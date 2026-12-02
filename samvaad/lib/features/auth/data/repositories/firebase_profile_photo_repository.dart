import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/repositories/profile_photo_repository.dart';

/// Firebase Storage + Cloud Firestore implementation of
/// [ProfilePhotoRepository].
class FirebaseProfilePhotoRepository implements ProfilePhotoRepository {
  FirebaseProfilePhotoRepository({
    FirebaseStorage? storage,
    FirebaseFirestore? firestore,
  }) : _storage = storage ?? FirebaseStorage.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseStorage _storage;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  Reference _avatarRef(String userId) =>
      _storage.ref().child('users').child(userId).child('avatar.jpg');

  @override
  Stream<String?> watchPhotoUrl(String userId) {
    return _users.doc(userId).snapshots().map((doc) {
      final String? url = doc.data()?['photoUrl'] as String?;
      if (url == null || url.trim().isEmpty) return null;
      return url;
    });
  }

  @override
  Future<Result<String?>> getPhotoUrl(String userId) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _users
          .doc(userId)
          .get();
      final String? url = doc.data()?['photoUrl'] as String?;
      if (url == null || url.trim().isEmpty) {
        return const Result.success(null);
      }
      return Result.success(url);
    } on FirebaseException catch (e) {
      return Result.failure(_mapFirebaseError(e));
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  @override
  Future<Result<String>> uploadProfilePhoto({
    required String userId,
    required File imageFile,
    void Function(double progress)? onProgress,
  }) async {
    StreamSubscription<TaskSnapshot>? progressSub;
    try {
      final Reference ref = _avatarRef(userId);
      final UploadTask task = ref.putFile(
        imageFile,
        SettableMetadata(
          contentType: 'image/jpeg',
          cacheControl: 'public,max-age=86400',
        ),
      );

      if (onProgress != null) {
        progressSub = task.snapshotEvents.listen((snapshot) {
          final int total = snapshot.totalBytes;
          if (total > 0) {
            onProgress((snapshot.bytesTransferred / total).clamp(0.0, 1.0));
          }
        });
      }

      await task;
      final String downloadUrl = await ref.getDownloadURL();

      await _users.doc(userId).set(<String, dynamic>{
        'photoUrl': downloadUrl,
      }, SetOptions(merge: true));

      return Result.success(downloadUrl);
    } on FirebaseException catch (e) {
      return Result.failure(_mapFirebaseError(e));
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    } finally {
      await progressSub?.cancel();
    }
  }

  @override
  Future<Result<void>> removeProfilePhoto({required String userId}) async {
    try {
      try {
        await _avatarRef(userId).delete();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') {
          rethrow;
        }
      }

      await _users.doc(userId).set(<String, dynamic>{
        'photoUrl': FieldValue.delete(),
      }, SetOptions(merge: true));

      return const Result.success(null);
    } on FirebaseException catch (e) {
      return Result.failure(_mapFirebaseError(e));
    } catch (e) {
      return Result.failure(Failure.unexpected(e.toString()));
    }
  }

  Failure _mapFirebaseError(FirebaseException e) {
    if (e.code == 'unauthorized' || e.code == 'permission-denied') {
      return const Failure.permission(
        'Permission denied while updating profile photo.',
      );
    }
    return Failure.unexpected(e.message ?? e.code);
  }
}
