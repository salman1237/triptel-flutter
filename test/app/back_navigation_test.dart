import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/features/account/presentation/account_screen.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/presentation/home_screen.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';
import 'package:triptel/features/esims/data/my_esims_api.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';
import 'package:triptel/features/wallet/data/models/manual_deposit.dart';
import 'package:triptel/features/wallet/data/models/topup_checkout.dart';
import 'package:triptel/features/wallet/data/models/wallet.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';
import 'package:triptel/features/wallet/presentation/wallet_screen.dart';
import 'package:triptel/main.dart';
import 'package:triptel/app/router.dart';
import 'package:triptel/app/back_guards.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/auth/presentation/login_screen.dart';
import 'package:triptel/features/auth/presentation/register_screen.dart';
import 'package:triptel/features/guides/presentation/troubleshooting_screen.dart';
import '../features/auth/secure_storage_test_mock.dart';

import 'package:triptel/features/onboarding/application/welcome_providers.dart';

import '../helpers/welcome_overrides.dart';

class _FakeMyEsimsApi implements MyEsimsApi {
  @override
  Future<List<MyEsim>> getMyEsims() async => const [];
}

class _FakeWalletsApi implements WalletsApi {
  @override
  Future<List<Wallet>> getMyWallets() async => const [];

  @override
  Future<List<LedgerEntry>> getLedger({String? walletType, int limit = 50}) =>
      throw UnimplementedError();

  @override
  Future<TopupCheckout> initiateTopup(
          {required double amount, required String currency}) =>
      throw UnimplementedError();

  @override
  Future<ManualDeposit> submitManualDeposit({
    required double amount,
    required String currency,
    required String bankName,
    required String transactionId,
  }) =>
      throw UnimplementedError();
}

Future<void> _pumpApp(WidgetTester tester, {bool welcome = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (welcome)
          storedSessionAtLaunchProvider.overrideWith((ref) async => false)
        else
          ...skipWelcome,
        bootstrapProvider.overrideWith(
          (ref) async => const BootstrapData(
            settings: PublicSettings(
              platformName: 'Triptel',
              maintenanceMode: false,
              defaultCurrency: 'EUR',
            ),
            rates: [],
            languages: [],
            fromCache: false,
          ),
        ),
        popularCountriesProvider.overrideWith((ref) async => const []),
        featuredPackagesProvider.overrideWith((ref) async => const []),
        myEsimsApiProvider.overrideWithValue(_FakeMyEsimsApi()),
        walletsApiProvider.overrideWithValue(_FakeWalletsApi()),
      ],
      child: const TriptelApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// FR-F08: Android back never closes the app by surprise.
void main() {
  late List<String> platformCalls;

  setUp(() {
    SharedPreferences.setMockInitialValues({'onboarding.seen': true});
    installFakeSecureStorage();
    platformCalls = [];
  });

  Future<void> pump(WidgetTester tester, {bool welcome = false}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    // appRouter is app-global: start every test from Home.
    appRouter.go('/home');
    await _pumpApp(tester, welcome: welcome);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  bool exited() => platformCalls.contains('SystemNavigator.pop');

  testWidgets('back on another tab goes to Home, not out of the app',
      (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Wallet')).last);
    await tester.pumpAndSettle();
    expect(find.byType(WalletScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('exit-confirm-dialog')), findsNothing);
    expect(exited(), isFalse);
  });

  testWidgets('back on Home asks "Exit Triptel?"; Stay stays, Exit exits',
      (tester) async {
    await pump(tester);

    await back(tester);
    expect(find.byKey(const ValueKey('exit-confirm-dialog')), findsOneWidget);
    expect(find.text('Exit Triptel?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('exit-confirm-stay')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(exited(), isFalse);

    await back(tester);
    await tester.tap(find.byKey(const ValueKey('exit-confirm-exit')));
    await tester.pumpAndSettle();
    expect(exited(), isTrue);
  });

  testWidgets(
      'a page opened with nothing under it (deep link / go) goes Home on '
      'back', (tester) async {
    await pump(tester);
    appRouter.go('/troubleshooting');
    await tester.pumpAndSettle();
    expect(find.byType(TroubleshootingScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(exited(), isFalse);
  });

  testWidgets('a pushed page pops back to where it came from', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Wallet')).last);
    await tester.pumpAndSettle();
    appRouter.push('/troubleshooting');
    await tester.pumpAndSettle();

    await back(tester);
    expect(find.byType(WalletScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('exit-confirm-dialog')), findsNothing);
  });

  testWidgets('Account (signed out) -> Sign in -> back returns to Account',
      (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Account')).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(exited(), isFalse);
  });
  testWidgets(
      'Sign in -> Create an account -> back returns to Account, not to '
      'Sign in or out of the app', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Account')).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(exited(), isFalse);
  });

  testWidgets(
      'Create account -> Sign in -> back returns to Account, not to Create '
      'account', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Account')).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('register-sign-in')));
    await tester.ensureVisible(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(AccountScreen), findsOneWidget);
  });

  testWidgets('signed out: back on the welcome asks before exiting',
      (tester) async {
    await pump(tester, welcome: true);
    expect(find.byKey(const ValueKey('welcome-screen')), findsOneWidget);

    await back(tester);
    expect(find.byKey(const ValueKey('exit-confirm-dialog')), findsOneWidget);
    expect(exited(), isFalse);
    await tester.tap(find.byKey(const ValueKey('exit-confirm-exit')));
    await tester.pumpAndSettle();
    expect(exited(), isTrue);
  });

  testWidgets('Forgot password -> back returns to Sign in', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('tab-Account')).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('login-forgot-password')));
    await tester.tap(find.byKey(const ValueKey('login-forgot-password')));
    await tester.pumpAndSettle();

    await back(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets(
      "a screen's own back handling (KYC closing its form) is not "
      'overridden by the guard', (tester) async {
    var innerBacks = 0;
    final router = GoRouter(initialLocation: '/base', routes: [
      GoRoute(path: '/base', builder: (c, s) => const Text('base')),
      GoRoute(path: '/home', builder: (c, s) => const Text('home')),
      GoRoute(
        path: '/form',
        builder: (c, s) => HomeFallbackBackGuard(
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) => innerBacks++,
            child: const Text('form'),
          ),
        ),
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/form');
    await tester.pumpAndSettle();

    await back(tester);
    expect(innerBacks, 1);
    expect(find.text('form'), findsOneWidget);
    expect(find.text('home'), findsNothing);
  });
}
