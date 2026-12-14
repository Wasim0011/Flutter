import 'chat_date_formatter.dart';

/// Human-readable formatter for user "last seen" timestamps.
class PresenceFormatter {
  const PresenceFormatter._();

  static const List<String> _monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Formats [lastSeenAt] relative to [now] (e.g., `last seen today at 12:15 AM`,
  /// `last seen yesterday at 9:30 PM`, or `last seen 10 Dec`).
  static String formatLastSeen(
    DateTime lastSeenAt, {
    DateTime? now,
    bool use24HourFormat = false,
  }) {
    final DateTime reference = now ?? DateTime.now();
    final String time = ChatDateFormatter.formatMessageTime(
      lastSeenAt,
      use24HourFormat: use24HourFormat,
    );

    if (ChatDateFormatter.isSameCalendarDay(lastSeenAt, reference)) {
      return 'last seen today at $time';
    }

    final DateTime yesterday = reference.subtract(const Duration(days: 1));
    if (ChatDateFormatter.isSameCalendarDay(lastSeenAt, yesterday)) {
      return 'last seen yesterday at $time';
    }

    final String month = _monthNames[lastSeenAt.month - 1];
    return 'last seen ${lastSeenAt.day} $month';
  }
}
