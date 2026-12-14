/// Real-time online and "last seen" presence state for a user.
class UserPresence {
  const UserPresence({
    required this.userId,
    required this.isOnline,
    this.lastSeenAt,
    this.showOnlineStatus = true,
  });

  final String userId;
  final bool isOnline;
  final DateTime? lastSeenAt;
  final bool showOnlineStatus;

  /// Returns `true` only if the user enabled presence sharing, is marked
  /// online, and sent a heartbeat within [heartbeatTolerance].
  bool isEffectivelyOnline({
    DateTime? now,
    Duration heartbeatTolerance = const Duration(seconds: 75),
  }) {
    if (!showOnlineStatus || !isOnline) return false;
    final DateTime? seen = lastSeenAt;
    if (seen == null) return true;
    final DateTime reference = now ?? DateTime.now();
    return reference.difference(seen).abs() <= heartbeatTolerance;
  }

  /// Returns the timestamp to display for "last seen", or `null` if hidden.
  DateTime? get visibleLastSeen => showOnlineStatus ? lastSeenAt : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UserPresence &&
          other.userId == userId &&
          other.isOnline == isOnline &&
          other.lastSeenAt == lastSeenAt &&
          other.showOnlineStatus == showOnlineStatus);

  @override
  int get hashCode =>
      Object.hash(userId, isOnline, lastSeenAt, showOnlineStatus);
}
