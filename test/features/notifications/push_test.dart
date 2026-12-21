import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/config/firebase_config.dart';
import 'package:triptel/core/update/app_update.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/notifications/application/push_providers.dart';
import 'package:triptel/features/notifications/data/notifications_api.dart';
import 'package:triptel/features/notifications/data/push_messaging.dart';
import 'package:triptel/features/notifications/presentation/notifications_screen.dart';

/// FR-G18 push notifications (app side) and FR-G17 Play in-app updates.
/// The user's ask (2026-12-19): "push Notifications (in app specially package
/// related notifications before deadline or package lower data balance)" and
/// "auto updater from playstore".

class _FakeMessaging implements PushMessaging {
  _FakeMessaging({this.available = true});

  final bool available;
  String? token = 'tok-1';
  @override
  bool Function(Map<String, String> data)? showWhileOpen;
  int permissionRequests = 0;
  int deletes = 0;
  final refresh = StreamController<String>.broadcast();

  @override
  Future<bool> init() async => available;
  @override
  Future<void> requestPermission() async => permissionRequests++;
  @override
  Future<String?> getToken() async => token;
  @override
  Stream<String> get onTokenRefresh => refresh.stream;
  @override
  Future<void> deleteToken() async => deletes++;
  @override
  Stream<Map<String, String>> get onOpened => const Stream.empty();
  @override
  Stream<void> get onReceived => const Stream.empty();
  @override
  Future<Map<String, String>?> initialOpened() async => null;
}

class _SlowDeleteMessaging extends _FakeMessaging {
  final log = <String>[];

  @override
  Future<void> deleteToken() async {
    log.add('delete-start');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    log.add('delete-end');
  }

  @override
  Future<String?> getToken() async {
    log.add('getToken');
    return 'tok-new';
  }
}

class _FakeApi implements NotificationsApi {
  _FakeApi({this.items = const [], this.fail = false});

  List<AppNotification> items;
  bool fail;
  int lists = 0;
  final registered = <String>[];

  @override
  Future<void> registerDevice(
      {required String token,
      required String platform,
      String? appVersion}) async {
    if (fail) throw Exception('offline');
    registered.add('$token/$platform/$appVersion');
  }

  @override
  Future<List<AppNotification>> list() async {
    lists++;
    return items;
  }
}

PushRegistrar _registrar(_FakeMessaging m, _FakeApi api) => PushRegistrar(
    messaging: m, api: api, platform: 'android', appVersion: '1.0.1 (7)');

void main() {
  group('FR-G18 tapped notification routing', () {
    test('a package alert opens that eSIM', () {
      expect(routeForPushData({'type': 'esim', 'esim_id': 'e-1'}),
          '/my-esims/e-1');
    });
    test('anything else opens the inbox', () {
      expect(routeForPushData({}), '/notifications');
      expect(routeForPushData({'type': 'esim'}), '/notifications');
      expect(routeForPushData({'type': 'promo'}), '/notifications');
      // FR-N04: the customer's own events.
      expect(routeForPushData({'type': 'support', 'ticket_id': 't-9'}),
          '/support/t-9');
      expect(routeForPushData({'type': 'support'}), '/notifications');
      expect(
          routeForPushData({'type': 'wallet', 'order_no': 'ORD-1'}), '/wallet');
      expect(routeForPushData({'type': 'withdrawal', 'withdrawal_id': 'w'}),
          '/wallet/withdraw/history');
    });
    test('a tap for the screen already on top does not stack a second copy',
        () {
      expect(shouldPushForNotification('/notifications', '/notifications'),
          isFalse);
      expect(shouldPushForNotification('/home', '/notifications'), isTrue);
      expect(
          shouldPushForNotification('/notifications', '/my-esims/e-1'), isTrue);
    });
  });

  group('FR-G18 token registration follows the signed-in account', () {
    test('signing in registers this install once, with platform + version',
        () async {
      final m = _FakeMessaging();
      final api = _FakeApi();
      final r = _registrar(m, api);
      expect(await r.start(), isTrue);

      await r.onSession('user-1');
      await r.onSession('user-1'); // auth state rebuilt: no duplicate
      expect(api.registered, ['tok-1/android/1.0.1 (7)']);
      expect(m.permissionRequests, 1);
    });

    test('signing out invalidates the token; the next account registers again',
        () async {
      final m = _FakeMessaging();
      final api = _FakeApi();
      final r = _registrar(m, api);
      await r.start();
      await r.onSession('user-1');

      await r.onSession(null);
      expect(m.deletes, 1);

      m.token = 'tok-2';
      await r.onSession('user-2');
      expect(api.registered.last, 'tok-2/android/1.0.1 (7)');
    });

    test(
        'sign-out invalidates the token even if this run never registered '
        'it (review F2: registered in an earlier run, offline now)', () async {
      final m = _FakeMessaging();
      final api = _FakeApi(fail: true);
      final r = _registrar(m, api);
      await r.start();
      await r.onSession('user-1'); // registration fails offline
      await r.onSession(null);
      expect(m.deletes, 1);
    });

    test(
        'session changes apply in order (sign-out finishes before the next '
        'sign-in registers)', () async {
      final m = _SlowDeleteMessaging();
      final api = _FakeApi();
      final r = _registrar(m, api);
      await r.start();
      final out = r.onSession(null);
      final inB = r.onSession('user-2');
      await Future.wait([out, inB]);
      expect(m.log, ['delete-start', 'delete-end', 'getToken']);
      expect(api.registered, hasLength(1));
    });

    test('a rotated token is re-registered while signed in', () async {
      final m = _FakeMessaging();
      final api = _FakeApi();
      final r = _registrar(m, api);
      await r.start();
      await r.onSession('user-1');

      m.refresh.add('tok-rotated');
      await Future<void>.delayed(Duration.zero);
      expect(api.registered.last, startsWith('tok-rotated/'));
    });

    test('guests and a build without Firebase register nothing', () async {
      final api = _FakeApi();
      final off = _registrar(_FakeMessaging(available: false), api);
      expect(await off.start(), isFalse);
      await off.onSession('user-1');

      final on = _registrar(_FakeMessaging(), api);
      await on.start();
      await on.onSession(null); // guest
      expect(api.registered, isEmpty);
    });

    test('an offline registration is retried on the next session event',
        () async {
      final m = _FakeMessaging();
      final api = _FakeApi(fail: true);
      final r = _registrar(m, api);
      await r.start();
      await r.onSession('user-1'); // fails quietly
      expect(api.registered, isEmpty);

      api.fail = false;
      await r.onSession('user-1');
      expect(api.registered, hasLength(1));
    });
  });

  group('FR-G18 Firebase config', () {
    test('push is off unless all four values are present', () {
      expect(
          FirebaseConfig.optionsFrom(
              apiKey: 'k', appId: 'a', senderId: '', projectId: 'p'),
          isNull);
      final o = FirebaseConfig.optionsFrom(
          apiKey: 'k', appId: 'a', senderId: '1', projectId: 'p');
      expect(o?.projectId, 'p');
      expect(o?.messagingSenderId, '1');
    });

    test('this test build has no Firebase config (push disabled)', () {
      expect(FirebaseConfig.options, isNull);
    });
  });

  group('FR-G17 in-app update decision', () {
    UpdateAction d(
            {bool available = true,
            bool immediate = true,
            bool flexible = true,
            int priority = 0}) =>
        decideUpdate(
            available: available,
            immediateAllowed: immediate,
            flexibleAllowed: flexible,
            priority: priority);

    test('no update -> nothing', () {
      expect(d(available: false), UpdateAction.none);
    });
    test('a normal release downloads in the background (flexible)', () {
      expect(d(), UpdateAction.flexible);
    });
    test('a priority >= 4 release installs immediately', () {
      expect(d(priority: 4), UpdateAction.immediate);
      expect(d(priority: 5, immediate: false), UpdateAction.flexible);
    });
    test('falls back to whichever kind Play allows', () {
      expect(d(flexible: false), UpdateAction.immediate);
      expect(d(flexible: false, immediate: false), UpdateAction.none);
    });
  });

  group('FR-G18 inbox screen', () {
    Future<GoRouter> pump(WidgetTester tester, List<AppNotification> items,
        {String? userId = 'user-1', _FakeApi? api}) async {
      final router = GoRouter(
        initialLocation: '/notifications',
        routes: [
          GoRoute(
              path: '/notifications',
              builder: (_, __) => const NotificationsScreen()),
          GoRoute(
              path: '/my-esims/:id',
              builder: (_, s) => Text('esim ${s.pathParameters['id']}',
                  key: const ValueKey('esim-page'))),
          GoRoute(
              path: '/home',
              builder: (_, __) =>
                  const Text('home', key: ValueKey('home-page'))),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sessionUserIdProvider.overrideWithValue(userId),
          notificationsApiProvider
              .overrideWithValue(api ?? _FakeApi(items: items)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('lists notifications; a package alert opens its eSIM',
        (tester) async {
      await pump(tester, [
        AppNotification(
            id: 'n1',
            kind: 'LOW_DATA',
            title: 'Thailand 3 GB: data running low',
            body: 'Only 400 MB left.',
            data: const {'type': 'esim', 'esim_id': 'e-9'},
            createdAt: DateTime(2026, 12, 19, 10)),
        const AppNotification(
            id: 'n2',
            kind: 'ADMIN',
            title: 'Eid offer',
            body: '20 % off',
            data: {}),
      ]);
      expect(find.text('Thailand 3 GB: data running low'), findsOneWidget);
      expect(find.text('Eid offer'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('notification-row-n1')));
      await tester.pumpAndSettle();
      expect(find.text('esim e-9'), findsOneWidget);
    });

    testWidgets(
        'opened with nothing underneath (a launch notification), '
        'the back arrow and system Back go Home, not out of the app',
        (tester) async {
      await pump(tester, const []);
      await tester.tap(find.byKey(const ValueKey('notifications-home')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-page')), findsOneWidget);

      await pump(tester, const []);
      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue, reason: 'Back must not close the app');
      expect(find.byKey(const ValueKey('home-page')), findsOneWidget);
    });

    testWidgets('pushed on top of a screen it uses the normal back arrow',
        (tester) async {
      final router = await pump(tester, const []);
      router.go('/home');
      await tester.pumpAndSettle();
      router.push('/notifications');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('notifications-home')), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets(
        'the top location is the pushed inbox, so a second tap is not pushed',
        (tester) async {
      final router = await pump(tester, const []);
      router.go('/home');
      await tester.pumpAndSettle();
      router.push('/notifications');
      await tester.pumpAndSettle();
      expect(topLocation(router), '/notifications');
      expect(shouldPushForNotification(topLocation(router), '/notifications'),
          isFalse);
      router.push('/my-esims/e-3');
      await tester.pumpAndSettle();
      expect(topLocation(router), '/my-esims/e-3');
    });

    testWidgets('an empty inbox can be pulled to refresh', (tester) async {
      final api = _FakeApi();
      await pump(tester, const [], api: api);
      api.items = const [
        AppNotification(
            id: 'n7', kind: 'ADMIN', title: 'Fresh', body: 'b', data: {}),
      ];
      await tester.fling(find.byKey(const ValueKey('notifications-empty')),
          const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Fresh'), findsOneWidget);
    });

    testWidgets('coming back to the app reloads the inbox', (tester) async {
      final api = _FakeApi();
      await pump(tester, const [], api: api);
      final before = api.lists;
      api.items = const [
        AppNotification(
            id: 'n8', kind: 'ADMIN', title: 'While away', body: 'b', data: {}),
      ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(api.lists, greaterThan(before));
      expect(find.text('While away'), findsOneWidget);
    });

    testWidgets('empty inbox explains what will appear', (tester) async {
      await pump(tester, const []);
      expect(find.textContaining('No notifications yet'), findsOneWidget);
    });
  });
}
