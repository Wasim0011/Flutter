import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../data/services/voice_recorder_service.dart';
import 'voice_message_player.dart';

/// Active recording bar shown while capturing a voice note.
class ActiveVoiceRecordingBar extends StatelessWidget {
  const ActiveVoiceRecordingBar({
    required this.elapsed,
    required this.liveTranscript,
    required this.onCancel,
    required this.onStopAndReview,
    this.amplitude = 0.0,
    super.key,
  });

  final Duration elapsed;
  final String liveTranscript;
  final double amplitude;
  final VoidCallback onCancel;
  final VoidCallback onStopAndReview;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (liveTranscript.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
              child: Text(
                'Caption: ${liveTranscript.trim()}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          Row(
            children: <Widget>[
              Semantics(
                button: true,
                label: 'Cancel recording',
                child: IconButton(
                  onPressed: onCancel,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: theme.colorScheme.error,
                  ),
                  tooltip: 'Cancel recording',
                ),
              ),
              Icon(
                Icons.fiber_manual_record_rounded,
                size: 14,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 8),
              Text(
                formatAudioDuration(elapsed),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: <Widget>[
                    _LiveLevelBars(
                      amplitude: amplitude,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Recording...',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: 'Stop recording',
                child: IconButton.filled(
                  onPressed: onStopAndReview,
                  icon: const Icon(Icons.stop_rounded),
                  tooltip: 'Stop & review',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LiveLevelBars extends StatelessWidget {
  const _LiveLevelBars({required this.amplitude, required this.color});

  final double amplitude;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const List<double> multipliers = <double>[0.45, 0.85, 0.65, 1.0, 0.55];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: multipliers.map((m) {
        final double height = 6.0 + (16.0 * (amplitude * m).clamp(0.08, 1.0));
        return AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 3,
          height: height,
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }).toList(),
    );
  }
}

/// Pre-send review bar allowing the user to preview playback, discard, edit
/// the optional accessibility caption, or send the recorded [RecordedVoiceNote].
class VoiceNoteReviewBar extends StatefulWidget {
  const VoiceNoteReviewBar({
    required this.note,
    required this.isSending,
    required this.onDiscard,
    required this.onSend,
    this.previewController,
    super.key,
  });

  final RecordedVoiceNote note;
  final bool isSending;
  final VoidCallback onDiscard;
  final ValueChanged<String> onSend;
  final VoicePlaybackController? previewController;

  @override
  State<VoiceNoteReviewBar> createState() => _VoiceNoteReviewBarState();
}

class _VoiceNoteReviewBarState extends State<VoiceNoteReviewBar> {
  late final TextEditingController _captionController;
  VoicePlaybackController? _previewPlayer;
  bool _ownsPreviewPlayer = false;

  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _completedSub;
  bool _isPreviewPlaying = false;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.note.transcript);
  }

  VoicePlaybackController _ensurePreviewPlayer() {
    final VoicePlaybackController? existing = _previewPlayer;
    if (existing != null) return existing;

    _ownsPreviewPlayer = widget.previewController == null;
    final VoicePlaybackController player =
        widget.previewController ?? AudioPlayersVoiceController();
    _previewPlayer = player;

    _playingSub = player.isPlayingStream.listen((playing) {
      if (!mounted) return;
      setState(() {
        _isPreviewPlaying = playing;
      });
    });
    _completedSub = player.completedStream.listen((_) {
      if (!mounted) return;
      setState(() {
        _isPreviewPlaying = false;
      });
    });
    return player;
  }

  @override
  void dispose() {
    _playingSub?.cancel();
    _completedSub?.cancel();
    final VoicePlaybackController? player = _previewPlayer;
    if (_ownsPreviewPlayer && player != null) {
      unawaited(player.dispose());
    }
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _togglePreview() async {
    final VoicePlaybackController player = _ensurePreviewPlayer();
    if (_isPreviewPlaying) {
      await player.pause();
    } else {
      await player.playBytes(widget.note.bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Semantics(
                button: true,
                label: 'Discard voice note',
                child: IconButton(
                  onPressed: widget.isSending ? null : widget.onDiscard,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: theme.colorScheme.error,
                  ),
                  tooltip: 'Discard',
                ),
              ),
              Semantics(
                button: true,
                label: _isPreviewPlaying
                    ? 'Pause voice preview'
                    : 'Play voice preview',
                child: IconButton.filledTonal(
                  onPressed: widget.isSending ? null : _togglePreview,
                  icon: Icon(
                    _isPreviewPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  tooltip: _isPreviewPlaying ? 'Pause preview' : 'Preview',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Voice note (${formatAudioDuration(widget.note.duration)})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: 'Send voice message',
                enabled: !widget.isSending,
                child: IconButton.filled(
                  onPressed: widget.isSending
                      ? null
                      : () {
                          if (_isPreviewPlaying) {
                            unawaited(_previewPlayer?.pause());
                          }
                          widget.onSend(_captionController.text.trim());
                        },
                  icon: const Icon(Icons.send_rounded),
                  tooltip: 'Send voice message',
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
            child: TextField(
              controller: _captionController,
              enabled: !widget.isSending,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 2,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.closed_caption_outlined, size: 18),
                hintText: 'Add caption for accessibility (optional)...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
