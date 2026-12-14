import 'package:cloud_firestore/cloud_firestore.dart';
import 'user_presence.dart';

typedef _JsonMap = Map<String, dynamic>;

/// Contract for reading and publishing user online/last-seen presence.
abstract interface class PresenceRepository {
  /// Live presence stream for [userId].
  Stream<UserPresence?> watchPresence(String userId);

  /// Updates [userId]'s online status and `lastSeenAt` timestamp.
  Future<void> setOnlineStatus({
    required String userId,
    required bool isOnline,
  });
}

/// Firestore implementation backed by `users/{userId}` documents.
class FirestorePresenceRepository implements PresenceRepository {
  FirestorePresenceRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Stream<UserPresence?> watchPresence(String userId) {
    return _firestore.collection('users').doc(userId).snapshots().map((doc) {
      final _JsonMap? data = doc.data();
      if (!doc.exists || data == null) return null;
      return UserPresence(
        userId: doc.id,
        isOnline: (data['isOnline'] as bool?) ?? false,
        lastSeenAt: (data['lastSeenAt'] as Timestamp?)?.toDate(),
        showOnlineStatus: (data['showOnlineStatus'] as bool?) ?? true,
      );
    });
  }

  @override
  Future<void> setOnlineStatus({
    required String userId,
    required bool isOnline,
  }) async {
    try {
      await _firestore.collection('users').doc(userId).set(<String, dynamic>{
        'isOnline': isOnline,
        'lastSeenAt': Timestamp.fromDate(DateTime.now()),
      }, SetOptions(merge: true));
    } catch (_) {
      // Best-effort background presence update.
    }
  }
}
