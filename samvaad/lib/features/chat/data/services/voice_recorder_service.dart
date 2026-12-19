import 'dart:async';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Output of a completed voice note recording.
class RecordedVoiceNote {
  const RecordedVoiceNote({
    required this.bytes,
    required this.fileName,
    required this.duration,
    this.transcript = '',
  });

  final Uint8List bytes;
  final String fileName;
  final Duration duration;
  final String transcript;
}

/// Contract for recording voice notes.
abstract interface class VoiceRecorderService {
  /// Stream of partial/final caption text while recording (if available).
  Stream<String> get liveTranscriptStream;

  /// Normalized microphone input level (`0.0` to `1.0`) while recording.
  Stream<double> get amplitudeStream;

  /// Requests microphone permission and starts recording. Returns `false` if
  /// permission was denied or recording could not start.
  Future<bool> startRecording({bool enableAutoCaption = true});

  /// Stops recording and returns the captured [RecordedVoiceNote], or `null`
  /// if no audio was recorded.
  Future<RecordedVoiceNote?> stopRecording();

  /// Cancels an active recording and discards temporary files.
  Future<void> cancelRecording();

  /// Releases underlying platform resources.
  Future<void> dispose();
}

/// Device implementation using `record` with exclusive microphone access so
/// Android never preempts audio capture.
class DeviceVoiceRecorderService implements VoiceRecorderService {
  DeviceVoiceRecorderService({AudioRecorder? recorder})
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();

  StreamSubscription<Amplitude>? _amplitudeSub;
  DateTime? _startedAt;
  bool _isRecording = false;

  @override
  Stream<String> get liveTranscriptStream => _transcriptController.stream;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<bool> startRecording({bool enableAutoCaption = true}) async {
    if (_isRecording) return true;

    final bool permitted = await _recorder.hasPermission();
    if (!permitted) return false;

    final dir = await getTemporaryDirectory();
    final String filePath =
        '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

    _startedAt = DateTime.now();

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
        numChannels: 1,
        androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.mic),
      ),
      path: filePath,
    );
    _isRecording = true;

    await _amplitudeSub?.cancel();
    _amplitudeSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 120))
        .listen((amp) {
          if (_amplitudeController.isClosed) return;
          // Map dBFS (-60..0) to 0.0..1.0
          final double normalized = ((amp.current + 60.0) / 60.0).clamp(
            0.0,
            1.0,
          );
          _amplitudeController.add(normalized);
        });

    return true;
  }

  @override
  Future<RecordedVoiceNote?> stopRecording() async {
    if (!_isRecording) return null;
    _isRecording = false;

    await _amplitudeSub?.cancel();
    _amplitudeSub = null;

    final DateTime? startedAt = _startedAt;
    _startedAt = null;

    final String? recordedPath = await _recorder.stop();
    if (recordedPath == null || recordedPath.isEmpty) return null;

    final Uint8List bytes = await XFile(recordedPath).readAsBytes();
    if (bytes.isEmpty) return null;

    final Duration elapsed = startedAt != null
        ? DateTime.now().difference(startedAt)
        : const Duration(seconds: 1);
    final Duration safeDuration = elapsed.inMilliseconds < 500
        ? const Duration(seconds: 1)
        : elapsed;

    final String fileName = recordedPath.split(RegExp(r'[/\\]')).last;
    return RecordedVoiceNote(
      bytes: bytes,
      fileName: fileName.isEmpty ? 'voice_note.m4a' : fileName,
      duration: safeDuration,
    );
  }

  @override
  Future<void> cancelRecording() async {
    _isRecording = false;
    _startedAt = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Ignore cancel errors if already stopped.
    }
  }

  @override
  Future<void> dispose() async {
    await cancelRecording();
    await _transcriptController.close();
    await _amplitudeController.close();
    await _recorder.dispose();
  }
}
