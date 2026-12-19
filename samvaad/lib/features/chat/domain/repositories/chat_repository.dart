import 'dart:typed_data';
import '../../../../core/error/result.dart';
import '../entities/conversation.dart';
import '../entities/message.dart';

/// Contract for chat persistence and real-time delivery.
abstract interface class ChatRepository {
  /// Live list of conversations [userId] participates in (excluding chats
  /// deleted by [userId]), ordered by most recent activity first.
  Stream<List<Conversation>> watchConversations(String userId);

  /// Live stream of a single conversation's metadata (typing state,
  /// clear-chat cutoff, participant list).
  Stream<Conversation?> watchConversation(String conversationId);

  /// Live list of messages in [conversationId], ordered oldest first.
  Stream<List<Message>> watchMessages(String conversationId);

  /// Creates a new direct (1:1) conversation between [currentUserId]
  /// and [otherUserId], or returns the existing one.
  Future<Result<Conversation>> createOrGetDirectConversation({
    required String currentUserId,
    required String otherUserId,
  });

  /// Creates a new named group conversation with [participantIds].
  Future<Result<Conversation>> createGroupConversation({
    required String currentUserId,
    required List<String> participantIds,
    required String title,
  });

  /// Fetches a single conversation by id.
  Future<Result<Conversation>> getConversationById(String conversationId);

  /// Sends a text message into [conversationId], optionally quoting an
  /// earlier message.
  Future<Result<void>> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  });

  /// Uploads [imageBytes] to cloud storage and sends an image message with an
  /// optional [caption] into [conversationId].
  Future<Result<void>> sendImageMessage({
    required String conversationId,
    required String senderId,
    required Uint8List imageBytes,
    required String fileName,
    String caption = '',
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  });

  /// Uploads [audioBytes] to cloud storage and sends a voice message with
  /// [durationMs] and an optional accessibility [transcript] into
  /// [conversationId].
  Future<Result<void>> sendAudioMessage({
    required String conversationId,
    required String senderId,
    required Uint8List audioBytes,
    required String fileName,
    required int durationMs,
    String transcript = '',
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  });

  /// Marks unread messages in [conversationId] as delivered and read by
  /// [userId], and resets [userId]'s unread counter to zero.
  Future<Result<void>> markConversationAsRead({
    required String conversationId,
    required String userId,
  });

  /// Updates [userId]'s live typing indicator in [conversationId].
  Future<Result<void>> setTypingStatus({
    required String conversationId,
    required String userId,
    required bool isTyping,
  });

  /// Clears message history up to now for [userId] and hides [conversationId]
  /// from [userId]'s chat list.
  Future<Result<void>> deleteConversationForUser({
    required String conversationId,
    required String userId,
  });

  /// Clears message history up to now for [userId] while keeping the
  /// conversation visible in [userId]'s chat list.
  Future<Result<void>> clearConversationHistoryForUser({
    required String conversationId,
    required String userId,
  });

  /// Toggles [emoji] reaction by [userId] on [messageId].
  Future<Result<void>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  });

  /// Hides a single message [messageId] for [userId] ("Delete for me").
  Future<Result<void>> deleteMessageForUser({
    required String conversationId,
    required String messageId,
    required String userId,
  });

  /// Marks a single message sent by [senderId] as deleted for all
  /// participants ("Delete for everyone").
  Future<Result<void>> deleteMessageForEveryone({
    required String conversationId,
    required String messageId,
    required String senderId,
  });
}
