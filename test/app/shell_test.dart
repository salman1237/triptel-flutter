import 'package:curved_navigation_bar/curved_navigation_bar.dart';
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
import 'package:triptel/core/theme/tokens.dart';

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
    for (final t in ['Home', 'My eSIMs', 'Wallet', 'Support', 'Account']) {
      expect(find.byKey(ValueKey('tab-$t')), findsWidgets);
    }

    await tester.tap(_tab('My eSIMs'));
    await tester.pumpAndSettle();
    expect(find.byType(MyEsimsScreen), findsOneWidget);

    await tester.tap(_tab('Wallet'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletScreen), findsOneWidget);

    await tester.tap(_tab('Support'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportHomeScreen), findsOneWidget);

    await tester.tap(_tab('Account'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);

    await tester.tap(_tab('Home'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });
  group('FR-G16 swipe between tabs', () {
    int barIndex(WidgetTester tester) => tester
        .widget<CurvedNavigationBar>(
            find.byKey(const ValueKey('curved-navbar')))
        .index;

    Future<void> swipe(WidgetTester tester, {required bool left}) async {
      await tester.fling(find.byKey(const ValueKey('shell-pages')),
          Offset(left ? -400 : 400, 0), 1500);
      await tester.pumpAndSettle();
    }

    testWidgets(
        'swiping left/right moves to the next/previous tab and the '
        'navbar follows', (tester) async {
      await _pumpApp(tester);
      expect(barIndex(tester), 0);

      await swipe(tester, left: true);
      expect(barIndex(tester), 1);
      expect(find.byType(MyEsimsScreen), findsOneWidget);

      await swipe(tester, left: true);
      expect(barIndex(tester), 2);
      expect(find.byType(WalletScreen), findsOneWidget);

      await swipe(tester, left: false);
      expect(barIndex(tester), 1);

      // A swipe right on the first tab goes nowhere.
      await tester.tap(_tab('Home'));
      await tester.pumpAndSettle();
      await swipe(tester, left: false);
      expect(barIndex(tester), 0);
    });

    testWidgets(
        'a navbar tap jumps straight to the tab, then swiping '
        'continues from there', (tester) async {
      await _pumpApp(tester);
      await tester.tap(_tab('Account'));
      await tester.pumpAndSettle();
      expect(barIndex(tester), 4);
      expect(find.byType(AccountScreen), findsOneWidget);

      await swipe(tester, left: false);
      expect(barIndex(tester), 3);
      expect(find.byType(SupportHomeScreen), findsOneWidget);
    });

    testWidgets(
        'only the visible tab keeps its tickers running (videos '
        'pause off-screen)', (tester) async {
      await _pumpApp(tester);
      // The router outlives a test: start from Home so it has been built.
      await tester.tap(_tab('Home'));
      await tester.pumpAndSettle();
      await tester.tap(_tab('Wallet'));
      await tester.pumpAndSettle();
      final home = tester.element(find.byType(HomeScreen, skipOffstage: false));
      final wallet = tester.element(find.byType(WalletScreen));
      expect(TickerMode.of(home), isFalse);
      expect(TickerMode.of(wallet), isTrue);
    });
  });

  group('FR-G11 curved navbar', () {
    testWidgets(
        'the curved_navigation_bar package; the selected tab rises as a '
        'white icon in the purple circle, the others show their labels',
        (tester) async {
      await _pumpApp(tester);
      await tester.tap(_tab('Home'));
      await tester.pumpAndSettle();
      final bar = tester.widget<CurvedNavigationBar>(
          find.byKey(const ValueKey('curved-navbar')));
      expect(bar.items, hasLength(5));
      expect(bar.index, 0);
      expect(bar.buttonBackgroundColor, AppColors.primary);
      // Home is selected: no "Home" label in the bar, the others labelled.
      final inBar = find.descendant(
          of: find.byKey(const ValueKey('curved-navbar')),
          matching: find.byType(Text));
      final labels = tester.widgetList<Text>(inBar).map((t) => t.data).toSet();
      expect(labels, {'My eSIMs', 'Wallet', 'Support', 'Account'});

      await tester.tap(_tab('Wallet'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<CurvedNavigationBar>(
                  find.byKey(const ValueKey('curved-navbar')))
              .index,
          2);
      final after = tester.widgetList<Text>(inBar).map((t) => t.data).toSet();
      expect(after, {'Home', 'My eSIMs', 'Support', 'Account'});
    });

    testWidgets('each tab is a labelled, pressable button for screen readers',
        (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await tester.tap(_tab('Home'));
      await tester.pumpAndSettle();
      expect(
          tester.getSemantics(_tab('Support')),
          matchesSemantics(
              label: 'Support', isButton: true, hasTapAction: true));
      handle.dispose();
    });

    testWidgets('RTL: Home sits on the right', (tester) async {
      await _pumpApp(tester, rtl: true);
      await tester.tap(_tab('Home'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_tab('Home')).dx,
          greaterThan(tester.getCenter(_tab('Account')).dx));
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
      expect(find.text('My eSIMs'), findsWidgets);
    });
  });
}

/// The tappable row item for [label]. The package also draws the selected
/// one inside its raised circle (no tap there), so the row's is the last.
Finder _tab(String label) => find.byKey(ValueKey('tab-$label')).last;
