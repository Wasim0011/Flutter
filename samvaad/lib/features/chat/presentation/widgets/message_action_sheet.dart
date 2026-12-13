import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/message.dart';

/// Standard quick-reaction emojis shown when long-pressing a message bubble.
const List<String> kQuickReactionEmojis = <String>[
  '👍',
  '❤️',
  '😂',
  '😮',
  '😢',
  '🙏',
];

/// Opens the WhatsApp-style message actions sheet (emoji reactions, Reply,
/// Copy, and Delete for me / Delete for everyone).
Future<void> showMessageActionSheet({
  required BuildContext context,
  required Message message,
  required String currentUserId,
  required ValueChanged<String> onReact,
  required VoidCallback onReply,
  required VoidCallback onDeleteForMe,
  required VoidCallback onDeleteForEveryone,
}) async {
  final ThemeData theme = Theme.of(context);
  final bool isMine = message.senderId == currentUserId;
  final bool isDeleted = message.deletedForEveryone;
  final String? currentUserReaction = message.reactions[currentUserId];

  await showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              if (!isDeleted) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: kQuickReactionEmojis.map((emoji) {
                      final bool selected = currentUserReaction == emoji;
                      return InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          onReact(emoji);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: selected
                                ? theme.colorScheme.primaryContainer
                                : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('Reply'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onReply();
                  },
                ),
                if (message.text.trim().isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.copy_rounded),
                    title: const Text('Copy'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await Clipboard.setData(
                        ClipboardData(text: message.text),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Message copied')),
                        );
                      }
                    },
                  ),
              ],
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  'Delete',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showDeleteMessageDialog(
                    context: context,
                    canDeleteForEveryone: isMine && !isDeleted,
                    onDeleteForMe: onDeleteForMe,
                    onDeleteForEveryone: onDeleteForEveryone,
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _showDeleteMessageDialog({
  required BuildContext context,
  required bool canDeleteForEveryone,
  required VoidCallback onDeleteForMe,
  required VoidCallback onDeleteForEveryone,
}) async {
  final ThemeData theme = Theme.of(context);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Delete message?'),
        content: Text(
          canDeleteForEveryone
              ? 'You can delete this message for everyone or just for yourself.'
              : 'This message will be removed from your view.',
        ),
        actionsAlignment: MainAxisAlignment.end,
        actions: <Widget>[
          if (canDeleteForEveryone)
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                onDeleteForEveryone();
              },
              child: Text(
                'Delete for everyone',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onDeleteForMe();
            },
            child: Text(
              'Delete for me',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
}
