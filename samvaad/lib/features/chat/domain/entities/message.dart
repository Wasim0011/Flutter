/// Delivery and read state of an outgoing message.
enum MessageDeliveryStatus {
  /// Stored on the server, awaiting delivery to recipient(s).
  sent,

  /// Received on recipient(s)' device, not yet opened.
  delivered,

  /// Opened and read by recipient(s).
  read,
}

enum MessageType { text, image, audio, call }

/// A single message within a conversation.
class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.type = MessageType.text,
    this.imageUrl,
    this.audioUrl,
    this.audioDurationMs,
    this.callId,
    this.callType,
    this.callStatus,
    this.callDurationSeconds,
    this.deliveredTo = const <String>[],
    this.readBy = const <String>[],
    this.replyToMessageId,
    this.replyToSenderId,
    this.replyToText,
    this.reactions = const <String, String>{},
    this.deletedFor = const <String>[],
    this.deletedForEveryone = false,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String text;
  final DateTime sentAt;
  final MessageType type;
  final String? callId;
  final String? callType;
  final String? callStatus;
  final int? callDurationSeconds;

  bool get isCall => type == MessageType.call;
  bool get isVideoCall => callType != 'voice';

  /// Download URL when [type] is [MessageType.image].
  final String? imageUrl;

  /// Download URL when [type] is [MessageType.audio].
  final String? audioUrl;

  /// Audio clip length in milliseconds when [type] is [MessageType.audio].
  final int? audioDurationMs;

  /// User IDs of recipients whose devices have received this message.
  final List<String> deliveredTo;

  /// User IDs of recipients who have opened and read this message.
  final List<String> readBy;

  /// Optional metadata when this message quotes an earlier message.
  final String? replyToMessageId;
  final String? replyToSenderId;
  final String? replyToText;

  /// Map of `userId -> emoji` reactions on this message.
  final Map<String, String> reactions;

  /// User IDs who deleted this individual message from their own view.
  final List<String> deletedFor;

  /// Whether the sender deleted this message for all participants.
  final bool deletedForEveryone;

  bool get isImage =>
      type == MessageType.image && imageUrl != null && imageUrl!.isNotEmpty;

  bool get isAudio =>
      type == MessageType.audio && audioUrl != null && audioUrl!.isNotEmpty;

  Duration get audioDuration => Duration(milliseconds: audioDurationMs ?? 0);

  bool get hasReply =>
      replyToMessageId != null &&
      replyToText != null &&
      replyToText!.trim().isNotEmpty;

  bool isDeletedFor(String userId) => deletedFor.contains(userId);

  /// Short human-readable summary used in reply quotes and chat list previews.
  String get previewLabel {
    if (deletedForEveryone) return 'This message was deleted';
    if (isImage) {
      final String caption = text.trim();
      return caption.isNotEmpty ? '📷 $caption' : '📷 Photo';
    }
    if (isAudio) {
      final String transcript = text.trim();
      return transcript.isNotEmpty ? '🎤 $transcript' : '🎤 Voice message';
    }
    if (isCall) {
      final String kind = isVideoCall ? 'video call' : 'voice call';
      return switch (callStatus) {
        'missed' => 'Missed $kind',
        'declined' => 'Declined $kind',
        'cancelled' => 'Cancelled $kind',
        _ => isVideoCall ? 'Video call' : 'Voice call',
      };
    }
    return text;
  }

  /// Aggregates [reactions] into `emoji -> count` preserving insertion order.
  Map<String, int> get reactionCounts {
    final Map<String, int> counts = <String, int>{};
    for (final String emoji in reactions.values) {
      if (emoji.isEmpty) continue;
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    return counts;
  }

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
          other.imageUrl == imageUrl &&
          other.audioUrl == audioUrl &&
          other.audioDurationMs == audioDurationMs &&
          _listEquals(other.deliveredTo, deliveredTo) &&
          _listEquals(other.readBy, readBy) &&
          other.replyToMessageId == replyToMessageId &&
          other.replyToSenderId == replyToSenderId &&
          other.replyToText == replyToText &&
          _stringMapEquals(other.reactions, reactions) &&
          _listEquals(other.deletedFor, deletedFor) &&
          other.deletedForEveryone == deletedForEveryone);

  @override
  int get hashCode => Object.hash(
    id,
    conversationId,
    senderId,
    text,
    sentAt,
    type,
    imageUrl,
    audioUrl,
    audioDurationMs,
    Object.hashAll(deliveredTo),
    Object.hashAll(readBy),
    replyToMessageId,
    replyToSenderId,
    replyToText,
    Object.hashAllUnordered(
      reactions.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(deletedFor),
    deletedForEveryone,
  );

  @override
  String toString() =>
      'Message(id: $id, senderId: $senderId, type: $type, text: $text, sentAt: $sentAt)';
}

// enum MessageType { text, image, audio }

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _stringMapEquals(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final MapEntry<String, String> entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}
