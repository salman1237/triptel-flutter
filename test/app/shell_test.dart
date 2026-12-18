import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/features/support/presentation/support_home_screen.dart';
import 'package:triptel/app/app_shell.dart';
import 'package:triptel/features/account/presentation/account_screen.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/presentation/home_screen.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';
import 'package:triptel/features/esims/data/my_esims_api.dart';
import 'package:triptel/features/esims/presentation/my_esims_screen.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';
import 'package:triptel/features/wallet/data/models/manual_deposit.dart';
import 'package:triptel/features/wallet/data/models/topup_checkout.dart';
import 'package:triptel/features/wallet/data/models/wallet.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';
import 'package:triptel/features/wallet/presentation/wallet_screen.dart';
import 'package:triptel/main.dart';
import 'package:triptel/core/i18n/language_providers.dart';
import '../features/auth/secure_storage_test_mock.dart';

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

Future<void> _pumpApp(WidgetTester tester, {bool rtl = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...skipWelcome,
        if (rtl) isRtlProvider.overrideWith((ref) async => true),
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

void main() {
  // FR-R04: these tests aren't about the first-launch welcome.
  setUp(() {
    SharedPreferences.setMockInitialValues({'onboarding.seen': true});
    // FR-F09/F10: Wallet and My eSIMs wait for auth to resolve.
    installFakeSecureStorage();
  });

  testWidgets('FR-004/FR-R03: the 5-tab shell starts on Home and switches tabs',
      (tester) async {
    await _pumpApp(tester);

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-Home')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-My eSIMs')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-Wallet')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-Support')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-Account')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-My eSIMs')));
    await tester.pumpAndSettle();
    expect(find.byType(MyEsimsScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-Wallet')));
    await tester.pumpAndSettle();
    expect(find.byType(WalletScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-Support')));
    await tester.pumpAndSettle();
    expect(find.byType(SupportHomeScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-Account')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-Home')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });
  group('FR-F16 floating navbar', () {
    testWidgets(
        'a rounded bar inset from the edges, with a selected pill '
        'that moves to the tapped tab', (tester) async {
      await _pumpApp(tester);
      final bar = find.byKey(const ValueKey('floating-navbar'));
      final deco = tester.widget<Container>(bar).decoration! as BoxDecoration;
      expect(deco.borderRadius, isNotNull);
      expect(deco.boxShadow, isNotEmpty);
      final screen = tester.getSize(find.byType(AppShell));
      final rect = tester.getRect(bar);
      expect(rect.left, greaterThan(0));
      expect(rect.right, lessThan(screen.width));

      final indicator = find.byKey(const ValueKey('navbar-indicator'));
      final homeX = tester.getRect(indicator).center.dx;
      expect(
          homeX,
          closeTo(
              tester.getCenter(find.byKey(const ValueKey('tab-Home'))).dx, 1));

      await tester.tap(find.byKey(const ValueKey('tab-Wallet')));
      // Mid-slide: the pill is between Home and Wallet (it animates).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final walletX =
          tester.getCenter(find.byKey(const ValueKey('tab-Wallet'))).dx;
      final midX = tester.getRect(indicator).center.dx;
      expect(midX, greaterThan(homeX + 1));
      expect(midX, lessThan(walletX - 1));
      await tester.pumpAndSettle();
      expect(tester.getRect(indicator).center.dx, closeTo(walletX, 1));
    });

    testWidgets('RTL: the pill follows the tab (Home is on the right)',
        (tester) async {
      await _pumpApp(tester, rtl: true);
      // appRouter is app-global: start from Home whatever ran before.
      await tester.tap(find.byKey(const ValueKey('tab-Home')));
      await tester.pumpAndSettle();
      final indicator = find.byKey(const ValueKey('navbar-indicator'));
      final home = tester.getCenter(find.byKey(const ValueKey('tab-Home')));
      expect(home.dx, greaterThan(400)); // really laid out right-to-left
      expect(tester.getRect(indicator).center.dx, closeTo(home.dx, 1));

      await tester.tap(find.byKey(const ValueKey('tab-Wallet')));
      await tester.pumpAndSettle();
      expect(
          tester.getRect(indicator).center.dx,
          closeTo(tester.getCenter(find.byKey(const ValueKey('tab-Wallet'))).dx,
              1));
    });

    testWidgets('fits five tabs on a 360 dp phone at text scale 1.3',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpApp(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('My eSIMs'), findsOneWidget);
    });
  });
}
