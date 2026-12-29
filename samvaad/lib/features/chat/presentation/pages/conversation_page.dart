import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/presence/presence_providers.dart';
import '../../../../core/presence/user_presence.dart';
import '../../../../core/providers/notification_providers.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../../core/utils/presence_formatter.dart';
import '../../../../core/widgets/avatar_preview_dialog.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/controllers/onboarding_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/providers/profile_photo_providers.dart';
import '../../../calling/domain/entities/call.dart';
import '../../../calling/presentation/providers/call_providers.dart';
import '../../../safety/data/safety_service.dart';
import '../../data/services/voice_recorder_service.dart';
import '../../domain/entities/chat_wallpaper.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/repositories/chat_repository.dart';
import '../controllers/message_thread_controller.dart';
import '../providers/chat_providers.dart';
import '../providers/wallpaper_providers.dart';
import '../widgets/chat_display_style.dart';
import '../widgets/chat_wallpaper_background.dart';
import '../widgets/full_screen_image_viewer.dart';
import '../widgets/image_send_preview_dialog.dart';
import '../widgets/message_action_sheet.dart';
import '../widgets/message_status_icon.dart';
import '../widgets/typing_indicator_bubble.dart';
import '../widgets/voice_message_player.dart';
import '../widgets/voice_recorder_bar.dart';

final conversationDetailsProvider = StreamProvider.autoDispose
    .family<Conversation?, String>((ref, conversationId) {
      return ref
          .watch(chatRepositoryProvider)
          .watchConversation(conversationId);
    });

/// The messaging screen for one conversation.
class ConversationPage extends ConsumerStatefulWidget {
  const ConversationPage({
    required this.conversationId,
    required this.title,
    this.imagePicker,
    this.voiceRecorder,
    this.voicePlaybackFactory,
    super.key,
  });

  final String conversationId;
  final String title;
  final ImagePicker? imagePicker;
  final VoiceRecorderService? voiceRecorder;
  final VoicePlaybackController Function(Message message)? voicePlaybackFactory;

  @override
  ConsumerState<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends ConsumerState<ConversationPage> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  late final ImagePicker _picker;
  late final VoiceRecorderService _voiceRecorder;
  late final bool _ownsVoiceRecorder;
  late final ChatRepository _chatRepository;
  late final ActiveConversationNotifier _activeConversationNotifier;

  Timer? _midnightTimer;
  Timer? _typingIdleTimer;
  Timer? _recordingTicker;
  StreamSubscription<String>? _liveTranscriptSub;
  StreamSubscription<double>? _amplitudeSub;
  DateTime? _lastTypingSentAt;
  bool _isCurrentlyTyping = false;
  String? _cachedUserId;
  String? _lastReadSyncSignature;

  bool _isSearching = false;
  String _searchQuery = '';

  Message? _replyingTo;
  bool _isSending = false;
  bool _isUploadingMedia = false;
  bool _hasComposerText = false;

  bool _isRecordingVoice = false;
  Duration _recordingElapsed = Duration.zero;
  double _recordingAmplitude = 0.0;
  String _liveVoiceTranscript = '';
  RecordedVoiceNote? _pendingVoiceNote;

  @override
  void initState() {
    super.initState();
    _picker = widget.imagePicker ?? ImagePicker();
    _ownsVoiceRecorder = widget.voiceRecorder == null;
    _voiceRecorder = widget.voiceRecorder ?? DeviceVoiceRecorderService();
    _chatRepository = ref.read(chatRepositoryProvider);
    _activeConversationNotifier = ref.read(
      activeConversationIdProvider.notifier,
    );
    _liveTranscriptSub = _voiceRecorder.liveTranscriptStream.listen((text) {
      if (!mounted) return;
      setState(() {
        _liveVoiceTranscript = text;
      });
    });
    _amplitudeSub = _voiceRecorder.amplitudeStream.listen((level) {
      if (!mounted) return;
      setState(() {
        _recordingAmplitude = level;
      });
    });
    _textController.addListener(_onComposerTextChanged);
    _scheduleMidnightRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _activeConversationNotifier.setActive(widget.conversationId);
      final String? userId = ref.read(authStateChangesProvider).value?.id;
      _cachedUserId = userId;
      if (userId != null) {
        final UserPrivacySettings? privacy = ref
            .read(userPrivacyProvider(userId))
            .value;
        if (privacy != null) {
          _syncReadReceipts(
            userId: userId,
            signature: 'initial',
            showReadReceipts: privacy.showReadReceipts,
          );
        }
      }
    });
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  void _onComposerTextChanged() {
    final bool hasText = _textController.text.trim().isNotEmpty;
    if (hasText != _hasComposerText) {
      setState(() {
        _hasComposerText = hasText;
      });
    }

    final String? userId = _cachedUserId;
    if (userId == null) return;

    if (!hasText) {
      _clearTypingIndicator(userId);
      return;
    }

    final DateTime now = DateTime.now();
    final bool needsHeartbeat =
        !_isCurrentlyTyping ||
        _lastTypingSentAt == null ||
        now.difference(_lastTypingSentAt!) >= const Duration(seconds: 4);

    if (needsHeartbeat) {
      _isCurrentlyTyping = true;
      _lastTypingSentAt = now;
      unawaited(
        _chatRepository.setTypingStatus(
          conversationId: widget.conversationId,
          userId: userId,
          isTyping: true,
        ),
      );
    }

    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 3), () {
      _clearTypingIndicator(userId);
    });
  }

  void _clearTypingIndicator(String userId) {
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    if (!_isCurrentlyTyping) return;
    _isCurrentlyTyping = false;
    _lastTypingSentAt = null;
    unawaited(
      _chatRepository.setTypingStatus(
        conversationId: widget.conversationId,
        userId: userId,
        isTyping: false,
      ),
    );
  }

  Future<void> _syncReadReceipts({
    required String userId,
    required String signature,
    required bool showReadReceipts,
  }) async {
    final String key = '$signature:$showReadReceipts';
    if (_lastReadSyncSignature == key) return;
    _lastReadSyncSignature = key;

    if (showReadReceipts) {
      final result = await _chatRepository.markConversationAsRead(
        conversationId: widget.conversationId,
        userId: userId,
      );
      if (result.isFailure && mounted && _lastReadSyncSignature == key) {
        _lastReadSyncSignature = null;
      }
    } else {
      try {
        await ref
            .read(safetyServiceProvider)
            .clearUnreadCountOnly(
              conversationId: widget.conversationId,
              userId: userId,
            );
      } catch (_) {
        if (mounted && _lastReadSyncSignature == key) {
          _lastReadSyncSignature = null;
        }
      }
    }
  }

  bool _isDirectPeerBlocked(String currentUserId) {
    final Conversation? conv = ref
        .read(conversationDetailsProvider(widget.conversationId))
        .value;
    if (conv == null || conv.isGroup) return false;
    final String? peerId = conv.otherParticipantId(currentUserId);
    if (peerId == null) return false;
    final Set<String> blocked =
        ref.read(blockedUserIdsProvider(currentUserId)).value ??
        const <String>{};
    return blocked.contains(peerId);
  }

  Future<void> _toggleBlockUser({
    required String currentUserId,
    required String targetUserId,
    required bool currentlyBlocked,
  }) async {
    final SafetyService safety = ref.read(safetyServiceProvider);

    if (currentlyBlocked) {
      try {
        await safety.unblockUser(
          currentUserId: currentUserId,
          targetUserId: targetUserId,
        );
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('${widget.title} unblocked')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Couldn\'t unblock user: $e')));
        }
      }
      return;
    }

    final ThemeData theme = Theme.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Block ${widget.title}?'),
        content: const Text(
          'You won\'t be able to send messages or place calls to this user until you unblock them.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await safety.blockUser(
        currentUserId: currentUserId,
        targetUserId: targetUserId,
      );
      _clearTypingIndicator(currentUserId);
      if (_isRecordingVoice) {
        await _cancelVoiceRecording();
      }
      if (!mounted) return;
      setState(() {
        _replyingTo = null;
        _pendingVoiceNote = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${widget.title} blocked')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Couldn\'t block user: $e')));
      }
    }
  }

  Future<void> _showReportDialog({
    required String reporterId,
    required String targetUserId,
  }) async {
    String selected = SafetyService.reportReasons.first;
    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Report user'),
          content: RadioGroup<String>(
            groupValue: selected,
            onChanged: (val) {
              if (val != null) setDialogState(() => selected = val);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: SafetyService.reportReasons
                  .map(
                    (reason) => RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      title: Text(reason),
                      value: reason,
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    );

    if (submitted != true || !mounted) return;
    try {
      await ref
          .read(safetyServiceProvider)
          .reportUser(
            reporterId: reporterId,
            targetUserId: targetUserId,
            reason: selected,
            conversationId: widget.conversationId,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report submitted. Thank you.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Couldn\'t submit report: $e')));
      }
    }
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    _midnightTimer = Timer(ChatDateFormatter.durationUntilNextMidnight(), () {
      if (!mounted) return;
      setState(() {});
      _scheduleMidnightRefresh();
    });
  }

  @override
  void dispose() {
    _activeConversationNotifier.setActive(null);
    _midnightTimer?.cancel();
    _typingIdleTimer?.cancel();
    _recordingTicker?.cancel();
    _liveTranscriptSub?.cancel();
    _amplitudeSub?.cancel();
    if (_ownsVoiceRecorder) {
      unawaited(_voiceRecorder.dispose());
    }
    final String? uid = _cachedUserId;
    if (_isCurrentlyTyping && uid != null) {
      unawaited(
        _chatRepository.setTypingStatus(
          conversationId: widget.conversationId,
          userId: uid,
          isTyping: false,
        ),
      );
    }
    _textController.removeListener(_onComposerTextChanged);
    _textController.dispose();
    _searchController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _startReply(Message message) {
    if (message.deletedForEveryone) return;
    final String? userId = _cachedUserId;
    if (userId != null && _isDirectPeerBlocked(userId)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _replyingTo = message;
    });
    _inputFocusNode.requestFocus();
  }

  Future<void> _send(String currentUserId) async {
    if (_isDirectPeerBlocked(currentUserId)) return;
    final String text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    _clearTypingIndicator(currentUserId);
    final Message? replyTarget = _replyingTo;
    _textController.clear();
    setState(() {
      _replyingTo = null;
      _isSending = true;
    });

    final result = await _chatRepository.sendMessage(
      conversationId: widget.conversationId,
      senderId: currentUserId,
      text: text,
      replyToMessageId: replyTarget?.id,
      replyToSenderId: replyTarget?.senderId,
      replyToText: replyTarget?.previewLabel,
    );

    if (!mounted) return;
    setState(() {
      _isSending = false;
    });

    result.fold(
      onSuccess: (_) {},
      onFailure: (failure) {
        if (_textController.text.isEmpty) {
          _textController.text = text;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t send: ${failure.message}')),
        );
      },
    );
  }

  Future<void> _startVoiceRecording() async {
    final String? userId = _cachedUserId;
    if (userId != null && _isDirectPeerBlocked(userId)) return;
    if (_isRecordingVoice || _isUploadingMedia) return;
    try {
      final bool started = await _voiceRecorder.startRecording();
      if (!mounted) return;
      if (!started) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission is required for voice notes.'),
          ),
        );
        return;
      }

      unawaited(HapticFeedback.mediumImpact());
      _recordingTicker?.cancel();
      setState(() {
        _isRecordingVoice = true;
        _recordingElapsed = Duration.zero;
        _recordingAmplitude = 0.0;
        _liveVoiceTranscript = '';
        _pendingVoiceNote = null;
      });
      _recordingTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecordingVoice) return;
        setState(() {
          _recordingElapsed += const Duration(seconds: 1);
        });
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Couldn\'t start recording: $e')));
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordingTicker?.cancel();
    _recordingTicker = null;
    await _voiceRecorder.cancelRecording();
    if (!mounted) return;
    setState(() {
      _isRecordingVoice = false;
      _recordingElapsed = Duration.zero;
      _recordingAmplitude = 0.0;
      _liveVoiceTranscript = '';
      _pendingVoiceNote = null;
    });
  }

  Future<void> _stopAndReviewVoiceRecording() async {
    _recordingTicker?.cancel();
    _recordingTicker = null;
    final RecordedVoiceNote? note = await _voiceRecorder.stopRecording();
    if (!mounted) return;
    setState(() {
      _isRecordingVoice = false;
      _recordingElapsed = Duration.zero;
      _recordingAmplitude = 0.0;
      _pendingVoiceNote = note;
    });
    if (note == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn\'t capture audio. Please try recording again.'),
        ),
      );
    }
  }

  Future<void> _sendVoiceNote({
    required String currentUserId,
    required RecordedVoiceNote note,
    required String caption,
  }) async {
    final Message? replyTarget = _replyingTo;
    setState(() {
      _replyingTo = null;
      _pendingVoiceNote = null;
      _isUploadingMedia = true;
    });

    final result = await _chatRepository.sendAudioMessage(
      conversationId: widget.conversationId,
      senderId: currentUserId,
      audioBytes: note.bytes,
      fileName: note.fileName,
      durationMs: note.duration.inMilliseconds,
      transcript: caption,
      replyToMessageId: replyTarget?.id,
      replyToSenderId: replyTarget?.senderId,
      replyToText: replyTarget?.previewLabel,
    );

    if (!mounted) return;
    setState(() {
      _isUploadingMedia = false;
    });

    result.fold(
      onSuccess: (_) {},
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Couldn\'t send voice note: ${failure.message}'),
          ),
        );
      },
    );
  }

  Future<void> _showAttachmentPicker(String currentUserId) async {
    if (_isDirectPeerBlocked(currentUserId) || _isUploadingMedia) return;
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Take a photo'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null || !mounted) return;
    await _pickAndSendImage(currentUserId: currentUserId, source: source);
  }

  Future<void> _pickAndSendImage({
    required String currentUserId,
    required ImageSource source,
  }) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      final Uint8List bytes = await picked.readAsBytes();
      if (!mounted) return;

      final String? caption = await showImageSendPreviewDialog(
        context: context,
        imageBytes: bytes,
        recipientTitle: widget.title,
      );
      if (caption == null || !mounted) return;

      final Message? replyTarget = _replyingTo;
      setState(() {
        _replyingTo = null;
        _isUploadingMedia = true;
      });

      final result = await _chatRepository.sendImageMessage(
        conversationId: widget.conversationId,
        senderId: currentUserId,
        imageBytes: bytes,
        fileName: picked.name,
        caption: caption,
        replyToMessageId: replyTarget?.id,
        replyToSenderId: replyTarget?.senderId,
        replyToText: replyTarget?.previewLabel,
      );

      if (!mounted) return;
      setState(() {
        _isUploadingMedia = false;
      });

      result.fold(
        onSuccess: (_) {},
        onFailure: (failure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Couldn\'t send photo: ${failure.message}')),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploadingMedia = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Couldn\'t select photo: $e')));
    }
  }

  Future<void> _toggleReaction({
    required Message message,
    required String currentUserId,
    required String emoji,
  }) async {
    final result = await _chatRepository.toggleReaction(
      conversationId: widget.conversationId,
      messageId: message.id,
      userId: currentUserId,
      emoji: emoji,
    );
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {},
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t react: ${failure.message}')),
        );
      },
    );
  }

  Future<void> _deleteMessageForMe({
    required Message message,
    required String currentUserId,
  }) async {
    final result = await _chatRepository.deleteMessageForUser(
      conversationId: widget.conversationId,
      messageId: message.id,
      userId: currentUserId,
    );
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {},
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t delete: ${failure.message}')),
        );
      },
    );
  }

  Future<void> _deleteMessageForEveryone({
    required Message message,
    required String currentUserId,
  }) async {
    final result = await _chatRepository.deleteMessageForEveryone(
      conversationId: widget.conversationId,
      messageId: message.id,
      senderId: currentUserId,
    );
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {},
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t delete: ${failure.message}')),
        );
      },
    );
  }

  Future<void> _confirmClearOrDelete({
    required String currentUserId,
    required bool deleteConversation,
  }) async {
    final ThemeData theme = Theme.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            deleteConversation
                ? 'Delete chat with ${widget.title}?'
                : 'Clear this chat?',
          ),
          content: Text(
            deleteConversation
                ? 'Messages will be cleared for you and this chat will be removed from your chat list.'
                : 'Messages in this chat will be cleared from your view.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(deleteConversation ? 'Delete' : 'Clear'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final result = deleteConversation
        ? await _chatRepository.deleteConversationForUser(
            conversationId: widget.conversationId,
            userId: currentUserId,
          )
        : await _chatRepository.clearConversationHistoryForUser(
            conversationId: widget.conversationId,
            userId: currentUserId,
          );

    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        if (deleteConversation) {
          context.pop();
        } else {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Chat cleared')));
        }
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Action failed: ${failure.message}')),
        );
      },
    );
  }

  Future<void> _startCall(
    String currentUserId, {
    CallType callType = CallType.video,
  }) async {
    if (_isDirectPeerBlocked(currentUserId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unblock this user to place a call.')),
      );
      return;
    }

    final List<Permission> needed = callType == CallType.video
        ? <Permission>[Permission.camera, Permission.microphone]
        : <Permission>[Permission.microphone];
    final statuses = await needed.request();
    if (!mounted) return;
    if (!statuses.values.every((s) => s.isGranted)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            callType == CallType.video
                ? 'Camera and microphone access are required to call.'
                : 'Microphone access is required to call.',
          ),
        ),
      );
      return;
    }

    final conversationResult = await _chatRepository.getConversationById(
      widget.conversationId,
    );
    if (!mounted) return;

    conversationResult.fold(
      onSuccess: (conversation) async {
        final List<String> calleeIds = conversation.participantIds
            .where((id) => id != currentUserId)
            .toList();
        final Set<String> blockedIds =
            ref.read(blockedUserIdsProvider(currentUserId)).value ??
            const <String>{};
        if (!conversation.isGroup &&
            calleeIds.length == 1 &&
            blockedIds.contains(calleeIds.first)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unblock this user to place a call.')),
          );
          return;
        }

        final callResult = await ref
            .read(callRepositoryProvider)
            .startCall(
              callerId: currentUserId,
              calleeIds: calleeIds,
              conversationId: widget.conversationId,
              callType: callType,
            );
        if (!mounted) return;
        callResult.fold(
          onSuccess: (call) => context.push(AppRoutes.call, extra: call),
          onFailure: (failure) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Couldn\'t start call: ${failure.message}')),
          ),
        );
      },
      onFailure: (failure) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t start call: ${failure.message}')),
      ),
    );
  }

  void _showConversationInfoSheet({
    required BuildContext context,
    required String currentUserId,
    required String? otherId,
    required bool isGroup,
    required String? statusLabel,
  }) {
    final ThemeData theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return Consumer(
          builder: (context, ref, _) {
            final String? bio = (!isGroup && otherId != null)
                ? ref.watch(bioProvider(otherId)).value
                : null;
            final String? photoUrl = (!isGroup && otherId != null)
                ? ref.watch(userPhotoUrlProvider(otherId)).value
                : null;

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    GestureDetector(
                      onTap: (photoUrl != null && photoUrl.isNotEmpty)
                          ? () {
                              Navigator.of(sheetContext).pop();
                              showFullScreenAvatarViewer(
                                context: this.context,
                                userId: otherId,
                                photoUrl: photoUrl,
                                displayName: widget.title,
                              );
                            }
                          : null,
                      child: UserAvatar(
                        userId: otherId,
                        photoUrl: photoUrl,
                        displayName: widget.title,
                        isGroup: isGroup,
                        radius: 48,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (statusLabel != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        statusLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: statusLabel == 'Online'
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: statusLabel == 'Online'
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                    if (bio != null && bio.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        bio.trim(),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: <Widget>[
                        FilledButton.tonalIcon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _startCall(currentUserId);
                          },
                          icon: const Icon(Icons.videocam_outlined),
                          label: const Text('Video call'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            this.context.push(
                              AppRoutes.chatWallpaper,
                              extra: <String, String>{
                                'conversationId': widget.conversationId,
                                'title': widget.title,
                              },
                            );
                          },
                          icon: const Icon(Icons.wallpaper_outlined),
                          label: const Text('Wallpaper'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _senderLabelFor(String? senderId, String currentUserId) {
    if (senderId == null) return 'Message';
    if (senderId == currentUserId) return 'You';
    return widget.title;
  }

  String? _buildHeaderSubtitle({
    required bool isTyping,
    required bool isGroup,
    required UserPresence? presence,
    required DateTime now,
    required bool use24HourFormat,
  }) {
    if (isTyping) {
      return isGroup ? 'Someone is typing...' : 'typing...';
    }
    if (isGroup || presence == null) return null;
    if (presence.isEffectivelyOnline(now: now)) {
      return 'Online';
    }
    final DateTime? lastSeen = presence.visibleLastSeen;
    if (lastSeen != null) {
      return PresenceFormatter.formatLastSeen(
        lastSeen,
        now: now,
        use24HourFormat: use24HourFormat,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool use24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    final String? currentUserId = ref.watch(authStateChangesProvider).value?.id;
    _cachedUserId = currentUserId;

    if (currentUserId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final AsyncValue<CommunicationPreference?> preferenceAsync = ref.watch(
      communicationPreferenceProvider(currentUserId),
    );
    final ChatDisplayStyle style = ChatDisplayStyle.forPreference(
      preferenceAsync.value,
    );

    final AsyncValue<UserPrivacySettings> privacyAsync = ref.watch(
      userPrivacyProvider(currentUserId),
    );
    final UserPrivacySettings? loadedPrivacy = privacyAsync.value;

    final Set<String> blockedUserIds =
        ref.watch(blockedUserIdsProvider(currentUserId)).value ??
        const <String>{};

    final Conversation? conv = ref
        .watch(conversationDetailsProvider(widget.conversationId))
        .value;
    final bool isGroup = conv?.isGroup ?? false;
    final String? otherId = isGroup
        ? null
        : conv?.otherParticipantId(currentUserId);
    final bool isPeerBlocked =
        !isGroup && otherId != null && blockedUserIds.contains(otherId);
    final List<String> participantIds =
        conv?.participantIds ?? const <String>[];
    final DateTime? clearedAt = conv?.clearedAtFor(currentUserId);

    final DateTime now = DateTime.now();
    final List<String> activeTypers =
        conv?.activeTypingUserIds(excludeUserId: currentUserId, now: now) ??
        const <String>[];
    final bool isOtherTyping = activeTypers.isNotEmpty;

    final UserPresence? otherPresence = (!isGroup && otherId != null)
        ? ref.watch(userPresenceProvider(otherId)).value
        : null;
    final bool isOtherOnline =
        otherPresence?.isEffectivelyOnline(now: now) ?? false;

    final String? headerSubtitle = _buildHeaderSubtitle(
      isTyping: isOtherTyping,
      isGroup: isGroup,
      presence: otherPresence,
      now: now,
      use24HourFormat: use24HourFormat,
    );
    final bool highlightSubtitle = isOtherTyping || isOtherOnline;

    final ChatWallpaper wallpaper =
        ref.watch(conversationWallpaperProvider(widget.conversationId)).value ??
        const ChatWallpaper.defaultWallpaper();

    final AsyncValue<List<Message>> messagesAsync = ref.watch(
      messageThreadProvider(widget.conversationId),
    );

    final List<Message>? currentMessages = messagesAsync.value;
    if (loadedPrivacy != null &&
        currentMessages != null &&
        currentMessages.isNotEmpty) {
      final Message latest = currentMessages.last;
      final bool hasUnreadIncoming = currentMessages.any(
        (m) => m.senderId != currentUserId && !m.readBy.contains(currentUserId),
      );
      if (hasUnreadIncoming) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncReadReceipts(
            userId: currentUserId,
            signature: latest.id,
            showReadReceipts: loadedPrivacy.showReadReceipts,
          );
        });
      }
    }

    return PopScope(
      canPop: !_isSearching,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isSearching) {
          _toggleSearch();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          titleSpacing: 0,
          title: _isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Search messages…',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                  onChanged: (val) =>
                      setState(() => _searchQuery = val.trim().toLowerCase()),
                )
              : InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showConversationInfoSheet(
                    context: context,
                    currentUserId: currentUserId,
                    otherId: otherId,
                    isGroup: isGroup,
                    statusLabel: isOtherTyping ? 'Online' : headerSubtitle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: <Widget>[
                        Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            UserAvatar(
                              userId: otherId,
                              displayName: widget.title,
                              isGroup: isGroup,
                              radius: 18,
                            ),
                            if (isOtherOnline)
                              Positioned(
                                right: -1,
                                bottom: -1,
                                child: Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: theme.colorScheme.surface,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (headerSubtitle != null)
                                Text(
                                  headerSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: highlightSubtitle
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                    fontWeight: highlightSubtitle
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          actions: _isSearching
              ? <Widget>[
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close search',
                    onPressed: _toggleSearch,
                  ),
                ]
              : <Widget>[
                  IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: 'Search messages',
                    onPressed: _toggleSearch,
                  ),
                  IconButton(
                    icon: const Icon(Icons.call_outlined),
                    tooltip: 'Start voice call',
                    onPressed: () =>
                        _startCall(currentUserId, callType: CallType.voice),
                  ),
                  IconButton(
                    icon: const Icon(Icons.videocam_outlined),
                    tooltip: 'Start video call',
                    onPressed: () =>
                        _startCall(currentUserId, callType: CallType.video),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Chat options',
                    onSelected: (value) {
                      if (value == 'wallpaper') {
                        context.push(
                          AppRoutes.chatWallpaper,
                          extra: <String, String>{
                            'conversationId': widget.conversationId,
                            'title': widget.title,
                          },
                        );
                      } else if (value == 'block_toggle' && otherId != null) {
                        _toggleBlockUser(
                          currentUserId: currentUserId,
                          targetUserId: otherId,
                          currentlyBlocked: isPeerBlocked,
                        );
                      } else if (value == 'report' && otherId != null) {
                        _showReportDialog(
                          reporterId: currentUserId,
                          targetUserId: otherId,
                        );
                      } else if (value == 'clear') {
                        _confirmClearOrDelete(
                          currentUserId: currentUserId,
                          deleteConversation: false,
                        );
                      } else if (value == 'delete') {
                        _confirmClearOrDelete(
                          currentUserId: currentUserId,
                          deleteConversation: true,
                        );
                      }
                    },
                    itemBuilder: (context) => <PopupMenuEntry<String>>[
                      const PopupMenuItem<String>(
                        value: 'wallpaper',
                        child: Row(
                          children: <Widget>[
                            Icon(Icons.wallpaper_outlined, size: 20),
                            SizedBox(width: 12),
                            Text('Wallpaper'),
                          ],
                        ),
                      ),
                      if (!isGroup &&
                          otherId != null) ...<PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'block_toggle',
                          child: Row(
                            children: <Widget>[
                              Icon(
                                isPeerBlocked
                                    ? Icons.lock_open_outlined
                                    : Icons.block_outlined,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                isPeerBlocked ? 'Unblock user' : 'Block user',
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'report',
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.flag_outlined,
                                size: 20,
                                color: theme.colorScheme.error,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Report user',
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const PopupMenuItem<String>(
                        value: 'clear',
                        child: Row(
                          children: <Widget>[
                            Icon(Icons.cleaning_services_outlined, size: 20),
                            SizedBox(width: 12),
                            Text('Clear chat'),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Delete chat',
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
        ),
        body: ChatWallpaperBackground(
          wallpaper: wallpaper,
          child: Column(
            children: <Widget>[
              Expanded(
                child: messagesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: Text(
                      'Couldn\'t load messages.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  data: (messages) {
                    final List<Message> visibleMessages = messages
                        .where((m) => !m.isDeletedFor(currentUserId))
                        .where(
                          (m) =>
                              clearedAt == null || m.sentAt.isAfter(clearedAt),
                        )
                        .toList();

                    final List<Message> displayedMessages = _searchQuery.isEmpty
                        ? visibleMessages
                        : visibleMessages
                              .where(
                                (m) =>
                                    !m.deletedForEveryone &&
                                    !m.isCall &&
                                    m.text.toLowerCase().contains(_searchQuery),
                              )
                              .toList();

                    final bool showTyping =
                        isOtherTyping && _searchQuery.isEmpty && !isPeerBlocked;

                    final Widget listArea;
                    if (displayedMessages.isEmpty && !showTyping) {
                      listArea = Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withValues(
                              alpha: 0.88,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _searchQuery.isNotEmpty
                                ? 'No messages match "${_searchController.text.trim()}".'
                                : 'No messages yet. Say hello.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    } else {
                      final List<Message> reversedMessages = displayedMessages
                          .reversed
                          .toList();
                      final int extraTypingItem = showTyping ? 1 : 0;

                      listArea = ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        itemCount: reversedMessages.length + extraTypingItem,
                        itemBuilder: (context, index) {
                          if (showTyping && index == 0) {
                            return const TypingIndicatorBubble();
                          }

                          final int msgIndex = index - extraTypingItem;
                          final Message message = reversedMessages[msgIndex];
                          final bool isMine = message.senderId == currentUserId;
                          final bool isOldestInList =
                              msgIndex == reversedMessages.length - 1;
                          final bool showDateSeparator =
                              isOldestInList ||
                              !ChatDateFormatter.isSameCalendarDay(
                                message.sentAt,
                                reversedMessages[msgIndex + 1].sentAt,
                              );

                          final Widget bubble = _SwipeableMessageTile(
                            canReply:
                                !isPeerBlocked &&
                                !message.deletedForEveryone &&
                                !message.isCall,
                            onSwipeReply: () => _startReply(message),
                            child: _MessageBubble(
                              message: message,
                              isMine: isMine,
                              senderLabel: _senderLabelFor(
                                message.senderId,
                                currentUserId,
                              ),
                              style: style,
                              use24HourFormat: use24HourFormat,
                              participantIds: participantIds,
                              replySenderLabel: _senderLabelFor(
                                message.replyToSenderId,
                                currentUserId,
                              ),
                              onCallBack: (callType) =>
                                  _startCall(currentUserId, callType: callType),
                              voicePlaybackController: widget
                                  .voicePlaybackFactory
                                  ?.call(message),
                              onLongPress: () => showMessageActionSheet(
                                context: context,
                                message: message,
                                currentUserId: currentUserId,
                                onReact: (emoji) => _toggleReaction(
                                  message: message,
                                  currentUserId: currentUserId,
                                  emoji: emoji,
                                ),
                                onReply: () => _startReply(message),
                                onDeleteForMe: () => _deleteMessageForMe(
                                  message: message,
                                  currentUserId: currentUserId,
                                ),
                                onDeleteForEveryone: () =>
                                    _deleteMessageForEveryone(
                                      message: message,
                                      currentUserId: currentUserId,
                                    ),
                              ),
                              onTapReactionChip: (emoji) => _toggleReaction(
                                message: message,
                                currentUserId: currentUserId,
                                emoji: emoji,
                              ),
                            ),
                          );

                          final Widget messageWidget =
                              (style.announceIncomingMessages && !isMine)
                              ? Semantics(liveRegion: true, child: bubble)
                              : bubble;

                          if (!showDateSeparator) {
                            return messageWidget;
                          }

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _DateSeparatorPill(
                                label: ChatDateFormatter.formatDateSeparator(
                                  message.sentAt,
                                  now: now,
                                ),
                              ),
                              messageWidget,
                            ],
                          );
                        },
                      );
                    }

                    if (_searchQuery.isEmpty) {
                      return listArea;
                    }

                    final int matchCount = displayedMessages.length;
                    final String matchLabel = matchCount == 1
                        ? '1 match'
                        : '$matchCount matches';

                    return Column(
                      children: <Widget>[
                        _SearchMatchBanner(label: matchLabel),
                        Expanded(child: listArea),
                      ],
                    );
                  },
                ),
              ),
              if (_isUploadingMedia)
                const LinearProgressIndicator(minHeight: 2.5),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: isPeerBlocked
                      ? _BlockedUserBanner(
                          onUnblock: () => _toggleBlockUser(
                            currentUserId: currentUserId,
                            targetUserId: otherId,
                            currentlyBlocked: true,
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (_replyingTo != null)
                              _ReplyComposerBanner(
                                senderLabel: _senderLabelFor(
                                  _replyingTo!.senderId,
                                  currentUserId,
                                ),
                                quotedText: _replyingTo!.previewLabel,
                                onCancel: () =>
                                    setState(() => _replyingTo = null),
                              ),
                            if (_isRecordingVoice)
                              ActiveVoiceRecordingBar(
                                elapsed: _recordingElapsed,
                                amplitude: _recordingAmplitude,
                                liveTranscript: _liveVoiceTranscript,
                                onCancel: _cancelVoiceRecording,
                                onStopAndReview: _stopAndReviewVoiceRecording,
                              )
                            else if (_pendingVoiceNote != null)
                              VoiceNoteReviewBar(
                                note: _pendingVoiceNote!,
                                isSending: _isUploadingMedia,
                                onDiscard: () =>
                                    setState(() => _pendingVoiceNote = null),
                                onSend: (caption) => _sendVoiceNote(
                                  currentUserId: currentUserId,
                                  note: _pendingVoiceNote!,
                                  caption: caption,
                                ),
                              )
                            else
                              Row(
                                children: <Widget>[
                                  Semantics(
                                    button: true,
                                    label: 'Attach photo',
                                    enabled: !_isUploadingMedia,
                                    child: IconButton(
                                      onPressed: _isUploadingMedia
                                          ? null
                                          : () => _showAttachmentPicker(
                                              currentUserId,
                                            ),
                                      icon: const Icon(
                                        Icons.add_photo_alternate_outlined,
                                      ),
                                      tooltip: 'Attach photo',
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _textController,
                                      focusNode: _inputFocusNode,
                                      minLines: 1,
                                      maxLines: 4,
                                      textCapitalization:
                                          TextCapitalization.sentences,
                                      decoration: InputDecoration(
                                        hintText: 'Message',
                                        filled: true,
                                        fillColor: theme.colorScheme.surface
                                            .withValues(alpha: 0.94),
                                        suffixIcon: _hasComposerText
                                            ? null
                                            : IconButton(
                                                onPressed: _isUploadingMedia
                                                    ? null
                                                    : _startVoiceRecording,
                                                icon: const Icon(
                                                  Icons.mic_none_rounded,
                                                ),
                                                tooltip: 'Record voice message',
                                              ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: theme
                                                .colorScheme
                                                .outlineVariant
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: theme
                                                .colorScheme
                                                .outlineVariant
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                      ),
                                      onSubmitted: (_) => _send(currentUserId),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Semantics(
                                    button: true,
                                    label: 'Send message',
                                    enabled: !_isSending,
                                    child: IconButton.filled(
                                      onPressed: _isSending
                                          ? null
                                          : () => _send(currentUserId),
                                      icon: const Icon(Icons.send),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockedUserBanner extends StatelessWidget {
  const _BlockedUserBanner({required this.onUnblock});

  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.96,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.block_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You blocked this user. Unblock to send messages or call.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onUnblock, child: const Text('Unblock')),
        ],
      ),
    );
  }
}

class _SearchMatchBanner extends StatelessWidget {
  const _SearchMatchBanner({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.94),
          border: Border(
            bottom: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ReplyComposerBanner extends StatelessWidget {
  const _ReplyComposerBanner({
    required this.senderLabel,
    required this.quotedText,
    required this.onCancel,
  });

  final String senderLabel;
  final String quotedText;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 4,
            height: 36,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  senderLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  quotedText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: 'Cancel reply',
            visualDensity: VisualDensity.compact,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

class _SwipeableMessageTile extends StatefulWidget {
  const _SwipeableMessageTile({
    required this.canReply,
    required this.onSwipeReply,
    required this.child,
  });

  final bool canReply;
  final VoidCallback onSwipeReply;
  final Widget child;

  @override
  State<_SwipeableMessageTile> createState() => _SwipeableMessageTileState();
}

class _SwipeableMessageTileState extends State<_SwipeableMessageTile> {
  double _dragOffset = 0;
  bool _triggered = false;
  static const double _triggerThreshold = 54;

  @override
  Widget build(BuildContext context) {
    if (!widget.canReply) return widget.child;

    final ThemeData theme = Theme.of(context);
    final double progress = (_dragOffset / _triggerThreshold).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) {
        if (details.delta.dx > 0 || _dragOffset > 0) {
          setState(() {
            _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, 74.0);
          });
          if (_dragOffset >= _triggerThreshold && !_triggered) {
            _triggered = true;
            HapticFeedback.mediumImpact();
          }
        }
      },
      onHorizontalDragEnd: (_) {
        if (_triggered) {
          widget.onSwipeReply();
        }
        setState(() {
          _dragOffset = 0;
          _triggered = false;
        });
      },
      onHorizontalDragCancel: () {
        setState(() {
          _dragOffset = 0;
          _triggered = false;
        });
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          if (_dragOffset > 4)
            Opacity(
              opacity: progress,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.9),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.reply_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _DateSeparatorPill extends StatelessWidget {
  const _DateSeparatorPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.senderLabel,
    required this.style,
    required this.use24HourFormat,
    required this.participantIds,
    required this.replySenderLabel,
    required this.onLongPress,
    required this.onTapReactionChip,
    this.voicePlaybackController,
    this.onCallBack,
  });

  final Message message;
  final bool isMine;
  final String senderLabel;
  final ChatDisplayStyle style;
  final bool use24HourFormat;
  final List<String> participantIds;
  final String replySenderLabel;
  final VoidCallback onLongPress;
  final ValueChanged<String> onTapReactionChip;
  final VoicePlaybackController? voicePlaybackController;
  final ValueChanged<CallType>? onCallBack;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color bubbleColor = isMine
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.surfaceContainerHigh;
    final Color textColor = isMine
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;
    final Color timestampColor = isMine
        ? theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.72)
        : theme.colorScheme.onSurfaceVariant;

    final bool isDeleted = message.deletedForEveryone;
    final bool showImage = !isDeleted && message.isImage;
    final bool showAudio = !isDeleted && message.isAudio;
    final Map<String, int> reactionCounts = isDeleted
        ? const <String, int>{}
        : message.reactionCounts;

    final String formattedTime = ChatDateFormatter.formatMessageTime(
      message.sentAt,
      use24HourFormat: use24HourFormat,
    );

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          top: 4,
          bottom: reactionCounts.isNotEmpty ? 12 : 4,
        ),
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: showImage ? 8 : 14,
                  vertical: showImage ? 8 : 10,
                ),
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.78,
                  minWidth: showAudio ? 230 : 0,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isMine ? 16 : 4),
                    bottomRight: Radius.circular(isMine ? 4 : 16),
                  ),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.22,
                    ),
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (!isDeleted && message.hasReply)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            left: BorderSide(
                              color: theme.colorScheme.primary,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              replySenderLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              message.replyToText ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: textColor.withValues(alpha: 0.82),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (isDeleted)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.block_rounded,
                            size: 16,
                            color: timestampColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isMine
                                  ? 'You deleted this message'
                                  : 'This message was deleted',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: timestampColor,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        ],
                      )
                    else if (!isDeleted && message.isCall)
                      _CallHistoryContent(
                        message: message,
                        isMine: isMine,
                        textColor: textColor,
                        subtitleColor: timestampColor,
                        onCallBack: onCallBack,
                      )
                    else if (showAudio)
                      VoiceMessagePlayer(
                        audioUrl: message.audioUrl!,
                        initialDuration: message.audioDuration,
                        foregroundColor: textColor,
                        accentColor: theme.colorScheme.primary,
                        transcript: message.text,
                        controller: voicePlaybackController,
                      )
                    else ...<Widget>[
                      if (showImage)
                        GestureDetector(
                          onTap: () => showFullScreenChatImage(
                            context: context,
                            imageUrl: message.imageUrl!,
                            senderLabel: senderLabel,
                            timestampLabel: formattedTime,
                            caption: message.text,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxHeight: 260,
                                minWidth: 180,
                              ),
                              child: Image.network(
                                message.imageUrl!,
                                fit: BoxFit.cover,
                                semanticLabel: message.text.trim().isNotEmpty
                                    ? 'Shared photo: ${message.text}'
                                    : 'Shared photo',
                                loadingBuilder:
                                    (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return Container(
                                        height: 180,
                                        width: 220,
                                        color: Colors.black.withValues(
                                          alpha: 0.12,
                                        ),
                                        child: const Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      );
                                    },
                                errorBuilder: (context, error, stackTrace) =>
                                    Container(
                                      height: 140,
                                      width: 220,
                                      color: Colors.black.withValues(
                                        alpha: 0.12,
                                      ),
                                      child: const Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          size: 32,
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      if (message.text.trim().isNotEmpty)
                        Padding(
                          padding: EdgeInsets.only(
                            top: showImage ? 6 : 0,
                            left: showImage ? 4 : 0,
                            right: showImage ? 4 : 0,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              message.text,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: textColor,
                                fontSize:
                                    (theme.textTheme.bodyLarge?.fontSize ??
                                        17) *
                                    style.fontScale,
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (style.showTimestamps || isMine) ...<Widget>[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (style.showTimestamps)
                            Text(
                              formattedTime,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: timestampColor,
                              ),
                            ),
                          if (isMine &&
                              !isDeleted &&
                              !message.isCall) ...<Widget>[
                            const SizedBox(width: 4),
                            MessageStatusIcon(
                              status: message.statusFor(
                                participantIds: participantIds,
                              ),
                              defaultColor: timestampColor,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (reactionCounts.isNotEmpty)
                Positioned(
                  bottom: -14,
                  right: isMine ? 8 : null,
                  left: isMine ? null : 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: reactionCounts.entries.map((entry) {
                        return GestureDetector(
                          onTap: () => onTapReactionChip(entry.key),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Text(
                              entry.value > 1
                                  ? '${entry.key} ${entry.value}'
                                  : entry.key,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallHistoryContent extends StatelessWidget {
  const _CallHistoryContent({
    required this.message,
    required this.isMine,
    required this.textColor,
    required this.subtitleColor,
    this.onCallBack,
  });

  final Message message;
  final bool isMine;
  final Color textColor;
  final Color subtitleColor;
  final ValueChanged<CallType>? onCallBack;

  String _formatDuration(int seconds) {
    if (seconds < 60) return '$seconds sec';
    final int hours = seconds ~/ 3600;
    final int minutes = (seconds % 3600) ~/ 60;
    final int rem = seconds % 60;
    if (hours > 0) return '$hours hr $minutes min';
    return rem > 0 ? '$minutes min $rem sec' : '$minutes min';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isVideo = message.isVideoCall;
    final String kind = isVideo ? 'video call' : 'voice call';
    final String status = message.callStatus ?? 'ended';
    final bool isMissedOrDeclined =
        status == 'declined' ||
        (!isMine && (status == 'missed' || status == 'cancelled'));

    final String title = switch (status) {
      'missed' => isMine ? 'No answer' : 'Missed $kind',
      'declined' => isMine ? 'Call declined' : 'Declined $kind',
      'cancelled' => isMine ? 'Cancelled $kind' : 'Missed $kind',
      _ => isMine ? 'Outgoing $kind' : 'Incoming $kind',
    };

    final String subtitle = status == 'ended'
        ? _formatDuration(message.callDurationSeconds ?? 0)
        : (isVideo ? 'Video call' : 'Voice call');

    final IconData directionIcon = isMissedOrDeclined
        ? (isMine ? Icons.call_missed_outgoing : Icons.call_missed)
        : (isMine ? Icons.call_made : Icons.call_received);

    final Color accentColor = isMissedOrDeclined
        ? theme.colorScheme.error
        : textColor;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(directionIcon, size: 20, color: accentColor),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: isVideo ? 'Call back (video)' : 'Call back (voice)',
          icon: Icon(
            isVideo ? Icons.videocam_outlined : Icons.call_outlined,
            color: theme.colorScheme.primary,
            size: 20,
          ),
          onPressed: onCallBack == null
              ? null
              : () => onCallBack!(isVideo ? CallType.video : CallType.voice),
        ),
      ],
    );
  }
}
