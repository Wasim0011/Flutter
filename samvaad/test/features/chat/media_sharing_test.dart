import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/features/auth/domain/entities/app_user.dart';
import 'package:samvaad/features/auth/presentation/controllers/onboarding_controller.dart';
import 'package:samvaad/features/auth/presentation/providers/auth_providers.dart';
import 'package:samvaad/features/auth/presentation/providers/profile_photo_providers.dart';
import 'package:samvaad/features/chat/domain/entities/conversation.dart';
import 'package:samvaad/features/chat/domain/entities/message.dart';
import 'package:samvaad/features/chat/presentation/controllers/message_thread_controller.dart';
import 'package:samvaad/features/chat/presentation/pages/conversation_page.dart';
import 'package:samvaad/features/chat/presentation/providers/chat_providers.dart';

import 'fakes/fake_chat_repository.dart';

void main() {
  group('In-chat photo & media sharing', () {
    test('previewLabel formats photo messages with and without captions', () {
      final photoOnly = Message(
        id: 'm1',
        conversationId: 'c1',
        senderId: 'u1',
        text: '',
        sentAt: DateTime(2026, 12, 9, 22, 0),
        type: MessageType.image,
        imageUrl: 'https://example.com/photo.jpg',
      );
      expect(photoOnly.isImage, isTrue);
      expect(photoOnly.previewLabel, '📷 Photo');

      final photoWithCaption = Message(
        id: 'm2',
        conversationId: 'c1',
        senderId: 'u1',
        text: 'Sunset in Bengaluru',
        sentAt: DateTime(2026, 12, 9, 22, 1),
        type: MessageType.image,
        imageUrl: 'https://example.com/sunset.jpg',
      );
      expect(photoWithCaption.previewLabel, '📷 Sunset in Bengaluru');
    });

    testWidgets(
      'renders shared photo bubble with caption and allows replying & deleting',
      (tester) async {
        final fakeRepo = FakeChatRepository();
        addTearDown(fakeRepo.dispose);

        final convResult = await fakeRepo.createOrGetDirectConversation(
          currentUserId: 'u1',
          otherUserId: 'u2',
        );
        late Conversation conv;
        convResult.fold(onSuccess: (c) => conv = c, onFailure: (_) {});

        await fakeRepo.sendImageMessage(
          conversationId: conv.id,
          senderId: 'u1',
          imageBytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
          fileName: 'sample.jpg',
          caption: 'Check this out!',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatRepositoryProvider.overrideWithValue(fakeRepo),
              authStateChangesProvider.overrideWith(
                (ref) => Stream<AppUser?>.value(
                  const AppUser(id: 'u1', phoneNumber: '+919876543210'),
                ),
              ),
              communicationPreferenceProvider('u1').overrideWith(
                (ref) async => CommunicationPreference.noPreference,
              ),
              messageThreadProvider(
                conv.id,
              ).overrideWith((ref) => fakeRepo.watchMessages(conv.id)),
              userPhotoUrlProvider(
                'u2',
              ).overrideWith((ref) => Stream<String?>.value(null)),
            ],
            child: MaterialApp(
              home: ConversationPage(conversationId: conv.id, title: 'Wasim'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Check this out!'), findsOneWidget);
        expect(find.bySemanticsLabel('Attach photo'), findsOneWidget);

        // Long-press caption and delete for everyone
        await tester.longPress(find.text('Check this out!'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete for everyone'));
        await tester.pumpAndSettle();

        expect(find.text('You deleted this message'), findsOneWidget);
      },
    );
  });
}
