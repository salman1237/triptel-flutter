import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/referrals/application/referrals_providers.dart';
import 'package:triptel/features/referrals/data/models/referral_summary.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';
import 'package:triptel/features/wallet/data/models/manual_deposit.dart';
import 'package:triptel/features/wallet/data/models/topup_checkout.dart';
import 'package:triptel/features/wallet/data/models/wallet.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';
import 'package:triptel/features/wallet/presentation/wallet_screen.dart';
import '../auth/signed_in_override.dart';

class _FixedCurrency extends CurrencyPreferenceNotifier {
  @override
  Future<String> build() async => 'EUR';
}

class _FakeWalletsApi implements WalletsApi {
  _FakeWalletsApi(this._result);
  final Object _result; // List<Wallet> or Exception.
  var calls = 0;

  @override
  Future<List<Wallet>> getMyWallets() async {
    calls++;
    final r = _result;
    if (r is Exception) throw r;
    return r as List<Wallet>;
  }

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

const _summary = ReferralSummary(
  code: 'ALICE1',
  isEnabled: true,
  events: {},
  promoBalance: Money(0),
  totalEarned: Money(1200),
  referredCount: 3,
  referred: [],
  rewards: [],
  shareUrl: 'https://triptel.co/r/ALICE1',
  canClaim: false,
);

var _referralFetches = 0;

Widget _app(Object result,
        {_FakeWalletsApi? api, bool referralFails = false}) =>
    ProviderScope(
      overrides: [
        signedInOverride(),
        walletsApiProvider.overrideWithValue(api ?? _FakeWalletsApi(result)),
        selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
        currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
        referralSummaryProvider.overrideWith((ref) async {
          _referralFetches++;
          if (referralFails) throw Exception('network error');
          return _summary;
        }),
      ],
      child: MaterialApp.router(routerConfig: _testRouter()),
    );

GoRouter _testRouter() => GoRouter(routes: [
      GoRoute(path: '/', builder: (context, state) => const WalletScreen()),
      for (final (path, label) in [
        ('/wallet/topup', 'topup-screen-placeholder'),
        ('/wallet/withdraw', 'withdraw-screen-placeholder'),
        ('/wallet/history', 'history-screen-placeholder'),
        ('/wallet/withdraw/accounts', 'payout-accounts-placeholder'),
        ('/refer', 'refer-screen-placeholder'),
      ])
        GoRoute(
          path: path,
          builder: (context, state) => Scaffold(body: Text(label)),
        ),
    ]);

const _basic = [
  Wallet(walletType: 'DEFAULT', balance: Money(53370), isFrozen: false),
  Wallet(walletType: 'REWARD', balance: Money(1250), isFrozen: false),
];

Future<void> _tapAndExpect(
    WidgetTester tester, String key, String placeholder) async {
  await tester.pumpWidget(_app(_basic));
  await tester.pumpAndSettle();
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(find.text(placeholder), findsOneWidget);
}

void main() {
  testWidgets(
      'FR-R12: the main card shows the real DEFAULT balance; the reward card '
      'shows REWARD as not withdrawable', (tester) async {
    await tester.pumpWidget(_app(_basic));
    await tester.pumpAndSettle();

    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('wallet-main-balance')))
            .data,
        '€533.70');
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('wallet-reward-balance')))
            .data,
        '€12.50');
    expect(find.textContaining('Not withdrawable'), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-commission-row')), findsNothing);
  });

  testWidgets('Commission is shown only when its balance is > 0',
      (tester) async {
    await tester.pumpWidget(_app(const [
      Wallet(walletType: 'DEFAULT', balance: Money(10000), isFrozen: false),
      Wallet(walletType: 'COMMISSION', balance: Money(2500), isFrozen: false),
    ]));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wallet-commission-row')), findsOneWidget);
    expect(find.text('€25.00'), findsOneWidget);
  });

  testWidgets('a zero COMMISSION wallet is treated the same as having none',
      (tester) async {
    await tester.pumpWidget(_app(const [
      Wallet(walletType: 'DEFAULT', balance: Money(100), isFrozen: false),
      Wallet(walletType: 'COMMISSION', balance: Money(0), isFrozen: false),
    ]));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wallet-commission-row')), findsNothing);
  });

  testWidgets('no wallets yet shows zero balances, not an error',
      (tester) async {
    await tester.pumpWidget(_app(const <Wallet>[]));
    await tester.pumpAndSettle();

    expect(find.text('€0.00'), findsAtLeastNWidgets(2));
  });

  testWidgets('FR-R12: the eye hides every amount and shows them again',
      (tester) async {
    await tester.pumpWidget(_app(_basic));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('wallet-balance-eye')));
    await tester.pumpAndSettle();
    expect(find.text('€533.70'), findsNothing);
    expect(find.text('€12.50'), findsNothing);
    expect(find.textContaining('€12.00'), findsNothing); // referral earnings
    expect(find.text('••••••'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('wallet-balance-eye')));
    await tester.pumpAndSettle();
    expect(find.text('€533.70'), findsOneWidget);
  });

  testWidgets('FR-R12: referral earnings show FR-801\'s real total',
      (tester) async {
    await tester.pumpWidget(_app(_basic));
    await tester.pumpAndSettle();
    expect(find.text('€12.00 earned'), findsOneWidget);
  });

  testWidgets('FR-R12: a failed referral load just omits the figure',
      (tester) async {
    await tester.pumpWidget(_app(_basic, referralFails: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('wallet-referral-earnings-row')),
        findsOneWidget);
    expect(find.textContaining('earned'), findsNothing);
  });

  testWidgets('the card "Top Up" pill opens the real top-up screen (FR-603)',
      (tester) async {
    await _tapAndExpect(
        tester, 'wallet-card-topup', 'topup-screen-placeholder');
  });

  testWidgets('quick action Top Up opens top-up', (tester) async {
    await _tapAndExpect(
        tester, 'wallet-topup-button', 'topup-screen-placeholder');
  });

  testWidgets('quick action Withdraw opens the withdraw screen (FR-702)',
      (tester) async {
    await _tapAndExpect(
        tester, 'wallet-withdraw-button', 'withdraw-screen-placeholder');
  });

  testWidgets('quick action History opens the ledger', (tester) async {
    await _tapAndExpect(
        tester, 'wallet-view-history-button', 'history-screen-placeholder');
  });

  testWidgets('quick action Rewards opens Refer & Earn (no "coming soon")',
      (tester) async {
    await _tapAndExpect(
        tester, 'wallet-refer-button', 'refer-screen-placeholder');
  });

  testWidgets('the payout accounts row opens FR-701/702 accounts',
      (tester) async {
    await _tapAndExpect(
        tester, 'wallet-payout-accounts-row', 'payout-accounts-placeholder');
  });

  testWidgets('a load error shows ErrorState, and Retry fetches again',
      (tester) async {
    final api = _FakeWalletsApi(Exception('network error'));
    await tester.pumpWidget(_app(const [], api: api));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsOneWidget);
    final before = api.calls;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(api.calls, greaterThan(before));
  });

  group('FR-R12 review', () {
    testWidgets('the eye also hides Commission -- no amount left on screen',
        (tester) async {
      await tester.pumpWidget(_app(const [
        Wallet(walletType: 'DEFAULT', balance: Money(10000), isFrozen: false),
        Wallet(walletType: 'REWARD', balance: Money(500), isFrozen: false),
        Wallet(walletType: 'COMMISSION', balance: Money(2500), isFrozen: false),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('wallet-balance-eye')));
      await tester.pumpAndSettle();
      expect(find.textContaining('€'), findsNothing);
    });

    testWidgets('the reward card opens Refer & Earn', (tester) async {
      await _tapAndExpect(
          tester, 'wallet-reward-card', 'refer-screen-placeholder');
    });

    testWidgets('the Referral earnings row opens Refer & Earn', (tester) async {
      await _tapAndExpect(
          tester, 'wallet-referral-earnings-row', 'refer-screen-placeholder');
    });

    testWidgets('pull to refresh re-fetches the wallets and referral total',
        (tester) async {
      final api = _FakeWalletsApi(_basic);
      await tester.pumpWidget(_app(const [], api: api));
      await tester.pumpAndSettle();
      final walletCalls = api.calls;
      final referralCalls = _referralFetches;

      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(api.calls, greaterThan(walletCalls));
      expect(_referralFetches, greaterThan(referralCalls));
      expect(find.text('€533.70'), findsOneWidget);
    });

    testWidgets('quick actions are activatable buttons for screen readers',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(_basic));
      await tester.pumpAndSettle();
      for (final (key, label) in [
        ('wallet-topup-button', 'Top Up'),
        ('wallet-withdraw-button', 'Withdraw'),
        ('wallet-view-history-button', 'History'),
        ('wallet-refer-button', 'Rewards'),
      ]) {
        expect(tester.getSemantics(find.byKey(ValueKey(key))),
            matchesSemantics(isButton: true, hasTapAction: true, label: label));
      }
      handle.dispose();
    });

    testWidgets('the card "Top Up" pill is >= 48 dp and its own button',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(_basic));
      await tester.pumpAndSettle();
      final pill = find.byKey(const ValueKey('wallet-card-topup'));
      expect(tester.getSize(pill).height, greaterThanOrEqualTo(48));
      final node = tester.getSemantics(pill);
      expect(node.label, 'Top Up');
      expect(node.hasFlag(SemanticsFlag.isButton), isTrue);
      handle.dispose();
    });
  });
}
