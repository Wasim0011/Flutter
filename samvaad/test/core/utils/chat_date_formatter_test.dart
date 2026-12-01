import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/core/utils/chat_date_formatter.dart';

void main() {
  group('ChatDateFormatter.formatDateSeparator', () {
    final DateTime referenceNow = DateTime(2026, 12, 1, 18, 30); // Tuesday

    test('returns Today for messages on the current local calendar day', () {
      final DateTime morningToday = DateTime(2026, 12, 1, 0, 15);
      expect(
        ChatDateFormatter.formatDateSeparator(morningToday, now: referenceNow),
        'Today',
      );
    });

    test('returns Yesterday for messages on the previous calendar day', () {
      final DateTime lateYesterday = DateTime(2026, 11, 30, 23, 59);
      expect(
        ChatDateFormatter.formatDateSeparator(lateYesterday, now: referenceNow),
        'Yesterday',
      );
    });

    test('returns weekday names for messages within the past 7 days', () {
      final DateTime saturday = DateTime(2026, 11, 28, 14, 0);
      final DateTime friday = DateTime(2026, 11, 27, 9, 45);
      final DateTime wednesday = DateTime(2026, 11, 25, 11, 20);

      expect(
        ChatDateFormatter.formatDateSeparator(saturday, now: referenceNow),
        'Saturday',
      );
      expect(
        ChatDateFormatter.formatDateSeparator(friday, now: referenceNow),
        'Friday',
      );
      expect(
        ChatDateFormatter.formatDateSeparator(wednesday, now: referenceNow),
        'Wednesday',
      );
    });

    test('returns full day, month, and year for messages 7+ days old', () {
      final DateTime older = DateTime(2026, 11, 23, 16, 10);
      expect(
        ChatDateFormatter.formatDateSeparator(older, now: referenceNow),
        '23 November 2026',
      );
    });

    test('handles midnight rollover accurately', () {
      final DateTime messageAt1158Pm = DateTime(2026, 12, 1, 23, 58);
      final DateTime beforeMidnight = DateTime(2026, 12, 1, 23, 59);
      final DateTime afterMidnight = DateTime(2026, 12, 2, 0, 1);

      expect(
        ChatDateFormatter.formatDateSeparator(
          messageAt1158Pm,
          now: beforeMidnight,
        ),
        'Today',
      );
      expect(
        ChatDateFormatter.formatDateSeparator(
          messageAt1158Pm,
          now: afterMidnight,
        ),
        'Yesterday',
      );
    });
  });

  group('ChatDateFormatter.formatMessageTime', () {
    test('formats 24-hour timestamps with zero-padded hours and minutes', () {
      expect(
        ChatDateFormatter.formatMessageTime(
          DateTime(2026, 12, 1, 0, 5),
          use24HourFormat: true,
        ),
        '00:05',
      );
      expect(
        ChatDateFormatter.formatMessageTime(
          DateTime(2026, 12, 1, 21, 42),
          use24HourFormat: true,
        ),
        '21:42',
      );
    });

    test('formats 12-hour timestamps with AM/PM correctly', () {
      expect(
        ChatDateFormatter.formatMessageTime(
          DateTime(2026, 12, 1, 0, 5),
          use24HourFormat: false,
        ),
        '12:05 AM',
      );
      expect(
        ChatDateFormatter.formatMessageTime(
          DateTime(2026, 12, 1, 12, 30),
          use24HourFormat: false,
        ),
        '12:30 PM',
      );
      expect(
        ChatDateFormatter.formatMessageTime(
          DateTime(2026, 12, 1, 21, 42),
          use24HourFormat: false,
        ),
        '9:42 PM',
      );
    });
  });
}
