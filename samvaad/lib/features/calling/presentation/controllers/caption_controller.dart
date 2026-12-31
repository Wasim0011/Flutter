import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../../translation/domain/repositories/sign_interpretation_repository.dart';
import '../../../translation/domain/entities/sign_interpretation.dart';

part 'caption_controller.g.dart';

/// Publishes a caption, typed message, or sign guess over LiveKit's data channel.
void broadcastCaptionLine(Room room, CaptionLine line) {
  final String payload = jsonEncode(<String, Object>{
    'senderId': line.participantId,
    'text': line.text,
    'isFinal': line.isFinal,
    'source': line.source.name,
  });
  try {
    final Future<void>? publishFuture = room.localParticipant?.publishData(
      utf8.encode(payload),
    );
    if (publishFuture != null) {
      unawaited(
        publishFuture.catchError((Object e) {
          debugPrint('broadcastCaptionLine publishData error: $e');
        }),
      );
    }
  } catch (e) {
    debugPrint('broadcastCaptionLine error: $e');
  }
}

/// Periodically asks [SignInterpretationRepository] to interpret the
/// local camera feed as sign language, surfacing results through the
/// same caption feed speech captions use.
class SignFrameCaptureService {
  SignFrameCaptureService({
    required SignInterpretationRepository repository,
    required String localParticipantId,
    required void Function(CaptionLine) onInterpretation,
    required Future<Uint8List?> Function() captureFrame,
    Room? room,
    void Function(String? status)? onStatusChanged,
  }) : _repository = repository,
       _localParticipantId = localParticipantId,
       _onInterpretation = onInterpretation,
       _captureFrame = captureFrame,
       _room = room,
       _onStatusChanged = onStatusChanged;

  final SignInterpretationRepository _repository;
  final String _localParticipantId;
  final void Function(CaptionLine) _onInterpretation;
  final Future<Uint8List?> Function() _captureFrame;
  final Room? _room;
  final void Function(String? status)? _onStatusChanged;

  Timer? _initialDelayTimer;
  Timer? _timer;
  bool _isRunning = false;
  bool _requestInFlight = false;
  bool _pausedWithError = false;
  int _runGeneration = 0;

  bool get isRunning => _isRunning;

  void start({Duration interval = const Duration(seconds: 2)}) {
    if (_isRunning) return;
    _isRunning = true;
    _pausedWithError = false;
    final int generation = ++_runGeneration;
    _onStatusChanged?.call('Sign detection active');
    _initialDelayTimer?.cancel();
    _timer?.cancel();

    _initialDelayTimer = Timer(const Duration(seconds: 1), () {
      if (_isRunning && generation == _runGeneration) {
        unawaited(_tick());
      }
    });
    _timer = Timer.periodic(interval, (_) {
      if (_isRunning && generation == _runGeneration) {
        unawaited(_tick());
      }
    });
  }

  /// Triggers a single sign-interpretation request on demand.
  Future<void> captureOnce() => _tick(manual: true);

  bool _isFatalBillingOrQuotaError(String message) {
    final String lower = message.toLowerCase();
    return lower.contains('unable to load asset') ||
        lower.contains('gesture_recognizer') ||
        lower.contains('prepayment credits are depleted') ||
        lower.contains('credits are depleted') ||
        lower.contains('billing') ||
        lower.contains('insufficient quota') ||
        lower.contains('api key') ||
        lower.contains('permission_denied');
  }

  void _pauseOnFatalError(String message) {
    _isRunning = false;
    _pausedWithError = true;
    _runGeneration++;
    _initialDelayTimer?.cancel();
    _initialDelayTimer = null;
    _timer?.cancel();
    _timer = null;

    final String lower = message.toLowerCase();
    if (lower.contains('unable to load asset') ||
        lower.contains('gesture_recognizer')) {
      _onStatusChanged?.call(
        'Sign model missing: run bundle_models and check assets/mediapipe/',
      );
    } else if (lower.contains('credits are depleted') ||
        lower.contains('billing')) {
      _onStatusChanged?.call(
        'Sign detection unavailable: Gemini credits depleted. Switch to on-device model.',
      );
    } else {
      _onStatusChanged?.call('Sign detection paused: check model/API setup');
    }
  }

  Future<void> _tick({bool manual = false}) async {
    if ((!manual && !_isRunning) || _requestInFlight) return;
    final int generation = _runGeneration;

    if (manual) {
      _pausedWithError = false;
      _onStatusChanged?.call('Scanning sign…');
    }

    final Uint8List? frame = await _captureFrame();
    if ((!manual && (!_isRunning || generation != _runGeneration)) ||
        frame == null ||
        frame.isEmpty) {
      return;
    }

    _requestInFlight = true;
    try {
      final result = await _repository.interpretFrame(frame);
      if (!manual && (!_isRunning || generation != _runGeneration)) return;

      result.fold(
        onSuccess: (interpretation) {
          if (interpretation.text.isEmpty) {
            _onStatusChanged?.call('Sign detection active (no clear sign)');
            return;
          }
          _onStatusChanged?.call('Sign detection active');
          final String suffix =
              interpretation.confidence == InterpretationConfidence.high
              ? ''
              : ' (?)';
          final CaptionLine line = CaptionLine(
            participantId: _localParticipantId,
            text: '${interpretation.text}$suffix',
            isFinal: true,
            source: CaptionSource.signLanguageGuess,
          );
          _onInterpretation(line);
          if (_room != null) {
            broadcastCaptionLine(_room, line);
          }
        },
        onFailure: (failure) {
          debugPrint('SignFrameCaptureService error: ${failure.message}');
          if (_isFatalBillingOrQuotaError(failure.message)) {
            _pauseOnFatalError(failure.message);
          } else {
            _onStatusChanged?.call('Sign error: ${failure.message}');
          }
        },
      );
    } catch (e) {
      debugPrint('SignFrameCaptureService unexpected error: $e');
      final String msg = e.toString();
      if (_isFatalBillingOrQuotaError(msg)) {
        _pauseOnFatalError(msg);
      } else if (manual || _isRunning) {
        _onStatusChanged?.call('Sign error: $msg');
      }
    } finally {
      _requestInFlight = false;
    }
  }

  void stop({bool clearStatus = false}) {
    _isRunning = false;
    _runGeneration++;
    _initialDelayTimer?.cancel();
    _initialDelayTimer = null;
    _timer?.cancel();
    _timer = null;
    if (clearStatus || !_pausedWithError) {
      _pausedWithError = false;
      _onStatusChanged?.call(null);
    }
  }
}

/// One caption line attributed to a participant.
class CaptionLine {
  const CaptionLine({
    required this.participantId,
    required this.text,
    required this.isFinal,
    this.source = CaptionSource.speech,
  });

  final String participantId;
  final String text;
  final bool isFinal;
  final CaptionSource source;
}

enum CaptionSource { speech, signLanguageGuess, typed }

@riverpod
class CaptionsEnabled extends _$CaptionsEnabled {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

@riverpod
class CaptionFeed extends _$CaptionFeed {
  @override
  Map<String, CaptionLine> build() => {};

  void update(CaptionLine line) {
    state = {...state, line.participantId: line};
  }

  void clear() => state = {};
}

/// Bridges on-device speech-to-text to a LiveKit room's data channel.
/// Includes a startup watchdog so the UI never hangs on "Starting…".
class CaptionSpeechService {
  CaptionSpeechService({
    required Room room,
    required String localParticipantId,
    required void Function(CaptionLine) onLocalCaption,
    String? localeId,
    void Function(String? status)? onStatusChanged,
  }) : _room = room,
       _localParticipantId = localParticipantId,
       _onLocalCaption = onLocalCaption,
       _localeId = localeId,
       _onStatusChanged = onStatusChanged;

  static const int _maxSilentTimeouts = 3;
  static const int _maxConsecutiveErrors = 4;
  static const Duration _startupWatchdog = Duration(seconds: 5);

  final Room _room;
  final String _localParticipantId;
  final void Function(CaptionLine) _onLocalCaption;
  final void Function(String? status)? _onStatusChanged;
  final stt.SpeechToText _speech = stt.SpeechToText();

  String? _localeId;
  bool _initialized = false;
  bool _shouldListen = false;
  bool _isStarting = false;
  int _consecutiveErrors = 0;
  int _consecutiveTimeouts = 0;
  int _sessionGeneration = 0;
  Timer? _restartTimer;
  Timer? _watchdogTimer;

  String? get localeId => _localeId;

  Future<bool> start() async {
    _shouldListen = true;
    _consecutiveErrors = 0;
    _consecutiveTimeouts = 0;
    final int generation = ++_sessionGeneration;
    _onStatusChanged?.call('Starting live captions…');

    if (!_initialized) {
      final bool available = await _speech.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
      );
      if (!available) {
        debugPrint(
          'CaptionSpeechService: SpeechToText.initialize returned false',
        );
        _shouldListen = false;
        _onStatusChanged?.call('Speech recognition unavailable on this device');
        return false;
      }
      _initialized = true;
    }

    if (!_shouldListen || generation != _sessionGeneration) {
      return false;
    }

    await _beginListenCycle();
    return true;
  }

  Future<void> setLocale(String? localeId) async {
    if (_localeId == localeId) return;
    _localeId = localeId;
    if (!_shouldListen || !_initialized) return;

    _cancelTimers();
    _sessionGeneration++;
    _consecutiveTimeouts = 0;
    if (_speech.isListening) {
      await _speech.stop();
    }
    _scheduleRestart(const Duration(milliseconds: 300));
  }

  void _armWatchdog(int generation) {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(_startupWatchdog, () {
      if (!_shouldListen || generation != _sessionGeneration) return;
      _shouldListen = false;
      _onStatusChanged?.call(
        'Speech engine timed out. Tap Caption Mic to retry.',
      );
    });
  }

  void _cancelTimers() {
    _restartTimer?.cancel();
    _restartTimer = null;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
  }

  Future<void> _beginListenCycle() async {
    if (!_shouldListen || _isStarting || _speech.isListening) return;
    _isStarting = true;
    final int generation = _sessionGeneration;
    _armWatchdog(generation);

    try {
      await _speech.listen(
        onResult: (result) {
          if (!_shouldListen || generation != _sessionGeneration) return;
          _watchdogTimer?.cancel();
          final String text = result.recognizedWords.trim();
          if (text.isEmpty) return;

          _consecutiveErrors = 0;
          _consecutiveTimeouts = 0;
          _onStatusChanged?.call('Listening…');
          final CaptionLine line = CaptionLine(
            participantId: _localParticipantId,
            text: text,
            isFinal: result.finalResult,
          );
          _onLocalCaption(line);
          broadcastCaptionLine(_room, line);
        },
        listenOptions: stt.SpeechListenOptions(
          localeId: _localeId,
          listenFor: const Duration(minutes: 5),
          pauseFor: const Duration(seconds: 10),
          partialResults: true,
          cancelOnError: false,
        ),
      );
    } catch (e) {
      _watchdogTimer?.cancel();
      debugPrint('CaptionSpeechService listen error: $e');
      _onStatusChanged?.call('Speech error: $e');
      _consecutiveErrors++;
      if (_consecutiveErrors >= _maxConsecutiveErrors) {
        _shouldListen = false;
        return;
      }
      _scheduleRestart(Duration(seconds: _consecutiveErrors * 2));
    } finally {
      _isStarting = false;
    }
  }

  void _handleStatus(String status) {
    debugPrint('CaptionSpeechService status: $status');
    if (!_shouldListen) return;
    if (status == 'listening') {
      _watchdogTimer?.cancel();
      _onStatusChanged?.call('Listening…');
    } else if (status == 'done' || status == 'notListening') {
      _watchdogTimer?.cancel();
      _scheduleRestart(const Duration(milliseconds: 600));
    }
  }

  void _handleError(SpeechRecognitionError error) {
    final String msg = error.errorMsg;
    final bool permanent = error.permanent;
    debugPrint('CaptionSpeechService STT error: $msg (permanent: $permanent)');

    _cancelTimers();

    if (!_shouldListen) return;

    if (msg == 'error_no_match' || msg == 'error_speech_timeout') {
      _consecutiveTimeouts++;
      if (_consecutiveTimeouts >= _maxSilentTimeouts) {
        _shouldListen = false;
        _onStatusChanged?.call(
          'Live captions paused — tap Caption Mic to retry.',
        );
        return;
      }
      _scheduleRestart(const Duration(seconds: 2));
      return;
    }

    if (permanent && msg == 'error_permission') {
      _shouldListen = false;
      _onStatusChanged?.call('Speech permission denied');
      return;
    }

    _consecutiveErrors++;
    if (msg == 'error_audio' || msg == 'error_busy') {
      _onStatusChanged?.call(
        'Speech error: $msg (turn on Caption Mic to free the mic)',
      );
    } else {
      _onStatusChanged?.call('Speech error: $msg');
    }

    if (_consecutiveErrors >= _maxConsecutiveErrors) {
      _shouldListen = false;
      return;
    }
    _scheduleRestart(Duration(seconds: _consecutiveErrors * 2));
  }

  void _scheduleRestart(Duration delay) {
    if (!_shouldListen || _restartTimer?.isActive == true) return;
    _restartTimer = Timer(delay, () {
      _restartTimer = null;
      if (_shouldListen) {
        unawaited(_beginListenCycle());
      }
    });
  }

  Future<void> stop({bool notifyStatus = true}) async {
    _shouldListen = false;
    _sessionGeneration++;
    _cancelTimers();
    if (_initialized && _speech.isListening) {
      await _speech.stop();
    }
    if (notifyStatus) {
      _onStatusChanged?.call(null);
    }
  }
}
