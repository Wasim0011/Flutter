import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/providers/notification_providers.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/controllers/onboarding_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../calling/presentation/widgets/incoming_call_gate.dart';
import '../../domain/entities/conversation.dart';
import '../controllers/conversation_list_controller.dart';
import '../providers/chat_providers.dart';

class ConversationListPage extends ConsumerStatefulWidget {
  const ConversationListPage({super.key});

  @override
  ConsumerState<ConversationListPage> createState() =>
      _ConversationListPageState();
}

class _ConversationListPageState extends ConsumerState<ConversationListPage> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';
  String? _boundNotificationUserId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  void _ensurePushBound(String userId) {
    if (_boundNotificationUserId == userId) return;
    _boundNotificationUserId = userId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final GoRouter? router = GoRouter.maybeOf(context);
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .bindUser(
              userId: userId,
              activeConversationIdReader: () =>
                  ref.read(activeConversationIdProvider),
              onOpenConversation: (conversationId, title) {
                if (!mounted) return;
                context.push(
                  AppRoutes.conversation,
                  extra: <String, String>{
                    'conversationId': conversationId,
                    'title': title,
                  },
                );
              },
              onOpenIncomingCall: (call) {
                IncomingCallGate.markHandled(call.id);
                if (router == null) return;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  router.push(AppRoutes.incomingCall, extra: call);
                });
              },
              onAcceptCall: (call) {
                IncomingCallGate.markHandled(call.id);
                if (router == null) return;
                WidgetsBinding.instance.addPostFrameCallback((_) async {
                  final List<Permission> needed = call.isVideo
                      ? <Permission>[Permission.camera, Permission.microphone]
                      : <Permission>[Permission.microphone];
                  final statuses = await needed.request();
                  if (statuses.values.every((s) => s.isGranted)) {
                    await router.push(AppRoutes.call, extra: call);
                  } else {
                    await router.push(AppRoutes.incomingCall, extra: call);
                  }
                });
              },
            ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<AppUser?> authState = ref.watch(authStateChangesProvider);
    final String? userId = authState.value?.id;

    if (userId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    _ensurePushBound(userId);

    final AsyncValue<List<Conversation>> conversations = ref.watch(
      conversationListProvider(userId),
    );
    final String? ownDisplayName =
        ref.watch(displayNameProvider(userId)).value ??
        authState.value?.displayName;

    return PopScope(
      canPop: !_isSearching,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isSearching) {
          _toggleSearch();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          title: _isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Search chats…',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                  onChanged: (val) =>
                      setState(() => _searchQuery = val.trim().toLowerCase()),
                )
              : const Text(
                  'Samvaad',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          actions: _isSearching
              ? <Widget>[
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close search',
                    onPressed: _toggleSearch,
                  ),
                ]
              : <Widget>[
                  IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: 'Search chats',
                    onPressed: _toggleSearch,
                  ),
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
                  IconButton(
                    icon: const Icon(Icons.call_outlined),
                    tooltip: 'Calls',
                    onPressed: () => context.push(AppRoutes.calls),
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

            final List<Conversation> filtered = _searchQuery.isEmpty
                ? list
                : list.where((conv) {
                    final String preview = (conv.lastMessagePreview ?? '')
                        .toLowerCase();
                    String title;
                    if (conv.isGroup) {
                      title = (conv.title ?? 'Group').toLowerCase();
                    } else {
                      final String? otherId = conv.otherParticipantId(userId);
                      title = otherId == null
                          ? ''
                          : (ref.watch(displayNameProvider(otherId)).value ??
                                    otherId)
                                .toLowerCase();
                    }
                    return title.contains(_searchQuery) ||
                        preview.contains(_searchQuery);
                  }).toList();

            if (filtered.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No chats match "${_searchController.text.trim()}".',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            return ListView.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                return _ConversationTile(
                  conversation: filtered[index],
                  currentUserId: userId,
                );
              },
            );
          },
        ),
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

  Future<void> _confirmDeleteChat(
    BuildContext context,
    WidgetRef ref,
    String title,
  ) async {
    final ThemeData theme = Theme.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('Delete chat with $title?'),
          content: const Text(
            'Messages in this chat will be cleared from your device and removed from your chat list.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    final result = await ref
        .read(chatRepositoryProvider)
        .deleteConversationForUser(
          conversationId: conversation.id,
          userId: currentUserId,
        );

    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted chat with $title')));
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t delete chat: ${failure.message}')),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final bool use24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    final String? otherId = conversation.otherParticipantId(currentUserId);
    final String title = conversation.isGroup
        ? (conversation.title ?? 'Group')
        : _resolveDirectTitle(ref, otherId);
    final DateTime? lastActivity = conversation.lastMessageAt;
    final int unreadCount = conversation.unreadCountFor(currentUserId);
    final bool hasUnread = unreadCount > 0;
    final bool isTyping = conversation
        .activeTypingUserIds(excludeUserId: currentUserId)
        .isNotEmpty;
    final Color badgeColor = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;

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
          fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      subtitle: Text(
        isTyping
            ? 'typing...'
            : (conversation.lastMessagePreview ?? 'No messages yet'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: isTyping
            ? theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              )
            : hasUnread
            ? theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              )
            : null,
      ),
      trailing: lastActivity == null && !hasUnread
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (lastActivity != null)
                  Text(
                    ChatDateFormatter.formatConversationListTime(
                      lastActivity,
                      use24HourFormat: use24HourFormat,
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: hasUnread
                          ? badgeColor
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                if (hasUnread) ...<Widget>[
                  const SizedBox(height: 5),
                  Semantics(
                    container: true,
                    label: '$unreadCount unread messages',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      constraints: const BoxConstraints(minWidth: 22),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        unreadCount > 99 ? '99+' : '$unreadCount',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDark
                              ? const Color(0xFF10151A)
                              : Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
      onLongPress: () => _confirmDeleteChat(context, ref, title),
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
