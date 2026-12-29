import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_sign_out_button.dart';
import '../../../../core/widgets/avatar_preview_dialog.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../safety/data/safety_service.dart';
import '../../domain/entities/app_user.dart';
import '../controllers/edit_profile_controller.dart';
import '../controllers/onboarding_controller.dart';
import '../providers/auth_providers.dart';
import '../providers/profile_photo_providers.dart';

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  bool _prefilled = false;

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _prefillIfNeeded(String? name, String? bio) {
    if (_prefilled) return;
    _prefilled = true;
    _nameController.text = name ?? '';
    _bioController.text = bio ?? '';
  }

  Future<void> _updatePrivacy({
    required String userId,
    bool? showReadReceipts,
    bool? showOnlineStatus,
  }) async {
    try {
      await ref
          .read(safetyServiceProvider)
          .updatePrivacySettings(
            userId: userId,
            showReadReceipts: showReadReceipts,
            showOnlineStatus: showOnlineStatus,
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t update privacy setting: $e')),
      );
    }
  }

  Future<void> _pickCropAndUpload({
    required String userId,
    required ImageSource source,
  }) async {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
        preferredCameraDevice: CameraDevice.front,
      );
      if (picked == null || !mounted) return;

      final File? cropped = await ref
          .read(profilePhotoCropperProvider)
          .cropCircular(sourceFile: File(picked.path), isDark: isDark);
      if (cropped == null || !mounted) return;

      final bool ok = await ref
          .read(profilePhotoControllerProvider.notifier)
          .upload(userId: userId, imageFile: cropped);

      if (ok && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile photo updated')));
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      final String target = source == ImageSource.camera ? 'camera' : 'gallery';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Couldn\'t access $target: ${e.message ?? 'check app permissions'}',
          ),
        ),
      );
    }
  }

  Future<void> _removePhoto(String userId) async {
    final bool ok = await ref
        .read(profilePhotoControllerProvider.notifier)
        .remove(userId: userId);
    if (ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile photo removed')));
    }
  }

  void _showPhotoOptions({
    required String userId,
    required String? photoUrl,
    required String? displayName,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool hasExistingPhoto = photoUrl != null && photoUrl.isNotEmpty;

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  'Profile photo',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (hasExistingPhoto)
                  ListTile(
                    leading: const Icon(Icons.visibility_outlined),
                    title: const Text('View photo'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      showFullScreenAvatarViewer(
                        context: context,
                        userId: userId,
                        photoUrl: photoUrl,
                        displayName: displayName,
                      );
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('Take photo'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickCropAndUpload(
                      userId: userId,
                      source: ImageSource.camera,
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickCropAndUpload(
                      userId: userId,
                      source: ImageSource.gallery,
                    );
                  },
                ),
                if (hasExistingPhoto)
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                    title: Text(
                      'Remove photo',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _removePhoto(userId);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AppUser? user = ref.watch(authStateChangesProvider).value;
    final String? userId = user?.id;

    if (userId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final AsyncValue<String?> nameAsync = ref.watch(
      displayNameProvider(userId),
    );
    final AsyncValue<String?> bioAsync = ref.watch(bioProvider(userId));
    if (nameAsync.hasValue && bioAsync.hasValue) {
      _prefillIfNeeded(nameAsync.value, bioAsync.value);
    }

    final AsyncValue<UserPrivacySettings> privacyAsync = ref.watch(
      userPrivacyProvider(userId),
    );
    final UserPrivacySettings privacy =
        privacyAsync.value ?? const UserPrivacySettings();

    final String? photoUrl = ref.watch(userPhotoUrlProvider(userId)).value;
    final ProfilePhotoState photoState = ref.watch(
      profilePhotoControllerProvider,
    );
    final bool isPhotoBusy =
        photoState is ProfilePhotoUploading ||
        photoState is ProfilePhotoRemoving;

    final EditProfileState state = ref.watch(editProfileControllerProvider);
    final bool isSubmitting = state is EditProfileSubmitting;
    final String? phoneNumber = user?.phoneNumber;
    final String? resolvedName = _nameController.text.isNotEmpty
        ? _nameController.text
        : nameAsync.value;

    ref.listen<EditProfileState>(editProfileControllerProvider, (
      previous,
      next,
    ) {
      if (next is EditProfileSuccess && context.mounted) {
        context.pop();
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Semantics(
                  button: true,
                  enabled: !isPhotoBusy,
                  label: 'Change profile photo',
                  child: GestureDetector(
                    onTap: isPhotoBusy
                        ? null
                        : () => _showPhotoOptions(
                            userId: userId,
                            photoUrl: photoUrl,
                            displayName: resolvedName,
                          ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        UserAvatar(
                          userId: userId,
                          photoUrl: photoUrl,
                          displayName: resolvedName,
                          radius: 52,
                          showBorder: true,
                        ),
                        if (isPhotoBusy)
                          Container(
                            width: 104,
                            height: 104,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.52),
                            ),
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Colors.white,
                                value:
                                    photoState is ProfilePhotoUploading &&
                                        photoState.progress > 0.05
                                    ? photoState.progress
                                    : null,
                              ),
                            ),
                          ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF4FD1C5)
                                  : AppColors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.surface,
                                width: 2.5,
                              ),
                            ),
                            child: Icon(
                              Icons.camera_alt_rounded,
                              size: 18,
                              color: isDark
                                  ? const Color(0xFF10151A)
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: isPhotoBusy
                      ? null
                      : () => _showPhotoOptions(
                          userId: userId,
                          photoUrl: photoUrl,
                          displayName: resolvedName,
                        ),
                  child: Text(
                    photoUrl != null && photoUrl.isNotEmpty
                        ? 'Change photo'
                        : 'Add profile photo',
                  ),
                ),
              ),
              if (photoState is ProfilePhotoFailed)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      photoState.message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Display name'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _bioController,
                maxLines: 3,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Bio',
                  hintText: 'Tell people a little about yourself',
                ),
              ),
              const SizedBox(height: 16),
              if (state is EditProfileFailed)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      state.message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () => ref
                          .read(editProfileControllerProvider.notifier)
                          .submit(
                            userId: userId,
                            displayName: _nameController.text,
                            bio: _bioController.text,
                          ),
                child: isSubmitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Text('Save'),
              ),
              const SizedBox(height: 32),
              const Divider(),
              const SizedBox(height: 20),
              Text('Privacy', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Changes apply immediately.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Read receipts'),
                subtitle: const Text(
                  'Let others see when you read their messages',
                ),
                value: privacy.showReadReceipts,
                onChanged: privacyAsync.isLoading
                    ? null
                    : (val) =>
                          _updatePrivacy(userId: userId, showReadReceipts: val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Online & last seen'),
                subtitle: const Text('Show when you are online or last active'),
                value: privacy.showOnlineStatus,
                onChanged: privacyAsync.isLoading
                    ? null
                    : (val) =>
                          _updatePrivacy(userId: userId, showOnlineStatus: val),
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 20),
              Text('Account', style: theme.textTheme.titleMedium),
              if (phoneNumber != null && phoneNumber.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  'Signed in as $phoneNumber',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const AppSignOutButton(),
            ],
          ),
        ),
      ),
    );
  }
}
