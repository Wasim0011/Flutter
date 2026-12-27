/// A call session — either an active room to join, or a pending
/// invitation waiting to be accepted/declined.
class Call {
  const Call({
    required this.id,
    required this.roomName,
    required this.callerId,
    required this.participantIds,
    required this.status,
    required this.createdAt,
    this.callType = CallType.video,
    this.conversationId,
    this.answeredAt,
    this.endedAt,
    this.endedBy,
    this.durationSeconds,
  });

  final String id;
  final String roomName;
  final String callerId;
  final List<String> participantIds;
  final CallStatus status;
  final CallType callType;
  final DateTime createdAt;
  final String? conversationId;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final String? endedBy;
  final int? durationSeconds;

  bool get isGroup => participantIds.length > 2;
  bool get isVideo => callType == CallType.video;

  Call copyWith({
    CallStatus? status,
    DateTime? answeredAt,
    DateTime? endedAt,
    String? endedBy,
    int? durationSeconds,
  }) {
    return Call(
      id: id,
      roomName: roomName,
      callerId: callerId,
      participantIds: participantIds,
      status: status ?? this.status,
      callType: callType,
      createdAt: createdAt,
      conversationId: conversationId,
      answeredAt: answeredAt ?? this.answeredAt,
      endedAt: endedAt ?? this.endedAt,
      endedBy: endedBy ?? this.endedBy,
      durationSeconds: durationSeconds ?? this.durationSeconds,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          (other is Call &&
              other.id == id &&
              other.roomName == roomName &&
              other.callerId == callerId &&
              _listEquals(other.participantIds, participantIds) &&
              other.status == status &&
              other.callType == callType &&
              other.createdAt == createdAt &&
              other.conversationId == conversationId &&
              other.answeredAt == answeredAt &&
              other.endedAt == endedAt &&
              other.endedBy == endedBy &&
              other.durationSeconds == durationSeconds);

  @override
  int get hashCode => Object.hash(
    id,
    roomName,
    callerId,
    Object.hashAll(participantIds),
    status,
    callType,
    createdAt,
    conversationId,
    answeredAt,
    endedAt,
    endedBy,
    durationSeconds,
  );

  @override
  String toString() =>
      'Call(id: $id, type: $callType, status: $status, participantIds: $participantIds)';
}

enum CallType { voice, video }

enum CallStatus {
  ringing,
  active,
  ended,
  declined,
  missed,
  cancelled,
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}