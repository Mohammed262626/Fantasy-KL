// firebase_messaging 17 exposes `register()`/`onRegistered`, but those emit the
// Firebase Installation ID, not the FCM registration token that FCM v1
// `messages:send` requires. Keep the deprecated token APIs on purpose.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Android channel the `push-send` edge function targets (channel_id).
const kamsaPushChannel = AndroidNotificationChannel(
  'kamsa_default',
  'إشعارات كمسا',
  description: 'نتائج الجولات ومواعيد إقفال التشكيلة',
  importance: Importance.high,
  playSound: true,
);

/// Runs when a message arrives with the app in the background. The FCM
/// notification payload is already rendered by the system, so nothing to do.
@pragma('vm:entry-point')
Future<void> kamsaBackgroundHandler(RemoteMessage message) async {
  // no-op on purpose
}

class PushNotice {
  const PushNotice({required this.title, required this.body, required this.route});

  final String title;
  final String body;
  final String route;
}

/// Real push notifications over Firebase Cloud Messaging.
///
/// Configured entirely at runtime (`.env` or `--dart-define`), so the APK keeps
/// building and running when Firebase is not set up yet: in that case
/// [enabled] stays false and the local notification service keeps doing the
/// work.
///
/// Keys:
///   FCM_PROJECT_ID, FCM_APP_ID, FCM_API_KEY, FCM_SENDER_ID
/// Pure mapping of the four `.env` values to Firebase options, so the wiring
/// can be tested without a device.
FirebaseOptions? firebaseOptionsFrom({
  required String projectId,
  required String appId,
  required String apiKey,
  required String senderId,
}) {
  if (projectId.trim().isEmpty ||
      appId.trim().isEmpty ||
      apiKey.trim().isEmpty ||
      senderId.trim().isEmpty) {
    return null;
  }
  return FirebaseOptions(
    projectId: projectId.trim(),
    appId: appId.trim(),
    apiKey: apiKey.trim(),
    messagingSenderId: senderId.trim(),
  );
}

class PushService {
  PushService._();
  static final instance = PushService._();

  final _messages = StreamController<PushNotice>.broadcast();
  final _routes = StreamController<String>.broadcast();

  bool _started = false;
  bool _configured = false;
  String? _registeredToken;

  /// Foreground messages, for the in-app paper banner.
  Stream<PushNotice> get messages => _messages.stream;

  /// Tap-to-open routes, handled by the router shell.
  Stream<String> get routes => _routes.stream;

  /// Firebase is configured and initialised.
  bool get configured => _configured;

  /// The device token is registered on the server — only then is it safe to
  /// silence the local notifications (otherwise the manager gets nothing).
  bool get active => _configured && _registeredToken != null;

  FirebaseOptions? _options() {
    String read(String key, String fallback) {
      final v = dotenv.maybeGet(key) ?? '';
      if (v.trim().isNotEmpty) return v.trim();
      return fallback.trim();
    }

    return firebaseOptionsFrom(
      projectId: read('FCM_PROJECT_ID', const String.fromEnvironment('FCM_PROJECT_ID')),
      appId: read('FCM_APP_ID', const String.fromEnvironment('FCM_APP_ID')),
      apiKey: read('FCM_API_KEY', const String.fromEnvironment('FCM_API_KEY')),
      senderId: read('FCM_SENDER_ID', const String.fromEnvironment('FCM_SENDER_ID')),
    );
  }

  Future<void> init() async {
    if (_started || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _started = true;

    final options = _options();
    if (options == null) return; // local notifications remain the only channel

    try {
      await Firebase.initializeApp(options: options);
      _configured = true;
    } catch (_) {
      _configured = false;
      return;
    }

    // Channel must exist before an FCM message references it (Android 8+).
    try {
      final android = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(kamsaPushChannel);
    } catch (_) {}

    FirebaseMessaging.onBackgroundMessage(kamsaBackgroundHandler);
    FirebaseMessaging.onMessage.listen((m) => _messages.add(_notice(m)));
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      final route = m.data['route'] as String?;
      if (route != null && route.isNotEmpty) _routes.add(route);
    });

    FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      _registeredToken = null;
      _refreshToken(token);
    });

    final initial = await FirebaseMessaging.instance.getInitialMessage();
    final route = initial?.data['route'] as String?;
    if (route != null && route.isNotEmpty) _routes.add(route);
  }

  PushNotice _notice(RemoteMessage m) => PushNotice(
        title: m.notification?.title ?? (m.data['title'] as String? ?? 'كمسا'),
        body: m.notification?.body ?? (m.data['body'] as String? ?? ''),
        route: m.data['route'] as String? ?? '/',
      );

  /// Called after login / on resume: asks for permission once, then upserts
  /// the device token against the signed-in user.
  Future<void> ensureRegistered() async {
    if (!_configured) return;
    if (Supabase.instance.client.auth.currentSession == null) return;

    try {
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        await FirebaseMessaging.instance.requestPermission();
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      if (token == _registeredToken) return;
      await _refreshToken(token);
    } catch (_) {
      // offline / denied permission → retried on the next app start
    }
  }

  Future<void> _refreshToken(String token) async {
    if (Supabase.instance.client.auth.currentSession == null) return;
    try {
      await Supabase.instance.client.rpc('register_device_token', params: {
        'p_token': token,
        'p_platform': defaultTargetPlatform.name,
      });
      _registeredToken = token;
    } catch (_) {}
  }

  /// Logout: stop delivering to this device.
  Future<void> unregisterMyDevices() async {
    if (!_configured) return;
    try {
      await Supabase.instance.client.rpc('unregister_my_devices');
    } catch (_) {}
    _registeredToken = null;
  }

  void dispose() {
    _messages.close();
    _routes.close();
  }
}