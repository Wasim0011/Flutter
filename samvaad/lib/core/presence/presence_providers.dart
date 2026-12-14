import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'presence_repository.dart';
import 'user_presence.dart';

final presenceRepositoryProvider = Provider<PresenceRepository>(
  (ref) => FirestorePresenceRepository(),
);

final userPresenceProvider = StreamProvider.autoDispose
    .family<UserPresence?, String>((ref, userId) {
      return ref.watch(presenceRepositoryProvider).watchPresence(userId);
    });
