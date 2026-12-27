import 'dart:typed_data';
import 'package:firebase_ai/firebase_ai.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/entities/sign_interpretation.dart';
import '../../domain/repositories/sign_interpretation_repository.dart';

/// Gemini-backed implementation of [SignInterpretationRepository], via
/// Firebase AI Logic (no separate API key management needed — this
/// authenticates through the existing Firebase project).
class GeminiSignInterpretationRepository
    implements SignInterpretationRepository {
  GeminiSignInterpretationRepository({GenerativeModel? model})
    : _model =
          model ??
          FirebaseAI.googleAI().generativeModel(
            model: defaultModel,
            systemInstruction: Content.system(_systemPrompt),
          );

  /// Update if Firebase AI Logic recommends a newer Flash model ID.
  static const String defaultModel = 'gemini-2.5-flash';

  final GenerativeModel _model;

  static const String _systemPrompt =
      'You are assisting a deaf or hard-of-hearing user during a video '
      'call by interpreting sign language gestures visible in a single '
      'photo frame. Respond with ONLY the most likely word or short '
      'phrase being signed, in plain text, no punctuation, no '
      'explanation. If no clear sign is visible, respond with exactly: '
      'NONE';

  static String _detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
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
      return 'image/webp';
    }
    return 'image/jpeg';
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

    try {
      final Uint8List bytes = Uint8List.fromList(imageBytes);
      final String mimeType = _detectImageMimeType(bytes);
      final response = await _model.generateContent([
        Content.multi([InlineDataPart(mimeType, bytes)]),
      ]);

      final String raw = (response.text ?? '').trim();
      if (raw.isEmpty || raw.toUpperCase() == 'NONE') {
        return const Result.success(
          SignInterpretation(
            text: '',
            confidence: InterpretationConfidence.low,
          ),
        );
      }

      final InterpretationConfidence confidence = raw.split(' ').length <= 2
          ? InterpretationConfidence.medium
          : InterpretationConfidence.low;

      return Result.success(
        SignInterpretation(text: raw, confidence: confidence),
      );
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }
}
