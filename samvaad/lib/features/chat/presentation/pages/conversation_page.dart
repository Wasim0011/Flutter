import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/providers/notification_providers.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../../core/widgets/avatar_preview_dialog.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/controllers/onboarding_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/providers/profile_photo_providers.dart';
import '../../../calling/presentation/providers/call_providers.dart';
import '../../domain/entities/chat_wallpaper.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../controllers/message_thread_controller.dart';
import '../providers/chat_providers.dart';
import '../providers/wallpaper_providers.dart';
import '../widgets/chat_display_style.dart';
import '../widgets/chat_wallpaper_background.dart';
import '../widgets/message_status_icon.dart';

final conversationDetailsProvider = FutureProvider.autoDispose
    .family<Conversation?, String>((ref, conversationId) async {
      final result = await ref
          .watch(chatRepositoryProvider)
          .getConversationById(conversationId);
      return result.fold(onSuccess: (c) => c, onFailure: (_) => null);
    });

/// The messaging screen for one conversation.
class ConversationPage extends ConsumerStatefulWidget {
  const ConversationPage({
    required this.conversationId,
    required this.title,
    super.key,
  });

  final String conversationId;
  final String title;

  @override
  ConsumerState<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends ConsumerState<ConversationPage> {
  final _textController = TextEditingController();
  Timer? _midnightTimer;
  String? _lastReadSyncSignature;
  late final ActiveConversationNotifier _activeConversationNotifier;

  @override
  void initState() {
    super.initState();
    _activeConversationNotifier = ref.read(
      activeConversationIdProvider.notifier,
    );
    _scheduleMidnightRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _activeConversationNotifier.setActive(widget.conversationId);
      final String? userId = ref.read(authStateChangesProvider).value?.id;
      if (userId != null) {
        _syncReadReceipts(userId: userId, signature: 'initial');
      }
    });
  }

  Future<void> _syncReadReceipts({
    required String userId,
    required String signature,
  }) async {
    if (_lastReadSyncSignature == signature) return;
    _lastReadSyncSignature = signature;

    final result = await ref
        .read(chatRepositoryProvider)
        .markConversationAsRead(
          conversationId: widget.conversationId,
          userId: userId,
        );

    if (result.isFailure && mounted && _lastReadSyncSignature == signature) {
      _lastReadSyncSignature = null;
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
    _textController.dispose();
    super.dispose();
  }

  void _send(String currentUserId) {
    final String text = _textController.text;
    if (text.trim().isEmpty) return;
    ref
        .read(sendMessageControllerProvider.notifier)
        .send(
          conversationId: widget.conversationId,
          senderId: currentUserId,
          text: text,
        );
    _textController.clear();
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

    final repo = ref.read(chatRepositoryProvider);
    final result = deleteConversation
        ? await repo.deleteConversationForUser(
            conversationId: widget.conversationId,
            userId: currentUserId,
          )
        : await repo.clearConversationHistoryForUser(
            conversationId: widget.conversationId,
            userId: currentUserId,
          );

    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        ref.invalidate(conversationDetailsProvider(widget.conversationId));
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

  Future<void> _startCall(String currentUserId) async {
    final conversationResult = await ref
        .read(chatRepositoryProvider)
        .getConversationById(widget.conversationId);

    if (!mounted) return;

    conversationResult.fold(
      onSuccess: (conversation) async {
        final calleeIds = conversation.participantIds
            .where((id) => id != currentUserId)
            .toList();
        final callResult = await ref
            .read(callRepositoryProvider)
            .startCall(
              callerId: currentUserId,
              calleeIds: calleeIds,
              conversationId: widget.conversationId,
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
                        showBorder: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool use24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    final String? currentUserId = ref.watch(authStateChangesProvider).value?.id;

    if (currentUserId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final AsyncValue<CommunicationPreference?> preferenceAsync = ref.watch(
      communicationPreferenceProvider(currentUserId),
    );
    final ChatDisplayStyle style = ChatDisplayStyle.forPreference(
      preferenceAsync.value,
    );

    final Conversation? conv = ref
        .watch(conversationDetailsProvider(widget.conversationId))
        .value;
    final bool isGroup = conv?.isGroup ?? false;
    final String? otherId = isGroup
        ? null
        : conv?.otherParticipantId(currentUserId);
    final List<String> participantIds =
        conv?.participantIds ?? const <String>[];
    final DateTime? clearedAt = conv?.clearedAtFor(currentUserId);

    final ChatWallpaper wallpaper =
        ref.watch(conversationWallpaperProvider(widget.conversationId)).value ??
        const ChatWallpaper.defaultWallpaper();

    final AsyncValue<List<Message>> messagesAsync = ref.watch(
      messageThreadProvider(widget.conversationId),
    );
    final SendMessageState sendState = ref.watch(sendMessageControllerProvider);

    final List<Message>? currentMessages = messagesAsync.value;
    if (currentMessages != null && currentMessages.isNotEmpty) {
      final Message latest = currentMessages.last;
      final bool hasUnreadIncoming = currentMessages.any(
        (m) => m.senderId != currentUserId && !m.readBy.contains(currentUserId),
      );
      if (hasUnreadIncoming) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncReadReceipts(userId: currentUserId, signature: latest.id);
        });
      }
    }

    ref.listen<SendMessageState>(sendMessageControllerProvider, (
      previous,
      next,
    ) {
      if (next is SendMessageFailed && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t send: ${next.message}')),
        );
      }
    });

    final DateTime now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showConversationInfoSheet(
            context: context,
            currentUserId: currentUserId,
            otherId: otherId,
            isGroup: isGroup,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Row(
              children: <Widget>[
                UserAvatar(
                  userId: otherId,
                  displayName: widget.title,
                  isGroup: isGroup,
                  radius: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.videocam_outlined),
            tooltip: 'Start video call',
            onPressed: () => _startCall(currentUserId),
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
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Text(
                    'Couldn\'t load messages.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
                data: (messages) {
                  final List<Message> visibleMessages = clearedAt == null
                      ? messages
                      : messages
                            .where((m) => m.sentAt.isAfter(clearedAt))
                            .toList();

                  if (visibleMessages.isEmpty) {
                    return Center(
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
                          'No messages yet. Say hello.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }

                  final List<Message> reversedMessages = visibleMessages
                      .reversed
                      .toList();
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    itemCount: reversedMessages.length,
                    itemBuilder: (context, index) {
                      final Message message = reversedMessages[index];
                      final bool isMine = message.senderId == currentUserId;
                      final bool isOldestInList =
                          index == reversedMessages.length - 1;
                      final bool showDateSeparator =
                          isOldestInList ||
                          !ChatDateFormatter.isSameCalendarDay(
                            message.sentAt,
                            reversedMessages[index + 1].sentAt,
                          );

                      final Widget bubble = _MessageBubble(
                        message: message,
                        isMine: isMine,
                        style: style,
                        use24HourFormat: use24HourFormat,
                        participantIds: participantIds,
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
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Message',
                          filled: true,
                          fillColor: theme.colorScheme.surface.withValues(
                            alpha: 0.94,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide(
                              color: theme.colorScheme.outlineVariant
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
                      enabled: sendState is! SendMessageSending,
                      child: IconButton.filled(
                        onPressed: sendState is SendMessageSending
                            ? null
                            : () => _send(currentUserId),
                        icon: const Icon(Icons.send),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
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
    required this.style,
    required this.use24HourFormat,
    required this.participantIds,
  });

  final Message message;
  final bool isMine;
  final ChatDisplayStyle style;
  final bool use24HourFormat;
  final List<String> participantIds;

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

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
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
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.22),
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
            Text(
              message.text,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: textColor,
                fontSize:
                    (theme.textTheme.bodyLarge?.fontSize ?? 17) *
                    style.fontScale,
              ),
            ),
            if (style.showTimestamps || isMine) ...<Widget>[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (style.showTimestamps)
                    Text(
                      ChatDateFormatter.formatMessageTime(
                        message.sentAt,
                        use24HourFormat: use24HourFormat,
                      ),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        color: timestampColor,
                      ),
                    ),
                  if (isMine) ...<Widget>[
                    const SizedBox(width: 4),
                    MessageStatusIcon(
                      status: message.statusFor(participantIds: participantIds),
                      defaultColor: timestampColor,
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
