import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../auth/presentation/guest_prompt.dart';
import '../../referrals/application/referrals_providers.dart';
import '../application/wallet_balance.dart';
import '../application/wallet_providers.dart';
import '../data/models/wallet.dart';

/// FR-601 / FR-R12 (screenbook p10): wallet overview from
/// `/wallets/my-wallets`.
/// Main balance card (DEFAULT) with a show/hide eye and a "Top Up" pill,
/// the Reward Credit card (REWARD, not withdrawable), Commission only when
/// > 0 (customers only earn it as partners, API.md §5), quick actions Top Up
/// · Withdraw · History · Rewards (→ Refer & Earn), and rows for payout
/// accounts (FR-702) and referral earnings (FR-801's real `total_earned`).
/// No top-up bonus banner -- there's no campaign data behind one.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  /// Session-only: hiding the balance is a glance-privacy toggle, not a
  /// setting.
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    // FR-F09: signed out = a guest prompt, never a wallet load error (the
    // wallet call would only 401).
    final auth = ref.watch(authNotifierProvider);
    if (!auth.hasValue && auth.isLoading) {
      // Don't fire the signed-in call before we know who's here.
      return const Scaffold(
        key: ValueKey('wallet-tab'),
        backgroundColor: AppColors.lilac50,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (auth.hasValue && auth.value is! AuthAuthenticated) {
      return const Scaffold(
        key: ValueKey('wallet-tab'),
        backgroundColor: AppColors.lilac50,
        body: SafeArea(bottom: false, child: WalletGuestPrompt()),
      );
    }
    final walletsAsync = ref.watch(myWalletsProvider);
    final rate = ref.watch(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.watch(currencyPreferenceProvider).valueOrNull;
    String money(Money amount) => rate == null || code == null
        ? ''
        : formatMoney(amount, currencyCode: code, rateToBase: rate);

    return Scaffold(
      key: const ValueKey('wallet-tab'),
      backgroundColor: AppColors.lilac50,
      body: SafeArea(
        bottom: false,
        child: switch (walletsAsync) {
          AsyncData(:final value) => RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(myWalletsProvider);
                ref.invalidate(referralSummaryProvider);
                try {
                  await ref.read(myWalletsProvider.future);
                } catch (_) {
                  // The screen shows the ErrorState; nothing to rethrow.
                }
              },
              child: _Body(
                wallets: value,
                money: money,
                hidden: _hidden,
                onToggleHidden: () => setState(() => _hidden = !_hidden),
              ),
            ),
          AsyncError() => Center(
              child: ErrorState(
                message: "We couldn't load your wallet.",
                onRetry: () => ref.invalidate(myWalletsProvider),
              ),
            ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.wallets,
    required this.money,
    required this.hidden,
    required this.onToggleHidden,
  });

  final List<Wallet> wallets;
  final String Function(Money) money;
  final bool hidden;
  final VoidCallback onToggleHidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final commission = walletBalance(wallets, 'COMMISSION');
    final earned = ref.watch(referralSummaryProvider).valueOrNull?.totalEarned;
    String shown(Money amount) => hidden ? '••••••' : money(amount);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 16, AppSpacing.gutter, AppSpacing.gutter),
      children: [
        Text('Wallet', style: AppTypography.title()),
        const SizedBox(height: 16),
        _MainBalanceCard(
          amountText: shown(walletBalance(wallets, 'DEFAULT')),
          hidden: hidden,
          onToggleHidden: onToggleHidden,
          onTopUp: () => context.push('/wallet/topup'),
        ),
        const SizedBox(height: 12),
        _RewardCard(
          amountText: shown(walletBalance(wallets, 'REWARD')),
          onTap: () => context.push('/refer'),
        ),
        if (commission.eurCents > 0) ...[
          const SizedBox(height: 12),
          IconTileGroup(
            children: [
              IconTileRow(
                key: const ValueKey('wallet-commission-row'),
                icon: Icons.handshake_outlined,
                accent: AppColors.success,
                title: 'Commission',
                subtitle: shown(commission),
                showChevron: false,
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _QuickAction(
              key: const ValueKey('wallet-topup-button'),
              icon: Icons.add_circle_outline,
              label: 'Top Up',
              onTap: () => context.push('/wallet/topup'),
            ),
            _QuickAction(
              key: const ValueKey('wallet-withdraw-button'),
              icon: Icons.file_upload_outlined,
              label: 'Withdraw',
              onTap: () => context.push('/wallet/withdraw'),
            ),
            _QuickAction(
              key: const ValueKey('wallet-view-history-button'),
              icon: Icons.history,
              label: 'History',
              onTap: () => context.push('/wallet/history'),
            ),
            _QuickAction(
              key: const ValueKey('wallet-refer-button'),
              icon: Icons.card_giftcard,
              label: 'Rewards',
              onTap: () => context.push('/refer'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        IconTileGroup(
          children: [
            IconTileRow(
              key: const ValueKey('wallet-payout-accounts-row'),
              icon: Icons.account_balance_outlined,
              title: 'Payout accounts',
              subtitle: 'Bank and mobile wallets for withdrawals',
              onTap: () => context.push('/wallet/withdraw/accounts'),
            ),
            IconTileRow(
              key: const ValueKey('wallet-referral-earnings-row'),
              icon: Icons.groups_outlined,
              accent: AppColors.warning,
              title: 'Referral earnings',
              // FR-801's real lifetime total; nothing shown until it loads.
              subtitle: earned == null ? null : '${shown(earned)} earned',
              onTap: () => context.push('/refer'),
            ),
          ],
        ),
      ],
    );
  }
}

class _MainBalanceCard extends StatelessWidget {
  const _MainBalanceCard({
    required this.amountText,
    required this.hidden,
    required this.onToggleHidden,
    required this.onTopUp,
  });

  final String amountText;
  final bool hidden;
  final VoidCallback onToggleHidden;
  final VoidCallback onTopUp;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('wallet-balance-card'),
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryBright],
        ),
        boxShadow: const [appCardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Main Balance',
                    style: AppTypography.body(color: AppColors.surface)),
              ),
              IconButton(
                key: const ValueKey('wallet-balance-eye'),
                tooltip: hidden ? 'Show balance' : 'Hide balance',
                onPressed: onToggleHidden,
                icon: Icon(
                    hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppColors.surface),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(amountText,
                      semanticsLabel: hidden ? 'Balance hidden' : null,
                      key: const ValueKey('wallet-main-balance'),
                      style: AppTypography.bigNumber(color: AppColors.surface)),
                ),
              ),
              const SizedBox(width: 12),
              // Its own button node, at least 48 dp tall (NFR).
              Semantics(
                button: true,
                container: true,
                child: Material(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: InkWell(
                    key: const ValueKey('wallet-card-topup'),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    onTap: onTopUp,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text('Top Up',
                              style: AppTypography.label(
                                  color: AppColors.primary)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({required this.amountText, required this.onTap});

  final String amountText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('wallet-reward-card'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            gradient: const LinearGradient(
              colors: [AppColors.rewardStart, AppColors.rewardEnd],
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.card_giftcard,
                  size: 32, color: AppColors.warning),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reward Credit', style: AppTypography.label()),
                    Text(amountText,
                        key: const ValueKey('wallet-reward-balance'),
                        style: AppTypography.headline()),
                    Text('Not withdrawable -- spend it on eSIMs',
                        style: AppTypography.caption(color: AppColors.ink)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // onTap keeps the action on the merged node, so TalkBack / Switch
    // Access can activate it (excludeSemantics alone dropped it).
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 72,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: AppColors.lilac100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: AppColors.primary),
                ),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption(color: AppColors.ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// FR-F09: the signed-out Wallet -- what an account's wallet gives, all
/// real: wallet balance to pay for eSIMs (FR-601), referral reward credit
/// (FR-801), and the full history (FR-603).
class WalletGuestPrompt extends StatelessWidget {
  const WalletGuestPrompt({super.key});

  @override
  Widget build(BuildContext context) {
    return const GuestPrompt(
      key: ValueKey('wallet-guest'),
      icon: Icons.account_balance_wallet_outlined,
      secondaryIcon: Icons.card_giftcard_rounded,
      title: 'Your Triptel wallet',
      message: 'Create an account to keep a balance for your trips and '
          'earn rewards.',
      benefits: [
        (
          icon: Icons.bolt_rounded,
          accent: AppColors.primary,
          text: 'Top up once, then pay for eSIMs with your balance',
        ),
        (
          icon: Icons.card_giftcard_rounded,
          accent: AppColors.promo,
          text: 'Earn reward credit when friends join with your code',
        ),
        (
          icon: Icons.receipt_long_rounded,
          accent: AppColors.sky,
          text: 'See every top-up, purchase and reward in one history',
        ),
      ],
    );
  }
}
