import 'dart:async';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../data/repositories/mediapipe_sign_interpretation_repository.dart';
import '../../domain/repositories/sign_interpretation_repository.dart';

part 'translation_providers.g.dart';

@Riverpod(keepAlive: true)
SignInterpretationRepository signInterpretationRepository(Ref ref) {
  final MediaPipeSignInterpretationRepository repository =
      MediaPipeSignInterpretationRepository();
  ref.onDispose(() {
    unawaited(repository.dispose());
  });
  return repository;
}
