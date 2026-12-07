import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';
import 'package:triptel/features/esims/presentation/my_esims_screen.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/presentation/wallet_screen.dart';

class _FixedAuth extends AuthNotifier {
  _FixedAuth(this._state);
  final AuthState _state;

  @override
  Future<AuthState> build() async => _state;
}

const _signedIn = AuthAuthenticated(AuthToken(
  accessToken: 'jwt',
  tokenType: 'bearer',
  role: 'USER',
  userId: 'u-1',
  username: 'alice',
  mustChangePassword: false,
));

/// FR-F09 / FR-F10: Wallet and My eSIMs when signed out.
void main() {
  late int walletCalls;
  late int esimCalls;

  Widget app(Widget screen, AuthState auth) {
    walletCalls = 0;
    esimCalls = 0;
    final router = GoRouter(initialLocation: '/tab', routes: [
      GoRoute(path: '/tab', builder: (c, s) => screen),
      GoRoute(path: '/register', builder: (c, s) => const Text('register')),
      GoRoute(path: '/login', builder: (c, s) => const Text('login')),
    ]);
    return ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(() => _FixedAuth(auth)),
        myWalletsProvider.overrideWith((ref) async {
          walletCalls++;
          throw Exception('401');
        }),
        myEsimsProvider.overrideWith((ref) async {
          esimCalls++;
          return const <MyEsim>[];
        }),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  for (final (name, screen, guestKey, error) in [
    (
      'Wallet',
      const WalletScreen(),
      'wallet-guest',
      "We couldn't load your wallet.",
    ),
    (
      'My eSIMs',
      MyEsimsScreen(),
      'my-esims-guest',
      "We couldn't load your eSIMs.",
    ),
  ]) {
    testWidgets('$name signed out: guest prompt with benefits, no load error',
        (tester) async {
      await tester.pumpWidget(app(screen, const AuthUnauthenticated()));
      await tester.pumpAndSettle();

      expect(find.byKey(ValueKey(guestKey)), findsOneWidget);
      expect(find.byKey(const ValueKey('guest-benefit-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('guest-benefit-2')), findsOneWidget);
      expect(find.text(error), findsNothing);
      // The signed-in data call is never made for a guest.
      expect(walletCalls + esimCalls, 0);
    });

    testWidgets('$name signed out: Create account and Sign in open the forms',
        (tester) async {
      await tester.pumpWidget(app(screen, const AuthUnauthenticated()));
      await tester.pumpAndSettle();

      await tester
          .ensureVisible(find.byKey(const ValueKey('guest-create-account')));
      await tester.tap(find.byKey(const ValueKey('guest-create-account')));
      await tester.pumpAndSettle();
      expect(find.text('register'), findsOneWidget);

      // Pushed, so back returns to the tab (FR-F08).
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('guest-sign-in')));
      await tester.tap(find.byKey(const ValueKey('guest-sign-in')));
      await tester.pumpAndSettle();
      expect(find.text('login'), findsOneWidget);
    });

    testWidgets('$name signed in: no guest prompt', (tester) async {
      await tester.pumpWidget(app(screen, _signedIn));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(guestKey)), findsNothing);
    });
  }

  testWidgets('guest prompts fit 360 dp at text scale 1.3', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final screen in [const WalletScreen(), MyEsimsScreen()]) {
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(
            size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
        child: app(screen, const AuthUnauthenticated()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
