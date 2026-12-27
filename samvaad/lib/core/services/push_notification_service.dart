import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../features/calling/domain/entities/call.dart';
import '../../firebase_options.dart';

typedef _JsonMap = Map<String, dynamic>;

const String _callsChannelId = 'samvaad_incoming_calls_v2';
final Int64List _callVibrationPattern = Int64List.fromList(<int>[
  0,
  700,
  300,
  700,
  300,
  700,
]);
const String _callsChannelName = 'Incoming calls';
const String _callsChannelDescription = 'Incoming voice and video call alerts';
const String _acceptActionId = 'accept_call';
const String _declineActionId = 'decline_call';

// Android Notification.FLAG_INSISTENT loops notification sound until acted on.
const int _androidFlagInsistent = 4;

Call? _callFromData(_JsonMap data) {
  final String? callId = data['callId'] as String?;
  final String? callerId = data['callerId'] as String?;
  if (callId == null ||
      callId.isEmpty ||
      callerId == null ||
      callerId.isEmpty) {
    return null;
  }

  List<String> participantIds = <String>[callerId];
  final Object? rawParticipants = data['participantIds'];
  if (rawParticipants is String && rawParticipants.isNotEmpty) {
    try {
      final Object? decoded = jsonDecode(rawParticipants);
      if (decoded is List) {
        participantIds = decoded.whereType<String>().toList();
      }
    } catch (_) {}
  } else if (rawParticipants is List) {
    participantIds = rawParticipants.whereType<String>().toList();
  }

  final String callTypeRaw = (data['callType'] as String?) ?? 'video';
  final String convId = (data['conversationId'] as String?) ?? '';

  return Call(
    id: callId,
    roomName: (data['roomName'] as String?) ?? callId,
    callerId: callerId,
    participantIds: participantIds,
    status: CallStatus.ringing,
    callType: callTypeRaw == 'voice' ? CallType.voice : CallType.video,
    createdAt: DateTime.now(),
    conversationId: convId.isEmpty ? null : convId,
  );
}

Future<void> _ensureCallChannel(FlutterLocalNotificationsPlugin plugin) async {
  if (kIsWeb || !Platform.isAndroid) return;
  final AndroidFlutterLocalNotificationsPlugin? androidPlugin = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await androidPlugin?.createNotificationChannel(
    AndroidNotificationChannel(
      vibrationPattern: _callVibrationPattern,
      enableLights: true,
      ledColor: const Color(0xFF00E5FF),
      _callsChannelId,
      _callsChannelName,
      description: _callsChannelDescription,
      importance: Importance.max,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('ringtone'),
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      enableVibration: true,
    ),
  );
}

Future<void> _showIncomingCallNotification(
  FlutterLocalNotificationsPlugin plugin,
  _JsonMap data,
) async {
  final String? callId = data['callId'] as String?;
  if (callId == null || callId.isEmpty) return;

  await _ensureCallChannel(plugin);

  final String callerName = ((data['callerName'] as String?) ?? '').trim();
  final String title = callerName.isEmpty ? 'Samvaad user' : callerName;
  final bool isVoice = data['callType'] == 'voice';
  final String body = isVoice ? 'Incoming voice call' : 'Incoming video call';

  await plugin.show(
    id: callId.hashCode,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        enableVibration: true,
        vibrationPattern: _callVibrationPattern,
        enableLights: true,
        ledColor: const Color(0xFF00E5FF),
        ledOnMs: 500,
        ledOffMs: 500,
        _callsChannelId,
        _callsChannelName,
        channelDescription: _callsChannelDescription,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        fullScreenIntent: true,
        ongoing: true,
        autoCancel: false,
        timeoutAfter: 35000,
        sound: const RawResourceAndroidNotificationSound('ringtone'),
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        additionalFlags: Int32List.fromList(<int>[_androidFlagInsistent]),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            _declineActionId,
            'Decline',
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            _acceptActionId,
            'Accept',
            showsUserInterface: true,
            cancelNotification: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(presentSound: true),
    ),
    payload: jsonEncode(<String, dynamic>{'type': 'incoming_call', ...data}),
  );
}

Future<void> _showMissedCallNotification(
  FlutterLocalNotificationsPlugin plugin,
  _JsonMap data,
) async {
  final String callId = (data['callId'] as String?) ?? '';
  final String callerName = ((data['callerName'] as String?) ?? '').trim();
  final String title = callerName.isEmpty ? 'Samvaad user' : callerName;
  final bool isVoice = data['callType'] == 'voice';
  final String convId = (data['conversationId'] as String?) ?? '';

  await plugin.show(
    id: 'missed_$callId'.hashCode,
    title: title,
    body: isVoice ? 'Missed voice call' : 'Missed video call',
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        PushNotificationService.channelId,
        PushNotificationService.channelName,
        channelDescription: PushNotificationService.channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
    payload: convId.isEmpty
        ? null
        : jsonEncode(<String, String>{
            'conversationId': convId,
            'title': title,
          }),
  );
}

Future<void> _declineCallInFirestore(String callId) async {
  try {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final DocumentReference<_JsonMap> docRef = FirebaseFirestore.instance
        .collection('calls')
        .doc(callId);
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final DocumentSnapshot<_JsonMap> snap = await tx.get(docRef);
      final _JsonMap? data = snap.data();
      if (data == null || data['status'] != CallStatus.ringing.name) return;
      tx.update(docRef, <String, dynamic>{
        'status': CallStatus.declined.name,
        'endedAt': FieldValue.serverTimestamp(),
        'endedBy': uid,
      });
    });
  } catch (e) {
    debugPrint('Decline call failed: $e');
  }
}

/// Top-level background handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final _JsonMap data = message.data;
  final String? type = data['type'] as String?;
  if (type != 'incoming_call' && type != 'call_cancel') return;

  final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  const InitializationSettings initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(),
  );
  await plugin.initialize(settings: initSettings);

  if (type == 'incoming_call') {
    await _showIncomingCallNotification(plugin, data);
  } else if (type == 'call_cancel') {
    final String? callId = data['callId'] as String?;
    if (callId != null && callId.isNotEmpty) {
      await plugin.cancel(id: callId.hashCode);
    }
    if (data['status'] == 'missed') {
      await _showMissedCallNotification(plugin, data);
    }
  }
}

/// Top-level handler for notification action buttons tapped in the background.
@pragma('vm:entry-point')
Future<void> notificationBackgroundResponseHandler(
  NotificationResponse response,
) async {
  if (response.actionId != _declineActionId) return;
  final String? payload = response.payload;
  if (payload == null || payload.isEmpty) return;

  try {
    final Object? decoded = jsonDecode(payload);
    if (decoded is! _JsonMap) return;
    final String? callId = decoded['callId'] as String?;
    if (callId == null || callId.isEmpty) return;

    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    await _declineCallInFirestore(callId);
    final FlutterLocalNotificationsPlugin plugin =
        FlutterLocalNotificationsPlugin();
    await plugin.cancel(id: callId.hashCode);
  } catch (e) {
    debugPrint('Background notification decline error: $e');
  }
}

/// Manages FCM tokens, foreground banners, incoming call alerts, and tap routing.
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
  bool _launchDetailsChecked = false;
  String? _boundUserId;
  String? _currentToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  String? Function()? _activeConversationIdReader;
  void Function(String conversationId, String title)? _onOpenConversation;
  void Function(Call call)? _onOpenIncomingCall;
  void Function(Call call)? _onAcceptCall;

  Future<void> bindUser({
    required String userId,
    required String? Function() activeConversationIdReader,
    required void Function(String conversationId, String title)
    onOpenConversation,
    void Function(Call call)? onOpenIncomingCall,
    void Function(Call call)? onAcceptCall,
  }) async {
    _activeConversationIdReader = activeConversationIdReader;
    _onOpenConversation = onOpenConversation;
    _onOpenIncomingCall = onOpenIncomingCall;
    _onAcceptCall = onAcceptCall;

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

    if (!_launchDetailsChecked) {
      _launchDetailsChecked = true;
      final NotificationAppLaunchDetails? launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails != null &&
          launchDetails.didNotificationLaunchApp &&
          launchDetails.notificationResponse != null) {
        _handleNotificationResponse(launchDetails.notificationResponse!);
      }
    }
  }

  Future<void> unbindUser(String userId) async {
    final String? token = _currentToken ?? await _messaging.getToken();
    _boundUserId = null;
    if (token == null || token.isEmpty) return;
    try {
      await _firestore.collection('users').doc(userId).set(<String, dynamic>{
        'fcmTokens': FieldValue.arrayRemove(<String>[token]),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _initializePlugin() async {
    const InitializationSettings initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          notificationBackgroundResponseHandler,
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
      await _ensureCallChannel(_localNotifications);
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
    } catch (_) {}
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final String? payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    try {
      final Object? decoded = jsonDecode(payload);
      if (decoded is! _JsonMap) return;

      if (decoded['type'] == 'incoming_call') {
        final Call? call = _callFromData(decoded);
        if (call == null) return;
        unawaited(_localNotifications.cancel(id: call.id.hashCode));

        if (response.actionId == _declineActionId) {
          unawaited(_declineCallInFirestore(call.id));
        } else if (response.actionId == _acceptActionId) {
          _onAcceptCall?.call(call);
        } else {
          _onOpenIncomingCall?.call(call);
        }
        return;
      }

      final String? conversationId = decoded['conversationId'] as String?;
      final String title = (decoded['title'] as String?) ?? 'Chat';
      if (conversationId != null && conversationId.isNotEmpty) {
        _onOpenConversation?.call(conversationId, title);
      }
    } catch (_) {}
  }

  Future<void> _showForegroundBanner(RemoteMessage message) async {
    final _JsonMap data = message.data;
    final String? type = data['type'] as String?;

    // Foreground incoming calls are already handled by IncomingCallGate.
    if (type == 'incoming_call') return;
    if (type == 'call_cancel') {
      final String? callId = data['callId'] as String?;
      if (callId != null && callId.isNotEmpty) {
        await _localNotifications.cancel(id: callId.hashCode);
      }
      return;
    }

    final String? conversationId = data['conversationId'] as String?;
    final String? activeConversationId = _activeConversationIdReader?.call();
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
    final _JsonMap data = message.data;
    if (data['type'] == 'incoming_call') {
      final Call? call = _callFromData(data);
      if (call != null) _onOpenIncomingCall?.call(call);
      return;
    }

    final String? conversationId = data['conversationId'] as String?;
    if (conversationId == null || conversationId.isEmpty) return;
    final String title =
        (data['title'] as String?) ?? message.notification?.title ?? 'Chat';
    _onOpenConversation?.call(conversationId, title);
  }
}
