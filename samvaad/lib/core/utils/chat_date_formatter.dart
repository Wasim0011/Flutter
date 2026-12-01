/// Timezone-safe WhatsApp-style date and time formatting utilities for
/// Samvaad chat threads and conversation lists.
abstract final class ChatDateFormatter {
  static const List<String> _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// Converts [dateTime] to local time and projects its year/month/day onto
  /// an exact 24-hour UTC midnight timestamp to avoid DST drift when computing
  /// whole-day differences.
  static DateTime _localCalendarDay(DateTime dateTime) {
    final DateTime local = dateTime.toLocal();
    return DateTime.utc(local.year, local.month, local.day);
  }

  /// Returns `true` when [a] and [b] fall on the same local calendar date.
  static bool isSameCalendarDay(DateTime a, DateTime b) {
    return _localCalendarDay(a) == _localCalendarDay(b);
  }

  /// Formats a chat day separator pill:
  /// - Today -> `Today`
  /// - Yesterday -> `Yesterday`
  /// - Within the past 7 days -> Weekday name (e.g. `Saturday`, `Friday`)
  /// - Older -> `23 November 2026`
  static String formatDateSeparator(DateTime sentAt, {DateTime? now}) {
    final DateTime localSent = sentAt.toLocal();
    final DateTime localNow = (now ?? DateTime.now()).toLocal();

    final DateTime sentDay = _localCalendarDay(localSent);
    final DateTime today = _localCalendarDay(localNow);
    final int dayDifference = today.difference(sentDay).inDays;

    if (dayDifference <= 0) {
      return 'Today';
    }
    if (dayDifference == 1) {
      return 'Yesterday';
    }
    if (dayDifference < 7) {
      return _weekdays[localSent.weekday - 1];
    }
    return '${localSent.day} ${_months[localSent.month - 1]} ${localSent.year}';
  }

  /// Formats an individual message timestamp using either 24-hour (`14:05`)
  /// or 12-hour (`2:05 PM`) notation in the user's local timezone.
  static String formatMessageTime(
    DateTime sentAt, {
    required bool use24HourFormat,
  }) {
    final DateTime local = sentAt.toLocal();
    final String minute = local.minute.toString().padLeft(2, '0');

    if (use24HourFormat) {
      final String hour = local.hour.toString().padLeft(2, '0');
      return '$hour:$minute';
    }

    final int rawHour = local.hour % 12;
    final int hour12 = rawHour == 0 ? 12 : rawHour;
    final String period = local.hour < 12 ? 'AM' : 'PM';
    return '$hour12:$minute $period';
  }

  /// Formats a compact timestamp for conversation list tiles:
  /// - Today -> time (`2:05 PM` or `14:05`)
  /// - Yesterday -> `Yesterday`
  /// - Within the past 7 days -> weekday name (`Friday`)
  /// - Older -> `dd/MM/yyyy`
  static String formatConversationListTime(
    DateTime sentAt, {
    DateTime? now,
    required bool use24HourFormat,
  }) {
    final DateTime localSent = sentAt.toLocal();
    final DateTime localNow = (now ?? DateTime.now()).toLocal();

    final DateTime sentDay = _localCalendarDay(localSent);
    final DateTime today = _localCalendarDay(localNow);
    final int dayDifference = today.difference(sentDay).inDays;

    if (dayDifference <= 0) {
      return formatMessageTime(localSent, use24HourFormat: use24HourFormat);
    }
    if (dayDifference == 1) {
      return 'Yesterday';
    }
    if (dayDifference < 7) {
      return _weekdays[localSent.weekday - 1];
    }
    final String day = localSent.day.toString().padLeft(2, '0');
    final String month = localSent.month.toString().padLeft(2, '0');
    return '$day/$month/${localSent.year}';
  }

  /// Duration from [now] until 1 second past the next local midnight, used to
  /// refresh open chat screens when a new day begins.
  static Duration durationUntilNextMidnight({DateTime? now}) {
    final DateTime localNow = (now ?? DateTime.now()).toLocal();
    final DateTime nextMidnight = DateTime(
      localNow.year,
      localNow.month,
      localNow.day + 1,
      0,
      0,
      1,
    );
    return nextMidnight.difference(localNow);
  }
}
