import 'package:material_ui/material_ui.dart';

/// How a conversation's background is rendered.
enum ChatWallpaperType {
  /// Theme-adaptive Samvaad doodle pattern (default).
  defaultTheme,

  /// Built-in curated color/gradient wallpaper preset.
  preset,

  /// User-selected image copied from the device gallery.
  customImage,
}

/// Built-in curated wallpaper preset definition.
class ChatWallpaperPreset {
  const ChatWallpaperPreset({
    required this.id,
    required this.name,
    required this.lightColors,
    required this.darkColors,
    this.showPattern = true,
  });

  final String id;
  final String name;
  final List<Color> lightColors;
  final List<Color> darkColors;
  final bool showPattern;

  static const String defaultId = 'default_doodle';

  static const List<ChatWallpaperPreset> builtIn = <ChatWallpaperPreset>[
    ChatWallpaperPreset(
      id: defaultId,
      name: 'Default',
      lightColors: <Color>[Color(0xFFEFECE6), Color(0xFFE8E4DC)],
      darkColors: <Color>[Color(0xFF0B141A), Color(0xFF0F1A21)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'teal_mist',
      name: 'Teal Mist',
      lightColors: <Color>[Color(0xFFDDF0F0), Color(0xFFC8E4E5)],
      darkColors: <Color>[Color(0xFF0A2427), Color(0xFF0F3236)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'warm_sand',
      name: 'Warm Sand',
      lightColors: <Color>[Color(0xFFF5EBDD), Color(0xFFEBDEC9)],
      darkColors: <Color>[Color(0xFF1F1A14), Color(0xFF2A231B)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'sage_breeze',
      name: 'Sage Breeze',
      lightColors: <Color>[Color(0xFFE1EFE6), Color(0xFFD0E5D7)],
      darkColors: <Color>[Color(0xFF0F2118), Color(0xFF162E22)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'twilight_indigo',
      name: 'Twilight Slate',
      lightColors: <Color>[Color(0xFFE2E6F3), Color(0xFFD2D9EC)],
      darkColors: <Color>[Color(0xFF111626), Color(0xFF182038)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'coral_glow',
      name: 'Coral Glow',
      lightColors: <Color>[Color(0xFFFBE7E1), Color(0xFFF6D6CC)],
      darkColors: <Color>[Color(0xFF261411), Color(0xFF331B17)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'deep_ocean',
      name: 'Deep Ocean',
      lightColors: <Color>[Color(0xFFD9ECF5), Color(0xFFC3E0EE)],
      darkColors: <Color>[Color(0xFF091B26), Color(0xFF0E2736)],
      showPattern: true,
    ),
    ChatWallpaperPreset(
      id: 'clean_matte',
      name: 'Clean Matte',
      lightColors: <Color>[Color(0xFFF6F6F4), Color(0xFFF6F6F4)],
      darkColors: <Color>[Color(0xFF10151A), Color(0xFF10151A)],
      showPattern: false,
    ),
  ];

  static ChatWallpaperPreset byId(String? id) {
    if (id == null) return builtIn.first;
    return builtIn.firstWhere((p) => p.id == id, orElse: () => builtIn.first);
  }
}

/// Per-conversation background configuration persisted locally.
class ChatWallpaper {
  const ChatWallpaper({
    required this.type,
    this.presetId,
    this.imagePath,
    this.dimOpacity = 0.0,
  });

  const ChatWallpaper.defaultWallpaper()
    : type = ChatWallpaperType.defaultTheme,
      presetId = ChatWallpaperPreset.defaultId,
      imagePath = null,
      dimOpacity = 0.0;

  factory ChatWallpaper.preset(String presetId, {double dimOpacity = 0.0}) {
    if (presetId == ChatWallpaperPreset.defaultId && dimOpacity == 0.0) {
      return const ChatWallpaper.defaultWallpaper();
    }
    return ChatWallpaper(
      type: ChatWallpaperType.preset,
      presetId: presetId,
      dimOpacity: dimOpacity.clamp(0.0, 0.75),
    );
  }

  factory ChatWallpaper.customImage(
    String imagePath, {
    double dimOpacity = 0.35,
  }) {
    return ChatWallpaper(
      type: ChatWallpaperType.customImage,
      imagePath: imagePath,
      dimOpacity: dimOpacity.clamp(0.0, 0.75),
    );
  }

  factory ChatWallpaper.fromJson(Map<String, dynamic> json) {
    final String rawType = json['type'] as String? ?? '';
    final ChatWallpaperType parsedType = ChatWallpaperType.values.firstWhere(
      (t) => t.name == rawType,
      orElse: () => ChatWallpaperType.defaultTheme,
    );
    final double rawDim = (json['dimOpacity'] as num?)?.toDouble() ?? 0.0;
    return ChatWallpaper(
      type: parsedType,
      presetId: json['presetId'] as String?,
      imagePath: json['imagePath'] as String?,
      dimOpacity: rawDim.clamp(0.0, 0.75),
    );
  }

  final ChatWallpaperType type;
  final String? presetId;
  final String? imagePath;
  final double dimOpacity;

  bool get isDefault =>
      type == ChatWallpaperType.defaultTheme &&
      (presetId == null || presetId == ChatWallpaperPreset.defaultId) &&
      dimOpacity == 0.0;

  ChatWallpaper copyWith({
    ChatWallpaperType? type,
    String? presetId,
    String? imagePath,
    double? dimOpacity,
  }) {
    return ChatWallpaper(
      type: type ?? this.type,
      presetId: presetId ?? this.presetId,
      imagePath: imagePath ?? this.imagePath,
      dimOpacity: (dimOpacity ?? this.dimOpacity).clamp(0.0, 0.75),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': type.name,
    'presetId': presetId,
    'imagePath': imagePath,
    'dimOpacity': dimOpacity,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChatWallpaper &&
          other.type == type &&
          other.presetId == presetId &&
          other.imagePath == imagePath &&
          other.dimOpacity == dimOpacity);

  @override
  int get hashCode => Object.hash(type, presetId, imagePath, dimOpacity);
}
