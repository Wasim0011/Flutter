import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/features/chat/data/repositories/local_chat_wallpaper_repository.dart';
import 'package:samvaad/features/chat/domain/entities/chat_wallpaper.dart';
import 'package:samvaad/features/chat/presentation/pages/chat_wallpaper_page.dart';
import 'package:samvaad/features/chat/presentation/providers/wallpaper_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ChatWallpaper serialization & presets', () {
    test('round-trips preset and custom image wallpapers via JSON', () {
      final preset = ChatWallpaper.preset('teal_mist', dimOpacity: 0.2);
      expect(ChatWallpaper.fromJson(preset.toJson()), preset);

      final custom = ChatWallpaper.customImage(
        '/tmp/sample.jpg',
        dimOpacity: 0.45,
      );
      expect(ChatWallpaper.fromJson(custom.toJson()), custom);
    });

    test('clamps dimOpacity between 0.0 and 0.75', () {
      expect(
        ChatWallpaper.preset('warm_sand', dimOpacity: 1.5).dimOpacity,
        0.75,
      );
      expect(
        ChatWallpaper.preset('warm_sand', dimOpacity: -0.3).dimOpacity,
        0.0,
      );
    });
  });

  group('LocalChatWallpaperRepository', () {
    late Directory tempDir;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tempDir = await Directory.systemTemp.createTemp('samvaad_wallpaper_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'persists wallpapers independently per conversation and resets cleanly',
      () async {
        final repo = LocalChatWallpaperRepository(
          documentsDirectoryProvider: () async => tempDir,
        );

        expect(
          await repo.getWallpaper('conv-1'),
          const ChatWallpaper.defaultWallpaper(),
        );

        await repo.saveWallpaper(
          conversationId: 'conv-1',
          wallpaper: ChatWallpaper.preset('sage_breeze', dimOpacity: 0.1),
        );
        await repo.saveWallpaper(
          conversationId: 'conv-2',
          wallpaper: ChatWallpaper.preset('deep_ocean', dimOpacity: 0.25),
        );

        expect((await repo.getWallpaper('conv-1')).presetId, 'sage_breeze');
        expect((await repo.getWallpaper('conv-2')).presetId, 'deep_ocean');

        await repo.resetWallpaper('conv-1');
        expect(
          await repo.getWallpaper('conv-1'),
          const ChatWallpaper.defaultWallpaper(),
        );
        expect((await repo.getWallpaper('conv-2')).presetId, 'deep_ocean');
      },
    );

    test(
      'copies gallery image into managed directory and cleans up on reset',
      () async {
        final repo = LocalChatWallpaperRepository(
          documentsDirectoryProvider: () async => tempDir,
        );
        final File externalImage = File(
          '${tempDir.path}${Platform.pathSeparator}picked_photo.jpg',
        );
        await externalImage.writeAsBytes(<int>[1, 2, 3, 4]);

        final ChatWallpaper saved = await repo.saveWallpaper(
          conversationId: 'conv-gallery',
          wallpaper: ChatWallpaper.customImage(
            externalImage.path,
            dimOpacity: 0.4,
          ),
        );

        expect(saved.imagePath, isNot(externalImage.path));
        expect(File(saved.imagePath!).existsSync(), isTrue);

        await repo.resetWallpaper('conv-gallery');
        expect(File(saved.imagePath!).existsSync(), isFalse);
      },
    );
  });

  group('ChatWallpaperPage widget', () {
    testWidgets(
      'renders live preview, presets, gallery option, and dim slider',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final repo = LocalChatWallpaperRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatWallpaperRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              home: ChatWallpaperPage(
                conversationId: 'conv-preview',
                conversationTitle: 'Wasim',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chat wallpaper'), findsOneWidget);
        expect(find.text('Previewing wallpaper for Wasim'), findsOneWidget);
        expect(find.text('Gallery'), findsOneWidget);
        expect(find.text('Teal Mist'), findsOneWidget);
        expect(find.text('Apply wallpaper'), findsOneWidget);

        await tester.ensureVisible(find.text('Teal Mist'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Teal Mist'));
        await tester.pumpAndSettle();

        expect(find.text('Reset'), findsOneWidget);
      },
    );
  });
}
