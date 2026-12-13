import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../domain/entities/chat_wallpaper.dart';
import '../providers/wallpaper_providers.dart';
import '../widgets/chat_wallpaper_background.dart';

/// Allows users to preview, customize, and persist a wallpaper for a single
/// conversation (built-in presets, gallery photo, readability dim level, or
/// reset to default).
class ChatWallpaperPage extends ConsumerStatefulWidget {
  const ChatWallpaperPage({
    required this.conversationId,
    required this.conversationTitle,
    super.key,
  });

  final String conversationId;
  final String conversationTitle;

  @override
  ConsumerState<ChatWallpaperPage> createState() => _ChatWallpaperPageState();
}

class _ChatWallpaperPageState extends ConsumerState<ChatWallpaperPage> {
  final ImagePicker _picker = ImagePicker();
  ChatWallpaper? _draft;
  bool _saving = false;

  Future<void> _pickFromGallery(ChatWallpaper current) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _draft = ChatWallpaper.customImage(
          picked.path,
          dimOpacity: current.type == ChatWallpaperType.customImage
              ? current.dimOpacity
              : 0.35,
        );
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Couldn\'t open gallery: ${e.message ?? e.code}'),
        ),
      );
    }
  }

  Future<void> _apply(ChatWallpaper wallpaper) async {
    setState(() => _saving = true);
    try {
      await ref
          .read(chatWallpaperRepositoryProvider)
          .saveWallpaper(
            conversationId: widget.conversationId,
            wallpaper: wallpaper,
          );
      ref.invalidate(conversationWallpaperProvider(widget.conversationId));
      if (!mounted) return;
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Couldn\'t save wallpaper: $e')));
    }
  }

  Future<void> _reset() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(chatWallpaperRepositoryProvider)
          .resetWallpaper(widget.conversationId);
      ref.invalidate(conversationWallpaperProvider(widget.conversationId));
      if (!mounted) return;
      setState(() {
        _draft = const ChatWallpaper.defaultWallpaper();
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reset to default wallpaper')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Couldn\'t reset wallpaper: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final bool use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final AsyncValue<ChatWallpaper> savedAsync = ref.watch(
      conversationWallpaperProvider(widget.conversationId),
    );
    final ChatWallpaper active =
        _draft ?? savedAsync.value ?? const ChatWallpaper.defaultWallpaper();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat wallpaper'),
        actions: <Widget>[
          if (!active.isDefault)
            TextButton(
              onPressed: _saving ? null : _reset,
              child: const Text('Reset'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // Live interactive preview card
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  height: 230,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                  child: ChatWallpaperBackground(
                    wallpaper: active,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Today',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _PreviewBubble(
                            text:
                                'Previewing wallpaper for ${widget.conversationTitle}',
                            time: ChatDateFormatter.formatMessageTime(
                              DateTime.now(),
                              use24HourFormat: use24Hour,
                            ),
                            isMine: false,
                          ),
                          const SizedBox(height: 8),
                          _PreviewBubble(
                            text: 'Looks clean and easy to read!',
                            time: ChatDateFormatter.formatMessageTime(
                              DateTime.now(),
                              use24HourFormat: use24Hour,
                            ),
                            isMine: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Readability dim slider
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.brightness_6_outlined,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Background dim',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: active.dimOpacity,
                      min: 0.0,
                      max: 0.75,
                      divisions: 15,
                      label: '${(active.dimOpacity * 100).round()}%',
                      onChanged: _saving
                          ? null
                          : (value) {
                              setState(() {
                                _draft = active.copyWith(dimOpacity: value);
                              });
                            },
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${(active.dimOpacity * 100).round()}%',
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
            ),

            // Preset grid + Gallery picker
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.sizeOf(context).width >= 600
                      ? 5
                      : 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.86,
                ),
                itemCount: ChatWallpaperPreset.builtIn.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    final bool isGallerySelected =
                        active.type == ChatWallpaperType.customImage;
                    return _GalleryTile(
                      isSelected: isGallerySelected,
                      onTap: _saving ? null : () => _pickFromGallery(active),
                    );
                  }

                  final ChatWallpaperPreset preset =
                      ChatWallpaperPreset.builtIn[index - 1];
                  final bool isSelected =
                      active.type != ChatWallpaperType.customImage &&
                      (active.presetId ?? ChatWallpaperPreset.defaultId) ==
                          preset.id;
                  final List<Color> colors = isDark
                      ? preset.darkColors
                      : preset.lightColors;

                  return _PresetTile(
                    preset: preset,
                    colors: colors,
                    isSelected: isSelected,
                    onTap: _saving
                        ? null
                        : () {
                            setState(() {
                              _draft = ChatWallpaper.preset(
                                preset.id,
                                dimOpacity:
                                    preset.id == ChatWallpaperPreset.defaultId
                                    ? 0.0
                                    : 0.05,
                              );
                            });
                          },
                  );
                },
              ),
            ),

            // Apply CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                onPressed: _saving ? null : () => _apply(active),
                child: _saving
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Apply wallpaper'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble({
    required this.text,
    required this.time,
    required this.isMine,
  });

  final String text;
  final String time;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: const BoxConstraints(maxWidth: 240),
        decoration: BoxDecoration(
          color: isMine
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isMine
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              time,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                color: isMine
                    ? theme.colorScheme.onPrimaryContainer.withValues(
                        alpha: 0.72,
                      )
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GalleryTile extends StatelessWidget {
  const _GalleryTile({required this.isSelected, required this.onTap});

  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color accent = isDark ? const Color(0xFF4FD1C5) : AppColors.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? accent : theme.colorScheme.outlineVariant,
            width: isSelected ? 2.2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.photo_library_outlined, size: 28, color: accent),
            const SizedBox(height: 8),
            Text(
              'Gallery',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.preset,
    required this.colors,
    required this.isSelected,
    required this.onTap,
  });

  final ChatWallpaperPreset preset;
  final List<Color> colors;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color accent = isDark ? const Color(0xFF4FD1C5) : AppColors.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? accent : theme.colorScheme.outlineVariant,
            width: isSelected ? 2.4 : 1,
          ),
        ),
        child: Stack(
          children: <Widget>[
            if (isSelected)
              Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: accent,
                  child: Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: isDark ? const Color(0xFF10151A) : Colors.white,
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.85),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(14),
                  ),
                ),
                child: Text(
                  preset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
