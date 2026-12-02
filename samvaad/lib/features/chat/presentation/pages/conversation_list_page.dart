import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/controllers/onboarding_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/conversation.dart';
import '../controllers/conversation_list_controller.dart';

class ConversationListPage extends ConsumerWidget {
  const ConversationListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<AppUser?> authState = ref.watch(authStateChangesProvider);
    final String? userId = authState.value?.id;

    if (userId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final AsyncValue<List<Conversation>> conversations = ref.watch(
      conversationListProvider(userId),
    );
    final String? ownDisplayName =
        ref.watch(displayNameProvider(userId)).value ??
        authState.value?.displayName;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('Samvaad'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.people_outline),
            tooltip: 'Community',
            onPressed: () => context.push(AppRoutes.community),
          ),
          IconButton(
            icon: const Icon(Icons.group_add_outlined),
            tooltip: 'New group',
            onPressed: () => context.push(AppRoutes.createGroup),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Semantics(
              button: true,
              label: 'Profile & settings',
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => context.push(AppRoutes.editProfile),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: UserAvatar(
                    userId: userId,
                    displayName: ownDisplayName,
                    radius: 16,
                    showBorder: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push(AppRoutes.startChat),
        tooltip: 'New chat',
        child: const Icon(Icons.chat_bubble_outline),
      ),
      body: conversations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Text(
            'Couldn\'t load conversations.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No conversations yet. Tap the chat button to start one.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              return _ConversationTile(
                conversation: list[index],
                currentUserId: userId,
              );
            },
          );
        },
      ),
    );
  }
}

class _ConversationTile extends ConsumerWidget {
  const _ConversationTile({
    required this.conversation,
    required this.currentUserId,
  });

  final Conversation conversation;
  final String currentUserId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final bool use24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    final String? otherId = conversation.otherParticipantId(currentUserId);
    final String title = conversation.isGroup
        ? (conversation.title ?? 'Group')
        : _resolveDirectTitle(ref, otherId);
    final DateTime? lastActivity = conversation.lastMessageAt;

    return ListTile(
      leading: UserAvatar(
        userId: conversation.isGroup ? null : otherId,
        displayName: title,
        isGroup: conversation.isGroup,
        radius: 22,
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        conversation.lastMessagePreview ?? 'No messages yet',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: lastActivity == null
          ? null
          : Text(
              ChatDateFormatter.formatConversationListTime(
                lastActivity,
                use24HourFormat: use24HourFormat,
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      onTap: () {
        context.push(
          AppRoutes.conversation,
          extra: {'conversationId': conversation.id, 'title': title},
        );
      },
    );
  }

  String _resolveDirectTitle(WidgetRef ref, String? otherId) {
    if (otherId == null) return 'Unknown';
    final AsyncValue<String?> nameAsync = ref.watch(
      displayNameProvider(otherId),
    );
    return nameAsync.value ?? otherId;
  }
}
