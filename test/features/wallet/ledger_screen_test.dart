import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/core/theme/tokens.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';
import 'package:triptel/features/wallet/data/models/manual_deposit.dart';
import 'package:triptel/features/wallet/data/models/topup_checkout.dart';
import 'package:triptel/features/wallet/data/models/wallet.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';
import 'package:triptel/features/wallet/presentation/ledger_screen.dart';

class _FixedCurrency extends CurrencyPreferenceNotifier {
  @override
  Future<String> build() async => 'EUR';
}

class _FakeWalletsApi implements WalletsApi {
  _FakeWalletsApi(this._entries);
  final List<LedgerEntry> _entries;
  final List<String?> walletTypeCalls = [];

  @override
  Future<List<Wallet>> getMyWallets() async => const [];

  @override
  Future<List<LedgerEntry>> getLedger(
      {String? walletType, int limit = 50}) async {
    walletTypeCalls.add(walletType);
    if (walletType == null) return _entries;
    return _entries.where((e) => e.referenceType == walletType).toList();
  }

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

LedgerEntry _entry({
  String txType = 'DEBIT',
  String referenceType = 'ORDER_PURCHASE',
  String? description = 'Purchase eSIM: Japan 1GB 7Days',
  DateTime? at,
  int cents = 500,
}) =>
    LedgerEntry(
      txType: txType,
      amount: Money(cents),
      balanceAfter: const Money(1000),
      referenceType: referenceType,
      description: description,
      createdAt: at ?? DateTime.utc(2026, 11, 1, 12),
    );

Widget _app(_FakeWalletsApi api) => ProviderScope(
      overrides: [
        walletsApiProvider.overrideWithValue(api),
        selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
        currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
      ],
      child: MaterialApp(home: LedgerScreen(clock: () => _now)),
    );

// Local noon on Dec 7 2026, so Today/Yesterday don't depend on the
// test machine's timezone.
final _now = DateTime(2026, 12, 7, 12);

void main() {
  testWidgets('a debit entry shows a red minus-signed amount and its label',
      (tester) async {
    await tester.pumpWidget(_app(_FakeWalletsApi([
      _entry(txType: 'DEBIT', referenceType: 'ORDER_PURCHASE'),
    ])));
    await tester.pumpAndSettle();

    expect(find.text('eSIM purchase'), findsOneWidget);
    final amount = tester.widget<Text>(find.text('-€5.00'));
    expect((amount.style!.color), AppColors.danger);
  });

  testWidgets('a credit entry shows a green plus-signed amount and its label',
      (tester) async {
    await tester.pumpWidget(_app(_FakeWalletsApi([
      _entry(
          txType: 'CREDIT',
          referenceType: 'REFUND',
          description: 'Refund: eSIM provisioning failed'),
    ])));
    await tester.pumpAndSettle();

    expect(
        find.descendant(
            of: find.byKey(const ValueKey('ledger-list')),
            matching: find.text('Refund')),
        findsOneWidget);
    final amount = tester.widget<Text>(find.text('+€5.00'));
    expect((amount.style!.color), AppColors.success);
  });

  testWidgets('an undocumented reference_type falls back to its raw value',
      (tester) async {
    await tester.pumpWidget(_app(_FakeWalletsApi([
      _entry(referenceType: 'SOME_NEW_TYPE', description: null),
    ])));
    await tester.pumpAndSettle();

    expect(find.text('SOME_NEW_TYPE'), findsOneWidget);
  });

  testWidgets('no transactions yet shows EmptyState, not an error',
      (tester) async {
    await tester.pumpWidget(_app(_FakeWalletsApi(const [])));
    await tester.pumpAndSettle();

    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets(
      'FR-R13: type chips -- All, Purchase, Top Up, Reward always; others only '
      'when present -- filter client-side', (tester) async {
    final api = _FakeWalletsApi([
      _entry(referenceType: 'ORDER_PURCHASE', description: 'p'),
      _entry(
          txType: 'CREDIT', referenceType: 'DEPOSIT_GATEWAY', description: 't'),
      _entry(txType: 'CREDIT', referenceType: 'REFUND', description: 'r'),
    ]);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    for (final chip in ['All', 'Purchase', 'Top Up', 'Reward', 'Refund']) {
      expect(find.byKey(ValueKey('filter-chip-$chip')), findsOneWidget);
    }
    // No withdrawal/commission entries: no such chips.
    expect(find.byKey(const ValueKey('filter-chip-Withdrawal')), findsNothing);
    expect(find.byKey(const ValueKey('filter-chip-Commission')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Top Up')));
    await tester.pumpAndSettle();
    expect(find.text('Wallet top-up'), findsOneWidget);
    expect(find.text('eSIM purchase'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('ledger-list')),
            matching: find.text('Refund')),
        findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Reward')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No reward transactions'), findsOneWidget);
    // One fetch of everything; filtering never re-fetches.
    expect(api.walletTypeCalls, [null]);
  });

  testWidgets(
      'FR-R13: groups Today / Yesterday / date, newest first, with '
      'times', (tester) async {
    await tester.pumpWidget(_app(_FakeWalletsApi([
      _entry(description: 'old', at: DateTime(2026, 12, 1, 9, 5)),
      _entry(description: 'today', at: DateTime(2026, 12, 7, 10, 24)),
      _entry(description: 'yesterday', at: DateTime(2026, 12, 6, 18, 0)),
    ])));
    await tester.pumpAndSettle();

    final today = tester.getTopLeft(find.text('Today')).dy;
    final yesterday = tester.getTopLeft(find.text('Yesterday')).dy;
    final older = tester.getTopLeft(find.text('Dec 1, 2026')).dy;
    expect(today, lessThan(yesterday));
    expect(yesterday, lessThan(older));
    // Time only for today; month-day + time for older days. (intl puts a
    // narrow no-break space before AM/PM, so match the digits.)
    expect(find.textContaining('10:24'), findsOneWidget);
    expect(find.textContaining('Dec 7'), findsNothing);
    expect(find.textContaining('Dec 1 9:05'), findsOneWidget);
  });

  testWidgets('a load error shows ErrorState with a working retry',
      (tester) async {
    final container = ProviderContainer(overrides: [
      ledgerProvider.overrideWith((ref) async => throw Exception('network')),
      selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
      currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: LedgerScreen(clock: () => _now)),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsOneWidget);
  });

  group('FR-R13 review', () {
    testWidgets('the tapped chip is the selected one', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(_FakeWalletsApi([_entry()])));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-chip-Top Up')));
      await tester.pumpAndSettle();
      expect(
          tester
              .getSemantics(find.byKey(const ValueKey('filter-chip-Top Up')))
              .hasFlag(SemanticsFlag.isSelected),
          isTrue);
      expect(
          tester
              .getSemantics(find.byKey(const ValueKey('filter-chip-All')))
              .hasFlag(SemanticsFlag.isSelected),
          isFalse);
      handle.dispose();
    });

    testWidgets('each type has its own icon, and the description shows',
        (tester) async {
      await tester.pumpWidget(_app(_FakeWalletsApi([
        _entry(
            referenceType: 'ORDER_PURCHASE', description: 'Purchase eSIM: X'),
        _entry(
            txType: 'CREDIT',
            referenceType: 'REWARD_EARNED',
            description: 'Referral reward'),
      ])));
      await tester.pumpAndSettle();
      expect(
          find.byKey(
              ValueKey('ledger-icon-${Icons.sim_card_outlined.codePoint}')),
          findsOneWidget);
      expect(
          find.byKey(ValueKey('ledger-icon-${Icons.card_giftcard.codePoint}')),
          findsOneWidget);
      expect(find.text('Purchase eSIM: X'), findsOneWidget);
      expect(find.text('Referral reward'), findsOneWidget);
    });

    testWidgets(
        'at the fetch cap the screen says only the latest entries are shown',
        (tester) async {
      await tester.pumpWidget(_app(_FakeWalletsApi([
        for (var i = 0; i < ledgerPageSize; i++)
          _entry(description: 'p$i', at: DateTime(2026, 12, 7, 11, 0, i)),
      ])));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-chip-Reward')));
      await tester.pumpAndSettle();
      expect(
          find.text('No reward transactions in your latest '
              '$ledgerPageSize.'),
          findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('filter-chip-All')));
      await tester.pumpAndSettle();
      expect(find.text('Showing your latest $ledgerPageSize transactions.'),
          findsOneWidget);
    });

    testWidgets('below the cap there is no cap note', (tester) async {
      await tester.pumpWidget(_app(_FakeWalletsApi([_entry()])));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ledger-cap-note')), findsNothing);
    });

    testWidgets('Retry after an error fetches again', (tester) async {
      var calls = 0;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ledgerProvider.overrideWith((ref) async {
            calls++;
            throw Exception('network');
          }),
          selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
          currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
        ],
        child: MaterialApp(home: LedgerScreen(clock: () => _now)),
      ));
      await tester.pumpAndSettle();
      final before = calls;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(calls, greaterThan(before));
    });
  });
}
