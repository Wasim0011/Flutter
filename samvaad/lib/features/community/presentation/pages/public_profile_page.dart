import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../chat/presentation/providers/chat_providers.dart';
import '../../../safety/data/safety_service.dart';
import '../../domain/entities/public_profile.dart';
import '../controllers/directory_controller.dart';

class PublicProfilePage extends ConsumerStatefulWidget {
  const PublicProfilePage({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends ConsumerState<PublicProfilePage> {
  bool _startingChat = false;

  Future<void> _message(String currentUserId) async {
    setState(() => _startingChat = true);
    final result = await ref
        .read(chatRepositoryProvider)
        .createOrGetDirectConversation(
          currentUserId: currentUserId,
          otherUserId: widget.userId,
        );

    if (!mounted) return;
    setState(() => _startingChat = false);

    result.fold(
      onSuccess: (conversation) {
        final String title =
            ref.read(publicProfileProvider(widget.userId)).value?.displayName ??
            'Chat';
        context.pushReplacement(
          AppRoutes.conversation,
          extra: {'conversationId': conversation.id, 'title': title},
        );
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t start chat: ${failure.message}')),
        );
      },
    );
  }

  Future<void> _toggleBlockUser({
    required String currentUserId,
    required String displayName,
    required bool currentlyBlocked,
  }) async {
    final SafetyService safety = ref.read(safetyServiceProvider);

    if (currentlyBlocked) {
      try {
        await safety.unblockUser(
          currentUserId: currentUserId,
          targetUserId: widget.userId,
        );
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$displayName unblocked')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Couldn\'t unblock user: $e')));
        }
      }
      return;
    }

    final ThemeData theme = Theme.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Block $displayName?'),
        content: const Text(
          'You won\'t be able to send messages or place calls to this user until you unblock them.',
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
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await safety.blockUser(
        currentUserId: currentUserId,
        targetUserId: widget.userId,
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$displayName blocked')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Couldn\'t block user: $e')));
      }
    }
  }

  Future<void> _showReportDialog(String currentUserId) async {
    String selected = SafetyService.reportReasons.first;
    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Report user'),
          content: RadioGroup<String>(
            groupValue: selected,
            onChanged: (val) {
              if (val != null) setDialogState(() => selected = val);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: SafetyService.reportReasons
                  .map(
                    (reason) => RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      title: Text(reason),
                      value: reason,
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    );

    if (submitted != true || !mounted) return;
    try {
      await ref
          .read(safetyServiceProvider)
          .reportUser(
            reporterId: currentUserId,
            targetUserId: widget.userId,
            reason: selected,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report submitted. Thank you.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Couldn\'t submit report: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<PublicProfile?> profileAsync = ref.watch(
      publicProfileProvider(widget.userId),
    );
    final String? currentUserId = ref.watch(authStateChangesProvider).value?.id;
    final bool isSelf = currentUserId == widget.userId;
    final Set<String> blockedIds = (!isSelf && currentUserId != null)
        ? (ref.watch(blockedUserIdsProvider(currentUserId)).value ??
              const <String>{})
        : const <String>{};
    final bool isBlocked = blockedIds.contains(widget.userId);
    final String displayName = profileAsync.value?.displayName ?? 'this user';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: (!isSelf && currentUserId != null)
            ? <Widget>[
                PopupMenuButton<String>(
                  tooltip: 'More options',
                  onSelected: (value) {
                    if (value == 'block_toggle') {
                      _toggleBlockUser(
                        currentUserId: currentUserId,
                        displayName: displayName,
                        currentlyBlocked: isBlocked,
                      );
                    } else if (value == 'report') {
                      _showReportDialog(currentUserId);
                    }
                  },
                  itemBuilder: (context) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'block_toggle',
                      child: Row(
                        children: <Widget>[
                          Icon(
                            isBlocked
                                ? Icons.lock_open_outlined
                                : Icons.block_outlined,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Text(isBlocked ? 'Unblock user' : 'Block user'),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'report',
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.flag_outlined,
                            size: 20,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Report user',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ]
            : null,
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Text(
            'Couldn\'t load this profile.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        data: (profile) {
          if (profile == null) {
            return Center(
              child: Text(
                'This person hasn\'t set up their profile yet.',
                style: theme.textTheme.bodyMedium,
              ),
            );
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  UserAvatar(
                    userId: profile.userId,
                    displayName: profile.displayName,
                    radius: 48,
                    showBorder: true,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    profile.displayName,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    profile.bio ?? 'No bio yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  if (!isSelf && currentUserId != null) ...[
                    Semantics(
                      button: true,
                      label: 'Message ${profile.displayName}',
                      child: ElevatedButton.icon(
                        onPressed: _startingChat
                            ? null
                            : () => _message(currentUserId),
                        icon: _startingChat
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.chat_bubble_outline),
                        label: const Text('Message'),
                      ),
                    ),
                    if (isBlocked) ...[
                      const SizedBox(height: 16),
                      Text(
                        'You blocked this user.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _toggleBlockUser(
                          currentUserId: currentUserId,
                          displayName: profile.displayName,
                          currentlyBlocked: true,
                        ),
                        icon: const Icon(Icons.lock_open_outlined),
                        label: const Text('Unblock'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
