import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/entities/sign_interpretation.dart';
import '../../domain/repositories/sign_interpretation_repository.dart';

/// On-device, zero-cost implementation of [SignInterpretationRepository]
/// powered by MediaPipe GestureRecognizer.
///
/// MediaPipe's built-in gesture model classifies common hand gestures rather
/// than full continuous ASL/ISL sentences, so results remain a best-effort
/// hint alongside live captions and typed messages.
class MediaPipeSignInterpretationRepository
    implements SignInterpretationRepository {
  MediaPipeSignInterpretationRepository({this.minConfidence = 0.55});

  final double minConfidence;

  GestureRecognizer? _recognizer;
  Future<GestureRecognizer>? _initFuture;
  bool _isDisposed = false;

  /// Maps MediaPipe's canonical gesture labels to concise call captions.
  /// Returns an empty string for `None` or unrecognized labels.
  static String mapGestureToSign(String categoryName) {
    return switch (categoryName) {
      'Open_Palm' => 'Hello',
      'Closed_Fist' => 'Yes',
      'Thumb_Up' => 'Good / Yes',
      'Thumb_Down' => 'No / Bad',
      'Victory' => 'Peace',
      'Pointing_Up' => 'Wait / One',
      'ILoveYou' => 'I love you',
      _ => '',
    };
  }

  static InterpretationConfidence _mapConfidence(double score) {
    if (score >= 0.75) return InterpretationConfidence.high;
    if (score >= 0.55) return InterpretationConfidence.medium;
    return InterpretationConfidence.low;
  }

  static String _detectExtension(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return '.png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return '.webp';
    }
    return '.jpg';
  }

  Future<GestureRecognizer> _ensureRecognizer() {
    if (_recognizer != null) {
      return Future<GestureRecognizer>.value(_recognizer!);
    }
    return _initFuture ??= _createRecognizer().catchError((Object e) {
      _initFuture = null;
      throw e;
    });
  }

  Future<GestureRecognizer> _createRecognizer() async {
    final GestureRecognizer recognizer = await GestureRecognizer.create(
      GestureRecognizerOptions(
        model: VisionModels.gestureRecognizer,
        minHandDetectionConfidence: minConfidence,
        minHandPresenceConfidence: minConfidence,
        minTrackingConfidence: minConfidence,
      ),
    );
    if (_isDisposed) {
      await recognizer.dispose();
      throw StateError('MediaPipeSignInterpretationRepository was disposed.');
    }
    _recognizer = recognizer;
    return recognizer;
  }

  Future<({String label, double score})?> _recognizeFromFile(
    GestureRecognizer recognizer,
    File file,
  ) async {
    final VisionImage image = VisionImage.fromFile(file.path);
    final result = await recognizer.recognize(image);
    if (result.gestures.isEmpty || result.gestures.first.isEmpty) {
      return null;
    }
    final top = result.gestures.first.first;
    return (label: top.categoryName ?? '', score: top.score);
  }

  @override
  Future<Result<SignInterpretation>> interpretFrame(
    List<int> imageBytes,
  ) async {
    if (imageBytes.isEmpty) {
      return const Result.success(
        SignInterpretation(text: '', confidence: InterpretationConfidence.low),
      );
    }

    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return const Result.failure(
        Failure.unexpected(
          'On-device sign detection is supported on Android and iOS only.',
        ),
      );
    }

    if (_isDisposed) {
      return const Result.failure(
        Failure.unexpected('Sign interpreter has already been disposed.'),
      );
    }

    final Uint8List bytes = imageBytes is Uint8List
        ? imageBytes
        : Uint8List.fromList(imageBytes);
    File? tempFile;

    try {
      final GestureRecognizer recognizer = await _ensureRecognizer();
      final Directory tempDir = await getTemporaryDirectory();
      final String ext = _detectExtension(bytes);
      tempFile = File(
        '${tempDir.path}/samvaad_sign_frame_${DateTime.now().microsecondsSinceEpoch}$ext',
      );
      await tempFile.writeAsBytes(bytes, flush: true);

      final ({String label, double score})? top = await _recognizeFromFile(
        recognizer,
        tempFile,
      );
      if (top == null || top.score < minConfidence) {
        return const Result.success(
          SignInterpretation(
            text: '',
            confidence: InterpretationConfidence.low,
          ),
        );
      }

      final String mapped = mapGestureToSign(top.label);
      if (mapped.isEmpty) {
        return const Result.success(
          SignInterpretation(
            text: '',
            confidence: InterpretationConfidence.low,
          ),
        );
      }

      return Result.success(
        SignInterpretation(text: mapped, confidence: _mapConfidence(top.score)),
      );
    } catch (e) {
      debugPrint('MediaPipeSignInterpretationRepository error: $e');
      return Result.failure(Failure.unexpected(e.toString()));
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {
          // Ignore temp file cleanup errors.
        }
      }
    }
  }

  Future<void> dispose() async {
    _isDisposed = true;
    final GestureRecognizer? active = _recognizer;
    _recognizer = null;
    _initFuture = null;
    if (active != null) {
      await active.dispose();
    }
  }
}
