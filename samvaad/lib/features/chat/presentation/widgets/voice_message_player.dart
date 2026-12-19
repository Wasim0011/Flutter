import 'dart:async';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

/// Formats a [Duration] as `M:SS` (e.g. `0:07`, `1:24`).
String formatAudioDuration(Duration duration) {
  final int totalSeconds = duration.inSeconds.clamp(0, 35999);
  final int minutes = totalSeconds ~/ 60;
  final int seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Abstraction over audio playback so UI widgets can be tested deterministically.
abstract interface class VoicePlaybackController {
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get isPlayingStream;
  Stream<void> get completedStream;

  Future<void> playUrl(String url);
  Future<void> playBytes(Uint8List bytes);
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> dispose();
}

/// Default `audioplayers`-backed implementation of [VoicePlaybackController].
class AudioPlayersVoiceController implements VoicePlaybackController {
  AudioPlayersVoiceController({AudioPlayer? player})
    : _player = player ?? AudioPlayer() {
    unawaited(_configureAudioContext());
  }

  final AudioPlayer _player;

  Future<void> _configureAudioContext() async {
    try {
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
          iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
        ),
      );
    } catch (_) {
      // Ignore on platforms where AudioContext configuration is unsupported.
    }
  }

  @override
  Stream<Duration> get positionStream => _player.onPositionChanged;

  @override
  Stream<Duration> get durationStream => _player.onDurationChanged;

  @override
  Stream<bool> get isPlayingStream =>
      _player.onPlayerStateChanged.map((state) => state == PlayerState.playing);

  @override
  Stream<void> get completedStream => _player.onPlayerComplete;

  @override
  Future<void> playUrl(String url) async {
    await _player.stop();
    await _player.play(UrlSource(url));
  }

  @override
  Future<void> playBytes(Uint8List bytes) async {
    await _player.stop();
    await _player.play(BytesSource(bytes));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() => _player.dispose();
}

/// Inline voice message player with Play/Pause, progress scrubbing, and
/// optional speech-to-text accessibility caption.
class VoiceMessagePlayer extends StatefulWidget {
  const VoiceMessagePlayer({
    required this.audioUrl,
    required this.initialDuration,
    required this.foregroundColor,
    required this.accentColor,
    this.transcript = '',
    this.controller,
    super.key,
  });

  final String audioUrl;
  final Duration initialDuration;
  final Color foregroundColor;
  final Color accentColor;
  final String transcript;
  final VoicePlaybackController? controller;

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  late final VoicePlaybackController _controller;
  late final bool _ownsController;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _completedSub;

  Duration _position = Duration.zero;
  late Duration _duration;
  bool _isPlaying = false;
  bool _hasStarted = false;
  double? _scrubValueMs;

  @override
  void initState() {
    super.initState();
    _duration = widget.initialDuration;
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AudioPlayersVoiceController();

    _posSub = _controller.positionStream.listen((pos) {
      if (!mounted) return;
      setState(() {
        _position = pos;
      });
    });
    _durSub = _controller.durationStream.listen((dur) {
      if (!mounted || dur <= Duration.zero) return;
      setState(() {
        _duration = dur;
      });
    });
    _playingSub = _controller.isPlayingStream.listen((playing) {
      if (!mounted) return;
      setState(() {
        _isPlaying = playing;
      });
    });
    _completedSub = _controller.completedStream.listen((_) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _hasStarted = false;
        _position = Duration.zero;
        _scrubValueMs = null;
      });
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _playingSub?.cancel();
    _completedSub?.cancel();
    if (_ownsController) {
      unawaited(_controller.dispose());
    }
    super.dispose();
  }

  Future<void> _togglePlayPause() async {
    try {
      if (_isPlaying) {
        await _controller.pause();
      } else if (_hasStarted) {
        await _controller.resume();
      } else {
        _hasStarted = true;
        await _controller.playUrl(widget.audioUrl);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _hasStarted = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t play voice message: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1000.0;
    final double currentMs = (_scrubValueMs ?? _position.inMilliseconds)
        .toDouble()
        .clamp(0.0, maxMs);
    final Duration displayedTime = _isPlaying || _position > Duration.zero
        ? Duration(milliseconds: currentMs.round())
        : _duration;
    final String trimmedTranscript = widget.transcript.trim();

    final String toggleLabel = _isPlaying
        ? 'Pause voice message'
        : 'Play voice message';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              container: true,
              button: true,
              excludeSemantics: true,
              label: toggleLabel,
              onTap: _togglePlayPause,
              child: IconButton.filled(
                onPressed: _togglePlayPause,
                tooltip: toggleLabel,
                style: IconButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  foregroundColor: theme.colorScheme.onPrimary,
                  minimumSize: const Size(38, 38),
                  padding: EdgeInsets.zero,
                ),
                icon: Icon(
                  _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                      activeTrackColor: widget.accentColor,
                      inactiveTrackColor: widget.foregroundColor.withValues(
                        alpha: 0.25,
                      ),
                      thumbColor: widget.accentColor,
                    ),
                    child: Semantics(
                      label: 'Voice message progress',
                      child: Slider(
                        min: 0,
                        max: maxMs,
                        value: currentMs,
                        onChanged: (value) {
                          setState(() {
                            _scrubValueMs = value;
                          });
                        },
                        onChangeEnd: (value) async {
                          final Duration target = Duration(
                            milliseconds: value.round(),
                          );
                          setState(() {
                            _position = target;
                            _scrubValueMs = null;
                          });
                          await _controller.seek(target);
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      formatAudioDuration(displayedTime),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: widget.foregroundColor.withValues(alpha: 0.78),
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (trimmedTranscript.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.closed_caption_outlined,
                  size: 15,
                  color: widget.foregroundColor.withValues(alpha: 0.78),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    trimmedTranscript,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: widget.foregroundColor.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
