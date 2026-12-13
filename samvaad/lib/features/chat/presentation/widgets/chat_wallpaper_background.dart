import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../domain/entities/chat_wallpaper.dart';

/// Renders either Samvaad's WhatsApp-inspired default communication doodle
/// background, a built-in gradient/matte preset, or a user-selected gallery
/// wallpaper with a readability dim overlay.
class ChatWallpaperBackground extends StatelessWidget {
  const ChatWallpaperBackground({
    required this.wallpaper,
    required this.child,
    super.key,
  });

  final ChatWallpaper wallpaper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final ChatWallpaperPreset preset = ChatWallpaperPreset.byId(
      wallpaper.presetId,
    );
    final List<Color> gradientColors = isDark
        ? preset.darkColors
        : preset.lightColors;

    final bool hasValidCustomImage =
        wallpaper.type == ChatWallpaperType.customImage &&
        wallpaper.imagePath != null &&
        File(wallpaper.imagePath!).existsSync();

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Base layer: custom photo or curated theme gradient
        if (hasValidCustomImage)
          Image.file(
            File(wallpaper.imagePath!),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradientColors,
                ),
              ),
            ),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              ),
            ),
          ),

        // Subtle communication doodle overlay for default and patterned presets
        if (!hasValidCustomImage && preset.showPattern)
          RepaintBoundary(
            child: CustomPaint(
              painter: _SamvaadChatPatternPainter(isDark: isDark),
            ),
          ),

        // Configurable readability scrim to guarantee bubble/text legibility
        if (wallpaper.dimOpacity > 0)
          ColoredBox(
            color: (isDark ? Colors.black : Colors.black).withValues(
              alpha: wallpaper.dimOpacity,
            ),
          ),

        child,
      ],
    );
  }
}

/// Tiled subtle vector motif featuring chat bubbles, soundwaves, video frames,
/// and accessibility gestures at ultra-low opacity so messages remain effortless
/// to read.
class _SamvaadChatPatternPainter extends CustomPainter {
  const _SamvaadChatPatternPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final Color motifColor = isDark
        ? Colors.white.withValues(alpha: 0.042)
        : const Color(0xFF0F5257).withValues(alpha: 0.055);

    final Paint strokePaint = Paint()
      ..color = motifColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Paint fillPaint = Paint()
      ..color = motifColor
      ..style = PaintingStyle.fill;

    const double tileSize = 132.0;
    final int cols = (size.width / tileSize).ceil() + 1;
    final int rows = (size.height / tileSize).ceil() + 1;

    for (int row = 0; row < rows; row++) {
      for (int col = 0; col < cols; col++) {
        final double dx = col * tileSize + (row.isOdd ? tileSize * 0.5 : 0);
        final double dy = row * tileSize;

        // 1. Rounded chat bubble
        final RRect bubble = RRect.fromRectAndRadius(
          Rect.fromLTWH(dx + 16, dy + 18, 28, 20),
          const Radius.circular(7),
        );
        canvas.drawRRect(bubble, strokePaint);
        canvas.drawCircle(Offset(dx + 24, dy + 28), 1.5, fillPaint);
        canvas.drawCircle(Offset(dx + 30, dy + 28), 1.5, fillPaint);
        canvas.drawCircle(Offset(dx + 36, dy + 28), 1.5, fillPaint);

        // 2. Audio caption waveform bars
        const List<double> heights = <double>[8, 16, 12, 18, 9];
        for (int i = 0; i < heights.length; i++) {
          final double barX = dx + 74 + (i * 5);
          final double h = heights[i];
          canvas.drawLine(
            Offset(barX, dy + 34 - h / 2),
            Offset(barX, dy + 34 + h / 2),
            strokePaint,
          );
        }

        // 3. Video call camera frame
        final RRect cameraBody = RRect.fromRectAndRadius(
          Rect.fromLTWH(dx + 22, dy + 78, 22, 16),
          const Radius.circular(4),
        );
        canvas.drawRRect(cameraBody, strokePaint);
        final Path lens = Path()
          ..moveTo(dx + 44, dy + 82)
          ..lineTo(dx + 51, dy + 78)
          ..lineTo(dx + 51, dy + 94)
          ..lineTo(dx + 44, dy + 90)
          ..close();
        canvas.drawPath(lens, strokePaint);

        // 4. Four-point accessibility sparkle
        final Offset center = Offset(dx + 88, dy + 88);
        final Path sparkle = Path()
          ..moveTo(center.dx, center.dy - 9)
          ..quadraticBezierTo(center.dx, center.dy, center.dx + 9, center.dy)
          ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + 9)
          ..quadraticBezierTo(center.dx, center.dy, center.dx - 9, center.dy)
          ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - 9)
          ..close();
        canvas.drawPath(sparkle, strokePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SamvaadChatPatternPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
