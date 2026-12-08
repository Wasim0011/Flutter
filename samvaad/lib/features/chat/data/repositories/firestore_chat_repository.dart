import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/repositories/chat_repository.dart';

typedef _JsonMap = Map<String, dynamic>;

/// Firestore implementation of [ChatRepository].
class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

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
        return Result.success(_conversationFromDoc(existing.docs.first));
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
  }) async {
    try {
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

      await conversationRef.collection('messages').add(<String, dynamic>{
        'senderId': senderId,
        'text': text,
        'sentAt': Timestamp.fromDate(now),
        'type': MessageType.text.name,
        'deliveredTo': const <String>[],
        'readBy': const <String>[],
      });

      final Map<String, Object?> metadataUpdate = <String, Object?>{
        'lastMessagePreview': text,
        'lastMessageAt': Timestamp.fromDate(now),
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
          'lastMessagePreview': text,
          'lastMessageAt': Timestamp.fromDate(now),
        }, SetOptions(merge: true));
      }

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

    return Conversation(
      id: doc.id,
      type: ConversationType.values.firstWhere((t) => t.name == data['type']),
      participantIds: List<String>.from(data['participantIds'] as List),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      title: data['title'] as String?,
      lastMessagePreview: data['lastMessagePreview'] as String?,
      lastMessageAt: (data['lastMessageAt'] as Timestamp?)?.toDate(),
      unreadCounts: parsedUnread,
    );
  }

  Message _messageFromDoc(QueryDocumentSnapshot<_JsonMap> doc) {
    final _JsonMap data = doc.data();
    return Message(
      id: doc.id,
      conversationId: doc.reference.parent.parent!.id,
      senderId: data['senderId'] as String,
      text: data['text'] as String,
      sentAt: (data['sentAt'] as Timestamp).toDate(),
      type: MessageType.values.firstWhere((t) => t.name == data['type']),
      deliveredTo: List<String>.from(
        data['deliveredTo'] as List? ?? const <String>[],
      ),
      readBy: List<String>.from(data['readBy'] as List? ?? const <String>[]),
    );
  }
}
