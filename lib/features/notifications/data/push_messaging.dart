// firebase_messaging 17 deprecates the registration-token calls in favour of
// FID "direct send" (register/onRegistered). The backend (push_svc) sends with
// FCM HTTP v1's long-standing `message.token`, which these tokens are for, so
// they're kept on purpose until the server side moves to FIDs.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// FR-G18: the phone side of push notifications, behind an interface so the
/// registration/routing logic (push_providers.dart) is tested with a fake.
/// The Firebase implementation is deliberately untested glue -- it talks to
/// real native SDKs (same policy as google_auth_service.dart).
abstract class PushMessaging {
  /// Sets up Firebase + the Android channel. False = push unavailable in
  /// this build/device (no Firebase config, or init failed): every other
  /// call is then a no-op.
  Future<bool> init();

  /// Asks for the notification permission (Android 13+ shows a dialog).
  Future<void> requestPermission();

  Future<String?> getToken();

  Stream<String> get onTokenRefresh;

  /// Invalidates this install's token (sign-out): the backend's next send
  /// to it fails as UNREGISTERED and it deletes the token.
  Future<void> deleteToken();

  /// The data payload of a notification the user tapped while the app was
  /// running or in the background.
  Stream<Map<String, String>> get onOpened;

  /// The data payload of the notification that launched the app, if any.
  Future<Map<String, String>?> initialOpened();

  /// Fires when a push arrives while the app is open, so an inbox on screen
  /// can reload instead of showing a stale list.
  Stream<void> get onReceived;

  /// Decides whether a push arriving while the app is open is shown as a
  /// banner. Set by the bridge: one for the screen already on display (the
  /// support chat it's replying in) would just be noise.
  bool Function(Map<String, String> data)? showWhileOpen;
}

/// Android channel for every Triptel push; must match the backend's
/// push_svc.ANDROID_CHANNEL_ID.
const pushChannelId = 'triptel_alerts';
const pushChannelName = 'Plan alerts and news';

class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging(this._options);

  final FirebaseOptions? _options;
  final _local = FlutterLocalNotificationsPlugin();
  final _opened = StreamController<Map<String, String>>.broadcast();
  final _received = StreamController<void>.broadcast();
  bool _ready = false;

  @override
  bool Function(Map<String, String> data)? showWhileOpen;

  static Map<String, String> _strings(Map<String, dynamic> data) =>
      {for (final e in data.entries) e.key: '${e.value}'};

  @override
  Future<bool> init() async {
    if (_ready) return true;
    if (_options == null) return false;
    try {
      await Firebase.initializeApp(options: _options);
      await _local.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_triptel'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null || payload.isEmpty) return;
          _opened.add(Uri.splitQueryString(payload));
        },
      );
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
            pushChannelId,
            pushChannelName,
            description: 'Plan expiry, low data and Triptel announcements',
            importance: Importance.high,
          ));
      // While the app is open, FCM doesn't show the notification itself:
      // show it as a local one so it isn't silently swallowed.
      FirebaseMessaging.onMessage.listen((message) {
        _received.add(null);
        final n = message.notification;
        if (n == null) return;
        if (!(showWhileOpen?.call(_strings(message.data)) ?? true)) return;
        _local.show(
          message.hashCode,
          n.title,
          n.body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              pushChannelId,
              pushChannelName,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          payload: Uri(queryParameters: _strings(message.data)).query,
        );
      });
      FirebaseMessaging.onMessageOpenedApp
          .listen((m) => _opened.add(_strings(m.data)));
      _ready = true;
      return true;
    } catch (e) {
      debugPrint('push init failed: $e');
      return false;
    }
  }

  @override
  Future<void> requestPermission() async {
    if (!_ready) return;
    await FirebaseMessaging.instance.requestPermission();
  }

  @override
  Future<String?> getToken() async {
    if (!_ready) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      // No Play Services, offline at first launch, ...: try next launch.
      debugPrint('push getToken failed: $e');
      return null;
    }
  }

  @override
  Stream<String> get onTokenRefresh =>
      _ready ? FirebaseMessaging.instance.onTokenRefresh : const Stream.empty();

  @override
  Future<void> deleteToken() async {
    if (!_ready) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('push deleteToken failed: $e');
    }
  }

  @override
  Stream<Map<String, String>> get onOpened => _opened.stream;

  @override
  Stream<void> get onReceived => _received.stream;

  @override
  Future<Map<String, String>?> initialOpened() async {
    if (!_ready) return null;
    final message = await FirebaseMessaging.instance.getInitialMessage();
    if (message != null) return _strings(message.data);
    final launch = await _local.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true &&
        payload != null &&
        payload.isNotEmpty) {
      return Uri.splitQueryString(payload);
    }
    return null;
  }
}
