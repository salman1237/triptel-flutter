import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/ledger_shape.dart';
import '../application/wallet_providers.dart';
import '../data/models/ledger_entry.dart';

/// FR-602 / FR-R13 (screenbook p11): transactions from `GET
/// /wallets/ledger`. FilterChips by real entry type (All · Purchase · Top
/// Up · Reward, plus any other type present -- [ledgerFilterChips]),
/// grouped Today / Yesterday / date, each row with a type icon, FR-602's
/// human label, the description, a signed amount (+success / −danger) and
/// the time. (FR-602's Main/Reward/Commission wallet filter is superseded:
/// the type chips cover the same ground for a customer.)
class LedgerScreen extends ConsumerStatefulWidget {
  const LedgerScreen({super.key, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  @override
  ConsumerState<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends ConsumerState<LedgerScreen> {
  /// Null = "All".
  LedgerCategory? _category;

  @override
  Widget build(BuildContext context) {
    final ledgerAsync = ref.watch(ledgerProvider);
    final rate = ref.watch(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.watch(currencyPreferenceProvider).valueOrNull;
    String amountText(Money amount) => rate == null || code == null
        ? ''
        : formatMoney(amount, currencyCode: code, rateToBase: rate);

    return Scaffold(
      key: const ValueKey('ledger-screen'),
      backgroundColor: AppColors.lilac50,
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text('Transactions', style: AppTypography.headline()),
      ),
      body: switch (ledgerAsync) {
        AsyncData(:final value) when value.isEmpty => const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.gutter),
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                message: 'No transactions yet. Wallet activity will show '
                    'up here.',
              ),
            ),
          ),
        AsyncData(:final value) => _Body(
            entries: value,
            category: _category,
            now: widget._clock(),
            amountText: amountText,
            onCategoryChanged: (c) => setState(() => _category = c),
            onRefresh: () async {
              ref.invalidate(ledgerProvider);
              try {
                await ref.read(ledgerProvider.future);
              } catch (_) {
                // The ErrorState takes over; nothing to rethrow.
              }
            },
          ),
        AsyncError() => Center(
            child: ErrorState(
              message: "We couldn't load your transaction history.",
              onRetry: () => ref.invalidate(ledgerProvider),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.entries,
    required this.category,
    required this.now,
    required this.amountText,
    required this.onCategoryChanged,
    required this.onRefresh,
  });

  final List<LedgerEntry> entries;
  final LedgerCategory? category;
  final DateTime now;
  final String Function(Money) amountText;
  final ValueChanged<LedgerCategory?> onCategoryChanged;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final chips = ledgerFilterChips(entries);
    final shown = category == null
        ? entries
        : entries
            .where((e) => ledgerCategory(e.referenceType) == category)
            .toList();
    final groups = groupLedgerByDay(shown, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        FilterChips(
          key: const ValueKey('ledger-filter'),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          options: ['All', for (final c in chips) c.label],
          selectedIndex: category == null ? 0 : chips.indexOf(category!) + 1,
          onChanged: (i) => onCategoryChanged(i == 0 ? null : chips[i - 1]),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: groups.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(AppSpacing.gutter),
                    children: [
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        message: entries.length >= ledgerPageSize
                            ? 'No ${category!.label.toLowerCase()} '
                                'transactions in your latest '
                                '$ledgerPageSize.'
                            : 'No ${category!.label.toLowerCase()} '
                                'transactions yet.',
                      ),
                    ],
                  )
                : ListView(
                    key: const ValueKey('ledger-list'),
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.gutter, 0, AppSpacing.gutter, 24),
                    children: [
                      // Older entries exist past the cap: say so up front, so a
                      // filtered view isn't mistaken for the whole history.
                      if (entries.length >= ledgerPageSize)
                        Padding(
                          key: const ValueKey('ledger-cap-note'),
                          padding: const EdgeInsets.only(top: 4, bottom: 4),
                          child: Text(
                            'Showing your latest $ledgerPageSize transactions.',
                            textAlign: TextAlign.center,
                            style: AppTypography.caption(
                                color: AppColors.inkMuted),
                          ),
                        ),
                      for (final g in groups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                          child: Text(g.label,
                              key: ValueKey('ledger-group-${g.label}'),
                              style: AppTypography.label()),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            boxShadow: const [appCardShadow],
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < g.entries.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                      height: 1,
                                      indent: 70,
                                      color: AppColors.line),
                                _LedgerRow(
                                  entry: g.entries[i],
                                  amountText: amountText,
                                  timeOnly: g.label == 'Today' ||
                                      g.label == 'Yesterday',
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

({IconData icon, Color accent}) _iconFor(LedgerCategory c) => switch (c) {
      LedgerCategory.purchase => (
          icon: Icons.sim_card_outlined,
          accent: AppColors.primary
        ),
      LedgerCategory.topUp => (
          icon: Icons.account_balance_wallet_outlined,
          accent: AppColors.success
        ),
      LedgerCategory.reward => (
          icon: Icons.card_giftcard,
          accent: AppColors.warning
        ),
      LedgerCategory.refund => (
          icon: Icons.undo_rounded,
          accent: AppColors.sky
        ),
      LedgerCategory.withdrawal => (
          icon: Icons.file_upload_outlined,
          accent: AppColors.promo
        ),
      LedgerCategory.commission => (
          icon: Icons.handshake_outlined,
          accent: AppColors.success
        ),
      LedgerCategory.adjustment => (
          icon: Icons.tune_rounded,
          accent: AppColors.inkMuted
        ),
      LedgerCategory.other => (
          icon: Icons.receipt_long_outlined,
          accent: AppColors.inkMuted
        ),
    };

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({
    required this.entry,
    required this.amountText,
    required this.timeOnly,
  });

  final LedgerEntry entry;
  final String Function(Money) amountText;
  final bool timeOnly;

  @override
  Widget build(BuildContext context) {
    final color = entry.isCredit ? AppColors.success : AppColors.danger;
    final sign = entry.isCredit ? '+' : '-';
    final visual = _iconFor(ledgerCategory(entry.referenceType));
    final local = entry.createdAt.toLocal();
    final when = timeOnly
        ? DateFormat.jm().format(local)
        : DateFormat.MMMd().add_jm().format(local);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TintedIcon(
              key: ValueKey('ledger-icon-${visual.icon.codePoint}'),
              icon: visual.icon,
              accent: visual.accent,
              size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ledgerReferenceLabel(entry.referenceType),
                    style: AppTypography.label()),
                if (entry.description != null && entry.description!.isNotEmpty)
                  Text(entry.description!,
                      style: AppTypography.caption(color: AppColors.inkMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$sign${amountText(entry.amount)}',
                  style: AppTypography.label(color: color)),
              const SizedBox(height: 2),
              Text(when,
                  style: AppTypography.caption(color: AppColors.inkMuted)),
            ],
          ),
        ],
      ),
    );
  }
}
