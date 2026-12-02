import 'dart:io';

import '../../../../core/error/result.dart';

/// Contract for uploading, observing, and removing a user's profile picture.
abstract interface class ProfilePhotoRepository {
  /// Live stream of the user's current profile picture URL (`null` if unset).
  Stream<String?> watchPhotoUrl(String userId);

  /// Fetches the user's current profile picture URL once.
  Future<Result<String?>> getPhotoUrl(String userId);

  /// Uploads [imageFile] for [userId], updates their profile document with the
  /// resulting download URL, and reports upload fraction (`0.0`–`1.0`) via
  /// [onProgress].
  Future<Result<String>> uploadProfilePhoto({
    required String userId,
    required File imageFile,
    void Function(double progress)? onProgress,
  });

  /// Deletes the stored profile picture for [userId] and clears `photoUrl`
  /// from their profile document.
  Future<Result<void>> removeProfilePhoto({required String userId});
}
