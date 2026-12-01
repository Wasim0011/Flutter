import '../../../auth/domain/entities/app_user.dart';

/// Maps a user's [CommunicationPreference] to concrete display
/// decisions for the conversation screen.
class ChatDisplayStyle {
  const ChatDisplayStyle({
    required this.fontScale,
    required this.announceIncomingMessages,
    required this.showTimestamps,
  });

  /// Multiplier applied to message text size. Larger for
  /// captionsFirst, since captions/live text are the primary channel
  /// for that preference, not a secondary aid.
  final double fontScale;

  /// Whether incoming messages are wrapped in a `Semantics(liveRegion:
  /// true)` so screen readers announce them as they arrive.
  final bool announceIncomingMessages;

  /// Whether per-message timestamps are shown inside message bubbles.
  /// Always enabled so every user sees WhatsApp-style message times
  /// regardless of communication preference.
  final bool showTimestamps;

  factory ChatDisplayStyle.forPreference(CommunicationPreference? preference) {
    switch (preference) {
      case CommunicationPreference.captionsFirst:
        return const ChatDisplayStyle(
          fontScale: 1.2,
          announceIncomingMessages: true,
          showTimestamps: true,
        );
      case CommunicationPreference.textFirst:
        return const ChatDisplayStyle(
          fontScale: 1.0,
          announceIncomingMessages: false,
          showTimestamps: true,
        );
      case CommunicationPreference.signLanguage:
        return const ChatDisplayStyle(
          fontScale: 1.0,
          announceIncomingMessages: false,
          showTimestamps: true,
        );
      case CommunicationPreference.noPreference:
      case null:
        return const ChatDisplayStyle(
          fontScale: 1.0,
          announceIncomingMessages: false,
          showTimestamps: true,
        );
    }
  }
}
