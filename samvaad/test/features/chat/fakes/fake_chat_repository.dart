import 'dart:async';
import 'dart:typed_data';
import 'package:samvaad/core/error/failure.dart';
import 'package:samvaad/core/error/result.dart';
import 'package:samvaad/features/chat/domain/entities/conversation.dart';
import 'package:samvaad/features/chat/domain/entities/message.dart';
import 'package:samvaad/features/chat/domain/repositories/chat_repository.dart';

class FakeChatRepository implements ChatRepository {
  final Map<String, Conversation> _conversations = {};
  final Map<String, List<Message>> _messages = {};
  int _idCounter = 0;

  final StreamController<List<Conversation>> _conversationsController =
      StreamController.broadcast();
  final Map<String, StreamController<List<Message>>> _messageControllers = {};

  String _nextId() => 'fake-id-${_idCounter++}';

  void _emitConversations() =>
      _conversationsController.add(_conversations.values.toList());

  void _emitMessages(String conversationId) {
    _messageControllers[conversationId]?.add(
      List<Message>.of(_messages[conversationId] ?? const <Message>[]),
    );
  }

  @override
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
  }) async {
    final String trimmedTranscript = transcript.trim();
    final message = Message(
      id: _nextId(),
      conversationId: conversationId,
      senderId: senderId,
      text: trimmedTranscript,
      sentAt: DateTime.now(),
      type: MessageType.audio,
      audioUrl: 'https://example.com/fake_$fileName',
      audioDurationMs: durationMs,
      replyToMessageId: replyToMessageId,
      replyToSenderId: replyToSenderId,
      replyToText: replyToText,
    );
    _messages.putIfAbsent(conversationId, () => []).add(message);
    _emitMessages(conversationId);

    final existing = _conversations[conversationId];
    if (existing != null) {
      _conversations[conversationId] = Conversation(
        id: existing.id,
        type: existing.type,
        participantIds: existing.participantIds,
        createdAt: existing.createdAt,
        title: existing.title,
        lastMessagePreview: trimmedTranscript.isNotEmpty
            ? '🎤 $trimmedTranscript'
            : '🎤 Voice message',
        lastMessageAt: message.sentAt,
        unreadCounts: existing.unreadCounts,
        hiddenFor: const <String>[],
        clearedAtByUser: existing.clearedAtByUser,
      );
      _emitConversations();
    }

    return const Result.success(null);
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) {
    return Stream<Conversation?>.multi((controller) {
      controller.add(_conversations[conversationId]);
      final sub = _conversationsController.stream.listen(
        (_) => controller.add(_conversations[conversationId]),
      );
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Future<Result<void>> setTypingStatus({
    required String conversationId,
    required String userId,
    required bool isTyping,
  }) async {
    final existing = _conversations[conversationId];
    if (existing != null) {
      final nextTyping = <String, DateTime>{...existing.typingBy};
      if (isTyping) {
        nextTyping[userId] = DateTime.now();
      } else {
        nextTyping.remove(userId);
      }
      _conversations[conversationId] = Conversation(
        id: existing.id,
        type: existing.type,
        participantIds: existing.participantIds,
        createdAt: existing.createdAt,
        title: existing.title,
        lastMessagePreview: existing.lastMessagePreview,
        lastMessageAt: existing.lastMessageAt,
        unreadCounts: existing.unreadCounts,
        hiddenFor: existing.hiddenFor,
        clearedAtByUser: existing.clearedAtByUser,
        typingBy: nextTyping,
      );
      _emitConversations();
    }
    return const Result.success(null);
  }

  @override
  Future<Result<void>> sendImageMessage({
    required String conversationId,
    required String senderId,
    required Uint8List imageBytes,
    required String fileName,
    String caption = '',
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  }) async {
    final String trimmedCaption = caption.trim();
    final message = Message(
      id: _nextId(),
      conversationId: conversationId,
      senderId: senderId,
      text: trimmedCaption,
      sentAt: DateTime.now(),
      type: MessageType.image,
      imageUrl: 'https://example.com/fake_$fileName',
      replyToMessageId: replyToMessageId,
      replyToSenderId: replyToSenderId,
      replyToText: replyToText,
    );
    _messages.putIfAbsent(conversationId, () => []).add(message);
    _emitMessages(conversationId);

    final existing = _conversations[conversationId];
    if (existing != null) {
      _conversations[conversationId] = Conversation(
        id: existing.id,
        type: existing.type,
        participantIds: existing.participantIds,
        createdAt: existing.createdAt,
        title: existing.title,
        lastMessagePreview: trimmedCaption.isNotEmpty
            ? '📷 $trimmedCaption'
            : '📷 Photo',
        lastMessageAt: message.sentAt,
        unreadCounts: existing.unreadCounts,
        hiddenFor: const <String>[],
        clearedAtByUser: existing.clearedAtByUser,
      );
      _emitConversations();
    }

    return const Result.success(null);
  }

  @override
  Future<Result<void>> markConversationAsRead({
    required String conversationId,
    required String userId,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> deleteConversationForUser({
    required String conversationId,
    required String userId,
  }) async {
    final existing = _conversations[conversationId];
    if (existing != null) {
      _conversations[conversationId] = Conversation(
        id: existing.id,
        type: existing.type,
        participantIds: existing.participantIds,
        createdAt: existing.createdAt,
        title: existing.title,
        lastMessagePreview: existing.lastMessagePreview,
        lastMessageAt: existing.lastMessageAt,
        unreadCounts: <String, int>{...existing.unreadCounts, userId: 0},
        hiddenFor: <String>{...existing.hiddenFor, userId}.toList(),
        clearedAtByUser: <String, DateTime>{
          ...existing.clearedAtByUser,
          userId: DateTime.now(),
        },
      );
      _emitConversations();
    }
    return const Result.success(null);
  }

  @override
  Future<Result<void>> clearConversationHistoryForUser({
    required String conversationId,
    required String userId,
  }) async {
    final existing = _conversations[conversationId];
    if (existing != null) {
      _conversations[conversationId] = Conversation(
        id: existing.id,
        type: existing.type,
        participantIds: existing.participantIds,
        createdAt: existing.createdAt,
        title: existing.title,
        lastMessagePreview: existing.lastMessagePreview,
        lastMessageAt: existing.lastMessageAt,
        unreadCounts: <String, int>{...existing.unreadCounts, userId: 0},
        hiddenFor: existing.hiddenFor,
        clearedAtByUser: <String, DateTime>{
          ...existing.clearedAtByUser,
          userId: DateTime.now(),
        },
      );
      _emitConversations();
    }
    return const Result.success(null);
  }

  @override
  Future<Result<void>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  }) async {
    final list = _messages[conversationId];
    if (list == null) return const Result.success(null);
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx == -1) return const Result.success(null);
    final msg = list[idx];
    final nextReactions = <String, String>{...msg.reactions};
    if (nextReactions[userId] == emoji) {
      nextReactions.remove(userId);
    } else {
      nextReactions[userId] = emoji;
    }
    list[idx] = Message(
      id: msg.id,
      conversationId: msg.conversationId,
      senderId: msg.senderId,
      text: msg.text,
      sentAt: msg.sentAt,
      type: msg.type,
      imageUrl: msg.imageUrl,
      deliveredTo: msg.deliveredTo,
      readBy: msg.readBy,
      replyToMessageId: msg.replyToMessageId,
      replyToSenderId: msg.replyToSenderId,
      replyToText: msg.replyToText,
      reactions: nextReactions,
      deletedFor: msg.deletedFor,
      deletedForEveryone: msg.deletedForEveryone,
    );
    _emitMessages(conversationId);
    return const Result.success(null);
  }

  @override
  Future<Result<void>> deleteMessageForUser({
    required String conversationId,
    required String messageId,
    required String userId,
  }) async {
    final list = _messages[conversationId];
    if (list == null) return const Result.success(null);
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx == -1) return const Result.success(null);
    final msg = list[idx];
    list[idx] = Message(
      id: msg.id,
      conversationId: msg.conversationId,
      senderId: msg.senderId,
      text: msg.text,
      sentAt: msg.sentAt,
      type: msg.type,
      imageUrl: msg.imageUrl,
      deliveredTo: msg.deliveredTo,
      readBy: msg.readBy,
      replyToMessageId: msg.replyToMessageId,
      replyToSenderId: msg.replyToSenderId,
      replyToText: msg.replyToText,
      reactions: msg.reactions,
      deletedFor: <String>{...msg.deletedFor, userId}.toList(),
      deletedForEveryone: msg.deletedForEveryone,
    );
    _emitMessages(conversationId);
    return const Result.success(null);
  }

  @override
  Future<Result<void>> deleteMessageForEveryone({
    required String conversationId,
    required String messageId,
    required String senderId,
  }) async {
    final list = _messages[conversationId];
    if (list == null) return const Result.success(null);
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx == -1) return const Result.success(null);
    final msg = list[idx];
    list[idx] = Message(
      id: msg.id,
      conversationId: msg.conversationId,
      senderId: msg.senderId,
      text: '',
      sentAt: msg.sentAt,
      type: msg.type,
      imageUrl: null,
      deliveredTo: msg.deliveredTo,
      readBy: msg.readBy,
      deletedFor: msg.deletedFor,
      deletedForEveryone: true,
    );
    _emitMessages(conversationId);
    return const Result.success(null);
  }

  @override
  Stream<List<Conversation>> watchConversations(String userId) {
    return Stream<List<Conversation>>.multi((controller) {
      controller.add(
        _conversations.values
            .where(
              (c) =>
                  c.participantIds.contains(userId) && !c.isHiddenFor(userId),
            )
            .toList(),
      );
      final sub = _conversationsController.stream.listen(
        (all) => controller.add(
          all
              .where(
                (c) =>
                    c.participantIds.contains(userId) && !c.isHiddenFor(userId),
              )
              .toList(),
        ),
      );
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<Message>> watchMessages(String conversationId) {
    // False positive: this controller is stored in _messageControllers
    // and closed in dispose() — the lint can't trace across the
    // putIfAbsent callback boundary to see that.

    // ignore: close_sinks
    final controller = _messageControllers.putIfAbsent(
      conversationId,
      () => StreamController<List<Message>>.broadcast(),
    );
    return Stream<List<Message>>.multi((multiController) {
      multiController.add(
        List<Message>.of(_messages[conversationId] ?? const <Message>[]),
      );
      final sub = controller.stream.listen(multiController.add);
      multiController.onCancel = sub.cancel;
    });
  }

  @override
  Future<Result<Conversation>> createOrGetDirectConversation({
    required String currentUserId,
    required String otherUserId,
  }) async {
    final existing = _conversations.values
        .where(
          (c) =>
              !c.isGroup &&
              c.participantIds.contains(currentUserId) &&
              c.participantIds.contains(otherUserId),
        )
        .firstOrNull;
    if (existing != null) return Result.success(existing);

    final conversation = Conversation(
      id: _nextId(),
      type: ConversationType.direct,
      participantIds: [currentUserId, otherUserId],
      createdAt: DateTime.now(),
    );
    _conversations[conversation.id] = conversation;
    _emitConversations();
    return Result.success(conversation);
  }

  @override
  Future<Result<Conversation>> createGroupConversation({
    required String currentUserId,
    required List<String> participantIds,
    required String title,
  }) async {
    final conversation = Conversation(
      id: _nextId(),
      type: ConversationType.group,
      participantIds: {currentUserId, ...participantIds}.toList(),
      createdAt: DateTime.now(),
      title: title,
    );
    _conversations[conversation.id] = conversation;
    _emitConversations();
    return Result.success(conversation);
  }

  @override
  Future<Result<Conversation>> getConversationById(
    String conversationId,
  ) async {
    final conversation = _conversations[conversationId];
    if (conversation == null) {
      return const Result.failure(
        Failure.unexpected('Conversation not found.'),
      );
    }
    return Result.success(conversation);
  }

  @override
  Future<Result<void>> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  }) async {
    final message = Message(
      id: _nextId(),
      conversationId: conversationId,
      senderId: senderId,
      text: text,
      sentAt: DateTime.now(),
      replyToMessageId: replyToMessageId,
      replyToSenderId: replyToSenderId,
      replyToText: replyToText,
    );
    _messages.putIfAbsent(conversationId, () => []).add(message);
    _emitMessages(conversationId);

    final existing = _conversations[conversationId];
    if (existing != null) {
      _conversations[conversationId] = Conversation(
        id: existing.id,
        type: existing.type,
        participantIds: existing.participantIds,
        createdAt: existing.createdAt,
        title: existing.title,
        lastMessagePreview: text,
        lastMessageAt: message.sentAt,
        unreadCounts: existing.unreadCounts,
        hiddenFor: const <String>[],
        clearedAtByUser: existing.clearedAtByUser,
      );
      _emitConversations();
    }

    return const Result.success(null);
  }

  void dispose() {
    _conversationsController.close();
    for (final c in _messageControllers.values) {
      c.close();
    }
  }
}
