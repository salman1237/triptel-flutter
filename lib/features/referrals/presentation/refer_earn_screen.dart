import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/referral_terms.dart';
import '../application/referrals_providers.dart';
import '../data/models/referral_summary.dart';

const _eventLabels = {
  'JOINING': 'When a friend joins',
  'FIRST_PURCHASE': 'When their first eSIM is delivered',
};

/// FR-R14 (screenbook p12) layout: illustration, "Invite friends, earn
/// rewards!", the real reward terms ([referralTermsLine]; omitted when the
/// API states none), a code box with copy, "Share Invitation", and the
/// earnings / reward credit / friends-joined rows -- all amounts in the
/// display currency.
///
/// FR-801: refer & earn, Eskimo "Free data" card pattern (docs/design-
/// reference/10-rewards-referral.png) re-skinned in Triptel tokens. Code +
/// Invite (shares `share_url`), stats (promo balance/total earned/people
/// joined), how it works (per-event referrer/referred amounts -- API.md
/// §8's `NEW_MERCHANT` event is filtered out in the model, a merchant-only
/// feature out of scope for this customer app), referred people and
/// rewards lists, and (FR-802) a claim-a-referrer form shown only while
/// `can_claim` -- hidden once a referrer is already set.
class ReferEarnScreen extends ConsumerWidget {
  const ReferEarnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(referralSummaryProvider);

    return TriptelScaffold(
      key: const ValueKey('refer-earn-screen'),
      appBar: AppBar(
        centerTitle: true,
        title: Text('Refer & Earn', style: AppTypography.headline()),
      ),
      body: switch (summaryAsync) {
        AsyncData(:final value) => !value.isEnabled
            ? const Center(
                child: EmptyState(
                  icon: Icons.card_giftcard_outlined,
                  message: 'The referral programme isn\'t available right '
                      'now.',
                ),
              )
            : _ReferEarnBody(summary: value),
        AsyncError() => Center(
            child: ErrorState(
              message: "We couldn't load your referral details.",
              onRetry: () => ref.invalidate(referralSummaryProvider),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ReferEarnBody extends ConsumerStatefulWidget {
  const _ReferEarnBody({required this.summary});

  final ReferralSummary summary;

  @override
  ConsumerState<_ReferEarnBody> createState() => _ReferEarnBodyState();
}

class _ReferEarnBodyState extends ConsumerState<_ReferEarnBody> {
  final _claimController = TextEditingController();
  bool _claiming = false;

  @override
  void dispose() {
    _claimController.dispose();
    super.dispose();
  }

  Future<void> _claim() async {
    final code = _claimController.text.trim();
    if (code.length < 3 || code.length > 16) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter a code between 3 and 16 characters.')));
      return;
    }

    setState(() => _claiming = true);
    try {
      await ref.read(referralsApiProvider).claim(code);
      if (!mounted) return;
      _claimController.clear();
      ref.invalidate(referralSummaryProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Referrer claimed!')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Code copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final rate = ref.watch(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.watch(currencyPreferenceProvider).valueOrNull;
    String money(Money m) => rate == null || code == null
        ? ''
        : formatMoney(m, currencyCode: code, rateToBase: rate);
    final terms = referralTermsLine(summary.events, money);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: SpotIllustration(
              icon: Icons.groups_rounded,
              secondaryIcon: Icons.flight_rounded,
              size: 170,
            ),
          ),
          const SizedBox(height: 8),
          Text('Invite friends, earn rewards!',
              textAlign: TextAlign.center, style: AppTypography.title()),
          if (terms != null) ...[
            const SizedBox(height: 6),
            Text(terms,
                key: const ValueKey('refer-terms'),
                textAlign: TextAlign.center,
                style: AppTypography.body(color: AppColors.inkMuted)),
          ],
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 6, 12),
            decoration: BoxDecoration(
              color: AppColors.lilac100,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your referral code',
                          style: AppTypography.caption(color: AppColors.ink)),
                      Text(summary.code,
                          key: const ValueKey('refer-code-chip'),
                          style: AppTypography.title()),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('refer-copy-code'),
                  tooltip: 'Copy code',
                  onPressed: () => _copyCode(summary.code),
                  icon:
                      const Icon(Icons.copy_rounded, color: AppColors.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PillButton(
            key: const ValueKey('refer-invite-button'),
            label: 'Share Invitation',
            onPressed: () =>
                SharePlus.instance.share(ShareParams(text: summary.shareUrl)),
          ),
          const SizedBox(height: 20),
          IconTileGroup(
            children: [
              IconTileRow(
                key: const ValueKey('refer-earnings-row'),
                icon: Icons.savings_outlined,
                accent: AppColors.warning,
                title: 'Referral earnings',
                subtitle: money(summary.totalEarned),
                showChevron: false,
              ),
              IconTileRow(
                key: const ValueKey('refer-promo-row'),
                icon: Icons.card_giftcard,
                title: 'Reward credit',
                subtitle: money(summary.promoBalance),
                showChevron: false,
              ),
              IconTileRow(
                key: const ValueKey('refer-joined-row'),
                icon: Icons.people_outline,
                accent: AppColors.sky,
                title: 'Friends joined',
                subtitle: '${summary.referredCount}',
                showChevron: false,
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('How it works', style: AppTypography.headline()),
          const SizedBox(height: 8),
          // Only events that are switched on -- a disabled one pays nothing
          // (the web app hides them too).
          if (!summary.events.values.any((e) => e.enabled))
            const EmptyState(
              icon: Icons.card_giftcard_outlined,
              message: 'No referral rewards are running right now.',
            )
          else
            ListGroup(
              children: [
                for (final entry in summary.events.entries)
                  if (entry.value.enabled)
                    ListRow(
                      icon: Icons.card_giftcard_outlined,
                      title: _eventLabels[entry.key] ?? entry.key,
                      subtitle: 'You get ${money(entry.value.referrer)}'
                          ' · they get ${money(entry.value.referred)}',
                    ),
              ],
            ),
          if (summary.canClaim) ...[
            const SizedBox(height: 24),
            Text('Have a referral code?', style: AppTypography.headline()),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('refer-claim-code-field'),
              controller: _claimController,
              decoration: const InputDecoration(labelText: 'Referrer\'s code'),
            ),
            const SizedBox(height: 8),
            PillButton(
              key: const ValueKey('refer-claim-button'),
              label: 'Claim',
              fullWidth: false,
              onPressed: _claiming ? null : _claim,
            ),
          ],
          const SizedBox(height: 24),
          Text('Referred people (${summary.referred.length})',
              style: AppTypography.headline()),
          const SizedBox(height: 8),
          summary.referred.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: EmptyState(
                    icon: Icons.people_outline,
                    message: 'Nobody has joined with your code yet.',
                  ),
                )
              : ListGroup(
                  children: [
                    for (final person in summary.referred)
                      ListRow(
                        icon: Icons.person_outline,
                        title: person.username,
                        subtitle: DateFormat.yMMMd()
                            .format(person.joinedAt.toLocal()),
                      ),
                  ],
                ),
          const SizedBox(height: 24),
          Text('Rewards', style: AppTypography.headline()),
          const SizedBox(height: 8),
          summary.rewards.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: 'No rewards yet.',
                  ),
                )
              : ListGroup(
                  children: [
                    for (final reward in summary.rewards)
                      ListRow(
                        icon: Icons.stars_outlined,
                        title: '${money(reward.amount)} '
                            '· ${reward.referredUsername}',
                        subtitle: '${reward.status} · '
                            '${DateFormat.yMMMd().format(reward.createdAt.toLocal())}',
                      ),
                  ],
                ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
