import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/features/auth/domain/entities/app_user.dart';
import 'package:samvaad/features/auth/presentation/controllers/onboarding_controller.dart';
import 'package:samvaad/features/auth/presentation/providers/auth_providers.dart';
import 'package:samvaad/features/auth/presentation/providers/profile_photo_providers.dart';
import 'package:samvaad/features/chat/domain/entities/conversation.dart';
import 'package:samvaad/features/chat/presentation/controllers/message_thread_controller.dart';
import 'package:samvaad/features/chat/presentation/pages/conversation_page.dart';
import 'package:samvaad/features/chat/presentation/providers/chat_providers.dart';

import 'fakes/fake_chat_repository.dart';

void main() {
  group('Message reactions, replies, and individual deletion', () {
    testWidgets(
      'long-pressing a message lets user react, reply, and delete for me or everyone',
      (tester) async {
        final fakeRepo = FakeChatRepository();
        addTearDown(fakeRepo.dispose);

        final convResult = await fakeRepo.createOrGetDirectConversation(
          currentUserId: 'u1',
          otherUserId: 'u2',
        );
        late Conversation conv;
        convResult.fold(onSuccess: (c) => conv = c, onFailure: (_) {});

        await fakeRepo.sendMessage(
          conversationId: conv.id,
          senderId: 'u1',
          text: 'Hello from u1',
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

        expect(find.text('Hello from u1'), findsOneWidget);

        // 1. Long-press to add heart reaction
        await tester.longPress(find.text('Hello from u1'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('❤️'));
        await tester.pumpAndSettle();

        expect(find.text('❤️'), findsOneWidget);

        // 2. Long-press to reply
        await tester.longPress(find.text('Hello from u1'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();

        expect(find.text('You'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Replying to myself');
        await tester.tap(find.byIcon(Icons.send));
        await tester.pumpAndSettle();

        expect(find.text('Replying to myself'), findsOneWidget);

        // 3. Long-press and Delete for everyone
        await tester.longPress(find.text('Replying to myself'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete for everyone'));
        await tester.pumpAndSettle();

        expect(find.text('You deleted this message'), findsOneWidget);

        // 4. Long-press deleted placeholder and Delete for me
        await tester.longPress(find.text('You deleted this message'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete for me'));
        await tester.pumpAndSettle();

        expect(find.text('You deleted this message'), findsNothing);
      },
    );
  });
}
