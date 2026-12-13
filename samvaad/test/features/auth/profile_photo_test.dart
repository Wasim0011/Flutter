import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/core/error/failure.dart';
import 'package:samvaad/core/error/result.dart';
import 'package:samvaad/core/widgets/user_avatar.dart';
import 'package:samvaad/features/auth/domain/entities/app_user.dart';
import 'package:samvaad/features/auth/domain/repositories/profile_photo_repository.dart';
import 'package:samvaad/features/auth/presentation/controllers/onboarding_controller.dart';
import 'package:samvaad/features/auth/presentation/pages/edit_profile_page.dart';
import 'package:samvaad/features/auth/presentation/providers/auth_providers.dart';
import 'package:samvaad/features/auth/presentation/providers/profile_photo_providers.dart';

class _FakeProfilePhotoRepository implements ProfilePhotoRepository {
  String? currentUrl;
  bool shouldFail = false;

  @override
  Stream<String?> watchPhotoUrl(String userId) =>
      Stream<String?>.value(currentUrl);

  @override
  Future<Result<String?>> getPhotoUrl(String userId) async =>
      Result.success(currentUrl);

  @override
  Future<Result<String>> uploadProfilePhoto({
    required String userId,
    required File imageFile,
    void Function(double progress)? onProgress,
  }) async {
    if (shouldFail) {
      return const Result.failure(Failure.unexpected('Upload failed'));
    }
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    currentUrl = 'https://example.com/users/$userId/avatar.jpg';
    return Result.success(currentUrl!);
  }

  @override
  Future<Result<void>> removeProfilePhoto({required String userId}) async {
    if (shouldFail) {
      return const Result.failure(Failure.unexpected('Remove failed'));
    }
    currentUrl = null;
    return const Result.success(null);
  }
}

void main() {
  group('UserAvatar', () {
    test('extracts up to two uppercase initials from display names', () {
      expect(UserAvatar.initialsFor('Md Wasim'), 'MW');
      expect(UserAvatar.initialsFor('Wasim'), 'W');
      expect(UserAvatar.initialsFor('   '), '');
      expect(UserAvatar.initialsFor(null), '');
    });

    testWidgets('renders initials fallback and group icon cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: <Widget>[
                  UserAvatar(displayName: 'Md Wasim', radius: 24),
                  UserAvatar(displayName: 'Deaf Tech', isGroup: true),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('MW'), findsOneWidget);
      expect(find.byIcon(Icons.groups_rounded), findsOneWidget);
    });
  });

  group('ProfilePhotoController', () {
    test(
      'transitions through uploading and idle states on upload and remove',
      () async {
        final fakeRepo = _FakeProfilePhotoRepository();
        final container = ProviderContainer(
          overrides: [
            profilePhotoRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(
          profilePhotoControllerProvider.notifier,
        );
        expect(
          container.read(profilePhotoControllerProvider),
          isA<ProfilePhotoIdle>(),
        );

        final uploaded = await controller.upload(
          userId: 'u1',
          imageFile: File('dummy.jpg'),
        );
        expect(uploaded, isTrue);
        expect(fakeRepo.currentUrl, 'https://example.com/users/u1/avatar.jpg');
        expect(
          container.read(profilePhotoControllerProvider),
          isA<ProfilePhotoIdle>(),
        );

        final removed = await controller.remove(userId: 'u1');
        expect(removed, isTrue);
        expect(fakeRepo.currentUrl, isNull);
      },
    );

    test('emits ProfilePhotoFailed when upload fails', () async {
      final fakeRepo = _FakeProfilePhotoRepository()..shouldFail = true;
      final container = ProviderContainer(
        overrides: [profilePhotoRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      final uploaded = await container
          .read(profilePhotoControllerProvider.notifier)
          .upload(userId: 'u1', imageFile: File('dummy.jpg'));

      expect(uploaded, isFalse);
      expect(
        container.read(profilePhotoControllerProvider),
        isA<ProfilePhotoFailed>(),
      );
    });
  });

  group('EditProfilePage profile photo sheet', () {
    testWidgets('shows camera, gallery, and remove options when photo exists', (
      tester,
    ) async {
      final fakeRepo = _FakeProfilePhotoRepository()
        ..currentUrl = 'https://example.com/avatar.jpg';

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profilePhotoRepositoryProvider.overrideWithValue(fakeRepo),
            authStateChangesProvider.overrideWith(
              (ref) => Stream<AppUser?>.value(
                const AppUser(id: 'u1', phoneNumber: '+919876543210'),
              ),
            ),
            displayNameProvider('u1').overrideWith((ref) async => 'Wasim'),
            bioProvider('u1').overrideWith((ref) async => 'Building Samvaad'),
          ],
          child: const MaterialApp(home: EditProfilePage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Change photo'));
      await tester.pumpAndSettle();

      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      expect(find.text('Remove photo'), findsOneWidget);
    });
  });
}
