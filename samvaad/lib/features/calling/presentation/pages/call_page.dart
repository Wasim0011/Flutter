import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:material_ui/material_ui.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/controllers/onboarding_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../translation/presentation/providers/translation_providers.dart';
import '../../data/services/call_tone_player.dart';
import '../../domain/entities/call.dart';
import '../controllers/call_session_controller.dart';
import '../controllers/caption_controller.dart';
import '../providers/call_providers.dart';
import '../providers/incoming_call_providers.dart';

class CallPage extends ConsumerStatefulWidget {
  const CallPage({required this.call, super.key});

  final Call call;

  @override
  ConsumerState<CallPage> createState() => _CallPageState();
}

class _CallPageState extends ConsumerState<CallPage> {
  static const Duration _ringTimeout = Duration(seconds: 35);

  final CallTonePlayer _tonePlayer = CallTonePlayer();

  bool _micOn = true;
  late bool _cameraOn;
  late bool _speakerOn;
  bool _joinTriggered = false;
  bool _captionsSetupDone = false;
  bool _signCaptureAllowed = false;
  bool _isSwitchingCamera = false;
  bool _closing = false;

  String? _captionLocaleId;
  double _captionFontSize = 18;
  bool _captionHighContrast = false;

  Timer? _ringTimeoutTimer;
  Timer? _durationTimer;
  DateTime? _answeredAt;
  Duration _elapsed = Duration.zero;
  bool _ringbackPlaying = false;

  Room? _attachedRoom;
  EventsListener<RoomEvent>? _roomListener;
  CaptionSpeechService? _captionService;
  SignFrameCaptureService? _signCaptureService;

  @override
  void initState() {
    super.initState();
    _cameraOn = widget.call.isVideo;
    _speakerOn = widget.call.isVideo;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(captionFeedProvider.notifier).clear();
      final String? userId = ref.read(authStateChangesProvider).value?.id;
      _maybeStartJoin(userId);
      _syncConnectedRoom();
      _syncCallLifecycle(widget.call, userId);
    });
  }

  void _maybeStartJoin(String? userId) {
    if (userId == null || _joinTriggered) return;
    final CallSessionState state = ref.read(callSessionControllerProvider);
    if (state is! CallSessionIdle) return;

    _joinTriggered = true;
    unawaited(
      ref
          .read(callSessionControllerProvider.notifier)
          .join(callId: widget.call.id, call: widget.call, userId: userId),
    );
  }

  void _syncCallLifecycle(Call liveCall, String? userId) {
    if (_closing || userId == null) return;
    final bool isCaller = liveCall.callerId == userId;

    if (liveCall.status == CallStatus.ringing && isCaller) {
      if (!_ringbackPlaying) {
        _ringbackPlaying = true;
        unawaited(_tonePlayer.playRingback());
      }
      _ringTimeoutTimer ??= Timer(_ringTimeout, () {
        if (_closing || !mounted) return;
        unawaited(ref.read(callRepositoryProvider).markMissed(widget.call.id));
      });
    } else {
      if (_ringbackPlaying) {
        _ringbackPlaying = false;
        unawaited(_tonePlayer.stop());
      }
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
    }

    if (liveCall.status == CallStatus.active) {
      _answeredAt ??= liveCall.answeredAt ?? DateTime.now();
      _durationTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _answeredAt == null) return;
        setState(() {
          _elapsed = DateTime.now().difference(_answeredAt!);
        });
      });
    }

    if (liveCall.status == CallStatus.declined ||
        liveCall.status == CallStatus.missed ||
        liveCall.status == CallStatus.cancelled ||
        liveCall.status == CallStatus.ended) {
      final String message = switch (liveCall.status) {
        CallStatus.declined => 'Call declined',
        CallStatus.missed => 'No answer',
        CallStatus.cancelled => 'Call cancelled',
        _ => 'Call ended',
      };
      unawaited(_finishAndClose(userId: userId, snackMessage: message));
    }
  }

  Future<void> _finishAndClose({
    required String? userId,
    String? snackMessage,
  }) async {
    if (_closing) return;
    _closing = true;
    _ringTimeoutTimer?.cancel();
    _durationTimer?.cancel();
    unawaited(_tonePlayer.stop());
    await _captionService?.stop();
    _signCaptureService?.stop();
    ref.read(captionFeedProvider.notifier).clear();

    await ref
        .read(callSessionControllerProvider.notifier)
        .leave(widget.call.id, endedBy: userId);

    if (!mounted) return;
    if (snackMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(snackMessage)));
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _syncConnectedRoom() {
    if (!mounted) return;
    final CallSessionState state = ref.read(callSessionControllerProvider);
    if (state is! CallSessionConnected) return;

    _attachRoom(state.room);

    final String? userId = ref.read(authStateChangesProvider).value?.id;
    if (userId == null || _captionsSetupDone) return;

    final AsyncValue<CommunicationPreference?> prefAsync = ref.read(
      communicationPreferenceProvider(userId),
    );
    if (prefAsync.isLoading) return;

    _setupCaptions(state.room, userId, prefAsync.value);
  }

  void _attachRoom(Room room) {
    if (_attachedRoom == room) return;
    unawaited(_roomListener?.dispose());
    _attachedRoom = room;
    _captionsSetupDone = false;

    final EventsListener<RoomEvent> listener = room.createListener();
    _roomListener = listener;

    void refresh() {
      if (mounted) setState(() {});
    }

    listener
      ..on<ParticipantConnectedEvent>((_) => refresh())
      ..on<ParticipantDisconnectedEvent>((_) => refresh())
      ..on<TrackSubscribedEvent>((_) => refresh())
      ..on<TrackUnsubscribedEvent>((_) => refresh())
      ..on<TrackPublishedEvent>((_) => refresh())
      ..on<TrackUnpublishedEvent>((_) => refresh())
      ..on<TrackMutedEvent>((_) => refresh())
      ..on<TrackUnmutedEvent>((_) => refresh())
      ..on<LocalTrackPublishedEvent>((_) => refresh())
      ..on<LocalTrackUnpublishedEvent>((_) => refresh())
      ..on<DataReceivedEvent>(_handleDataReceived);
  }

  void _handleDataReceived(DataReceivedEvent event) {
    if (!mounted) return;
    try {
      final Object? decoded = jsonDecode(utf8.decode(event.data));
      if (decoded is! Map<String, dynamic>) return;
      final Object? senderId = decoded['senderId'];
      final Object? text = decoded['text'];
      final Object? isFinal = decoded['isFinal'];
      if (senderId is! String || text is! String || isFinal is! bool) return;
      if (text.trim().isEmpty) return;

      final CaptionSource source =
          decoded['source'] == CaptionSource.signLanguageGuess.name
          ? CaptionSource.signLanguageGuess
          : CaptionSource.speech;

      ref
          .read(captionFeedProvider.notifier)
          .update(
            CaptionLine(
              participantId: senderId,
              text: text.trim(),
              isFinal: isFinal,
              source: source,
            ),
          );
    } catch (_) {
      // Ignore malformed data packets.
    }
  }

  void _setupSignCapture(Room room, String userId) {
    _signCaptureService = SignFrameCaptureService(
      repository: ref.read(signInterpretationRepositoryProvider),
      localParticipantId: userId,
      room: room,
      onInterpretation: (line) =>
          ref.read(captionFeedProvider.notifier).update(line),
      captureFrame: () => _captureLocalVideoFrame(room),
    );
  }

  Future<Uint8List?> _captureLocalVideoFrame(Room room) async {
    try {
      final LocalVideoTrack? track = room
          .localParticipant
          ?.videoTrackPublications
          .where((pub) => !pub.muted && pub.track is LocalVideoTrack)
          .map((pub) => pub.track!)
          .firstOrNull;
      if (track == null) return null;

      final ByteBuffer buffer = await track.mediaStreamTrack.captureFrame();
      final Uint8List bytes = buffer.asUint8List();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  void _syncSignCapture({required bool captionsEnabled}) {
    if (captionsEnabled && _signCaptureAllowed && _cameraOn) {
      _signCaptureService?.start();
    } else {
      _signCaptureService?.stop();
    }
  }

  void _setupCaptions(
    Room room,
    String userId,
    CommunicationPreference? preference,
  ) {
    if (_captionsSetupDone) return;
    _captionsSetupDone = true;

    _signCaptureAllowed = preference == CommunicationPreference.signLanguage;
    final bool defaultOn =
        preference == CommunicationPreference.captionsFirst ||
        preference == CommunicationPreference.signLanguage;

    ref.read(captionsEnabledProvider.notifier).set(defaultOn);

    _captionService = CaptionSpeechService(
      room: room,
      localParticipantId: userId,
      localeId: _captionLocaleId,
      onLocalCaption: (line) =>
          ref.read(captionFeedProvider.notifier).update(line),
    );
    _setupSignCapture(room, userId);

    if (defaultOn) {
      if (_micOn) {
        unawaited(_captionService?.start());
      }
      _syncSignCapture(captionsEnabled: true);
    }
  }

  void _toggleCaptions(bool enabled) {
    ref.read(captionsEnabledProvider.notifier).set(enabled);
    if (enabled) {
      if (_micOn) unawaited(_captionService?.start());
    } else {
      unawaited(_captionService?.stop());
    }
    _syncSignCapture(captionsEnabled: enabled);
  }

  void _showCaptionSettingsSheet() {
    const List<(String label, String? localeId)> languages = [
      ('Default', null),
      ('English (IN)', 'en_IN'),
      ('Hindi', 'hi_IN'),
      ('English (US)', 'en_US'),
    ];
    const List<(String label, double size)> fontSizes = [
      ('Small', 14),
      ('Medium', 18),
      ('Large', 22),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.grey.shade900,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Caption & accessibility settings',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Caption language',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: languages.map((entry) {
                        final bool selected = _captionLocaleId == entry.$2;
                        return ChoiceChip(
                          label: Text(entry.$1),
                          selected: selected,
                          onSelected: (_) {
                            if (!mounted) return;
                            setState(() => _captionLocaleId = entry.$2);
                            setSheetState(() {});
                            unawaited(_captionService?.setLocale(entry.$2));
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Caption text size',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: fontSizes.map((entry) {
                        final bool selected = _captionFontSize == entry.$2;
                        return ChoiceChip(
                          label: Text(entry.$1),
                          selected: selected,
                          onSelected: (_) {
                            if (!mounted) return;
                            setState(() => _captionFontSize = entry.$2);
                            setSheetState(() {});
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'High-contrast captions',
                        style: TextStyle(color: Colors.white),
                      ),
                      subtitle: const Text(
                        'Solid black background with bold yellow text',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                      value: _captionHighContrast,
                      onChanged: (val) {
                        if (!mounted) return;
                        setState(() => _captionHighContrast = val);
                        setSheetState(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Sign language interpretation (beta)',
                        style: TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        _cameraOn
                            ? 'Uses Gemini AI on periodic camera frames'
                            : 'Turn on video to enable sign interpretation',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      value: _signCaptureAllowed,
                      onChanged: (val) {
                        if (!mounted) return;
                        setState(() => _signCaptureAllowed = val);
                        setSheetState(() {});
                        if (val && !ref.read(captionsEnabledProvider)) {
                          ref.read(captionsEnabledProvider.notifier).set(true);
                        }
                        _syncSignCapture(
                          captionsEnabled: ref.read(captionsEnabledProvider),
                        );
                      },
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

  Future<void> _switchCamera() async {
    if (_isSwitchingCamera || !_cameraOn) return;
    setState(() => _isSwitchingCamera = true);
    try {
      await ref.read(callSessionControllerProvider.notifier).switchCamera();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Couldn\'t switch camera: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSwitchingCamera = false);
      }
    }
  }

  String _formatElapsed(Duration duration) {
    final int hours = duration.inHours;
    final int minutes = duration.inMinutes.remainder(60);
    final int seconds = duration.inSeconds.remainder(60);
    final String mm = minutes.toString().padLeft(2, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  @override
  void dispose() {
    _ringTimeoutTimer?.cancel();
    _durationTimer?.cancel();
    unawaited(_tonePlayer.dispose());
    unawaited(_captionService?.stop());
    _signCaptureService?.stop();
    unawaited(_roomListener?.dispose());
    _roomListener = null;
    _attachedRoom = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String? userId = ref.watch(authStateChangesProvider).value?.id;
    final CallSessionState state = ref.watch(callSessionControllerProvider);
    final Call liveCall =
        ref.watch(watchCallProvider(widget.call.id)).value ?? widget.call;

    final String? peerId = userId == null
        ? null
        : widget.call.participantIds.where((id) => id != userId).firstOrNull;
    final CallPeerProfile? peer = peerId == null
        ? null
        : ref.watch(callPeerProfileProvider(peerId)).value;

    ref.listen<AsyncValue<AppUser?>>(authStateChangesProvider, (_, next) {
      _maybeStartJoin(next.value?.id);
      _syncConnectedRoom();
    });

    ref.listen<CallSessionState>(callSessionControllerProvider, (_, next) {
      if (next is CallSessionConnected) {
        _syncConnectedRoom();
      }
    });

    ref.listen<AsyncValue<Call?>>(watchCallProvider(widget.call.id), (_, next) {
      final Call? updated = next.value;
      if (updated != null) {
        _syncCallLifecycle(updated, userId);
      }
    });

    if (userId != null) {
      ref.listen<AsyncValue<CommunicationPreference?>>(
        communicationPreferenceProvider(userId),
        (_, next) {
          if (!next.isLoading) _syncConnectedRoom();
        },
      );
      ref.watch(communicationPreferenceProvider(userId));
    }

    final bool captionsEnabled = ref.watch(captionsEnabledProvider);
    final Map<String, CaptionLine> captions = ref.watch(captionFeedProvider);
    final bool isOutgoingRinging =
        liveCall.status == CallStatus.ringing && liveCall.callerId == userId;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_finishAndClose(userId: userId));
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              if (state is CallSessionFailed)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Couldn\'t join the call: ${state.message}',
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else if (isOutgoingRinging ||
                  (!widget.call.isVideo && !_cameraOn))
                _AudioOrRingingView(
                  peer: peer,
                  isGroup: liveCall.isGroup,
                  isVideo: liveCall.isVideo,
                  statusText: isOutgoingRinging
                      ? 'Ringing…'
                      : (state is CallSessionConnected
                            ? _formatElapsed(_elapsed)
                            : 'Connecting…'),
                )
              else if (state is CallSessionConnected)
                _ParticipantGrid(room: state.room, peerName: peer?.displayName)
              else
                _AudioOrRingingView(
                  peer: peer,
                  isGroup: liveCall.isGroup,
                  isVideo: liveCall.isVideo,
                  statusText: 'Connecting…',
                ),

              if (state is CallSessionConnected &&
                  !isOutgoingRinging &&
                  liveCall.status == CallStatus.active)
                Positioned(
                  top: 12,
                  left: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _formatElapsed(_elapsed),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),

              if (state is CallSessionConnected && !isOutgoingRinging)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Caption settings',
                        child: IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.tune_rounded),
                          tooltip: 'Caption settings',
                          onPressed: _showCaptionSettingsSheet,
                        ),
                      ),
                      if (_cameraOn) ...[
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Switch camera',
                          enabled: !_isSwitchingCamera,
                          child: IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.cameraswitch_rounded),
                            tooltip: 'Switch camera',
                            onPressed: _isSwitchingCamera
                                ? null
                                : _switchCamera,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              if (captionsEnabled && captions.isNotEmpty)
                Positioned(
                  bottom: 110,
                  left: 16,
                  right: 16,
                  child: Semantics(
                    liveRegion: true,
                    child: _CaptionsOverlay(
                      captions: captions,
                      fontSize: _captionFontSize,
                      highContrast: _captionHighContrast,
                    ),
                  ),
                ),

              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: _CallControls(
                  micOn: _micOn,
                  speakerOn: _speakerOn,
                  cameraOn: _cameraOn,
                  captionsOn: captionsEnabled,
                  onToggleMic: () {
                    final bool nextMicOn = !_micOn;
                    setState(() => _micOn = nextMicOn);
                    ref
                        .read(callSessionControllerProvider.notifier)
                        .toggleMicrophone(nextMicOn);
                    if (ref.read(captionsEnabledProvider)) {
                      if (nextMicOn) {
                        unawaited(_captionService?.start());
                      } else {
                        unawaited(_captionService?.stop());
                      }
                    }
                  },
                  onToggleSpeaker: () {
                    final bool nextSpeaker = !_speakerOn;
                    setState(() => _speakerOn = nextSpeaker);
                    ref
                        .read(callSessionControllerProvider.notifier)
                        .setSpeakerEnabled(nextSpeaker);
                  },
                  onToggleCamera: () {
                    final bool nextCameraOn = !_cameraOn;
                    setState(() => _cameraOn = nextCameraOn);
                    ref
                        .read(callSessionControllerProvider.notifier)
                        .toggleCamera(nextCameraOn);
                    _syncSignCapture(
                      captionsEnabled: ref.read(captionsEnabledProvider),
                    );
                  },
                  onToggleCaptions: () => _toggleCaptions(!captionsEnabled),
                  onHangUp: () => _finishAndClose(userId: userId),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioOrRingingView extends StatelessWidget {
  const _AudioOrRingingView({
    required this.peer,
    required this.isGroup,
    required this.isVideo,
    required this.statusText,
  });

  final CallPeerProfile? peer;
  final bool isGroup;
  final bool isVideo;
  final String statusText;

  @override
  Widget build(BuildContext context) {
    final String title = isGroup
        ? (isVideo ? 'Group video call' : 'Group voice call')
        : (peer?.displayName ?? 'Calling…');

    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 100),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 56,
              backgroundColor: Colors.grey.shade800,
              backgroundImage: peer?.photoUrl != null
                  ? NetworkImage(peer!.photoUrl!)
                  : null,
              child: peer?.photoUrl == null
                  ? const Icon(Icons.person, size: 56, color: Colors.white70)
                  : null,
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              statusText,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParticipantGrid extends StatelessWidget {
  const _ParticipantGrid({required this.room, this.peerName});

  final Room room;
  final String? peerName;

  @override
  Widget build(BuildContext context) {
    final List<Participant> participants = [
      room.localParticipant,
      ...room.remoteParticipants.values,
    ].whereType<Participant>().toList();

    final int columns = participants.length <= 1 ? 1 : 2;

    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 120),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
      ),
      itemCount: participants.length,
      itemBuilder: (context, index) {
        final Participant participant = participants[index];
        final bool isLocal = participant == room.localParticipant;
        if (isLocal) {
          return _ParticipantTile(
            key: ValueKey(participant.identity),
            participant: participant,
            label: 'You',
          );
        }
        return Consumer(
          key: ValueKey(participant.identity),
          builder: (context, ref, _) {
            final String? resolvedName = ref
                .watch(callPeerProfileProvider(participant.identity))
                .value
                ?.displayName;
            final String label =
                (resolvedName != null && resolvedName.trim().isNotEmpty)
                ? resolvedName.trim()
                : (peerName ?? 'Participant');
            return _ParticipantTile(participant: participant, label: label);
          },
        );
      },
    );
  }
}

class _ParticipantTile extends StatelessWidget {
  const _ParticipantTile({
    required this.participant,
    required this.label,
    super.key,
  });

  final Participant participant;
  final String label;

  @override
  Widget build(BuildContext context) {
    final VideoTrack? videoTrack = participant.videoTrackPublications
        .where((pub) => pub.track != null && !pub.muted)
        .map((pub) => pub.track as VideoTrack)
        .firstOrNull;
    final bool micEnabled = participant.isMicrophoneEnabled();

    return Container(
      margin: const EdgeInsets.all(2),
      color: Colors.grey.shade900,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (videoTrack != null)
            VideoTrackRenderer(videoTrack)
          else
            Center(
              child: Icon(Icons.person, size: 48, color: Colors.grey.shade600),
            ),
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!micEnabled) ...[
                    const Icon(
                      Icons.mic_off,
                      size: 14,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaptionsOverlay extends StatelessWidget {
  const _CaptionsOverlay({
    required this.captions,
    required this.fontSize,
    required this.highContrast,
  });

  final Map<String, CaptionLine> captions;
  final double fontSize;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final List<CaptionLine> lines = captions.values.toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: highContrast
            ? Colors.black
            : Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: highContrast
            ? Border.all(color: const Color(0xFFFFEE58), width: 2)
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines.map((line) {
          final bool isSign = line.source == CaptionSource.signLanguageGuess;
          final Color textColor = highContrast
              ? (isSign ? Colors.white : const Color(0xFFFFEE58))
              : (isSign ? Colors.amber.shade200 : Colors.white);

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSign)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.back_hand_outlined,
                      size: 16,
                      color: highContrast
                          ? const Color(0xFFFFEE58)
                          : Colors.amber,
                    ),
                  ),
                Flexible(
                  child: Text(
                    line.text,
                    style: TextStyle(
                      color: textColor,
                      fontSize: fontSize,
                      fontWeight: highContrast
                          ? FontWeight.w700
                          : FontWeight.w400,
                      fontStyle: isSign ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CallControls extends StatelessWidget {
  const _CallControls({
    required this.micOn,
    required this.speakerOn,
    required this.cameraOn,
    required this.captionsOn,
    required this.onToggleMic,
    required this.onToggleSpeaker,
    required this.onToggleCamera,
    required this.onToggleCaptions,
    required this.onHangUp,
  });

  final bool micOn;
  final bool speakerOn;
  final bool cameraOn;
  final bool captionsOn;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleSpeaker;
  final VoidCallback onToggleCamera;
  final VoidCallback onToggleCaptions;
  final VoidCallback onHangUp;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _ControlButton(
          icon: micOn ? Icons.mic : Icons.mic_off,
          label: micOn ? 'Mute' : 'Unmute',
          onPressed: onToggleMic,
        ),
        _ControlButton(
          icon: speakerOn ? Icons.volume_up : Icons.volume_off,
          label: speakerOn ? 'Earpiece' : 'Speaker',
          onPressed: onToggleSpeaker,
        ),
        _ControlButton(
          icon: cameraOn ? Icons.videocam : Icons.videocam_off,
          label: cameraOn ? 'Stop video' : 'Start video',
          onPressed: onToggleCamera,
        ),
        _ControlButton(
          icon: captionsOn ? Icons.closed_caption : Icons.closed_caption_off,
          label: captionsOn ? 'Hide captions' : 'Show captions',
          onPressed: onToggleCaptions,
        ),
        _ControlButton(
          icon: Icons.call_end,
          label: 'End call',
          backgroundColor: Colors.red,
          onPressed: onHangUp,
        ),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.backgroundColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: FloatingActionButton(
        heroTag: label,
        backgroundColor: backgroundColor ?? Colors.white24,
        onPressed: onPressed,
        child: Icon(icon, color: Colors.white),
      ),
    );
  }
}
