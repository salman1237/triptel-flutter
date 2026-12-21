import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/firebase_config.dart';
import '../../auth/application/auth_providers.dart';
import '../data/notifications_api.dart';
import '../data/push_messaging.dart';

/// FR-G18/N04: where a tapped notification goes, from its `type` (backend
/// push_svc / push_events): an eSIM opens that eSIM, a support reply its
/// chat, wallet credit/refunds the wallet, a withdrawal decision the
/// withdrawal history. Anything else (staff announcements) opens the inbox.
String routeForPushData(Map<String, String> data) {
  String? id(String key) {
    final v = data[key];
    return v == null || v.isEmpty ? null : Uri.encodeComponent(v);
  }

  return switch (data['type']) {
    'esim' when id('esim_id') != null => '/my-esims/${id('esim_id')}',
    'support' when id('ticket_id') != null => '/support/${id('ticket_id')}',
    'wallet' => '/wallet',
    'withdrawal' => '/wallet/withdraw/history',
    _ => '/notifications',
  };
}

final pushMessagingProvider = Provider<PushMessaging>(
    (ref) => FirebasePushMessaging(FirebaseConfig.options));

/// Keeps the backend's record of this install's push token in step with
/// who is signed in: registered on sign-in (and on every token rotation),
/// invalidated on sign-out so the next account on this phone doesn't get
/// the previous one's plan alerts. Guests get no push (the device endpoint
/// needs an account), only signed-in customers do.
class PushRegistrar {
  PushRegistrar({
    required this.messaging,
    required this.api,
    required this.platform,
    this.appVersion,
  });

  final PushMessaging messaging;
  final NotificationsApi api;
  final String platform;
  final String? appVersion;

  bool _available = false;
  String? _registeredFor;
  StreamSubscription<String>? _refresh;
  Future<void> _queue = Future.value();

  bool get available => _available;

  Future<bool> start() async {
    _available = await messaging.init();
    return _available;
  }

  /// Session changes are applied one at a time, in order: a quick
  /// sign-out -> sign-in must not register the token that the sign-out is
  /// still deleting.
  Future<void> onSession(String? userId) =>
      _queue = _queue.then((_) => _apply(userId)).catchError((_) {});

  Future<void> _apply(String? userId) async {
    if (!_available) return;
    if (userId == null) {
      // Always, not only when this run registered the token: an earlier
      // run (or one whose registration failed offline) may have left it
      // mapped to the account that just signed out. A fresh token is
      // minted for whoever signs in next. Also runs on a signed-out launch,
      // which retries a deletion that failed offline last time.
      _registeredFor = null;
      await messaging.deleteToken();
      return;
    }
    if (_registeredFor == userId) return;
    await messaging.requestPermission();
    final token = await messaging.getToken();
    if (token == null) return;
    if (await _register(token)) _registeredFor = userId;
    _refresh ??= messaging.onTokenRefresh.listen((t) {
      if (_registeredFor != null) _register(t);
    });
  }

  Future<bool> _register(String token) async {
    try {
      await api.registerDevice(
          token: token, platform: platform, appVersion: appVersion);
      return true;
    } catch (_) {
      // Offline or the server is busy: the next launch/sign-in retries.
      return false;
    }
  }

  Future<void> dispose() async => _refresh?.cancel();
}

/// FR-G18 inbox: the signed-in customer's notifications, newest first.
/// Whether opening [route] from a tapped notification should push a new
/// screen: not when that exact screen is already on top (it is refreshed
/// instead), so the inbox doesn't stack on itself.
bool shouldPushForNotification(String currentPath, String route) =>
    currentPath != route;

/// The location of the screen on top, pushed screens included. (The
/// router's `currentConfiguration.uri` stays on the screen underneath a
/// push, which let the inbox stack on itself -- found on device.)
String topLocation(GoRouter router) => router.state.matchedLocation;

final notificationsProvider =
    FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) return const [];
  return ref.watch(notificationsApiProvider).list();
});
