import '../entities/chat_wallpaper.dart';

/// Persistence contract for per-conversation chat wallpapers.
abstract interface class ChatWallpaperRepository {
  /// Returns the saved wallpaper for [conversationId], or
  /// [ChatWallpaper.defaultWallpaper] if none is configured.
  Future<ChatWallpaper> getWallpaper(String conversationId);

  /// Persists [wallpaper] for [conversationId]. If [wallpaper] uses a new
  /// gallery image outside the managed wallpapers folder, copies it into
  /// persistent app storage first.
  Future<ChatWallpaper> saveWallpaper({
    required String conversationId,
    required ChatWallpaper wallpaper,
  });

  /// Clears any custom wallpaper for [conversationId] and removes managed
  /// local image files associated with it.
  Future<void> resetWallpaper(String conversationId);
}
