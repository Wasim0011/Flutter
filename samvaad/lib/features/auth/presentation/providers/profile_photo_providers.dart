import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/firebase_profile_photo_repository.dart';
import '../../domain/repositories/profile_photo_repository.dart';
import '../../../../core/services/profile_photo_cropper.dart';

final Provider<ProfilePhotoCropper> profilePhotoCropperProvider =
    Provider<ProfilePhotoCropper>((ref) {
      return const ProfilePhotoCropper();
    });

final Provider<ProfilePhotoRepository> profilePhotoRepositoryProvider =
    Provider<ProfilePhotoRepository>((ref) {
      return FirebaseProfilePhotoRepository();
    });

/// Live profile picture URL for [userId]. Emits `null` when no photo is set.
final userPhotoUrlProvider = StreamProvider.autoDispose.family<String?, String>(
  (ref, userId) {
    return ref.watch(profilePhotoRepositoryProvider).watchPhotoUrl(userId);
  },
);

sealed class ProfilePhotoState {
  const ProfilePhotoState();
}

final class ProfilePhotoIdle extends ProfilePhotoState {
  const ProfilePhotoIdle();
}

final class ProfilePhotoUploading extends ProfilePhotoState {
  const ProfilePhotoUploading(this.progress);
  final double progress;
}

final class ProfilePhotoRemoving extends ProfilePhotoState {
  const ProfilePhotoRemoving();
}

final class ProfilePhotoFailed extends ProfilePhotoState {
  const ProfilePhotoFailed(this.message);
  final String message;
}

class ProfilePhotoController extends Notifier<ProfilePhotoState> {
  @override
  ProfilePhotoState build() => const ProfilePhotoIdle();

  Future<bool> upload({required String userId, required File imageFile}) async {
    state = const ProfilePhotoUploading(0.05);
    final result = await ref
        .read(profilePhotoRepositoryProvider)
        .uploadProfilePhoto(
          userId: userId,
          imageFile: imageFile,
          onProgress: (progress) {
            state = ProfilePhotoUploading(progress);
          },
        );

    return result.fold(
      onSuccess: (_) {
        state = const ProfilePhotoIdle();
        return true;
      },
      onFailure: (failure) {
        state = ProfilePhotoFailed(failure.message);
        return false;
      },
    );
  }

  Future<bool> remove({required String userId}) async {
    state = const ProfilePhotoRemoving();
    final result = await ref
        .read(profilePhotoRepositoryProvider)
        .removeProfilePhoto(userId: userId);

    return result.fold(
      onSuccess: (_) {
        state = const ProfilePhotoIdle();
        return true;
      },
      onFailure: (failure) {
        state = ProfilePhotoFailed(failure.message);
        return false;
      },
    );
  }

  void clearError() {
    if (state is ProfilePhotoFailed) {
      state = const ProfilePhotoIdle();
    }
  }
}

final profilePhotoControllerProvider =
    NotifierProvider.autoDispose<ProfilePhotoController, ProfilePhotoState>(
      ProfilePhotoController.new,
    );
