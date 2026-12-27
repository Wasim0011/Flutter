import 'dart:async';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/repositories/chat_repository.dart';

typedef _JsonMap = Map<String, dynamic>;

/// Firestore & Cloud Storage implementation of [ChatRepository].
class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  CollectionReference<_JsonMap> get _conversations =>
      _firestore.collection('conversations');

  String _directKeyFor(String a, String b) {
    final List<String> sorted = <String>[a, b]..sort();
    return sorted.join('_');
  }

  @override
  Stream<List<Conversation>> watchConversations(String userId) {
    return _conversations
        .where('participantIds', arrayContains: userId)
        .orderBy('lastMessageAt', descending: true)
        .snapshots()
        .map((snapshot) {
          final List<Conversation> list = snapshot.docs
              .map(_conversationFromDoc)
              .where((conv) => !conv.isHiddenFor(userId))
              .toList();
          for (final Conversation conv in list) {
            if (conv.unreadCountFor(userId) > 0) {
              unawaited(
                _markRecentMessagesDelivered(
                  conversationId: conv.id,
                  userId: userId,
                ),
              );
            }
          }
          return list;
        });
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) {
    return _conversations.doc(conversationId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return _conversationFromDoc(doc);
    });
  }

  @override
  Stream<List<Message>> watchMessages(String conversationId) {
    return _conversations
        .doc(conversationId)
        .collection('messages')
        .orderBy('sentAt')
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_messageFromDoc).toList());
  }

  @override
  Future<Result<Conversation>> createOrGetDirectConversation({
    required String currentUserId,
    required String otherUserId,
  }) async {
    try {
      final String key = _directKeyFor(currentUserId, otherUserId);
      final QuerySnapshot<_JsonMap> existing = await _conversations
          .where('participantIds', arrayContains: currentUserId)
          .where('directKey', isEqualTo: key)
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        final DocumentSnapshot<_JsonMap> doc = existing.docs.first;
        final Conversation conv = _conversationFromDoc(doc);
        if (conv.isHiddenFor(currentUserId)) {
          await doc.reference.update(<String, Object?>{
            'hiddenFor': FieldValue.arrayRemove(<String>[currentUserId]),
          });
          return Result.success(
            Conversation(
              id: conv.id,
              type: conv.type,
              participantIds: conv.participantIds,
              createdAt: conv.createdAt,
              title: conv.title,
              lastMessagePreview: conv.lastMessagePreview,
              lastMessageAt: conv.lastMessageAt,
              unreadCounts: conv.unreadCounts,
              hiddenFor: conv.hiddenFor
                  .where((id) => id != currentUserId)
                  .toList(),
              clearedAtByUser: conv.clearedAtByUser,
              typingBy: conv.typingBy,
            ),
          );
        }
        return Result.success(conv);
      }

      final DateTime now = DateTime.now();
      final Map<String, int> initialUnread = <String, int>{
        currentUserId: 0,
        otherUserId: 0,
      };
      final DocumentReference<_JsonMap> docRef = await _conversations.add(
        <String, dynamic>{
          'type': ConversationType.direct.name,
          'participantIds': <String>[currentUserId, otherUserId],
          'directKey': key,
          'createdAt': Timestamp.fromDate(now),
          'lastMessagePreview': null,
          'lastMessageAt': Timestamp.fromDate(now),
          'unreadCounts': initialUnread,
          'hiddenFor': const <String>[],
        },
      );

      return Result.success(
        Conversation(
          id: docRef.id,
          type: ConversationType.direct,
          participantIds: <String>[currentUserId, otherUserId],
          createdAt: now,
          unreadCounts: initialUnread,
        ),
      );
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<Conversation>> createGroupConversation({
    required String currentUserId,
    required List<String> participantIds,
    required String title,
  }) async {
    try {
      final DateTime now = DateTime.now();
      final Set<String> allParticipants = <String>{
        currentUserId,
        ...participantIds,
      };
      final Map<String, int> initialUnread = <String, int>{
        for (final String uid in allParticipants) uid: 0,
      };

      final DocumentReference<_JsonMap> docRef = await _conversations
          .add(<String, dynamic>{
            'type': ConversationType.group.name,
            'participantIds': allParticipants.toList(),
            'title': title,
            'createdAt': Timestamp.fromDate(now),
            'lastMessagePreview': null,
            'lastMessageAt': Timestamp.fromDate(now),
            'unreadCounts': initialUnread,
            'hiddenFor': const <String>[],
          });

      return Result.success(
        Conversation(
          id: docRef.id,
          type: ConversationType.group,
          participantIds: allParticipants.toList(),
          createdAt: now,
          title: title,
          unreadCounts: initialUnread,
        ),
      );
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<Conversation>> getConversationById(
    String conversationId,
  ) async {
    try {
      final DocumentSnapshot<_JsonMap> doc = await _conversations
          .doc(conversationId)
          .get();
      if (!doc.exists) {
        return const Result.failure(
          Failure.unexpected('Conversation not found.'),
        );
      }
      return Result.success(_conversationFromDoc(doc));
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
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
    try {
      await _writeMessageDocument(
        conversationId: conversationId,
        senderId: senderId,
        text: text,
        type: MessageType.text,
        previewText: text,
        replyToMessageId: replyToMessageId,
        replyToSenderId: replyToSenderId,
        replyToText: replyToText,
      );
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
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
    try {
      final String sanitizedName = fileName.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );
      final String storagePath =
          'chat_media/$conversationId/${senderId}_${DateTime.now().millisecondsSinceEpoch}_$sanitizedName';
      final Reference storageRef = _storage.ref().child(storagePath);

      await storageRef.putData(
        imageBytes,
        SettableMetadata(contentType: _inferImageMimeType(sanitizedName)),
      );
      final String downloadUrl = await storageRef.getDownloadURL();

      final String trimmedCaption = caption.trim();
      final String preview = trimmedCaption.isNotEmpty
          ? '📷 $trimmedCaption'
          : '📷 Photo';

      await _writeMessageDocument(
        conversationId: conversationId,
        senderId: senderId,
        text: trimmedCaption,
        type: MessageType.image,
        imageUrl: downloadUrl,
        previewText: preview,
        replyToMessageId: replyToMessageId,
        replyToSenderId: replyToSenderId,
        replyToText: replyToText,
      );
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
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
    try {
      final String sanitizedName = fileName.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );
      final String storagePath =
          'chat_media/$conversationId/${senderId}_${DateTime.now().millisecondsSinceEpoch}_$sanitizedName';
      final Reference storageRef = _storage.ref().child(storagePath);

      await storageRef.putData(
        audioBytes,
        SettableMetadata(contentType: _inferAudioMimeType(sanitizedName)),
      );
      final String downloadUrl = await storageRef.getDownloadURL();

      final String trimmedTranscript = transcript.trim();
      final String preview = trimmedTranscript.isNotEmpty
          ? '🎤 $trimmedTranscript'
          : '🎤 Voice message';

      await _writeMessageDocument(
        conversationId: conversationId,
        senderId: senderId,
        text: trimmedTranscript,
        type: MessageType.audio,
        audioUrl: downloadUrl,
        audioDurationMs: durationMs,
        previewText: preview,
        replyToMessageId: replyToMessageId,
        replyToSenderId: replyToSenderId,
        replyToText: replyToText,
      );
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  String _inferImageMimeType(String fileName) {
    final String lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  String _inferAudioMimeType(String fileName) {
    final String lower = fileName.toLowerCase();
    if (lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.webm')) return 'audio/webm';
    return 'audio/mp4';
  }

  Future<void> _writeMessageDocument({
    required String conversationId,
    required String senderId,
    required String text,
    required MessageType type,
    required String previewText,
    String? imageUrl,
    String? audioUrl,
    int? audioDurationMs,
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  }) async {
    final DateTime now = DateTime.now();
    final DocumentReference<_JsonMap> conversationRef = _conversations.doc(
      conversationId,
    );

    final DocumentSnapshot<_JsonMap> convSnap = await conversationRef.get();
    final List<String> participants = convSnap.exists
        ? List<String>.from(
            convSnap.data()?['participantIds'] as List? ?? const <String>[],
          )
        : const <String>[];

    final _JsonMap messagePayload = <String, dynamic>{
      'senderId': senderId,
      'text': text,
      'sentAt': Timestamp.fromDate(now),
      'type': type.name,
      'imageUrl': ?imageUrl,
      'audioUrl': ?audioUrl,
      'audioDurationMs': ?audioDurationMs,
      'deliveredTo': const <String>[],
      'readBy': const <String>[],
      'reactions': const <String, String>{},
      'deletedFor': const <String>[],
      'deletedForEveryone': false,
    };
    if (replyToMessageId != null && replyToText != null) {
      messagePayload['replyToMessageId'] = replyToMessageId;
      messagePayload['replyToSenderId'] = replyToSenderId;
      messagePayload['replyToText'] = replyToText;
    }

    await conversationRef.collection('messages').add(messagePayload);

    final Map<String, Object?> metadataUpdate = <String, Object?>{
      'lastMessagePreview': previewText,
      'lastMessageAt': Timestamp.fromDate(now),
      'hiddenFor': const <String>[],
      'typingBy.$senderId': FieldValue.delete(),
    };
    for (final String uid in participants) {
      if (uid != senderId) {
        metadataUpdate['unreadCounts.$uid'] = FieldValue.increment(1);
      }
    }

    if (convSnap.exists) {
      await conversationRef.update(metadataUpdate);
    } else {
      await conversationRef.set(<String, dynamic>{
        'lastMessagePreview': previewText,
        'lastMessageAt': Timestamp.fromDate(now),
      }, SetOptions(merge: true));
    }
  }

  @override
  Future<Result<void>> setTypingStatus({
    required String conversationId,
    required String userId,
    required bool isTyping,
  }) async {
    try {
      await _conversations.doc(conversationId).update(<String, Object?>{
        'typingBy.$userId': isTyping
            ? Timestamp.fromDate(DateTime.now())
            : FieldValue.delete(),
      });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> markConversationAsRead({
    required String conversationId,
    required String userId,
  }) async {
    try {
      final DocumentReference<_JsonMap> conversationRef = _conversations.doc(
        conversationId,
      );

      try {
        await conversationRef.update(<String, Object?>{
          'unreadCounts.$userId': 0,
        });
      } on FirebaseException catch (e) {
        if (e.code != 'not-found') rethrow;
      }

      final QuerySnapshot<_JsonMap> recentSnap = await conversationRef
          .collection('messages')
          .orderBy('sentAt', descending: true)
          .limit(50)
          .get();

      final WriteBatch batch = _firestore.batch();
      int pendingWrites = 0;

      for (final QueryDocumentSnapshot<_JsonMap> doc in recentSnap.docs) {
        final _JsonMap data = doc.data();
        final String senderId = data['senderId'] as String? ?? '';
        if (senderId == userId) continue;

        final List<String> readBy = List<String>.from(
          data['readBy'] as List? ?? const <String>[],
        );
        if (readBy.contains(userId)) continue;

        batch.update(doc.reference, <String, dynamic>{
          'deliveredTo': FieldValue.arrayUnion(<String>[userId]),
          'readBy': FieldValue.arrayUnion(<String>[userId]),
        });
        pendingWrites++;
      }

      if (pendingWrites > 0) {
        await batch.commit();
      }

      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteConversationForUser({
    required String conversationId,
    required String userId,
  }) async {
    try {
      final DateTime now = DateTime.now();
      await _conversations.doc(conversationId).update(<String, Object?>{
        'hiddenFor': FieldValue.arrayUnion(<String>[userId]),
        'clearedAt.$userId': Timestamp.fromDate(now),
        'unreadCounts.$userId': 0,
        'typingBy.$userId': FieldValue.delete(),
      });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> clearConversationHistoryForUser({
    required String conversationId,
    required String userId,
  }) async {
    try {
      final DateTime now = DateTime.now();
      await _conversations.doc(conversationId).update(<String, Object?>{
        'clearedAt.$userId': Timestamp.fromDate(now),
        'unreadCounts.$userId': 0,
      });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  }) async {
    try {
      final DocumentReference<_JsonMap> messageRef = _conversations
          .doc(conversationId)
          .collection('messages')
          .doc(messageId);
      final DocumentSnapshot<_JsonMap> snap = await messageRef.get();
      if (!snap.exists) {
        return const Result.failure(Failure.unexpected('Message not found.'));
      }

      final Object? rawReactions = snap.data()?['reactions'];
      String? existingEmoji;
      if (rawReactions is Map) {
        final Object? val = rawReactions[userId];
        if (val is String) existingEmoji = val;
      }

      if (existingEmoji == emoji) {
        await messageRef.update(<String, Object?>{
          'reactions.$userId': FieldValue.delete(),
        });
      } else {
        await messageRef.update(<String, Object?>{'reactions.$userId': emoji});
      }

      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteMessageForUser({
    required String conversationId,
    required String messageId,
    required String userId,
  }) async {
    try {
      await _conversations
          .doc(conversationId)
          .collection('messages')
          .doc(messageId)
          .update(<String, Object?>{
            'deletedFor': FieldValue.arrayUnion(<String>[userId]),
          });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteMessageForEveryone({
    required String conversationId,
    required String messageId,
    required String senderId,
  }) async {
    try {
      final DocumentReference<_JsonMap> conversationRef = _conversations.doc(
        conversationId,
      );
      await conversationRef
          .collection('messages')
          .doc(messageId)
          .update(<String, Object?>{
            'deletedForEveryone': true,
            'text': '',
            'imageUrl': null,
            'audioUrl': null,
            'audioDurationMs': null,
            'reactions': const <String, String>{},
          });

      final QuerySnapshot<_JsonMap> latestSnap = await conversationRef
          .collection('messages')
          .orderBy('sentAt', descending: true)
          .limit(1)
          .get();
      if (latestSnap.docs.isNotEmpty && latestSnap.docs.first.id == messageId) {
        await conversationRef.update(<String, Object?>{
          'lastMessagePreview': 'This message was deleted',
        });
      }

      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  Future<void> _markRecentMessagesDelivered({
    required String conversationId,
    required String userId,
  }) async {
    try {
      final QuerySnapshot<_JsonMap> recentSnap = await _conversations
          .doc(conversationId)
          .collection('messages')
          .orderBy('sentAt', descending: true)
          .limit(20)
          .get();

      final WriteBatch batch = _firestore.batch();
      int pendingWrites = 0;

      for (final QueryDocumentSnapshot<_JsonMap> doc in recentSnap.docs) {
        final _JsonMap data = doc.data();
        final String senderId = data['senderId'] as String? ?? '';
        if (senderId == userId) continue;

        final List<String> deliveredTo = List<String>.from(
          data['deliveredTo'] as List? ?? const <String>[],
        );
        final List<String> readBy = List<String>.from(
          data['readBy'] as List? ?? const <String>[],
        );
        if (deliveredTo.contains(userId) || readBy.contains(userId)) continue;

        batch.update(doc.reference, <String, dynamic>{
          'deliveredTo': FieldValue.arrayUnion(<String>[userId]),
        });
        pendingWrites++;
      }

      if (pendingWrites > 0) {
        await batch.commit();
      }
    } catch (_) {
      // Best-effort background delivery receipt.
    }
  }

  Conversation _conversationFromDoc(DocumentSnapshot<_JsonMap> doc) {
    final _JsonMap data = doc.data()!;
    final Map<String, int> parsedUnread = <String, int>{};
    final Object? rawUnread = data['unreadCounts'];
    if (rawUnread is Map) {
      for (final MapEntry<Object?, Object?> entry in rawUnread.entries) {
        if (entry.key is String && entry.value is num) {
          parsedUnread[entry.key! as String] = (entry.value! as num).toInt();
        }
      }
    }

    final Map<String, DateTime> parsedClearedAt = <String, DateTime>{};
    final Object? rawCleared = data['clearedAt'];
    if (rawCleared is Map) {
      for (final MapEntry<Object?, Object?> entry in rawCleared.entries) {
        if (entry.key is String && entry.value is Timestamp) {
          parsedClearedAt[entry.key! as String] = (entry.value! as Timestamp)
              .toDate();
        }
      }
    }

    final Map<String, DateTime> parsedTypingBy = <String, DateTime>{};
    final Object? rawTyping = data['typingBy'];
    if (rawTyping is Map) {
      for (final MapEntry<Object?, Object?> entry in rawTyping.entries) {
        if (entry.key is String && entry.value is Timestamp) {
          parsedTypingBy[entry.key! as String] = (entry.value! as Timestamp)
              .toDate();
        }
      }
    }

    return Conversation(
      id: doc.id,
      type: ConversationType.values.firstWhere((t) => t.name == data['type']),
      participantIds: List<String>.from(data['participantIds'] as List),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      title: data['title'] as String?,
      lastMessagePreview: data['lastMessagePreview'] as String?,
      lastMessageAt: (data['lastMessageAt'] as Timestamp?)?.toDate(),
      unreadCounts: parsedUnread,
      hiddenFor: List<String>.from(
        data['hiddenFor'] as List? ?? const <String>[],
      ),
      clearedAtByUser: parsedClearedAt,
      typingBy: parsedTypingBy,
    );
  }

  Message _messageFromDoc(QueryDocumentSnapshot<_JsonMap> doc) {
    final _JsonMap data = doc.data();
    final Map<String, String> parsedReactions = <String, String>{};
    final Object? rawReactions = data['reactions'];
    if (rawReactions is Map) {
      for (final MapEntry<Object?, Object?> entry in rawReactions.entries) {
        if (entry.key is String && entry.value is String) {
          parsedReactions[entry.key! as String] = entry.value! as String;
        }
      }
    }

    return Message(
      id: doc.id,
      conversationId: doc.reference.parent.parent!.id,
      senderId: data['senderId'] as String,
      text: (data['text'] as String?) ?? '',
      sentAt: (data['sentAt'] as Timestamp).toDate(),
      type: MessageType.values.firstWhere(
        (t) => t.name == data['type'],
        orElse: () => MessageType.text,
      ),
      imageUrl: data['imageUrl'] as String?,
      audioUrl: data['audioUrl'] as String?,
      audioDurationMs: (data['audioDurationMs'] as num?)?.toInt(),
      deliveredTo: List<String>.from(
        data['deliveredTo'] as List? ?? const <String>[],
      ),
      readBy: List<String>.from(data['readBy'] as List? ?? const <String>[]),
      replyToMessageId: data['replyToMessageId'] as String?,
      replyToSenderId: data['replyToSenderId'] as String?,
      replyToText: data['replyToText'] as String?,
      reactions: parsedReactions,
      deletedFor: List<String>.from(
        data['deletedFor'] as List? ?? const <String>[],
      ),
      deletedForEveryone: (data['deletedForEveryone'] as bool?) ?? false,
      callId: data['callId'] as String?,
      callType: data['callType'] as String?,
      callStatus: data['callStatus'] as String?,
      callDurationSeconds: (data['callDurationSeconds'] as num?)?.toInt(),
    );
  }
}
