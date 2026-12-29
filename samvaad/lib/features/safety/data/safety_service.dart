import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class UserPrivacySettings {
  const UserPrivacySettings({
    this.showReadReceipts = true,
    this.showOnlineStatus = true,
  });

  final bool showReadReceipts;

  /// Reuses the existing `showOnlineStatus` field read by
  /// `FirestorePresenceRepository` and `UserPresence.visibleLastSeen`.
  final bool showOnlineStatus;
}

class SafetyService {
  SafetyService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const List<String> reportReasons = <String>[
    'Spam or scam',
    'Harassment or abuse',
    'Inappropriate content',
    'Impersonation',
    'Other',
  ];

  Stream<Set<String>> watchBlockedUserIds(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection('blocked')
        .snapshots()
        .map((snap) => snap.docs.map((doc) => doc.id).toSet());
  }

  Future<void> blockUser({
    required String currentUserId,
    required String targetUserId,
  }) async {
    await _firestore
        .collection('users')
        .doc(currentUserId)
        .collection('blocked')
        .doc(targetUserId)
        .set(<String, dynamic>{
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> unblockUser({
    required String currentUserId,
    required String targetUserId,
  }) async {
    await _firestore
        .collection('users')
        .doc(currentUserId)
        .collection('blocked')
        .doc(targetUserId)
        .delete();
  }

  Future<void> reportUser({
    required String reporterId,
    required String targetUserId,
    required String reason,
    String? conversationId,
  }) async {
    await _firestore.collection('reports').add(<String, dynamic>{
      'reporterId': reporterId,
      'targetUserId': targetUserId,
      'conversationId': conversationId,
      'reason': reason,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Clears only the current user's unread badge without writing to `readBy`,
  /// used when `showReadReceipts` is disabled.
  Future<void> clearUnreadCountOnly({
    required String conversationId,
    required String userId,
  }) async {
    await _firestore
        .collection('conversations')
        .doc(conversationId)
        .update(<String, dynamic>{'unreadCounts.$userId': 0});
  }

  Stream<UserPrivacySettings> watchPrivacySettings(String userId) {
    return _firestore.collection('users').doc(userId).snapshots().map((snap) {
      final Map<String, dynamic> data = snap.data() ?? const {};
      return UserPrivacySettings(
        showReadReceipts: data['showReadReceipts'] as bool? ?? true,
        showOnlineStatus: data['showOnlineStatus'] as bool? ?? true,
      );
    });
  }

  Future<void> updatePrivacySettings({
    required String userId,
    bool? showReadReceipts,
    bool? showOnlineStatus,
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{};
    if (showReadReceipts != null) {
      updates['showReadReceipts'] = showReadReceipts;
    }
    if (showOnlineStatus != null) {
      updates['showOnlineStatus'] = showOnlineStatus;
    }
    if (updates.isEmpty) return;

    await _firestore
        .collection('users')
        .doc(userId)
        .set(updates, SetOptions(merge: true));
  }
}

final Provider<SafetyService> safetyServiceProvider = Provider<SafetyService>(
      (ref) => SafetyService(),
);

final blockedUserIdsProvider = StreamProvider.family<Set<String>, String>((
    ref,
    userId,
    ) {
  return ref.watch(safetyServiceProvider).watchBlockedUserIds(userId);
});

final userPrivacyProvider =
StreamProvider.family<UserPrivacySettings, String>((ref, userId) {
  return ref.watch(safetyServiceProvider).watchPrivacySettings(userId);
});