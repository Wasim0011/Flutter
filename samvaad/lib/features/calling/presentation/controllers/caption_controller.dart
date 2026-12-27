import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../../translation/domain/repositories/sign_interpretation_repository.dart';

part 'caption_controller.g.dart';

/// Publishes a caption or sign-language guess over a LiveKit room's data channel.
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
      unawaited(publishFuture.catchError((_) {}));
    }
  } catch (_) {
    // Room may already be disconnecting.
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
  }) : _repository = repository,
       _localParticipantId = localParticipantId,
       _onInterpretation = onInterpretation,
       _captureFrame = captureFrame,
       _room = room;

  final SignInterpretationRepository _repository;
  final String _localParticipantId;
  final void Function(CaptionLine) _onInterpretation;
  final Future<Uint8List?> Function() _captureFrame;
  final Room? _room;
  Timer? _timer;
  bool _isRunning = false;
  bool _requestInFlight = false;

  bool get isRunning => _isRunning;

  void start({Duration interval = const Duration(seconds: 4)}) {
    _isRunning = true;
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => _tick());
  }

  Future<void> _tick() async {
    if (!_isRunning || _requestInFlight) return;
    final Uint8List? frame = await _captureFrame();
    if (!_isRunning || frame == null || frame.isEmpty) return;

    _requestInFlight = true;
    try {
      final result = await _repository.interpretFrame(frame);
      if (!_isRunning) return;

      result.fold(
        onSuccess: (interpretation) {
          if (interpretation.text.isEmpty) return;
          final CaptionLine line = CaptionLine(
            participantId: _localParticipantId,
            text: '${interpretation.text} (?)',
            isFinal: true,
            source: CaptionSource.signLanguageGuess,
          );
          _onInterpretation(line);
          if (_room != null) {
            broadcastCaptionLine(_room, line);
          }
        },
        onFailure: (_) {},
      );
    } finally {
      _requestInFlight = false;
    }
  }

  void stop() {
    _isRunning = false;
    _timer?.cancel();
    _timer = null;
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

enum CaptionSource { speech, signLanguageGuess }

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

/// Bridges on-device speech-to-text to a LiveKit room's data channel,
/// automatically restarting across silence pauses and transient errors.
class CaptionSpeechService {
  CaptionSpeechService({
    required Room room,
    required String localParticipantId,
    required void Function(CaptionLine) onLocalCaption,
    String? localeId,
  }) : _room = room,
       _localParticipantId = localParticipantId,
       _onLocalCaption = onLocalCaption,
       _localeId = localeId;

  final Room _room;
  final String _localParticipantId;
  final void Function(CaptionLine) _onLocalCaption;
  final stt.SpeechToText _speech = stt.SpeechToText();

  String? _localeId;
  bool _initialized = false;
  bool _shouldListen = false;
  bool _isStarting = false;
  int _consecutiveErrors = 0;
  int _sessionGeneration = 0;
  Timer? _restartTimer;

  String? get localeId => _localeId;

  Future<bool> start() async {
    _shouldListen = true;
    final int generation = ++_sessionGeneration;

    if (!_initialized) {
      final bool available = await _speech.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
      );
      if (!available) {
        _shouldListen = false;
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

    _restartTimer?.cancel();
    _restartTimer = null;
    _sessionGeneration++;
    if (_speech.isListening) {
      await _speech.stop();
    }
    _scheduleRestart(const Duration(milliseconds: 200));
  }

  Future<void> _beginListenCycle() async {
    if (!_shouldListen || _isStarting || _speech.isListening) return;
    _isStarting = true;
    final int generation = _sessionGeneration;

    try {
      await _speech.listen(
        onResult: (result) {
          if (!_shouldListen || generation != _sessionGeneration) return;
          final String text = result.recognizedWords.trim();
          if (text.isEmpty) return;

          _consecutiveErrors = 0;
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
          listenFor: const Duration(minutes: 30),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: false,
        ),
      );
    } catch (e) {
      debugPrint('CaptionSpeechService listen error: $e');
      _consecutiveErrors = (_consecutiveErrors + 1).clamp(1, 6);
      _scheduleRestart(Duration(milliseconds: 500 * _consecutiveErrors));
    } finally {
      _isStarting = false;
    }
  }

  void _handleStatus(String status) {
    if (!_shouldListen) return;
    if (status == 'done' || status == 'notListening') {
      _scheduleRestart(const Duration(milliseconds: 300));
    }
  }

  void _handleError(SpeechRecognitionError error) {
    final String msg = error.errorMsg;
    final bool permanent = error.permanent;
    debugPrint('CaptionSpeechService STT error: $msg (permanent: $permanent)');

    if (!_shouldListen) return;
    if (permanent && msg == 'error_permission') {
      _shouldListen = false;
      return;
    }

    _consecutiveErrors = (_consecutiveErrors + 1).clamp(1, 6);
    _scheduleRestart(Duration(milliseconds: 500 * _consecutiveErrors));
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

  Future<void> stop() async {
    _shouldListen = false;
    _sessionGeneration++;
    _restartTimer?.cancel();
    _restartTimer = null;
    if (_initialized && _speech.isListening) {
      await _speech.stop();
    }
  }
}
