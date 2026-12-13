import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_cropper/image_cropper.dart';

import '../theme/app_colors.dart';

/// Launches a WhatsApp-style circular cropper so users can pan, zoom, and
/// frame their profile photo before uploading.
class ProfilePhotoCropper {
  const ProfilePhotoCropper();

  Future<File?> cropCircular({
    required File sourceFile,
    required bool isDark,
  }) async {
    final Color toolbarColor = isDark
        ? const Color(0xFF10151A)
        : AppColors.primary;
    final Color activeColor = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;

    final CroppedFile? cropped = await ImageCropper().cropImage(
      sourcePath: sourceFile.path,
      maxWidth: 800,
      maxHeight: 800,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 85,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: <PlatformUiSettings>[
        AndroidUiSettings(
          toolbarTitle: 'Move and scale',
          toolbarColor: toolbarColor,
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: activeColor,
          backgroundColor: const Color(0xFF0B141A),
          dimmedLayerColor: Colors.black.withValues(alpha: 0.72),
          cropStyle: CropStyle.circle,
          initAspectRatio: CropAspectRatioPreset.square,
          lockAspectRatio: true,
          showCropGrid: false,
          hideBottomControls: false,
        ),
        IOSUiSettings(
          title: 'Move and scale',
          cropStyle: CropStyle.circle,
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
          aspectRatioPickerButtonHidden: true,
        ),
      ],
    );

    if (cropped == null) return null;
    return File(cropped.path);
  }
}
