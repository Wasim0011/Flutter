/// Type of chat thread.
enum ConversationType { direct, group }

/// A 1:1 or group conversation thread.
class Conversation {
  const Conversation({
    required this.id,
    required this.type,
    required this.participantIds,
    required this.createdAt,
    this.title,
    this.lastMessagePreview,
    this.lastMessageAt,
    this.unreadCounts = const <String, int>{},
    this.hiddenFor = const <String>[],
    this.clearedAtByUser = const <String, DateTime>{},
    this.typingBy = const <String, DateTime>{},
  });

  final String id;
  final ConversationType type;
  final List<String> participantIds;
  final DateTime createdAt;
  final String? title;
  final String? lastMessagePreview;
  final DateTime? lastMessageAt;

  /// Per-user unread message counts (userId -> count).
  final Map<String, int> unreadCounts;

  /// User IDs who deleted this chat from their list (until new activity).
  final List<String> hiddenFor;

  /// Per-user history cutoff timestamps (userId -> clearedAt).
  final Map<String, DateTime> clearedAtByUser;

  /// Per-user last typing timestamps (userId -> lastTypedAt).
  final Map<String, DateTime> typingBy;

  bool get isGroup => type == ConversationType.group;

  /// For a direct chat, returns the other participant's user ID.
  String? otherParticipantId(String currentUserId) {
    if (isGroup) return null;

    for (final String participantId in participantIds) {
      if (participantId != currentUserId) {
        return participantId;
      }
    }

    return null;
  }

  int unreadCountFor(String userId) => unreadCounts[userId] ?? 0;

  bool isHiddenFor(String userId) => hiddenFor.contains(userId);

  DateTime? clearedAtFor(String userId) => clearedAtByUser[userId];

  /// Returns user IDs (excluding [excludeUserId]) who typed within [maxAge].
  List<String> activeTypingUserIds({
    required String excludeUserId,
    DateTime? now,
    Duration maxAge = const Duration(seconds: 7),
  }) {
    final DateTime reference = now ?? DateTime.now();

    return typingBy.entries
        .where((entry) {
          if (entry.key == excludeUserId) return false;

          final Duration age = reference.difference(entry.value);

          return !age.isNegative && age <= maxAge;
        })
        .map((entry) => entry.key)
        .toList();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Conversation &&
          other.id == id &&
          other.type == type &&
          _listEquals(other.participantIds, participantIds) &&
          other.createdAt == createdAt &&
          other.title == title &&
          other.lastMessagePreview == lastMessagePreview &&
          other.lastMessageAt == lastMessageAt &&
          _intMapEquals(other.unreadCounts, unreadCounts) &&
          _listEquals(other.hiddenFor, hiddenFor) &&
          _dateMapEquals(other.clearedAtByUser, clearedAtByUser) &&
          _dateMapEquals(other.typingBy, typingBy));

  @override
  int get hashCode => Object.hash(
    id,
    type,
    Object.hashAll(participantIds),
    createdAt,
    title,
    lastMessagePreview,
    lastMessageAt,
    Object.hashAllUnordered(
      unreadCounts.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
    Object.hashAll(hiddenFor),
    Object.hashAllUnordered(
      clearedAtByUser.entries.map(
        (entry) => Object.hash(entry.key, entry.value),
      ),
    ),
    Object.hashAllUnordered(
      typingBy.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );

  @override
  String toString() =>
      'Conversation(id: $id, type: $type, '
      'participantIds: $participantIds, title: $title)';
}

/// Compares two lists in order.
bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;

  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }

  return true;
}

/// Compares two integer maps.
bool _intMapEquals(Map<String, int> a, Map<String, int> b) {
  if (a.length != b.length) return false;

  for (final MapEntry<String, int> entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }

  return true;
}

/// Compares two DateTime maps.
bool _dateMapEquals(Map<String, DateTime> a, Map<String, DateTime> b) {
  if (a.length != b.length) return false;

  for (final MapEntry<String, DateTime> entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }

  return true;
}
