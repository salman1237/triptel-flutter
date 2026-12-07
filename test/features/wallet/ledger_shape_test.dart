import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/wallet/application/ledger_shape.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';

LedgerEntry _e(String type, DateTime at) => LedgerEntry(
      txType: 'DEBIT',
      amount: const Money(100),
      balanceAfter: const Money(0),
      referenceType: type,
      description: null,
      createdAt: at,
    );

void main() {
  test('FR-R13: every documented reference_type maps to a category', () {
    const documented = {
      'ORDER_PURCHASE': LedgerCategory.purchase,
      'ESIM_TOPUP_PURCHASE': LedgerCategory.purchase,
      'DEPOSIT_GATEWAY': LedgerCategory.topUp,
      'DEPOSIT_MANUAL': LedgerCategory.topUp,
      'REWARD_EARNED': LedgerCategory.reward,
      'REWARD_REVERSED': LedgerCategory.reward,
      'REFUND': LedgerCategory.refund,
      'WITHDRAWAL_HOLD': LedgerCategory.withdrawal,
      'WITHDRAWAL_REVERSED': LedgerCategory.withdrawal,
      'COMMISSION_EARNED': LedgerCategory.commission,
      'COMMISSION_TRANSFER': LedgerCategory.commission,
      'AGENT_COMMISSION_EARNED': LedgerCategory.commission,
      'ADMIN_ADJUSTMENT': LedgerCategory.adjustment,
    };
    documented.forEach((type, cat) => expect(ledgerCategory(type), cat));
    expect(ledgerCategory('SOMETHING_NEW'), LedgerCategory.other);
  });

  test('FR-R13: chips = Purchase, Top Up, Reward + present others, in order',
      () {
    final now = DateTime(2026, 12, 7);
    expect(ledgerFilterChips([]), [
      LedgerCategory.purchase,
      LedgerCategory.topUp,
      LedgerCategory.reward,
    ]);
    expect(
        ledgerFilterChips([
          _e('ADMIN_ADJUSTMENT', now),
          _e('WITHDRAWAL_HOLD', now),
          _e('ORDER_PURCHASE', now),
        ]),
        [
          LedgerCategory.purchase,
          LedgerCategory.topUp,
          LedgerCategory.reward,
          LedgerCategory.withdrawal,
          LedgerCategory.adjustment,
        ]);
  });

  test('FR-R13: day groups by local calendar day, newest first', () {
    final now = DateTime(2026, 12, 7, 0, 30); // just after midnight
    final groups = groupLedgerByDay([
      _e('A', DateTime(2026, 12, 6, 23, 50)), // 40 min ago: Yesterday
      _e('B', DateTime(2026, 12, 7, 0, 10)),
      _e('C', DateTime(2026, 11, 30, 12)),
    ], now);
    expect([for (final g in groups) g.label],
        ['Today', 'Yesterday', 'Nov 30, 2026']);
    expect(groups.first.entries.single.referenceType, 'B');
  });

  test('FR-R13: UTC timestamps from the API are grouped by the LOCAL day', () {
    final now = DateTime(2026, 12, 7, 12);
    final utc = DateTime.utc(2026, 12, 6, 20); // what the API sends
    final local = utc.toLocal();
    final today = DateTime.utc(now.year, now.month, now.day);
    final diff = today
        .difference(DateTime.utc(local.year, local.month, local.day))
        .inDays;
    final expected = diff == 0
        ? 'Today'
        : diff == 1
            ? 'Yesterday'
            : null;
    final label = groupLedgerByDay([_e('X', utc)], now).single.label;
    if (expected != null) {
      expect(label, expected);
    } else {
      expect(label, isNot(anyOf('Today', 'Yesterday')));
    }
    // And a UTC instant on the local "today" side of midnight lands in Today.
    final localNoon = DateTime(2026, 12, 7, 9).toUtc();
    expect(groupLedgerByDay([_e('Y', localNoon)], now).single.label, 'Today');
  });
}
