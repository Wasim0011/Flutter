import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/providers/profile_photo_providers.dart';
import '../theme/app_colors.dart';

/// Reusable circular avatar across Samvaad.
///
/// Automatically resolves and caches the user's live `photoUrl` when
/// [userId] is supplied (unless [photoUrl] is explicitly provided), and
/// falls back cleanly to uppercase initials or a default icon.
class UserAvatar extends ConsumerWidget {
  const UserAvatar({
    this.userId,
    this.photoUrl,
    this.displayName,
    this.radius = 20,
    this.isGroup = false,
    this.showBorder = false,
    super.key,
  });

  final String? userId;
  final String? photoUrl;
  final String? displayName;
  final double radius;
  final bool isGroup;
  final bool showBorder;

  /// Extracts up to two uppercase initials from [name].
  static String initialsFor(String? name) {
    final String cleaned = (name ?? '').trim();
    if (cleaned.isEmpty) return '';
    final List<String> parts = cleaned
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) {
      return parts.first.characters.first.toUpperCase();
    }
    return '${parts.first.characters.first}${parts.last.characters.first}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color foreground = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;
    final Color background = isDark
        ? const Color(0xFF4FD1C5).withValues(alpha: 0.18)
        : AppColors.primaryContainer;

    String? resolvedUrl = photoUrl;
    if (resolvedUrl == null && !isGroup && userId != null) {
      resolvedUrl = ref.watch(userPhotoUrlProvider(userId!)).value;
    }

    final bool hasImage =
        !isGroup && resolvedUrl != null && resolvedUrl.trim().isNotEmpty;
    final String initials = initialsFor(displayName);
    final double diameter = radius * 2;

    Widget fallbackCircle() {
      Widget content;
      if (isGroup) {
        content = Icon(
          Icons.groups_rounded,
          size: radius * 1.05,
          color: foreground,
        );
      } else if (initials.isNotEmpty) {
        content = Text(
          initials,
          style: TextStyle(
            fontSize: radius * 0.78,
            fontWeight: FontWeight.w700,
            color: foreground,
            letterSpacing: 0.3,
          ),
        );
      } else {
        content = Icon(
          Icons.person_rounded,
          size: radius * 1.05,
          color: foreground,
        );
      }

      return Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: background,
          border: showBorder
              ? Border.all(
                  color: foreground.withValues(alpha: 0.45),
                  width: 1.5,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: content,
      );
    }

    final Widget avatar = hasImage
        ? ClipOval(
            child: Image.network(
              resolvedUrl,
              width: diameter,
              height: diameter,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => fallbackCircle(),
            ),
          )
        : fallbackCircle();

    return Semantics(
      image: true,
      label: displayName != null && displayName!.trim().isNotEmpty
          ? '${displayName!.trim()} avatar'
          : (isGroup ? 'Group avatar' : 'User avatar'),
      child: avatar,
    );
  }
}
