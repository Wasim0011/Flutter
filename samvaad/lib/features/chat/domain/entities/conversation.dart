/// A conversation between two or more users — either a direct (1:1)
/// exchange or a named group.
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
  });

  final String id;
  final ConversationType type;
  final List<String> participantIds;
  final DateTime createdAt;
  final String? title;
  final String? lastMessagePreview;
  final DateTime? lastMessageAt;

  /// Map of `userId -> unread message count` for each participant.
  final Map<String, int> unreadCounts;

  /// Participant IDs who deleted this conversation from their chat list.
  final List<String> hiddenFor;

  /// Per-user cutoff timestamps (`userId -> clearedAt`). Messages sent at or
  /// before this timestamp are hidden for that user.
  final Map<String, DateTime> clearedAtByUser;

  bool get isGroup => type == ConversationType.group;

  /// Returns how many unread messages [userId] currently has in this chat.
  int unreadCountFor(String userId) => unreadCounts[userId] ?? 0;

  /// Whether [userId] has deleted/hidden this conversation from their list.
  bool isHiddenFor(String userId) => hiddenFor.contains(userId);

  /// Optional timestamp before which messages are cleared for [userId].
  DateTime? clearedAtFor(String userId) => clearedAtByUser[userId];

  /// For a direct conversation, returns the participant id that isn't
  /// [currentUserId].
  String? otherParticipantId(String currentUserId) {
    if (isGroup) return null;
    return participantIds.where((id) => id != currentUserId).firstOrNull;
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
          _dateMapEquals(other.clearedAtByUser, clearedAtByUser));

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
      unreadCounts.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(hiddenFor),
    Object.hashAllUnordered(
      clearedAtByUser.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );

  @override
  String toString() =>
      'Conversation(id: $id, type: $type, participantIds: $participantIds, title: $title)';
}

enum ConversationType { direct, group }

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _intMapEquals(Map<String, int> a, Map<String, int> b) {
  if (a.length != b.length) return false;
  for (final MapEntry<String, int> entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

bool _dateMapEquals(Map<String, DateTime> a, Map<String, DateTime> b) {
  if (a.length != b.length) return false;
  for (final MapEntry<String, DateTime> entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}
