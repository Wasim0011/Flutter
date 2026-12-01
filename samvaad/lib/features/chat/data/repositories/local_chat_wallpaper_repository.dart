import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/chat_wallpaper.dart';
import '../../domain/repositories/chat_wallpaper_repository.dart';

/// Local implementation of [ChatWallpaperRepository] backed by
/// [SharedPreferences] and an app-managed `chat_wallpapers` directory.
class LocalChatWallpaperRepository implements ChatWallpaperRepository {
  LocalChatWallpaperRepository({
    Future<SharedPreferences> Function()? preferencesProvider,
    Future<Directory> Function()? documentsDirectoryProvider,
  }) : _preferencesProvider =
           preferencesProvider ?? SharedPreferences.getInstance,
       _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final Future<SharedPreferences> Function() _preferencesProvider;
  final Future<Directory> Function() _documentsDirectoryProvider;

  static const String _keyPrefix = 'chat_wallpaper_v1_';
  static const String _folderName = 'chat_wallpapers';

  String _storageKey(String conversationId) => '$_keyPrefix$conversationId';

  @override
  Future<ChatWallpaper> getWallpaper(String conversationId) async {
    final SharedPreferences prefs = await _preferencesProvider();
    final String? raw = prefs.getString(_storageKey(conversationId));
    if (raw == null || raw.isEmpty) {
      return const ChatWallpaper.defaultWallpaper();
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final ChatWallpaper wallpaper = ChatWallpaper.fromJson(decoded);
        if (wallpaper.type == ChatWallpaperType.customImage) {
          final String? path = wallpaper.imagePath;
          if (path == null || !File(path).existsSync()) {
            return const ChatWallpaper.defaultWallpaper();
          }
        }
        return wallpaper;
      }
    } catch (_) {
      // Corrupt entry falls back cleanly to default wallpaper.
    }
    return const ChatWallpaper.defaultWallpaper();
  }

  @override
  Future<ChatWallpaper> saveWallpaper({
    required String conversationId,
    required ChatWallpaper wallpaper,
  }) async {
    final SharedPreferences prefs = await _preferencesProvider();
    final ChatWallpaper previous = await getWallpaper(conversationId);
    ChatWallpaper resolved = wallpaper;

    if (wallpaper.type == ChatWallpaperType.customImage &&
        wallpaper.imagePath != null) {
      final Directory docsDir = await _documentsDirectoryProvider();
      final Directory wallpaperDir = Directory(
        '${docsDir.path}${Platform.pathSeparator}$_folderName',
      );
      if (!wallpaperDir.existsSync()) {
        await wallpaperDir.create(recursive: true);
      }

      final File sourceFile = File(wallpaper.imagePath!);
      final bool alreadyManaged = sourceFile.parent.path == wallpaperDir.path;

      if (!alreadyManaged && sourceFile.existsSync()) {
        final String ext = _extensionOf(sourceFile.path);
        final String fileName =
            '${_sanitizeId(conversationId)}_${DateTime.now().millisecondsSinceEpoch}$ext';
        final String targetPath =
            '${wallpaperDir.path}${Platform.pathSeparator}$fileName';
        await sourceFile.copy(targetPath);
        resolved = wallpaper.copyWith(imagePath: targetPath);
      }
    }

    await prefs.setString(
      _storageKey(conversationId),
      jsonEncode(resolved.toJson()),
    );

    if (previous.imagePath != null &&
        previous.imagePath != resolved.imagePath) {
      await _deleteIfExists(previous.imagePath!);
    }

    return resolved;
  }

  @override
  Future<void> resetWallpaper(String conversationId) async {
    final SharedPreferences prefs = await _preferencesProvider();
    final ChatWallpaper previous = await getWallpaper(conversationId);
    await prefs.remove(_storageKey(conversationId));
    if (previous.imagePath != null) {
      await _deleteIfExists(previous.imagePath!);
    }
  }

  String _sanitizeId(String id) =>
      id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  String _extensionOf(String path) {
    final int dot = path.lastIndexOf('.');
    if (dot == -1 || dot < path.lastIndexOf(Platform.pathSeparator)) {
      return '.jpg';
    }
    return path.substring(dot);
  }

  Future<void> _deleteIfExists(String path) async {
    try {
      final File file = File(path);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}
