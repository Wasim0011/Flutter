/// Delivery and read state of an outgoing message.
enum MessageDeliveryStatus {
  /// Stored on the server, awaiting delivery to recipient(s).
  sent,

  /// Received on recipient(s)' device, not yet opened.
  delivered,

  /// Opened and read by recipient(s).
  read,
}

/// A single message within a conversation.
class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.type = MessageType.text,
    this.deliveredTo = const <String>[],
    this.readBy = const <String>[],
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String text;
  final DateTime sentAt;
  final MessageType type;

  /// User IDs of recipients whose devices have received this message.
  final List<String> deliveredTo;

  /// User IDs of recipients who have opened and read this message.
  final List<String> readBy;

  /// Computes the aggregate delivery status across all recipients in
  /// [participantIds] (excluding [senderId]).
  MessageDeliveryStatus statusFor({required List<String> participantIds}) {
    final List<String> recipients = participantIds
        .where((id) => id != senderId)
        .toList();
    if (recipients.isEmpty) {
      return MessageDeliveryStatus.sent;
    }
    if (recipients.every(readBy.contains)) {
      return MessageDeliveryStatus.read;
    }
    if (recipients.every(
      (id) => deliveredTo.contains(id) || readBy.contains(id),
    )) {
      return MessageDeliveryStatus.delivered;
    }
    return MessageDeliveryStatus.sent;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Message &&
          other.id == id &&
          other.conversationId == conversationId &&
          other.senderId == senderId &&
          other.text == text &&
          other.sentAt == sentAt &&
          other.type == type &&
          _listEquals(other.deliveredTo, deliveredTo) &&
          _listEquals(other.readBy, readBy));

  @override
  int get hashCode => Object.hash(
    id,
    conversationId,
    senderId,
    text,
    sentAt,
    type,
    Object.hashAll(deliveredTo),
    Object.hashAll(readBy),
  );

  @override
  String toString() =>
      'Message(id: $id, senderId: $senderId, text: $text, sentAt: $sentAt)';
}

enum MessageType { text }

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
