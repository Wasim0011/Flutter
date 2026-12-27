import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/core/error/result.dart';
import 'package:samvaad/core/providers/notification_providers.dart';
import 'package:samvaad/core/services/push_notification_service.dart';
import 'package:samvaad/features/auth/domain/entities/app_user.dart';
import 'package:samvaad/features/auth/presentation/controllers/onboarding_controller.dart';
import 'package:samvaad/features/auth/presentation/providers/auth_providers.dart';
import 'package:samvaad/features/auth/presentation/providers/profile_photo_providers.dart';
import 'package:samvaad/features/chat/domain/entities/conversation.dart';
import 'package:samvaad/features/chat/domain/entities/message.dart';
import 'package:samvaad/features/chat/domain/repositories/chat_repository.dart';
import 'package:samvaad/features/chat/presentation/controllers/conversation_list_controller.dart';
import 'package:samvaad/features/chat/presentation/controllers/message_thread_controller.dart';
import 'package:samvaad/features/chat/presentation/pages/conversation_list_page.dart';
import 'package:samvaad/features/chat/presentation/pages/conversation_page.dart';
import 'package:samvaad/features/chat/presentation/providers/chat_providers.dart';
import 'dart:typed_data';
import 'package:samvaad/features/calling/domain/entities/call.dart';

class _NoopPushNotificationService implements PushNotificationService {
  @override
  Future<void> bindUser({
    required String userId,
    required String? Function() activeConversationIdReader,
    required void Function(String conversationId, String title)
    onOpenConversation,
    void Function(Call call)? onOpenIncomingCall,
    void Function(Call call)? onAcceptCall,
  }) async {}

  @override
  Future<void> unbindUser(String userId) async {}
}

class _FakeDeleteChatRepository implements ChatRepository {
  _FakeDeleteChatRepository(this.conversation);

  final Conversation conversation;
  final List<String> deletedForCalls = <String>[];
  final List<String> clearedForCalls = <String>[];

  @override
  Future<Result<void>> sendAudioMessage({
    required String conversationId,
    required String senderId,
    required Uint8List audioBytes,
    required String fileName,
    required int durationMs,
    String transcript = '',
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  }) async => const Result.success(null);

  @override
  Stream<Conversation?> watchConversation(String conversationId) =>
      Stream<Conversation?>.value(conversation);

  @override
  Future<Result<void>> setTypingStatus({
    required String conversationId,
    required String userId,
    required bool isTyping,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> sendImageMessage({
    required String conversationId,
    required String senderId,
    required Uint8List imageBytes,
    required String fileName,
    String caption = '',
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  }) async => const Result.success(null);

  @override
  Stream<List<Conversation>> watchConversations(String userId) =>
      Stream<List<Conversation>>.value(<Conversation>[conversation]);

  @override
  Stream<List<Message>> watchMessages(String conversationId) =>
      Stream<List<Message>>.value(const <Message>[]);

  @override
  Future<Result<Conversation>> createOrGetDirectConversation({
    required String currentUserId,
    required String otherUserId,
  }) async => Result.success(conversation);

  @override
  Future<Result<Conversation>> createGroupConversation({
    required String currentUserId,
    required List<String> participantIds,
    required String title,
  }) async => Result.success(conversation);

  @override
  Future<Result<Conversation>> getConversationById(
    String conversationId,
  ) async => Result.success(conversation);

  @override
  Future<Result<void>> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToMessageId,
    String? replyToSenderId,
    String? replyToText,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> markConversationAsRead({
    required String conversationId,
    required String userId,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> deleteConversationForUser({
    required String conversationId,
    required String userId,
  }) async {
    deletedForCalls.add('$conversationId:$userId');
    return const Result.success(null);
  }

  @override
  Future<Result<void>> clearConversationHistoryForUser({
    required String conversationId,
    required String userId,
  }) async {
    clearedForCalls.add('$conversationId:$userId');
    return const Result.success(null);
  }

  @override
  Future<Result<void>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> deleteMessageForUser({
    required String conversationId,
    required String messageId,
    required String userId,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> deleteMessageForEveryone({
    required String conversationId,
    required String messageId,
    required String senderId,
  }) async => const Result.success(null);
}

void main() {
  group('Conversation per-user deletion and history cutoff', () {
    test('tracks hiddenFor and clearedAtFor per user independently', () {
      final cutoff = DateTime(2026, 12, 9, 1, 0);
      final conv = Conversation(
        id: 'c1',
        type: ConversationType.direct,
        participantIds: const <String>['u1', 'u2'],
        createdAt: DateTime(2026, 12, 1),
        hiddenFor: const <String>['u1'],
        clearedAtByUser: <String, DateTime>{'u1': cutoff},
      );

      expect(conv.isHiddenFor('u1'), isTrue);
      expect(conv.isHiddenFor('u2'), isFalse);
      expect(conv.clearedAtFor('u1'), cutoff);
      expect(conv.clearedAtFor('u2'), isNull);
    });
  });

  group('Delete & Clear chat UI', () {
    testWidgets(
      'long-pressing a conversation tile opens Delete chat dialog and deletes on confirm',
      (tester) async {
        final conv = Conversation(
          id: 'c1',
          type: ConversationType.direct,
          participantIds: const <String>['u1', 'u2'],
          createdAt: DateTime(2026, 12, 9, 0, 30),
          lastMessagePreview: 'Old test chat',
          lastMessageAt: DateTime(2026, 12, 9, 0, 45),
        );
        final fakeRepo = _FakeDeleteChatRepository(conv);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatRepositoryProvider.overrideWithValue(fakeRepo),
              pushNotificationServiceProvider.overrideWithValue(
                _NoopPushNotificationService(),
              ),
              authStateChangesProvider.overrideWith(
                (ref) => Stream<AppUser?>.value(
                  const AppUser(id: 'u1', phoneNumber: '+919876543210'),
                ),
              ),
              conversationListProvider(
                'u1',
              ).overrideWith((ref) => Stream<List<Conversation>>.value([conv])),
              displayNameProvider('u1').overrideWith((ref) async => 'Me'),
              displayNameProvider('u2').overrideWith((ref) async => 'Test'),
              userPhotoUrlProvider(
                'u1',
              ).overrideWith((ref) => Stream<String?>.value(null)),
              userPhotoUrlProvider(
                'u2',
              ).overrideWith((ref) => Stream<String?>.value(null)),
            ],
            child: const MaterialApp(home: ConversationListPage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.longPress(find.text('Test'));
        await tester.pumpAndSettle();

        expect(find.text('Delete chat with Test?'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(fakeRepo.deletedForCalls, contains('c1:u1'));
      },
    );

    testWidgets(
      'hides messages sent before clearedAtFor cutoff in ConversationPage',
      (tester) async {
        final cutoff = DateTime(2026, 12, 9, 1, 0);
        final conv = Conversation(
          id: 'c1',
          type: ConversationType.direct,
          participantIds: const <String>['u1', 'u2'],
          createdAt: DateTime(2026, 12, 9, 0, 30),
          clearedAtByUser: <String, DateTime>{'u1': cutoff},
        );
        final messages = <Message>[
          Message(
            id: 'm1',
            conversationId: 'c1',
            senderId: 'u2',
            text: 'Before clear',
            sentAt: DateTime(2026, 12, 9, 0, 55),
          ),
          Message(
            id: 'm2',
            conversationId: 'c1',
            senderId: 'u2',
            text: 'After clear',
            sentAt: DateTime(2026, 12, 9, 1, 5),
          ),
        ];
        final fakeRepo = _FakeDeleteChatRepository(conv);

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
                'c1',
              ).overrideWith((ref) => Stream<List<Message>>.value(messages)),
              userPhotoUrlProvider(
                'u2',
              ).overrideWith((ref) => Stream<String?>.value(null)),
            ],
            child: const MaterialApp(
              home: ConversationPage(conversationId: 'c1', title: 'Test'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Before clear'), findsNothing);
        expect(find.text('After clear'), findsOneWidget);
      },
    );
  });
}
