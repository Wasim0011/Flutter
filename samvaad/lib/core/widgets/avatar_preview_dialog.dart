import 'package:material_ui/material_ui.dart';

import 'user_avatar.dart';

/// Opens a full-screen pinch-to-zoom viewer for a user's profile picture.
Future<void> showFullScreenAvatarViewer({
  required BuildContext context,
  required String? userId,
  required String? photoUrl,
  required String? displayName,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    builder: (dialogContext) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const Border(),
          centerTitle: false,
          title: Text(
            (displayName != null && displayName.trim().isNotEmpty)
                ? displayName.trim()
                : 'Profile photo',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: Center(
          child: InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: UserAvatar(
                userId: userId,
                photoUrl: photoUrl,
                displayName: displayName,
                radius: 140,
              ),
            ),
          ),
        ),
      );
    },
  );
}
