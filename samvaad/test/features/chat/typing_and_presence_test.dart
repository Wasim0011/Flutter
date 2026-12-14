import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvaad/core/presence/presence_providers.dart';
import 'package:samvaad/core/presence/user_presence.dart';
import 'package:samvaad/core/utils/presence_formatter.dart';
import 'package:samvaad/features/auth/domain/entities/app_user.dart';
import 'package:samvaad/features/auth/presentation/controllers/onboarding_controller.dart';
import 'package:samvaad/features/auth/presentation/providers/auth_providers.dart';
import 'package:samvaad/features/auth/presentation/providers/profile_photo_providers.dart';
import 'package:samvaad/features/chat/domain/entities/conversation.dart';
import 'package:samvaad/features/chat/presentation/controllers/message_thread_controller.dart';
import 'package:samvaad/features/chat/presentation/pages/conversation_page.dart';
import 'package:samvaad/features/chat/presentation/providers/chat_providers.dart';
import 'package:samvaad/features/chat/presentation/widgets/typing_indicator_bubble.dart';

import 'fakes/fake_chat_repository.dart';

void main() {
  group('Typing indicators & user presence domain logic', () {
    test('ignores stale typing entries older than maxAge', () {
      final now = DateTime(2026, 12, 14, 0, 20, 0);
      final conv = Conversation(
        id: 'c1',
        type: ConversationType.direct,
        participantIds: const <String>['u1', 'u2'],
        createdAt: DateTime(2026, 12, 1),
        typingBy: <String, DateTime>{
          'u1': now.subtract(const Duration(seconds: 1)),
          'u2': now.subtract(const Duration(seconds: 2)),
          'u3': now.subtract(const Duration(seconds: 15)),
        },
      );

      expect(conv.activeTypingUserIds(excludeUserId: 'u1', now: now), <String>[
        'u2',
      ]);
    });

    test(
      'evaluates UserPresence heartbeat freshness and formats last seen',
      () {
        final now = DateTime(2026, 12, 14, 14, 30);
        final active = UserPresence(
          userId: 'u2',
          isOnline: true,
          lastSeenAt: now.subtract(const Duration(seconds: 25)),
        );
        expect(active.isEffectivelyOnline(now: now), isTrue);

        final stale = UserPresence(
          userId: 'u2',
          isOnline: true,
          lastSeenAt: now.subtract(const Duration(minutes: 3)),
        );
        expect(stale.isEffectivelyOnline(now: now), isFalse);

        expect(
          PresenceFormatter.formatLastSeen(
            DateTime(2026, 12, 14, 10, 5),
            now: now,
          ),
          'last seen today at 10:05 AM',
        );
        expect(
          PresenceFormatter.formatLastSeen(
            DateTime(2026, 12, 13, 21, 15),
            now: now,
          ),
          'last seen yesterday at 9:15 PM',
        );
      },
    );
  });

  group('ConversationPage live typing & Online header', () {
    testWidgets(
      'displays Online status, updates to typing... when peer types, and publishes local typing',
      (tester) async {
        final fakeRepo = FakeChatRepository();
        addTearDown(fakeRepo.dispose);

        final convResult = await fakeRepo.createOrGetDirectConversation(
          currentUserId: 'u1',
          otherUserId: 'u2',
        );
        late Conversation conv;
        convResult.fold(onSuccess: (c) => conv = c, onFailure: (_) {});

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
              userPresenceProvider('u2').overrideWith(
                (ref) => Stream<UserPresence?>.value(
                  UserPresence(
                    userId: 'u2',
                    isOnline: true,
                    lastSeenAt: DateTime.now(),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: ConversationPage(conversationId: conv.id, title: 'Wasim'),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Online'), findsOneWidget);

        // Simulate peer u2 starting to type
        await fakeRepo.setTypingStatus(
          conversationId: conv.id,
          userId: 'u2',
          isTyping: true,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('typing...'), findsOneWidget);
        expect(find.byType(TypingIndicatorBubble), findsOneWidget);

        // Type into local composer and verify typing status is published for u1
        await tester.enterText(find.byType(TextField), 'Hey Wasim!');
        await tester.pump();

        final updatedRes = await fakeRepo.getConversationById(conv.id);
        late Conversation updatedConv;
        updatedRes.fold(onSuccess: (c) => updatedConv = c, onFailure: (_) {});
        expect(updatedConv.typingBy.containsKey('u1'), isTrue);

        // Advance past the 3-second idle timeout to clear typing automatically
        await tester.pump(const Duration(seconds: 4));
        final idleRes = await fakeRepo.getConversationById(conv.id);
        late Conversation idleConv;
        idleRes.fold(onSuccess: (c) => idleConv = c, onFailure: (_) {});
        expect(idleConv.typingBy.containsKey('u1'), isFalse);
      },
    );
  });
}
