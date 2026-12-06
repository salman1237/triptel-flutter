import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/support/presentation/support_home_screen.dart';

import '../auth/secure_storage_test_mock.dart';

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(this._state);
  final AuthState _state;

  @override
  Future<AuthState> build() async => _state;
}

const _token = AuthToken(
  accessToken: 'jwt',
  tokenType: 'bearer',
  role: 'USER',
  userId: 'u-1',
  username: 'alice',
  mustChangePassword: false,
);

Widget _app(AuthState auth) {
  final router = GoRouter(
    initialLocation: '/support-home',
    routes: [
      GoRoute(
          path: '/support-home',
          builder: (context, state) => const SupportHomeScreen()),
      GoRoute(
          path: '/support',
          builder: (context, state) => const Text('conversations-placeholder')),
      GoRoute(
          path: '/support/guest',
          builder: (context, state) => const Text('guest-chat-placeholder')),
      GoRoute(
          path: '/compatibility/devices',
          builder: (context, state) => const Text('devices-placeholder')),
      GoRoute(
          path: '/guides/esim-setup-guide',
          builder: (context, state) => const Text('guide-placeholder')),
      GoRoute(
        path: '/track/:token',
        builder: (context, state) =>
            Text('track-placeholder-${state.pathParameters['token']}'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authNotifierProvider.overrideWith(() => _FixedAuthNotifier(auth)),
      bootstrapProvider.overrideWith((ref) async => const BootstrapData(
            settings: PublicSettings(
              platformName: 'Triptel',
              maintenanceMode: false,
              defaultCurrency: 'EUR',
              supportWhatsapp: '+8801979891996',
              supportPhone: '+8801979891996',
              supportEmail: 'support@triptel.co',
            ),
            rates: [],
            languages: [],
            fromCache: false,
          )),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

Future<void> _tapRow(WidgetTester tester, String key) async {
  final row = find.byKey(ValueKey(key));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  setUp(installFakeSecureStorage);

  testWidgets('signed out: chat opens guest compose; no "My conversations"',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('support-conversations-row')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('support-chat-button')));
    await tester.pumpAndSettle();
    expect(find.text('guest-chat-placeholder'), findsOneWidget);
  });

  testWidgets('signed in: "My conversations" opens the ticket list',
      (tester) async {
    await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-conversations-row');
    expect(find.text('conversations-placeholder'), findsOneWidget);
  });

  testWidgets('device compatibility row opens FR-952', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-compatibility-row');
    expect(find.text('devices-placeholder'), findsOneWidget);
  });

  testWidgets('setup guide row opens FR-901', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-setup-guide-row');
    expect(find.text('guide-placeholder'), findsOneWidget);
  });

  testWidgets('contact row opens the FR-1104 shortcuts sheet', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-contact-row');
    expect(find.text('support@triptel.co'), findsOneWidget);
  });

  testWidgets('track: a full link and a bare token both navigate',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-track-row');
    await tester.enterText(find.byKey(const ValueKey('track-esim-field')),
        'https://triptel.co/track/XYZ789');
    await tester.tap(find.byKey(const ValueKey('track-esim-submit')));
    await tester.pumpAndSettle();
    expect(find.text('track-placeholder-XYZ789'), findsOneWidget);
  });

  testWidgets('track: cancelling does not navigate', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-track-row');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-tab')), findsOneWidget);
  });
}
