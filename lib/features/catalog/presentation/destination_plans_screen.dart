import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_pill_switcher.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../checkout/presentation/checkout_review_screen.dart';
import '../../checkout/presentation/pre_checkout_gate.dart';
import '../application/catalog_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/network/api_exception.dart';
import '../application/day_pass_providers.dart';
import '../data/models/day_pass_quote.dart';
import '../application/plan_shape.dart';
import '../application/share_destination.dart';
import '../data/models/country.dart';
import '../data/models/destination.dart';
import '../data/models/product.dart';
import 'plan_detail_sheet.dart';

/// FR-204 / FR-R07 / FR-F01–F06b, laid out per FR-F19 (the decluttered
/// page): `/explore/<slug>`.
///
/// - A short photo hero (F03) carrying the flag, the name and the "from"
///   price; Back, Share and the currency switcher stay pinned (F04) and the
///   name fades into the toolbar once the hero scrolls away.
/// - A Data / Day Pass / Unlimited segmented switch (only the shapes that
///   exist).
/// - Fixed Data (F05): one "How long is your trip?" chip row, then "N plans"
///   with a Sort button whose sheet also holds the data-size filter.
/// - Day Pass (F06/F06b): GB/day chips and the 1–365 days stepper.
/// - Plans as a vertical list; the selected row has a purple border and a
///   tick. The admin-featured pick (F01) and the cheapest per GB wear
///   "Recommended" / "Best value" badges on their own rows.
/// - One "Plan details" row opens the coverage / validity / type sheet.
/// - A sticky bar naming what Buy Now buys, through FR-301's gate.
class DestinationPlansScreen extends ConsumerStatefulWidget {
  const DestinationPlansScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<DestinationPlansScreen> createState() =>
      _DestinationPlansScreenState();
}

class _DestinationPlansScreenState
    extends ConsumerState<DestinationPlansScreen> {
  PlanShape? _shape;
  String? _selectedProductId;
  // F05 (Fixed Data): null = "All".
  double? _fixedGb;
  int? _fixedDays;
  PlanSort _sort = PlanSort.data;
  bool _sortDescending = false;
  // F06 (Day Pass): null = the first real option.
  double? _perDay;
  int? _days;

  /// FR-F06b: [_days] settled for 350 ms -- only then is a custom-days
  /// quote requested, so tapping + ten times asks the server once.
  int? _quotedDays;
  Timer? _quoteDebounce;

  /// FR-F06b: the Day Pass row the customer was on -- custom day counts
  /// are quoted from its package (not another variant with the same
  /// GB/day); null = the cheapest row of that GB/day.
  String? _dayPassBaseId;

  /// FR-F01/F19: the row the recommended link just selected -- scrolled
  /// into view once; cleared by any other choice.
  String? _revealId;

  @override
  void dispose() {
    _quoteDebounce?.cancel();
    super.dispose();
  }

  void _setDays(int? d) {
    _quoteDebounce?.cancel();
    setState(() {
      _days = d;
      _selectedProductId = null;
    });
    _quoteDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _quotedDays = d);
    });
  }

  /// FR-F01/F19: the recommended pick may sit behind another shape or a
  /// filter -- show exactly that row.
  void _selectRecommended(Product product) => setState(() {
        _quoteDebounce?.cancel();
        _dayPassBaseId = product.id;
        _shape = planShape(product);
        _selectedProductId = product.id;
        _revealId = product.id;
        _fixedGb = null;
        _fixedDays = null;
        if (_shape == PlanShape.dayPass) {
          _perDay = dayPassPerDayGb(product);
          _days = product.validityDays;
          _quotedDays = product.validityDays;
        }
      });

  @override
  Widget build(BuildContext context) {
    final destinationAsync = ref.watch(destinationProvider(widget.slug));

    return Scaffold(
      key: const ValueKey('destination-plans-screen'),
      backgroundColor: AppColors.lilac50,
      body: switch (destinationAsync) {
        AsyncData(:final value) => _Body(
            destination: value,
            shape: _shape,
            selectedProductId: _selectedProductId,
            fixedGb: _fixedGb,
            fixedDays: _fixedDays,
            sort: _sort,
            sortDescending: _sortDescending,
            perDay: _perDay,
            days: _days,
            quotedDays: _quotedDays,
            dayPassBaseId: _dayPassBaseId,
            revealId: _revealId,
            onShapeChanged: (shape) => setState(() {
              _shape = shape;
              _selectedProductId = null;
            }),
            onProductSelected: (id) => setState(() {
              _revealId = null;
              _selectedProductId = id;
              _dayPassBaseId = id;
            }),
            onRecommended: _selectRecommended,
            onFixedGb: (gb) => setState(() {
              _fixedGb = gb;
              _selectedProductId = null;
            }),
            onFixedDays: (d) => setState(() {
              _fixedDays = d;
              _selectedProductId = null;
            }),
            onSort: (s) => setState(() => _sort = s),
            onSortDescending: (v) => setState(() => _sortDescending = v),
            onPerDay: (v) => setState(() {
              _quoteDebounce?.cancel();
              _dayPassBaseId = null;
              _perDay = v;
              _days = null;
              _quotedDays = null;
              _selectedProductId = null;
            }),
            onDays: _setDays,
            onBuy: (product, dayPass) => runPreCheckoutCompatibilityGate(
              context,
              ref,
              onContinue: () => context.push(
                '/checkout/review',
                extra: CheckoutReviewArgs(
                  product: product,
                  countryName: value.country.nameEn,
                  flagUrl: value.country.flagUrl,
                  dayPass: dayPass,
                ),
              ),
            ),
          ),
        AsyncError() => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: ErrorState(
                message: "We couldn't load this destination.",
                onRetry: () => ref.invalidate(destinationProvider(widget.slug)),
              ),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.destination,
    required this.shape,
    required this.selectedProductId,
    required this.fixedGb,
    required this.fixedDays,
    required this.sort,
    required this.sortDescending,
    required this.perDay,
    required this.days,
    required this.quotedDays,
    required this.dayPassBaseId,
    required this.revealId,
    required this.onShapeChanged,
    required this.onProductSelected,
    required this.onRecommended,
    required this.onFixedGb,
    required this.onFixedDays,
    required this.onSort,
    required this.onSortDescending,
    required this.onPerDay,
    required this.onDays,
    required this.onBuy,
  });

  final Destination destination;
  final PlanShape? shape;
  final String? selectedProductId;
  final double? fixedGb;
  final int? fixedDays;
  final PlanSort sort;
  final bool sortDescending;
  final double? perDay;
  final int? days;
  final int? quotedDays;
  final String? dayPassBaseId;
  final String? revealId;
  final ValueChanged<PlanShape> onShapeChanged;
  final ValueChanged<String> onProductSelected;
  final ValueChanged<Product> onRecommended;
  final ValueChanged<double?> onFixedGb;
  final ValueChanged<int?> onFixedDays;
  final ValueChanged<PlanSort> onSort;
  final ValueChanged<bool> onSortDescending;
  final ValueChanged<double> onPerDay;
  final ValueChanged<int> onDays;
  final void Function(Product product, DayPassQuote? dayPass) onBuy;

  static const _shapeLabels = {
    PlanShape.fixed: 'Data',
    PlanShape.dayPass: 'Day Pass',
    PlanShape.unlimited: 'Unlimited',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = destination.products.where((p) => p.isActive).toList();
    final grouped = groupByShape(active);
    final shapes = [
      for (final s in PlanShape.values)
        if (grouped[s]?.isNotEmpty ?? false) s,
    ];
    final effectiveShape = (shape != null && shapes.contains(shape))
        ? shape!
        : (shapes.isEmpty ? PlanShape.fixed : shapes.first);

    final rate = ref.watch(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.watch(currencyPreferenceProvider).valueOrNull;
    String money(Money m) => (rate == null || code == null)
        ? ''
        : formatMoney(m, currencyCode: code, rateToBase: rate);
    String price(Product p) => money(p.retailPrice);

    // Shape-specific narrowing (F05 / F06).
    final shapePlans = plansInOrder(active, effectiveShape);
    final controls = <Widget>[];
    Widget Function(Product? selected)? dayPassControls;
    List<Product> plans;
    String? bestValueId;
    // FR-F06b: a Day Pass for days no synced row has -- priced by the
    // server's quote for the cheapest row of that GB/day.
    Product? customBase;
    int? customDays;
    double? customPerDay;
    AsyncValue<DayPassQuote>? customQuote;
    switch (effectiveShape) {
      case PlanShape.fixed:
        final sizes = fixedDataSizes(shapePlans);
        final dayOpts = planValidityDays(shapePlans);
        final gb = sizes.contains(fixedGb) ? fixedGb : null;
        final d = dayOpts.contains(fixedDays) ? fixedDays : null;
        plans = filterFixedPlans(shapePlans,
            dataGb: gb, days: d, sort: sort, descending: sortDescending);
        // Stable while filtering: the best of everything on offer, shown
        // only when it is in view.
        bestValueId = bestValuePlanId(shapePlans);
        if (dayOpts.length > 1) {
          controls.add(_TripLengthChips(
              days: dayOpts, selected: d, onChanged: onFixedDays));
        }
        controls.add(_ListHeader(
          count: plans.length,
          sort: sort,
          descending: sortDescending,
          sizes: sizes,
          selectedGb: gb,
          showSortButton: shapePlans.length > 2 || sizes.length > 1,
          onSort: onSort,
          onDescending: onSortDescending,
          onGb: onFixedGb,
        ));
      case PlanShape.dayPass:
        final perDayOpts = dayPassPerDayOptions(shapePlans);
        final pd = perDayOpts.contains(perDay) ? perDay! : perDayOpts.first;
        final skuDays = dayPassDayOptions(shapePlans, pd);
        final wanted = days;
        final d = wanted != null &&
                wanted >= dayPassMinDays &&
                wanted <= dayPassMaxDays
            ? wanted
            : skuDays.first;
        plans = dayPassMatches(shapePlans, pd, d);
        if (plans.isEmpty) {
          final rows = [
            for (final p in shapePlans)
              if (dayPassPerDayGb(p) == pd) p,
          ]..sort((a, b) =>
              a.retailPrice.eurCents.compareTo(b.retailPrice.eurCents));
          // The row the customer was on, if it has this GB/day; else the
          // cheapest.
          customBase = rows.firstWhere((p) => p.id == dayPassBaseId,
              orElse: () => rows.first);
          customDays = d;
          customPerDay = pd;
          // Asked only once the stepper has settled on this day count.
          customQuote = quotedDays == d
              ? ref.watch(
                  dayPassQuoteProvider((productId: customBase.id, days: d)))
              : const AsyncLoading<DayPassQuote>();
        }
        final quote = customQuote;
        dayPassControls = (Product? selected) => _DayPassControls(
              perDayOptions: perDayOpts,
              perDay: pd,
              days: d,
              summary: selected != null
                  ? [
                      dayPassTotalGbLabel(selected),
                      if (price(selected).isNotEmpty) price(selected),
                    ].join(' · ')
                  : switch (quote) {
                      AsyncData(:final value) => [
                          dayPassTotalGbLabelOf(value.totalDataGb),
                          if (money(value.retailPrice).isNotEmpty)
                            money(value.retailPrice),
                        ].join(' · '),
                      AsyncError() => perDayLabel(pd),
                      _ =>
                        'Pricing ${perDayLabel(pd)} for ${dayCountLabel(d)}…',
                    },
              onPerDay: onPerDay,
              onDays: onDays,
            );
      case PlanShape.unlimited:
        plans = shapePlans;
        if (plans.length > 1) {
          controls.add(_ListHeader(
            count: plans.length,
            sort: sort,
            descending: sortDescending,
            sizes: const [],
            selectedGb: null,
            showSortButton: false,
            onSort: onSort,
            onDescending: onSortDescending,
            onGb: onFixedGb,
          ));
        }
    }

    // The first row is selected until the user picks another, so "Buy Now"
    // always names a real plan (p04 opens with one selected).
    final selected = plans.isEmpty
        ? null
        : plans.firstWhere((p) => p.id == selectedProductId,
            orElse: () => plans.first);
    if (dayPassControls != null) controls.add(dayPassControls(selected));

    final country = destination.country;
    final from = lowestPrice(active);
    // FR-F01: the badge shows the pick on its own row; when it is on
    // another tab or filtered out, one line links to it instead.
    final featured = featuredPlans(active);
    final hiddenPick =
        featured.isEmpty || featured.any((p) => plans.any((q) => q.id == p.id))
            ? null
            : featured.first;
    final detailsProduct = selected ?? customBase;
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              _HeroAppBar(
                country: country,
                fromText: from == null ? '' : money(from),
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (shapes.length > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.gutter, 18, AppSpacing.gutter, 0),
                        child: SegmentedPill(
                          key: const ValueKey('plan-shape-switch'),
                          expand: true,
                          options: [for (final s in shapes) _shapeLabels[s]!],
                          selectedIndex: shapes.indexOf(effectiveShape),
                          onChanged: (i) => onShapeChanged(shapes[i]),
                        ),
                      ),
                    if (hiddenPick != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.gutter, 12, AppSpacing.gutter, 0),
                        child: _RecommendedLink(
                          product: hiddenPick,
                          priceText: price(hiddenPick),
                          onTap: () => onRecommended(hiddenPick),
                        ),
                      ),
                    for (final c in controls) ...[
                      const SizedBox(height: 14),
                      c,
                    ],
                    const SizedBox(height: 12),
                    if (customBase != null)
                      _CustomDayPassCard(
                        quote: customQuote!,
                        perDayGb: customPerDay!,
                        days: customDays!,
                        money: money,
                        onRetry: () => ref.invalidate(dayPassQuoteProvider(
                            (productId: customBase!.id, days: customDays!))),
                      )
                    else if (plans.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.gutter),
                        child: EmptyState(
                          icon: Icons.sim_card_outlined,
                          // Only filters can empty a shape that has plans.
                          message: shapePlans.isEmpty
                              ? 'No plans available for this destination.'
                              : 'No plans match. Try another filter.',
                        ),
                      )
                    else
                      _PlanList(
                        plans: plans,
                        selectedId: selected?.id,
                        bestValueId: bestValueId,
                        revealId: revealId,
                        money: money,
                        countryName: country.nameEn,
                        onSelected: onProductSelected,
                      ),
                    if (detailsProduct != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.gutter, 16, AppSpacing.gutter, 24),
                        child: IconTileGroup(
                          children: [
                            IconTileRow(
                              key: const ValueKey('plan-details-link'),
                              icon: Icons.info_outline,
                              title: 'Plan details',
                              subtitle: 'Coverage, validity & plan type',
                              onTap: () => showPlanDetailSheet(context,
                                  product: detailsProduct,
                                  countryName: country.nameEn,
                                  validityDays: customDays),
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
        StickyTotalBar(
          summaryText: selected != null
              ? '${planDataLabel(selected)} · '
                  '${dayCountLabel(selected.validityDays)}'
              : customBase != null && customQuote is! AsyncError
                  ? '${perDayLabel(customPerDay!)} · '
                      '${dayCountLabel(customDays!)}'
                  : null,
          totalText: selected != null
              ? price(selected)
              : switch (customQuote) {
                  AsyncData(:final value) => money(value.retailPrice),
                  AsyncLoading() => 'Pricing…',
                  _ => 'No plan selected',
                },
          ctaLabel: 'Buy Now',
          onPressed: selected != null
              ? () => onBuy(selected, null)
              : switch (customQuote) {
                  AsyncData(:final value) => () => onBuy(customBase!, value),
                  _ => null,
                },
        ),
      ],
    );
  }
}

/// F04/F19: a short photo hero as a pinned app bar -- Back, Share and the
/// currency switcher stay at the top, and the destination's name fades
/// into the toolbar once the hero has scrolled away.
class _HeroAppBar extends StatelessWidget {
  const _HeroAppBar({required this.country, required this.fromText});

  final Country country;
  final String fromText;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      key: const ValueKey('plans-app-bar'),
      pinned: true,
      expandedHeight: 176,
      backgroundColor: AppColors.primaryDeep,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.surface,
      titleSpacing: 0,
      title: _CollapsedTitle(country: country),
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back, color: AppColors.surface),
      ),
      actions: [
        IconButton(
          key: const ValueKey('share-destination-button'),
          tooltip: 'Share',
          onPressed: () => SharePlus.instance.share(
            ShareParams(
              text: destinationShareUrl(country.slug),
              subject: country.nameEn,
            ),
          ),
          icon: const Icon(Icons.share, color: AppColors.surface),
        ),
        const Padding(
          padding: EdgeInsetsDirectional.only(end: AppSpacing.gutter),
          child: Center(child: CurrencyPillSwitcher()),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: _HeroBackground(country: country, fromText: fromText),
      ),
    );
  }
}

/// FR-F19: the toolbar title -- absent while the hero shows the name,
/// fading in over the last quarter of the collapse.
class _CollapsedTitle extends StatelessWidget {
  const _CollapsedTitle({required this.country});

  final Country country;

  @override
  Widget build(BuildContext context) {
    final s =
        context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final range = s == null ? 0.0 : s.maxExtent - s.minExtent;
    final t = (s == null || range <= 0)
        ? 1.0
        : ((s.maxExtent - s.currentExtent) / range).clamp(0.0, 1.0);
    final opacity = ((t - 0.75) / 0.25).clamp(0.0, 1.0);
    // Gone (not just transparent) while the hero shows the name: one
    // name for screen readers and finders.
    if (opacity == 0) return const SizedBox.shrink();
    return Opacity(
      opacity: opacity,
      child: Row(
        key: const ValueKey('plans-collapsed-title'),
        mainAxisSize: MainAxisSize.min,
        children: [
          FlagAvatar(flagUrl: country.flagUrl, size: 24),
          const SizedBox(width: 8),
          Flexible(
            child: Text(country.nameEn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.headline(color: AppColors.surface)),
          ),
        ],
      ),
    );
  }
}

/// FR-F03/F19: the destination's photo (admin-set `image_url`) under a
/// night scrim, with the flag, name and "from" price on it. No photo -- or
/// one that fails to load -- keeps the purple gradient (always painted
/// underneath).
class _HeroBackground extends StatelessWidget {
  const _HeroBackground({required this.country, required this.fromText});

  final Country country;
  final String fromText;

  @override
  Widget build(BuildContext context) {
    final photo = country.imageUrl;
    final onHero = AppColors.surface;
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          key: ValueKey('plans-hero-gradient'),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.night, AppColors.primary, AppColors.bannerSky],
            ),
          ),
        ),
        if (photo != null) ...[
          CachedNetworkImage(
            key: const ValueKey('plans-hero-photo'),
            imageUrl: photo,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 250),
            // A broken link shows the gradient underneath, never an error box.
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
            placeholder: (_, __) => const SizedBox.shrink(),
          ),
          DecoratedBox(
            key: const ValueKey('plans-hero-scrim'),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // >= 0.5 night through the toolbar band (top ~40% of this
                // short hero): white Back/Share keep >= 3:1 even over snow
                // or sky (WCAG 1.4.11). Dark again at the bottom, under the
                // white name and price.
                colors: [
                  AppColors.night.withValues(alpha: 0.6),
                  AppColors.night.withValues(alpha: 0.5),
                  AppColors.night.withValues(alpha: 0.15),
                  AppColors.night.withValues(alpha: 0.75),
                ],
                stops: const [0, 0.4, 0.62, 1],
              ),
            ),
          ),
        ],
        PositionedDirectional(
          start: AppSpacing.gutter,
          end: AppSpacing.gutter,
          bottom: 18,
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: onHero, width: 2),
                  boxShadow: const [appCardShadow],
                ),
                child: FlagAvatar(flagUrl: country.flagUrl, size: 44),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(country.nameEn,
                        key: const ValueKey('plans-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.title(color: onHero)),
                    if (fromText.isNotEmpty)
                      Text('eSIM plans from $fromText',
                          key: const ValueKey('plans-from-price'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.label(
                              color: onHero.withValues(alpha: 0.92))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// FR-F01/F19: one line pointing at the recommended pick when it is not in
/// the list on screen (another tab, or filtered out).
class _RecommendedLink extends StatelessWidget {
  const _RecommendedLink(
      {required this.product, required this.priceText, required this.onTap});

  final Product product;
  final String priceText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final what =
        '${planDataLabel(product)} · ${dayCountLabel(product.validityDays)}';
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.line),
      ),
      child: InkWell(
        key: ValueKey('recommended-link-${product.id}'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
          child: Row(
            children: [
              const Icon(Icons.star_rounded, size: 20, color: AppColors.promo),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: 'Recommended: ',
                        style: AppTypography.caption(color: AppColors.promo)),
                    TextSpan(text: what, style: AppTypography.label()),
                    if (priceText.isNotEmpty)
                      TextSpan(
                          text: '  $priceText',
                          style: AppTypography.label(color: AppColors.primary)),
                  ]),
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A section's small heading ("How long is your trip?").
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter, 0, AppSpacing.gutter, 8),
        child: Text(text, style: AppTypography.label()),
      );
}

/// F05/F19: Fixed Data's one filter row -- the trip length.
class _TripLengthChips extends StatelessWidget {
  const _TripLengthChips(
      {required this.days, required this.selected, required this.onChanged});

  final List<int> days;
  final int? selected;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('How long is your trip?'),
        FilterChips(
          key: const ValueKey('fixed-days-filter'),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          options: ['All', for (final d in days) dayCountLabel(d)],
          selectedIndex: selected == null ? 0 : days.indexOf(selected!) + 1,
          onChanged: (i) => onChanged(i == 0 ? null : days[i - 1]),
        ),
      ],
    );
  }
}

/// F05/F19: "N plans", the active data-size filter (tap to clear) and the
/// Sort button, whose sheet holds the sort order and the data-size filter.
class _ListHeader extends StatelessWidget {
  const _ListHeader({
    required this.count,
    required this.sort,
    required this.descending,
    required this.sizes,
    required this.selectedGb,
    required this.showSortButton,
    required this.onSort,
    required this.onDescending,
    required this.onGb,
  });

  final int count;
  final PlanSort sort;
  final bool descending;
  final List<double> sizes;
  final double? selectedGb;
  final bool showSortButton;
  final ValueChanged<PlanSort> onSort;
  final ValueChanged<bool> onDescending;
  final ValueChanged<double?> onGb;

  Future<void> _openSheet(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (_) => _SortFilterSheet(
          sort: sort,
          descending: descending,
          sizes: sizes,
          selectedGb: selectedGb,
          onSort: onSort,
          onDescending: onDescending,
          onGb: onGb,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final gb = selectedGb;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(planCountLabel(count),
                      key: const ValueKey('plans-count'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.label(color: AppColors.inkMuted)),
                ),
                if (gb != null) ...[
                  const SizedBox(width: 8),
                  Flexible(child: _ActiveFilterPill(gb: gb, onClear: onGb)),
                ],
              ],
            ),
          ),
          if (showSortButton)
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  key: const ValueKey('plan-sort-button'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    shape: const StadiumBorder(
                        side: BorderSide(color: AppColors.line)),
                    backgroundColor: AppColors.surface,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => _openSheet(context),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Semantics(
                    label: 'Sort by ${sort.label}, '
                        '${descending ? 'descending' : 'ascending'}',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text('Sort: ${sort.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.label(
                                  color: AppColors.primary)),
                        ),
                        const SizedBox(width: 4),
                        // FR-F19: arrow down = ascending, arrow up =
                        // descending (the user's convention).
                        Icon(
                          descending
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded,
                          key: ValueKey(
                              'plan-sort-direction-${descending ? 'desc' : 'asc'}'),
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// F05/F19: the data-size filter set in the Sort sheet, shown beside the
/// count; tapping it clears the filter.
class _ActiveFilterPill extends StatelessWidget {
  const _ActiveFilterPill({required this.gb, required this.onClear});

  final double gb;
  final ValueChanged<double?> onClear;

  @override
  Widget build(BuildContext context) {
    final label = fixedSizeLabel(gb);
    void clear() => onClear(null);
    // The Semantics node carries the tap itself: excludeSemantics would
    // otherwise drop the InkWell's action for TalkBack/VoiceOver.
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Showing $label plans. Tap to show all sizes',
      onTap: clear,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const ValueKey('fixed-data-active'),
          customBorder: const StadiumBorder(),
          onTap: clear,
          // A 48 dp hit area (NFR) around a compact visible pill.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                    color: AppColors.lilac100, shape: StadiumBorder()),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption(
                                color: AppColors.primary)),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.close,
                          size: 16, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// F05/F19: sort order + data-size filter, applied as they are tapped.
class _SortFilterSheet extends StatefulWidget {
  const _SortFilterSheet({
    required this.sort,
    required this.descending,
    required this.sizes,
    required this.selectedGb,
    required this.onSort,
    required this.onDescending,
    required this.onGb,
  });

  final PlanSort sort;
  final bool descending;
  final List<double> sizes;
  final double? selectedGb;
  final ValueChanged<PlanSort> onSort;
  final ValueChanged<bool> onDescending;
  final ValueChanged<double?> onGb;

  @override
  State<_SortFilterSheet> createState() => _SortFilterSheetState();
}

class _SortFilterSheetState extends State<_SortFilterSheet> {
  late PlanSort _sort = widget.sort;
  late bool _descending = widget.descending;
  late double? _gb = widget.selectedGb;

  @override
  Widget build(BuildContext context) {
    final sizes = widget.sizes;
    return Container(
      key: const ValueKey('plan-sort-sheet'),
      decoration: const BoxDecoration(
        color: AppColors.lilac50,
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(0, 20, 0, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.gutter, 0, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Sort & filter',
                          style: AppTypography.headline()),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const _SectionLabel('Sort by'),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                child: SegmentedPill(
                  key: const ValueKey('fixed-sort'),
                  expand: true,
                  options: [for (final s in PlanSort.values) s.label],
                  selectedIndex: PlanSort.values.indexOf(_sort),
                  onChanged: (i) {
                    setState(() => _sort = PlanSort.values[i]);
                    widget.onSort(_sort);
                  },
                ),
              ),
              const SizedBox(height: 18),
              const _SectionLabel('Order'),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                // FR-F19: arrow down = ascending, arrow up = descending.
                child: SegmentedPill(
                  key: const ValueKey('fixed-sort-order'),
                  expand: true,
                  options: const ['Ascending', 'Descending'],
                  icons: const [
                    Icons.arrow_downward_rounded,
                    Icons.arrow_upward_rounded,
                  ],
                  selectedIndex: _descending ? 1 : 0,
                  onChanged: (i) {
                    setState(() => _descending = i == 1);
                    widget.onDescending(_descending);
                  },
                ),
              ),
              if (sizes.length > 1) ...[
                const SizedBox(height: 18),
                const _SectionLabel('Data'),
                FilterChips(
                  key: const ValueKey('fixed-data-filter'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                  options: ['All', for (final s in sizes) fixedSizeLabel(s)],
                  selectedIndex: _gb == null ? 0 : sizes.indexOf(_gb!) + 1,
                  onChanged: (i) {
                    setState(() => _gb = i == 0 ? null : sizes[i - 1]);
                    widget.onGb(_gb);
                  },
                ),
              ],
              const SizedBox(height: 20),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                child: PillButton(
                  key: const ValueKey('plan-sort-done'),
                  label: 'Show plans',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// F06: Day Pass -- GB/day first, then a (− days +) stepper over the real
/// day variants of that allowance.
class _DayPassControls extends StatelessWidget {
  const _DayPassControls({
    required this.perDayOptions,
    required this.perDay,
    required this.days,
    required this.summary,
    required this.onPerDay,
    required this.onDays,
  });

  final List<double> perDayOptions;
  final double perDay;
  final int days;

  /// The line under the day count: what this many days buys (total GB and
  /// price, from the row or the server's quote) -- never computed here.
  final String summary;
  final ValueChanged<double> onPerDay;
  final ValueChanged<int> onDays;

  /// FR-F06b: type a day count instead of tapping + many times.
  Future<void> _enterDays(BuildContext context) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => _DaysDialog(initial: days),
    );
    if (picked != null && picked != days) onDays(picked);
  }

  @override
  Widget build(BuildContext context) {
    final canMinus = days > dayPassMinDays;
    final canPlus = days < dayPassMaxDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (perDayOptions.length > 1) ...[
          const _SectionLabel('Data per day'),
          FilterChips(
            key: const ValueKey('perday-filter'),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            options: [for (final v in perDayOptions) perDayLabel(v)],
            selectedIndex: perDayOptions.indexOf(perDay),
            onChanged: (k) => onPerDay(perDayOptions[k]),
          ),
          const SizedBox(height: 14),
        ],
        const _SectionLabel('How many days?'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          child: Container(
            key: const ValueKey('days-stepper'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: const [appCardShadow],
            ),
            child: Row(
              children: [
                IconButton.filledTonal(
                  key: const ValueKey('days-minus'),
                  tooltip: 'Fewer days',
                  onPressed: canMinus ? () => onDays(days - 1) : null,
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Semantics(
                    button: true,
                    excludeSemantics: true,
                    label: '${dayCountLabel(days)}, $summary. '
                        'Tap to type a number of days',
                    child: InkWell(
                      key: const ValueKey('days-value-edit'),
                      borderRadius: BorderRadius.circular(AppRadius.smallTag),
                      onTap: () => _enterDays(context),
                      child: Column(
                        children: [
                          Text(dayCountLabel(days),
                              key: const ValueKey('days-value'),
                              style: AppTypography.headline()),
                          Text(
                            key: const ValueKey('days-summary'),
                            summary,
                            textAlign: TextAlign.center,
                            style: AppTypography.caption(
                                color: AppColors.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  key: const ValueKey('days-plus'),
                  tooltip: 'More days',
                  onPressed: canPlus ? () => onDays(days + 1) : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// FR-F06b: "How many days?" -- owns its controller, so it lives exactly
/// as long as the dialog (closing animation included).
class _DaysDialog extends StatefulWidget {
  const _DaysDialog({required this.initial});

  final int initial;

  @override
  State<_DaysDialog> createState() => _DaysDialogState();
}

class _DaysDialogState extends State<_DaysDialog> {
  late final _controller = TextEditingController(text: '${widget.initial}');
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('days-dialog'),
      title: const Text('How many days?'),
      content: TextField(
        key: const ValueKey('days-dialog-field'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
            helperText: 'Between $dayPassMinDays and $dayPassMaxDays',
            errorText: _error),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('days-dialog-ok'),
          onPressed: () {
            final n = int.tryParse(_controller.text.trim());
            if (n == null || n < dayPassMinDays || n > dayPassMaxDays) {
              setState(() => _error =
                  'Choose between $dayPassMinDays and $dayPassMaxDays days.');
              return;
            }
            Navigator.of(context).pop(n);
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}

/// FR-F06b: the plan row for a Day Pass at a day count no synced row has,
/// styled as the selected row (FR-F19). Everything on it is the server's
/// quote; while it loads it says so, and a refusal shows the server's own
/// reason (e.g. a supplier that only sells its listed days) with Buy
/// disabled.
class _CustomDayPassCard extends StatelessWidget {
  const _CustomDayPassCard({
    required this.quote,
    required this.perDayGb,
    required this.days,
    required this.money,
    required this.onRetry,
  });

  final VoidCallback onRetry;
  final AsyncValue<DayPassQuote> quote;

  static bool _isRefusal(Object error) =>
      error is ApiException && error.statusCode == 400;
  final double perDayGb;
  final int days;
  final String Function(Money) money;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Container(
        key: const ValueKey('daypass-custom-card'),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.primary, width: 2),
          boxShadow: const [appCardShadow],
        ),
        child: switch (quote) {
          AsyncData(:final value) => Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DataAndDays(
                          data: perDayLabel(perDayGb),
                          days: dayCountLabel(days)),
                      Text(
                        '${dayPassTotalGbLabelOf(value.totalDataGb)} over '
                        '${dayCountLabel(days)}',
                        key: const ValueKey('daypass-custom-total'),
                        style: AppTypography.caption(color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _PriceColumn(
                  price: Text(money(value.retailPrice),
                      key: const ValueKey('daypass-custom-price'),
                      maxLines: 1,
                      style: AppTypography.headline(color: AppColors.primary)),
                ),
                const SizedBox(width: 10),
                const Icon(Icons.check_circle_rounded,
                    color: AppColors.primary, size: 24),
              ],
            ),
          AsyncError(:final error) => Column(
              children: [
                Text(
                  key: const ValueKey('daypass-custom-error'),
                  // A refusal (400) is the server's own reason; anything
                  // else is a connection problem worth retrying.
                  _isRefusal(error)
                      ? (error as ApiException).message
                      : "We couldn't price ${dayCountLabel(days)} right now.",
                  textAlign: TextAlign.center,
                  style: AppTypography.body(),
                ),
                if (!_isRefusal(error)) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    key: const ValueKey('daypass-custom-retry'),
                    onPressed: onRetry,
                    child: const Text('Retry'),
                  ),
                ],
              ],
            ),
          // Stacked, not a Row: "Pricing 365 days..." at a large font must
          // wrap, never overflow.
          _ => Column(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(height: 10),
                Text('Pricing ${dayCountLabel(days)}…',
                    key: const ValueKey('daypass-custom-loading'),
                    textAlign: TextAlign.center,
                    style: AppTypography.body()),
              ],
            ),
        },
      ),
    );
  }
}

/// FR-F19: the plans as a vertical list -- five or six visible at once, no
/// sideways scrolling.
class _PlanList extends StatelessWidget {
  const _PlanList({
    required this.plans,
    required this.selectedId,
    required this.bestValueId,
    required this.revealId,
    required this.money,
    required this.countryName,
    required this.onSelected,
  });

  final List<Product> plans;
  final String? selectedId;
  final String? bestValueId;
  final String? revealId;
  final String Function(Money) money;
  final String countryName;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const ValueKey('plan-cards'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < plans.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _RevealOnce(
              reveal: plans[i].id == revealId,
              child: _PlanRow(
                product: plans[i],
                priceText: money(plans[i].retailPrice),
                perGbText: switch (pricePerGb(plans[i])) {
                  final m? when money(m).isNotEmpty => '${money(m)}/GB',
                  _ => null,
                },
                note: planCardNote(plans[i], plans, countryName: countryName),
                bestValue: plans[i].id == bestValueId,
                selected: plans[i].id == selectedId,
                onTap: () => onSelected(plans[i].id),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// FR-F01/F19: scrolls its row into view when it becomes the one the
/// recommended link selected (on first build or on the change), never on
/// ordinary rebuilds.
class _RevealOnce extends StatefulWidget {
  const _RevealOnce({required this.reveal, required this.child});

  final bool reveal;
  final Widget child;

  @override
  State<_RevealOnce> createState() => _RevealOnceState();
}

class _RevealOnceState extends State<_RevealOnce> {
  @override
  void initState() {
    super.initState();
    if (widget.reveal) _schedule();
  }

  @override
  void didUpdateWidget(_RevealOnce old) {
    super.didUpdateWidget(old);
    if (widget.reveal && !old.reveal) _schedule();
  }

  void _schedule() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(context,
            alignment: 0.4,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "1 GB · 7 days": the plan's size big, its days beside it (wrapping under
/// it at large text sizes).
class _DataAndDays extends StatelessWidget {
  const _DataAndDays({required this.data, required this.days});

  final String data;
  final String days;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: data, style: AppTypography.headline()),
          // Non-breaking: "· 15 days" wraps as one piece -- never "15 / days"
          // or a dot left dangling at the end of the line.
          TextSpan(
              text: '  ·\u00A0${days.replaceAll(' ', '\u00A0')}',
              style: AppTypography.body(color: AppColors.inkMuted)),
        ]),
      );
}

/// The price (scaled down, never overflowing) and an optional hint under it.
class _PriceColumn extends StatelessWidget {
  const _PriceColumn({required this.price, this.hint});

  final Widget price;
  final Widget? hint;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 130),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: price),
            if (hint != null) hint!,
          ],
        ),
      );
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.product,
    required this.priceText,
    required this.selected,
    required this.bestValue,
    required this.onTap,
    this.perGbText,
    this.note,
  });

  final Product product;
  final String priceText;
  final String? perGbText;
  final String? note;
  final bool selected;
  final bool bestValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final id = product.id;
    final radius = BorderRadius.circular(AppRadius.card);
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: selected ? const [appCardShadow] : null,
        ),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? AppColors.primary : AppColors.line,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            key: ValueKey('plan-card-$id'),
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DataAndDays(
                            data: planDataLabel(product),
                            days: dayCountLabel(product.validityDays)),
                        if (planShape(product) == PlanShape.dayPass)
                          Text(dayPassTotalLabel(product),
                              key: ValueKey('daypass-total-$id'),
                              style: AppTypography.caption(
                                  color: AppColors.inkMuted)),
                        if (note != null)
                          Text(note!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption()),
                        if (product.isFeatured || bestValue) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              // FR-F01: the admin-featured pick, as a filled
                              // promo chip (white on promo 4.7:1).
                              if (product.isFeatured)
                                _Badge(
                                  key: ValueKey('plan-recommended-$id'),
                                  icon: Icons.star_rounded,
                                  text: 'Recommended',
                                  color: AppColors.promo,
                                ),
                              if (bestValue)
                                _Badge(
                                  key: ValueKey('plan-best-value-$id'),
                                  icon: Icons.local_offer_rounded,
                                  text: 'Best value',
                                  color: AppColors.successInk,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _PriceColumn(
                    price: Text(priceText,
                        maxLines: 1,
                        style:
                            AppTypography.headline(color: AppColors.primary)),
                    hint: perGbText == null
                        ? null
                        : Text(perGbText!,
                            key: ValueKey('plan-per-gb-$id'),
                            maxLines: 1,
                            style: AppTypography.caption(
                                color: AppColors.inkMuted)),
                  ),
                  const SizedBox(width: 10),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child: Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      key: ValueKey('plan-tick-$id-$selected'),
                      color: selected ? AppColors.primary : AppColors.inkMuted,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small filled badge on a plan row ("Recommended", "Best value").
class _Badge extends StatelessWidget {
  const _Badge({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: AppColors.surface),
              const SizedBox(width: 4),
              Flexible(
                child: Text(text,
                    style: AppTypography.caption(color: AppColors.surface)),
              ),
            ],
          ),
        ),
      );
}
