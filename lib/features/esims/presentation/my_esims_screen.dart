import '../../../core/format/day_count.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../auth/presentation/guest_prompt.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/data/models/country.dart';
import '../../guides/presentation/new_to_esim_sheet.dart';
import '../application/esim_card_details.dart';
import '../application/esim_card_shape.dart';
import '../application/esim_lifecycle_shape.dart';
import '../application/esim_status_providers.dart';
import '../application/esim_usage_shape.dart';
import '../application/my_esims_providers.dart';
import '../data/models/my_esim.dart';

/// FR-402 / FR-R09 (screenbook p06): `GET /orders/my-esims` as cards with
/// FilterChips **All · Active · Upcoming · Expired** (from the real dates,
/// [esimBucket]). Each card: flag + "{Country} eSIM" when the product title
/// matches a catalog country (else the plain title), "{data} · {days}
/// days", a status chip, and a footer ("Ready to install" / "{n} days
/// left" / "Expired on {date}"). No usage bar -- the list endpoint carries
/// no telemetry. Pull to refresh; empty state routes to Home.
class MyEsimsScreen extends ConsumerStatefulWidget {
  const MyEsimsScreen({super.key, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  @override
  ConsumerState<MyEsimsScreen> createState() => _MyEsimsScreenState();
}

class _MyEsimsScreenState extends ConsumerState<MyEsimsScreen> {
  /// Null = "All".
  EsimBucket? _bucket;

  Future<void> _refresh() async {
    // A failed country lookup only cost the flags -- retry it too.
    if (ref.read(allCountriesProvider).hasError) {
      ref.invalidate(allCountriesProvider);
    }
    // FR-F13: the cards' live dates and data left refresh too.
    final now = widget._clock();
    for (final e in ref.read(myEsimsProvider).valueOrNull ?? const <MyEsim>[]) {
      if (esimCardShowsDataLeft(e, now)) {
        ref.invalidate(esimStatusProvider(e.id));
      }
    }
    ref.invalidate(myEsimsProvider);
    await ref.read(myEsimsProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    // FR-F10: signed out = a guest prompt, never the load error (the list
    // call would only 401).
    final auth = ref.watch(authNotifierProvider);
    if (!auth.hasValue && auth.isLoading) {
      // Don't fire the signed-in call before we know who's here.
      return const Scaffold(
        key: ValueKey('my-esims-tab'),
        backgroundColor: AppColors.lilac50,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (auth.hasValue && auth.value is! AuthAuthenticated) {
      return const Scaffold(
        key: ValueKey('my-esims-tab'),
        backgroundColor: AppColors.lilac50,
        body: SafeArea(bottom: false, child: MyEsimsGuestPrompt()),
      );
    }
    final esimsAsync = ref.watch(myEsimsProvider);
    // Only for flags/names; a failure just means no flags.
    final countries =
        ref.watch(allCountriesProvider).valueOrNull ?? const <Country>[];
    final now = widget._clock();

    return Scaffold(
      key: const ValueKey('my-esims-tab'),
      backgroundColor: AppColors.lilac50,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter, 16, AppSpacing.gutter, 14),
              child: Text('My eSIMs', style: AppTypography.title()),
            ),
            Expanded(
              child: switch (esimsAsync) {
                AsyncData(:final value) when value.isEmpty => RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.6,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              EmptyState(
                                icon: Icons.sim_card_outlined,
                                message: "You haven't bought an eSIM yet -- "
                                    'explore destinations to get started.',
                                ctaLabel: 'Explore destinations',
                                onCtaPressed: () => context.go('/home'),
                              ),
                              PillButton(
                                key:
                                    const ValueKey('my-esims-new-to-esim-link'),
                                label: 'New to eSIM?',
                                variant: PillButtonVariant.text,
                                fullWidth: false,
                                onPressed: () => showNewToEsimSheet(context),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                AsyncData(:final value) => _List(
                    esims: value,
                    bucket: _bucket,
                    now: now,
                    countries: countries,
                    onBucketChanged: (b) => setState(() => _bucket = b),
                    onRefresh: _refresh,
                  ),
                AsyncError() => Center(
                    child: ErrorState(
                      message: "We couldn't load your eSIMs.",
                      onRetry: () => ref.invalidate(myEsimsProvider),
                    ),
                  ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List({
    required this.esims,
    required this.bucket,
    required this.now,
    required this.countries,
    required this.onBucketChanged,
    required this.onRefresh,
  });

  final List<MyEsim> esims;
  final EsimBucket? bucket;
  final DateTime now;
  final List<Country> countries;
  final ValueChanged<EsimBucket?> onBucketChanged;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // FR-405: an eSIM cancelled/revoked/expired at the supplier keeps
    // RELEASED in the list endpoint; the live status (already fetched for
    // running/upcoming cards, FR-F13) moves it to its real tab and chip.
    final effective = [
      for (final e in esims)
        if (esimCardShowsDataLeft(e, now))
          e.withStatus(effectiveEsimStatus(
              e.status,
              ref
                  .watch(esimStatusProvider(e.id))
                  .valueOrNull
                  ?.status
                  .supplierStatus))
        else
          e,
    ];
    final shown = bucket == null
        ? effective
        : effective.where((e) => esimBucket(e, now) == bucket).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterChips(
          key: const ValueKey('my-esims-filter'),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          options: ['All', for (final b in EsimBucket.values) b.label],
          selectedIndex: bucket == null ? 0 : bucket!.index + 1,
          onChanged: (i) =>
              onBucketChanged(i == 0 ? null : EsimBucket.values[i - 1]),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: shown.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(AppSpacing.gutter),
                    children: [
                      EmptyState(
                        icon: Icons.sim_card_outlined,
                        message:
                            'No ${bucket!.label.toLowerCase()} eSIMs right now.',
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.gutter, 0, AppSpacing.gutter, 16),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _EsimCard(
                      esim: shown[i],
                      now: now,
                      country: esimDestination(
                          shown[i].productTitle, countries, (c) => c.nameEn),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _EsimCard extends ConsumerWidget {
  const _EsimCard({required this.esim, required this.now, this.country});

  final MyEsim esim;
  final DateTime now;
  final Country? country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chip = esimBucketChip(esim, now);
    // FR-F13: live status (fresh dates after a top-up, real data left) --
    // only for running/upcoming eSIMs; a failure just leaves the list's
    // own dates and no data row (never a guessed amount).
    final live = esimCardShowsDataLeft(esim, now)
        ? ref.watch(esimStatusProvider(esim.id)).valueOrNull
        : null;
    final dates = esimCardDates(esim, live: live?.validity);
    final c = country;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: const [appCardShadow],
      ),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          key: ValueKey('esim-card-${esim.id}'),
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () => context.push('/my-esims/${esim.id}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // No catalog match: a neutral SIM icon, not the globe
                    // (which means "regional" elsewhere in the app).
                    c == null
                        ? const TintedIcon(
                            key: ValueKey('esim-card-no-flag'),
                            icon: Icons.sim_card_outlined,
                            size: 40,
                          )
                        : FlagAvatar(
                            key: ValueKey('esim-card-flag-${esim.id}'),
                            flagUrl: c.flagUrl,
                            size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c == null ? esim.productTitle : '${c.nameEn} eSIM',
                            key: ValueKey('esim-card-title-${esim.id}'),
                            style: AppTypography.label(),
                            maxLines: 2,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${esimDataLabel(esim)} · '
                            '${dayCountLabel(esim.validityDays)}',
                            style: AppTypography.caption(
                                color: AppColors.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(label: chip.label, tone: chip.tone),
                    const Icon(Icons.chevron_right, color: AppColors.inkMuted),
                  ],
                ),
                const SizedBox(height: 12),
                _EsimCardDetails(
                  esimId: esim.id,
                  dates: dates,
                  dataLeft: live == null ? null : usageSideLabels(live.usage),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(esimFooterLabel(esim, now),
                          key: ValueKey('esim-card-footer-${esim.id}'),
                          style: AppTypography.label()),
                    ),
                    Text(esimOwnershipLabel(esim),
                        style:
                            AppTypography.caption(color: AppColors.inkMuted)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// FR-F13: bought / activated / ends, and data left when live usage has
/// loaded -- a compact two-column grid inside the card.
class _EsimCardDetails extends StatelessWidget {
  const _EsimCardDetails({
    required this.esimId,
    required this.dates,
    required this.dataLeft,
  });

  final String esimId;
  final ({String bought, String activated, String ends}) dates;
  final ({String headline, String? detail})? dataLeft;

  @override
  Widget build(BuildContext context) {
    Widget cell(String key, IconData icon, String label, String value) => Row(
          key: ValueKey('esim-card-$key-$esimId'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: AppTypography.caption(color: AppColors.inkMuted)),
                  Text(value, style: AppTypography.label()),
                ],
              ),
            ),
          ],
        );
    final left = dataLeft;
    final cells = [
      cell('bought', Icons.shopping_bag_outlined, 'Bought', dates.bought),
      cell('activated', Icons.bolt_rounded, 'Activated', dates.activated),
      cell('ends', Icons.event_outlined, 'Ends', dates.ends),
      if (left != null)
        // "1.77 GB left of 3 GB": the live allowance, since the card's top
        // line is the plan as first bought (stale after a top-up, Rules.md).
        cell('data-left', Icons.data_usage_rounded, 'Data left',
            [left.headline, if (left.detail != null) left.detail!].join(' ')),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.lilac50,
        borderRadius: BorderRadius.circular(AppRadius.smallTag * 2),
      ),
      child: Column(
        children: [
          for (var r = 0; r < cells.length; r += 2) ...[
            if (r > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cells[r]),
                const SizedBox(width: 10),
                Expanded(
                    child: r + 1 < cells.length
                        ? cells[r + 1]
                        : const SizedBox.shrink()),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// FR-F10: the signed-out My eSIMs -- what an account keeps for them, all
/// real: every eSIM with its QR / install details (FR-402/403), live usage
/// and validity (FR-404) and top-ups (FR-405).
class MyEsimsGuestPrompt extends StatelessWidget {
  const MyEsimsGuestPrompt({super.key});

  @override
  Widget build(BuildContext context) {
    return const GuestPrompt(
      key: ValueKey('my-esims-guest'),
      icon: Icons.sim_card_outlined,
      secondaryIcon: Icons.flight_takeoff_rounded,
      title: 'Your eSIMs live here',
      message: 'Sign in to see the eSIMs you bought and install them on '
          'this phone.',
      benefits: [
        (
          icon: Icons.qr_code_2_rounded,
          accent: AppColors.primary,
          text: 'Every eSIM with its QR code and install steps',
        ),
        (
          icon: Icons.data_usage_rounded,
          accent: AppColors.sky,
          text: 'Live data usage and days left for each plan',
        ),
        (
          icon: Icons.add_circle_outline_rounded,
          accent: AppColors.promo,
          text: 'Top up a plan before it runs out',
        ),
      ],
    );
  }
}
