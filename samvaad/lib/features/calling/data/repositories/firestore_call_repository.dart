import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart' hide Result;

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/entities/call.dart';
import '../../domain/repositories/call_repository.dart';

typedef _JsonMap = Map<String, dynamic>;

class FirestoreCallRepository implements CallRepository {
  FirestoreCallRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<_JsonMap> get _calls => _firestore.collection('calls');

  @override
  Future<Result<Call>> startCall({
    required String callerId,
    required List<String> calleeIds,
    String? conversationId,
    CallType callType = CallType.video,
  }) async {
    try {
      final List<String> participantIds = [callerId, ...calleeIds];
      final docRef = _calls.doc();
      final String roomName = docRef.id;

      await docRef.set({
        'roomName': roomName,
        'callerId': callerId,
        'participantIds': participantIds,
        'status': CallStatus.ringing.name,
        'callType': callType.name,
        'createdAt': FieldValue.serverTimestamp(),
        'conversationId': conversationId,
      });

      return Result.success(
        Call(
          id: docRef.id,
          roomName: roomName,
          callerId: callerId,
          participantIds: participantIds,
          status: CallStatus.ringing,
          callType: callType,
          createdAt: DateTime.now(),
          conversationId: conversationId,
        ),
      );
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> markJoined({
    required String callId,
    required String userId,
  }) async {
    try {
      final docRef = _calls.doc(callId);
      final String? error = await _firestore.runTransaction<String?>((
        tx,
      ) async {
        final snap = await tx.get(docRef);
        final data = snap.data();
        if (data == null) return 'Call not found.';

        final String? status = data['status'] as String?;
        if (status == CallStatus.ringing.name) {
          tx.update(docRef, {
            'status': CallStatus.active.name,
            'answeredAt': FieldValue.serverTimestamp(),
          });
          return null;
        }
        if (status == CallStatus.active.name) return null;
        return 'Call is no longer active.';
      });

      if (error != null) return Result.failure(Failure.unexpected(error));
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> decline({
    required String callId,
    required String userId,
  }) async {
    try {
      final docRef = _calls.doc(callId);
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(docRef);
        final data = snap.data();
        if (data == null || data['status'] != CallStatus.ringing.name) return;

        tx.update(docRef, {
          'status': CallStatus.declined.name,
          'endedAt': FieldValue.serverTimestamp(),
          'endedBy': userId,
        });
      });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> markMissed(String callId) async {
    try {
      final docRef = _calls.doc(callId);
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(docRef);
        final data = snap.data();
        if (data == null || data['status'] != CallStatus.ringing.name) return;

        tx.update(docRef, {
          'status': CallStatus.missed.name,
          'endedAt': FieldValue.serverTimestamp(),
        });
      });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<void>> endCall(String callId, {String? endedBy}) async {
    try {
      final docRef = _calls.doc(callId);
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(docRef);
        final data = snap.data();
        if (data == null) return;

        final String? status = data['status'] as String?;
        if (status == CallStatus.ringing.name) {
          tx.update(docRef, {
            'status': CallStatus.cancelled.name,
            'endedAt': FieldValue.serverTimestamp(),
            'endedBy': ?endedBy,
          });
        } else if (status == CallStatus.active.name) {
          final Timestamp? answeredTs = data['answeredAt'] as Timestamp?;
          final int durationSeconds = answeredTs == null
              ? 0
              : DateTime.now()
                    .difference(answeredTs.toDate())
                    .inSeconds
                    .clamp(0, 864000);
          tx.update(docRef, {
            'status': CallStatus.ended.name,
            'endedAt': FieldValue.serverTimestamp(),
            'durationSeconds': durationSeconds,
            'endedBy': ?endedBy,
          });
        }
      });
      return const Result.success(null);
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Stream<Call?> watchCall(String callId) {
    return _calls.doc(callId).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return _callFromDoc(doc.id, data);
    });
  }

  @override
  Stream<List<Call>> watchIncomingAndActiveCalls(String userId) {
    return _calls
        .where('participantIds', arrayContains: userId)
        .where(
          'status',
          whereIn: [CallStatus.ringing.name, CallStatus.active.name],
        )
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => _callFromDoc(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<Result<String>> generateAccessToken({
    required String roomName,
    required String userId,
  }) async {
    try {
      final HttpsCallable callable = _functions.httpsCallable(
        'generateLiveKitToken',
      );
      final result = await callable.call<_JsonMap>({'roomName': roomName});
      final String? token = result.data['token'] as String?;
      if (token == null) {
        return const Result.failure(Failure.unexpected('No token returned.'));
      }
      return Result.success(token);
    } on FirebaseFunctionsException catch (e) {
      return Result.failure(Failure.unexpected(e.message ?? e.code));
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  Call _callFromDoc(String id, _JsonMap data) {
    return Call(
      id: id,
      roomName: data['roomName'] as String,
      callerId: data['callerId'] as String,
      participantIds: List<String>.from(data['participantIds'] as List),
      status: CallStatus.values.firstWhere(
        (s) => s.name == data['status'],
        orElse: () => CallStatus.ended,
      ),
      callType: CallType.values.firstWhere(
        (t) => t.name == data['callType'],
        orElse: () => CallType.video,
      ),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      conversationId: data['conversationId'] as String?,
      answeredAt: (data['answeredAt'] as Timestamp?)?.toDate(),
      endedAt: (data['endedAt'] as Timestamp?)?.toDate(),
      endedBy: data['endedBy'] as String?,
      durationSeconds: (data['durationSeconds'] as num?)?.toInt(),
    );
  }
}
