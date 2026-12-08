import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../firebase_options.dart';

typedef _JsonMap = Map<String, dynamic>;

/// Top-level background handler required by `firebase_messaging` when the app
/// is in the background or terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

/// Manages Firebase Cloud Messaging tokens, local foreground notification
/// banners, and tap-to-open navigation into conversations.
class PushNotificationService {
  PushNotificationService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _firestore;
  final FlutterLocalNotificationsPlugin _localNotifications;

  static const String channelId = 'samvaad_messages';
  static const String channelName = 'Messages';
  static const String channelDescription =
      'Incoming direct and group message notifications';

  bool _initialized = false;
  String? _boundUserId;
  String? _currentToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  String? Function()? _activeConversationIdReader;
  void Function(String conversationId, String title)? _onOpenConversation;

  /// Binds push notifications to [userId], registers their FCM token, and
  /// wires foreground + tap callbacks.
  Future<void> bindUser({
    required String userId,
    required String? Function() activeConversationIdReader,
    required void Function(String conversationId, String title)
    onOpenConversation,
  }) async {
    _activeConversationIdReader = activeConversationIdReader;
    _onOpenConversation = onOpenConversation;

    if (!_initialized) {
      await _initializePlugin();
      _initialized = true;
    }

    if (_boundUserId == userId) return;
    _boundUserId = userId;

    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    final String? token = await _messaging.getToken();
    if (token != null && token.isNotEmpty) {
      await _saveToken(userId: userId, token: token);
    }

    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
      final String? activeUid = _boundUserId;
      if (activeUid != null && newToken.isNotEmpty) {
        unawaited(_saveToken(userId: activeUid, token: newToken));
      }
    });

    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleRemoteMessageTap(initialMessage);
    }
  }

  /// Removes this device's FCM token from the signed-out user's profile so
  /// another account signing in on the same device won't receive their alerts.
  Future<void> unbindUser(String userId) async {
    final String? token = _currentToken ?? await _messaging.getToken();
    _boundUserId = null;
    if (token == null || token.isEmpty) return;
    try {
      await _firestore.collection('users').doc(userId).set(<String, dynamic>{
        'fcmTokens': FieldValue.arrayRemove(<String>[token]),
      }, SetOptions(merge: true));
    } catch (_) {
      // Best-effort cleanup on sign-out.
    }
  }

  Future<void> _initializePlugin() async {
    const AndroidInitializationSettings androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings darwinInit =
        DarwinInitializationSettings();
    const InitializationSettings initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final String? payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final Object? decoded = jsonDecode(payload);
          if (decoded is _JsonMap) {
            final String? conversationId = decoded['conversationId'] as String?;
            final String title = (decoded['title'] as String?) ?? 'Chat';
            if (conversationId != null && conversationId.isNotEmpty) {
              _onOpenConversation?.call(conversationId, title);
            }
          }
        } catch (_) {
          // Ignore malformed payload.
        }
      },
    );

    if (!kIsWeb && Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
          _localNotifications
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.high,
        ),
      );
    }

    await _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen(_showForegroundBanner);

    await _openedAppSub?.cancel();
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleRemoteMessageTap,
    );
  }

  Future<void> _saveToken({
    required String userId,
    required String token,
  }) async {
    _currentToken = token;
    try {
      await _firestore.collection('users').doc(userId).set(<String, dynamic>{
        'fcmTokens': FieldValue.arrayUnion(<String>[token]),
      }, SetOptions(merge: true));
    } catch (_) {
      // Token sync will retry on next launch or refresh.
    }
  }

  Future<void> _showForegroundBanner(RemoteMessage message) async {
    final _JsonMap data = message.data;
    final String? conversationId = data['conversationId'] as String?;
    final String? activeConversationId = _activeConversationIdReader?.call();

    // Suppress notification if the user is already inside this conversation.
    if (conversationId != null && conversationId == activeConversationId) {
      return;
    }

    final RemoteNotification? notification = message.notification;
    final String title =
        notification?.title ?? (data['title'] as String?) ?? 'Samvaad';
    final String body = notification?.body ?? 'New message';

    await _localNotifications.show(
      id: (conversationId ?? title).hashCode,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: conversationId == null
          ? null
          : jsonEncode(<String, String>{
              'conversationId': conversationId,
              'title': (data['title'] as String?) ?? title,
            }),
    );
  }

  void _handleRemoteMessageTap(RemoteMessage message) {
    final String? conversationId = message.data['conversationId'] as String?;
    if (conversationId == null || conversationId.isEmpty) return;
    final String title =
        (message.data['title'] as String?) ??
        message.notification?.title ??
        'Chat';
    _onOpenConversation?.call(conversationId, title);
  }
}
