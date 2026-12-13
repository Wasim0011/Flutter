import 'package:material_ui/material_ui.dart';

import '../../domain/entities/message.dart';

/// Renders WhatsApp-style single/double checkmarks for outgoing messages:
/// - `sent`: single check
/// - `delivered`: double check
/// - `read`: high-contrast cyan/blue double check
class MessageStatusIcon extends StatelessWidget {
  const MessageStatusIcon({
    required this.status,
    required this.defaultColor,
    super.key,
  });

  final MessageDeliveryStatus status;
  final Color defaultColor;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isRead = status == MessageDeliveryStatus.read;
    final Color readColor = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0284C7);

    final IconData iconData = status == MessageDeliveryStatus.sent
        ? Icons.done_rounded
        : Icons.done_all_rounded;

    final String semanticLabel = switch (status) {
      MessageDeliveryStatus.sent => 'Sent',
      MessageDeliveryStatus.delivered => 'Delivered',
      MessageDeliveryStatus.read => 'Read',
    };

    return Semantics(
      container: true,
      label: semanticLabel,
      child: Icon(iconData, size: 15, color: isRead ? readColor : defaultColor),
    );
  }
}
