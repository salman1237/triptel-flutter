import 'package:intl/intl.dart';

import '../data/models/ledger_entry.dart';

/// FR-R13 (screenbook p11): ledger filter chips, grouped from the API's
/// real `reference_type` values (API.md §5). Purchase / Top Up / Reward are
/// always offered (p11); the rest appear only when such entries exist.
enum LedgerCategory {
  purchase('Purchase'),
  topUp('Top Up'),
  reward('Reward'),
  refund('Refund'),
  withdrawal('Withdrawal'),
  commission('Commission'),
  adjustment('Adjustment'),
  other('Other');

  const LedgerCategory(this.label);
  final String label;
}

const _alwaysShown = [
  LedgerCategory.purchase,
  LedgerCategory.topUp,
  LedgerCategory.reward,
];

LedgerCategory ledgerCategory(String referenceType) => switch (referenceType) {
      'ORDER_PURCHASE' || 'ESIM_TOPUP_PURCHASE' => LedgerCategory.purchase,
      'DEPOSIT_GATEWAY' || 'DEPOSIT_MANUAL' => LedgerCategory.topUp,
      'REWARD_EARNED' || 'REWARD_REVERSED' => LedgerCategory.reward,
      'REFUND' => LedgerCategory.refund,
      'WITHDRAWAL_HOLD' || 'WITHDRAWAL_REVERSED' => LedgerCategory.withdrawal,
      'COMMISSION_EARNED' ||
      'COMMISSION_TRANSFER' ||
      'AGENT_COMMISSION_EARNED' =>
        LedgerCategory.commission,
      'ADMIN_ADJUSTMENT' => LedgerCategory.adjustment,
      _ => LedgerCategory.other,
    };

/// The chips after "All": p11's three, then any other category that
/// actually occurs in [entries], in enum order.
List<LedgerCategory> ledgerFilterChips(List<LedgerEntry> entries) {
  final present = {for (final e in entries) ledgerCategory(e.referenceType)};
  return [
    ..._alwaysShown,
    for (final c in LedgerCategory.values)
      if (!_alwaysShown.contains(c) && present.contains(c)) c,
  ];
}

/// Newest-first entries grouped by local calendar day: "Today",
/// "Yesterday", else "Jan 19, 2026".
List<({String label, List<LedgerEntry> entries})> groupLedgerByDay(
    List<LedgerEntry> entries, DateTime now) {
  final sorted = [...entries]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  // Calendar days compared as UTC dates, so a DST shift can't turn
  // "yesterday" into 23 hours and "Today".
  final n = now.toLocal();
  final today = DateTime.utc(n.year, n.month, n.day);
  final groups = <({String label, List<LedgerEntry> entries})>[];
  String? currentLabel;
  for (final e in sorted) {
    final local = e.createdAt.toLocal();
    final day = DateTime.utc(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final label = diff == 0
        ? 'Today'
        : diff == 1
            ? 'Yesterday'
            : DateFormat.yMMMd().format(day);
    if (label != currentLabel) {
      groups.add((label: label, entries: <LedgerEntry>[]));
      currentLabel = label;
    }
    groups.last.entries.add(e);
  }
  return groups;
}
