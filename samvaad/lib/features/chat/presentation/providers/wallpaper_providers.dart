import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/local_chat_wallpaper_repository.dart';
import '../../domain/entities/chat_wallpaper.dart';
import '../../domain/repositories/chat_wallpaper_repository.dart';

final Provider<ChatWallpaperRepository> chatWallpaperRepositoryProvider =
    Provider<ChatWallpaperRepository>((ref) {
      return LocalChatWallpaperRepository();
    });

final conversationWallpaperProvider = FutureProvider.autoDispose
    .family<ChatWallpaper, String>((ref, conversationId) {
      return ref
          .watch(chatWallpaperRepositoryProvider)
          .getWallpaper(conversationId);
    });
