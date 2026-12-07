import 'package:flutter/widgets.dart';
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
import '../features/auth/secure_storage_test_mock.dart';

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

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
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
}
