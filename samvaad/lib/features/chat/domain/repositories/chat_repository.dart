import '../../../../core/error/result.dart';
import '../entities/conversation.dart';
import '../entities/message.dart';

/// Contract for chat persistence and real-time delivery.
abstract interface class ChatRepository {
  /// Live list of conversations [userId] participates in, ordered by
  /// most recent activity first.
  Stream<List<Conversation>> watchConversations(String userId);

  /// Live list of messages in [conversationId], ordered oldest first.
  Stream<List<Message>> watchMessages(String conversationId);

  /// Creates a new direct (1:1) conversation between [currentUserId]
  /// and [otherUserId], or returns the existing one if a direct
  /// conversation between these two users already exists.
  Future<Result<Conversation>> createOrGetDirectConversation({
    required String currentUserId,
    required String otherUserId,
  });

  /// Creates a new named group conversation with [participantIds]
  /// (which should include [currentUserId]).
  Future<Result<Conversation>> createGroupConversation({
    required String currentUserId,
    required List<String> participantIds,
    required String title,
  });

  /// Fetches a single conversation by id.
  Future<Result<Conversation>> getConversationById(String conversationId);

  /// Sends a text message into [conversationId] and increments unread counts
  /// for all recipients.
  Future<Result<void>> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
  });

  /// Marks unread messages in [conversationId] as delivered and read by
  /// [userId], and resets [userId]'s unread counter to zero.
  Future<Result<void>> markConversationAsRead({
    required String conversationId,
    required String userId,
  });
}
