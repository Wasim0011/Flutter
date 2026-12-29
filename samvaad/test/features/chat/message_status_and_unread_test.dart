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
import 'package:samvaad/features/chat/presentation/widgets/message_status_icon.dart';
import 'dart:typed_data';
import 'package:samvaad/features/calling/domain/entities/call.dart';
import 'package:samvaad/features/safety/data/safety_service.dart';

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

class _FakeReceiptChatRepository implements ChatRepository {
  _FakeReceiptChatRepository({
    required this.conversation,
    required this.messages,
  });

  final Conversation conversation;
  final List<Message> messages;
  final List<String> markedReadCalls = <String>[];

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
      Stream<List<Message>>.value(messages);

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
  }) async {
    markedReadCalls.add('$conversationId:$userId');
    return const Result.success(null);
  }

  @override
  Future<Result<void>> deleteConversationForUser({
    required String conversationId,
    required String userId,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> clearConversationHistoryForUser({
    required String conversationId,
    required String userId,
  }) async => const Result.success(null);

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
  group('MessageDeliveryStatus & Conversation unreadCounts', () {
    test(
      'computes sent, delivered, and read statuses for direct and group chats',
      () {
        const participants = <String>['u1', 'u2'];
        final sent = Message(
          id: 'm1',
          conversationId: 'c1',
          senderId: 'u1',
          text: 'Hi',
          sentAt: DateTime(2026, 12, 2, 10, 0),
        );
        expect(
          sent.statusFor(participantIds: participants),
          MessageDeliveryStatus.sent,
        );

        final delivered = Message(
          id: 'm2',
          conversationId: 'c1',
          senderId: 'u1',
          text: 'Hi',
          sentAt: DateTime(2026, 12, 2, 10, 1),
          deliveredTo: const <String>['u2'],
        );
        expect(
          delivered.statusFor(participantIds: participants),
          MessageDeliveryStatus.delivered,
        );

        final read = Message(
          id: 'm3',
          conversationId: 'c1',
          senderId: 'u1',
          text: 'Hi',
          sentAt: DateTime(2026, 12, 2, 10, 2),
          deliveredTo: const <String>['u2'],
          readBy: const <String>['u2'],
        );
        expect(
          read.statusFor(participantIds: participants),
          MessageDeliveryStatus.read,
        );

        // Group requires all recipients to read before status becomes read.
        const groupParticipants = <String>['u1', 'u2', 'u3'];
        expect(
          read.statusFor(participantIds: groupParticipants),
          MessageDeliveryStatus.sent,
        );
      },
    );

    test('reads unreadCountFor safely with 0 fallback', () {
      final conv = Conversation(
        id: 'c1',
        type: ConversationType.direct,
        participantIds: const <String>['u1', 'u2'],
        createdAt: DateTime(2026, 12, 2),
        unreadCounts: const <String, int>{'u1': 4},
      );
      expect(conv.unreadCountFor('u1'), 4);
      expect(conv.unreadCountFor('u2'), 0);
    });
  });

  group('MessageStatusIcon & Conversation UI', () {
    testWidgets(
      'renders single check for sent and double check for delivered/read',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Row(
                children: <Widget>[
                  MessageStatusIcon(
                    status: MessageDeliveryStatus.sent,
                    defaultColor: Colors.grey,
                  ),
                  MessageStatusIcon(
                    status: MessageDeliveryStatus.delivered,
                    defaultColor: Colors.grey,
                  ),
                  MessageStatusIcon(
                    status: MessageDeliveryStatus.read,
                    defaultColor: Colors.grey,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.done_rounded), findsOneWidget);
        expect(find.byIcon(Icons.done_all_rounded), findsNWidgets(2));
        expect(find.bySemanticsLabel('Sent'), findsOneWidget);
        expect(find.bySemanticsLabel('Delivered'), findsOneWidget);
        expect(find.bySemanticsLabel('Read'), findsOneWidget);
      },
    );

    testWidgets('shows unread count badge pill on ConversationListPage', (
      tester,
    ) async {
      final conv = Conversation(
        id: 'c1',
        type: ConversationType.direct,
        participantIds: const <String>['u1', 'u2'],
        createdAt: DateTime(2026, 12, 2, 11, 0),
        lastMessagePreview: 'Are you free for a quick call?',
        lastMessageAt: DateTime(2026, 12, 2, 11, 15),
        unreadCounts: const <String, int>{'u1': 3, 'u2': 0},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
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
            displayNameProvider('u2').overrideWith((ref) async => 'Wasim'),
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

      expect(find.text('Wasim'), findsOneWidget);
      expect(find.text('Are you free for a quick call?'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets(
      'renders status ticks on outgoing messages and marks incoming messages read',
      (tester) async {
        final conv = Conversation(
          id: 'c1',
          type: ConversationType.direct,
          participantIds: const <String>['u1', 'u2'],
          createdAt: DateTime(2026, 12, 2, 11, 0),
        );
        final messages = <Message>[
          Message(
            id: 'm1',
            conversationId: 'c1',
            senderId: 'u2',
            text: 'Hey!',
            sentAt: DateTime(2026, 12, 2, 11, 10),
          ),
          Message(
            id: 'm2',
            conversationId: 'c1',
            senderId: 'u1',
            text: 'Hello there!',
            sentAt: DateTime(2026, 12, 2, 11, 11),
            deliveredTo: const <String>['u2'],
            readBy: const <String>['u2'],
          ),
        ];
        final fakeRepo = _FakeReceiptChatRepository(
          conversation: conv,
          messages: messages,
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
                'c1',
              ).overrideWith((ref) => Stream<List<Message>>.value(messages)),
              userPhotoUrlProvider(
                'u2',
              ).overrideWith((ref) => Stream<String?>.value(null)),
              userPrivacyProvider('u1').overrideWith(
                (ref) => Stream<UserPrivacySettings>.value(
                  const UserPrivacySettings(),
                ),
              ),
              blockedUserIdsProvider('u1').overrideWith(
                (ref) => Stream<Set<String>>.value(const <String>{}),
              ),
            ],
            child: const MaterialApp(
              home: ConversationPage(conversationId: 'c1', title: 'Wasim'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(MessageStatusIcon), findsOneWidget);
        expect(find.bySemanticsLabel('Read'), findsOneWidget);
        expect(fakeRepo.markedReadCalls, contains('c1:u1'));
      },
    );
  });
}
