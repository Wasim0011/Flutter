import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/push_notification_service.dart';

final Provider<PushNotificationService> pushNotificationServiceProvider =
    Provider<PushNotificationService>((ref) {
      return PushNotificationService();
    });

/// Tracks whichever conversation screen is currently visible so foreground
/// push banners are suppressed for the active chat.
class ActiveConversationNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setActive(String? conversationId) {
    state = conversationId;
  }
}

final activeConversationIdProvider =
    NotifierProvider<ActiveConversationNotifier, String?>(
      ActiveConversationNotifier.new,
    );
