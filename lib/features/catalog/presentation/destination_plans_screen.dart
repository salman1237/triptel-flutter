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
import 'coverage_sheet.dart';
import 'plan_detail_sheet.dart';

/// FR-204 / FR-R07 (screenbook p04) / FR-F01–F06: package details at
/// `/explore/<slug>`.
///
/// A pinned top bar keeps Back, Share and the currency switcher in reach while
/// the page scrolls (F04) over a gradient hero with the flag (no destination
/// photos yet: F03 is blocked on backend FR-M01). Below it:
/// - "Recommended for you": the country's real `is_featured` pick, hidden if
///   there is none (F01).
/// - Plan-shape chips.
/// - Shape controls: GB / days filters + sort for Fixed Data (F05), and a
///   GB/day choice plus a (− days +) stepper over the real day variants for a
///   Day Pass (F06).
/// - A horizontal card carousel whose selected card is wider and deep (F02).
/// - Info rows, and a sticky "Buy Now" through FR-301's compatibility gate.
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

  /// "Recommended for you" picks a product that may sit behind another
  /// shape, filter or day count: show exactly that card.
  void _selectRecommended(Product product) => setState(() {
        _quoteDebounce?.cancel();
        _dayPassBaseId = product.id;
        _shape = planShape(product);
        _selectedProductId = product.id;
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
            perDay: _perDay,
            days: _days,
            quotedDays: _quotedDays,
            dayPassBaseId: _dayPassBaseId,
            onShapeChanged: (shape) => setState(() {
              _shape = shape;
              _selectedProductId = null;
            }),
            onProductSelected: (id) => setState(() {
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
    required this.perDay,
    required this.days,
    required this.quotedDays,
    required this.dayPassBaseId,
    required this.onShapeChanged,
    required this.onProductSelected,
    required this.onRecommended,
    required this.onFixedGb,
    required this.onFixedDays,
    required this.onSort,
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
  final double? perDay;
  final int? days;
  final int? quotedDays;
  final String? dayPassBaseId;
  final ValueChanged<PlanShape> onShapeChanged;
  final ValueChanged<String> onProductSelected;
  final ValueChanged<Product> onRecommended;
  final ValueChanged<double?> onFixedGb;
  final ValueChanged<int?> onFixedDays;
  final ValueChanged<PlanSort> onSort;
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
    Widget? controls;
    Widget Function(Product? selected)? dayPassControls;
    List<Product> plans;
    // FR-F06b: a Day Pass for days no synced row has -- priced by the
    // server's quote for the cheapest row of that GB/day.
    Product? customBase;
    int? customDays;
    AsyncValue<DayPassQuote>? customQuote;
    switch (effectiveShape) {
      case PlanShape.fixed:
        final sizes = fixedDataSizes(shapePlans);
        final dayOpts = planValidityDays(shapePlans);
        final gb = sizes.contains(fixedGb) ? fixedGb : null;
        final d = dayOpts.contains(fixedDays) ? fixedDays : null;
        plans = filterFixedPlans(shapePlans, dataGb: gb, days: d, sort: sort);
        controls = _FixedControls(
          sizes: sizes,
          days: dayOpts,
          selectedGb: gb,
          selectedDays: d,
          sort: sort,
          showSort: shapePlans.length > 2,
          onGb: onFixedGb,
          onDays: onFixedDays,
          onSort: onSort,
        );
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
    }

    // The first card is selected until the user picks another, so "Buy Now"
    // always names a real plan (p04 opens with one selected).
    final selected = plans.isEmpty
        ? null
        : plans.firstWhere((p) => p.id == selectedProductId,
            orElse: () => plans.first);
    controls ??= dayPassControls?.call(selected);

    final country = destination.country;
    final featured = featuredPlans(active);
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              _HeroAppBar(country: country),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpacing.gutter, 18, AppSpacing.gutter, 0),
                      child: Row(
                        children: [
                          FlagAvatar(flagUrl: country.flagUrl, size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('${country.nameEn} eSIM',
                                key: const ValueKey('plans-title'),
                                style: AppTypography.headline()),
                          ),
                          if (selected != null)
                            Text(price(selected),
                                key: const ValueKey('plans-selected-price'),
                                style: AppTypography.headline(
                                    color: AppColors.primary))
                          else if (customQuote case AsyncData(:final value))
                            Text(money(value.retailPrice),
                                key: const ValueKey('plans-selected-price'),
                                style: AppTypography.headline(
                                    color: AppColors.primary)),
                        ],
                      ),
                    ),
                    if (selected != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.gutter, 6, AppSpacing.gutter, 0),
                        // The supplier's own title: the one field that tells
                        // otherwise-identical plans apart.
                        child: Text(selected.titleEn,
                            key: const ValueKey('plans-selected-title'),
                            style: AppTypography.caption(
                                color: AppColors.inkMuted)),
                      ),
                    if (featured.isNotEmpty)
                      _RecommendedSection(
                        products: featured,
                        selectedId: selected?.id,
                        priceOf: price,
                        onTap: onRecommended,
                      ),
                    if (shapes.length > 1) ...[
                      const SizedBox(height: 16),
                      FilterChips(
                        key: const ValueKey('plan-shape-chips'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.gutter),
                        options: [for (final s in shapes) _shapeLabels[s]!],
                        selectedIndex: shapes.indexOf(effectiveShape),
                        onChanged: (i) => onShapeChanged(shapes[i]),
                      ),
                    ],
                    if (controls != null) ...[
                      const SizedBox(height: 12),
                      controls,
                    ],
                    const SizedBox(height: 16),
                    if (customBase != null)
                      _CustomDayPassCard(
                        quote: customQuote!,
                        perDayGb: dayPassPerDayGb(customBase),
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
                      _PlanCarousel(
                        plans: plans,
                        selectedId: selected?.id,
                        priceOf: price,
                        countryName: country.nameEn,
                        onSelected: onProductSelected,
                      ),
                    if (selected != null || customBase != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.gutter, 20, AppSpacing.gutter, 24),
                        child: _InfoRows(
                          product: selected ?? customBase!,
                          country: country,
                          validityDays: customDays,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        StickyTotalBar(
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

/// F04: the gradient hero as a pinned app bar -- Back, Share and the
/// currency switcher stay at the top (on the purple bar) once the flag
/// scrolls away.
class _HeroAppBar extends StatelessWidget {
  const _HeroAppBar({required this.country});

  final Country country;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      key: const ValueKey('plans-app-bar'),
      pinned: true,
      expandedHeight: 210,
      backgroundColor: AppColors.primaryDeep,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.surface,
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
          padding: EdgeInsets.only(right: AppSpacing.gutter),
          child: Center(child: CurrencyPillSwitcher()),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: _HeroBackground(country: country),
      ),
    );
  }
}

/// FR-F03: the destination's photo (admin-set `image_url`) under a night
/// scrim, so Back/Share/currency stay readable; the flag moves to the
/// corner. No photo -- or one that fails to load -- keeps the purple
/// gradient header (it is always painted underneath).
class _HeroBackground extends StatelessWidget {
  const _HeroBackground({required this.country});

  final Country country;

  @override
  Widget build(BuildContext context) {
    final photo = country.imageUrl;
    final flag = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border:
            Border.all(color: AppColors.surface, width: photo == null ? 4 : 3),
        boxShadow: const [appCardShadow],
      ),
      child:
          FlagAvatar(flagUrl: country.flagUrl, size: photo == null ? 96 : 56),
    );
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
                // >= 0.5 night through the toolbar band (top ~35%): white
                // Back/Share keep >= 3:1 even over snow or sky (WCAG 1.4.11).
                colors: [
                  AppColors.night.withValues(alpha: 0.6),
                  AppColors.night.withValues(alpha: 0.5),
                  AppColors.night.withValues(alpha: 0.05),
                  AppColors.night.withValues(alpha: 0.45),
                ],
                stops: const [0, 0.35, 0.6, 1],
              ),
            ),
          ),
        ],
        SafeArea(
          bottom: false,
          child: Align(
            alignment: photo == null
                ? const Alignment(0, 0.55)
                : const AlignmentDirectional(-0.88, 0.8),
            child: flag,
          ),
        ),
      ],
    );
  }
}

/// F01: "Recommended for you" -- the destination's admin-featured pick(s).
class _RecommendedSection extends StatelessWidget {
  const _RecommendedSection({
    required this.products,
    required this.selectedId,
    required this.priceOf,
    required this.onTap,
  });

  final List<Product> products;
  final String? selectedId;
  final String Function(Product) priceOf;
  final ValueChanged<Product> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const ValueKey('recommended-section'),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 18, AppSpacing.gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, size: 18, color: AppColors.promo),
              const SizedBox(width: 6),
              Flexible(
                child:
                    Text('Recommended for you', style: AppTypography.label()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final p in products) ...[
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('recommended-card-${p.id}'),
                borderRadius: BorderRadius.circular(AppRadius.card),
                onTap: () => onTap(p),
                child: Ink(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryDeep, AppColors.primary],
                    ),
                    boxShadow: const [appCardShadow],
                  ),
                  child: Row(
                    children: [
                      const TintedIcon(
                          icon: Icons.star_rounded,
                          accent: AppColors.surface,
                          size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${planDataLabel(p)} · ${dayCountLabel(p.validityDays)}',
                              style:
                                  AppTypography.label(color: AppColors.surface),
                            ),
                            Text(p.titleEn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption(
                                    color: AppColors.surface
                                        .withValues(alpha: 0.85))),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Capped + scaled down: a 5-figure converted price at
                      // a large font must not push past the card edge.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(priceOf(p),
                                  key: ValueKey('recommended-price-${p.id}'),
                                  style: AppTypography.headline(
                                      color: AppColors.surface)),
                            ),
                            Text(
                                p.id == selectedId ? 'Selected' : 'Tap to pick',
                                style: AppTypography.caption(
                                    color: AppColors.surface
                                        .withValues(alpha: 0.85))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// F05: Fixed Data filters (data size, days) + sort.
class _FixedControls extends StatelessWidget {
  const _FixedControls({
    required this.sizes,
    required this.days,
    required this.selectedGb,
    required this.selectedDays,
    required this.sort,
    required this.showSort,
    required this.onGb,
    required this.onDays,
    required this.onSort,
  });

  final List<double> sizes;
  final List<int> days;
  final double? selectedGb;
  final int? selectedDays;
  final PlanSort sort;
  final bool showSort;
  final ValueChanged<double?> onGb;
  final ValueChanged<int?> onDays;
  final ValueChanged<PlanSort> onSort;

  @override
  Widget build(BuildContext context) {
    Widget label(IconData icon, String text) => Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, 8, 0, 6),
          child: Row(children: [
            Icon(icon, size: 16, color: AppColors.inkMuted),
            const SizedBox(width: 6),
            Text(text, style: AppTypography.caption(color: AppColors.inkMuted)),
          ]),
        );
    const pad = EdgeInsets.symmetric(horizontal: AppSpacing.gutter);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sizes.length > 1) ...[
          label(Icons.data_usage_rounded, 'Data'),
          FilterChips(
            key: const ValueKey('fixed-data-filter'),
            padding: pad,
            options: ['All', for (final s in sizes) fixedSizeLabel(s)],
            selectedIndex:
                selectedGb == null ? 0 : sizes.indexOf(selectedGb!) + 1,
            onChanged: (i) => onGb(i == 0 ? null : sizes[i - 1]),
          ),
        ],
        if (days.length > 1) ...[
          label(Icons.event_rounded, 'Days'),
          FilterChips(
            key: const ValueKey('fixed-days-filter'),
            padding: pad,
            options: ['All', for (final d in days) '$d days'],
            selectedIndex:
                selectedDays == null ? 0 : days.indexOf(selectedDays!) + 1,
            onChanged: (i) => onDays(i == 0 ? null : days[i - 1]),
          ),
        ],
        if (showSort) ...[
          label(Icons.sort_rounded, 'Sort by'),
          FilterChips(
            key: const ValueKey('fixed-sort'),
            padding: pad,
            options: [for (final s in PlanSort.values) s.label],
            selectedIndex: PlanSort.values.indexOf(sort),
            onChanged: (i) => onSort(PlanSort.values[i]),
          ),
        ],
      ],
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
        if (perDayOptions.length > 1)
          FilterChips(
            key: const ValueKey('perday-filter'),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            options: [for (final v in perDayOptions) perDayLabel(v)],
            selectedIndex: perDayOptions.indexOf(perDay),
            onChanged: (k) => onPerDay(perDayOptions[k]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.gutter, 12, AppSpacing.gutter, 0),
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

/// FR-F06b: the plan card for a Day Pass at a day count no synced row has.
/// Everything on it is the server's quote; while it loads it says so, and
/// a refusal shows the server's own reason (e.g. a supplier that only
/// sells its listed days) with Buy disabled.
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
    final onCard = AppColors.surface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Container(
        key: const ValueKey('daypass-custom-card'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: const [appCardShadow],
        ),
        child: switch (quote) {
          AsyncData(:final value) => Column(
              children: [
                Text(perDayLabel(perDayGb),
                    style: AppTypography.title(color: onCard)),
                const SizedBox(height: 4),
                Text(dayCountLabel(days),
                    style: AppTypography.body(color: onCard)),
                Text(
                  '${dayPassTotalGbLabelOf(value.totalDataGb)} over '
                  '${dayCountLabel(days)}',
                  key: const ValueKey('daypass-custom-total'),
                  textAlign: TextAlign.center,
                  style: AppTypography.caption(
                      color: onCard.withValues(alpha: 0.85)),
                ),
                const SizedBox(height: 10),
                Text(money(value.retailPrice),
                    key: const ValueKey('daypass-custom-price'),
                    style: AppTypography.headline(color: onCard)),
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
                  style: AppTypography.body(color: onCard),
                ),
                if (!_isRefusal(error)) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    key: const ValueKey('daypass-custom-retry'),
                    style: OutlinedButton.styleFrom(
                        foregroundColor: onCard,
                        side: BorderSide(color: onCard)),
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
                SizedBox(
                  width: 18,
                  height: 18,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: onCard),
                ),
                const SizedBox(height: 10),
                Text('Pricing ${dayCountLabel(days)}…',
                    key: const ValueKey('daypass-custom-loading'),
                    textAlign: TextAlign.center,
                    style: AppTypography.body(color: onCard)),
              ],
            ),
        },
      ),
    );
  }
}

/// F01/F02: when a card becomes selected (e.g. from "Recommended for you"
/// while it sits off-screen in the carousel), scroll it into view.
class _RevealWhenSelected extends StatefulWidget {
  const _RevealWhenSelected({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  State<_RevealWhenSelected> createState() => _RevealWhenSelectedState();
}

class _RevealWhenSelectedState extends State<_RevealWhenSelected> {
  @override
  void didUpdateWidget(_RevealWhenSelected oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      // After the width animation has started from the new layout.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Only the carousel scrolls (Scrollable.ensureVisible would also
        // move the page vertically on every card tap).
        final box = context.findRenderObject();
        if (box == null) return;
        Scrollable.of(context, axis: Axis.horizontal).position.ensureVisible(
            box,
            alignment: 0.5,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// F02: the plan cards as a horizontal carousel; the selected card is wider
/// and deep (primary fill, light text) so it stands apart.
class _PlanCarousel extends StatelessWidget {
  const _PlanCarousel({
    required this.plans,
    required this.selectedId,
    required this.priceOf,
    required this.countryName,
    required this.onSelected,
  });

  final List<Product> plans;
  final String? selectedId;
  final String Function(Product) priceOf;
  final String countryName;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    // As tall as the tallest card (notes, Recommended chip, large fonts);
    // a destination has a few dozen plans at most, so build them all.
    return SingleChildScrollView(
      key: const ValueKey('plan-cards'),
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < plans.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              _RevealWhenSelected(
                selected: plans[i].id == selectedId,
                child: _PlanCard(
                  product: plans[i],
                  priceText: priceOf(plans[i]),
                  note: planCardNote(plans[i], plans, countryName: countryName),
                  selected: plans[i].id == selectedId,
                  onTap: () => onSelected(plans[i].id),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.product,
    required this.priceText,
    required this.selected,
    required this.onTap,
    this.note,
  });

  final Product product;
  final String priceText;
  final String? note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.surface : AppColors.ink;
    final soft = selected
        ? AppColors.surface.withValues(alpha: 0.85)
        : AppColors.inkMuted;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        width: selected ? 168 : 128,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [appCardShadow],
        ),
        child: Material(
          color: selected ? AppColors.primary : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? AppColors.primaryDeep : AppColors.line,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            key: ValueKey('plan-card-${product.id}'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(planDataLabel(product),
                        maxLines: 1, style: AppTypography.headline(color: fg)),
                  ),
                  const SizedBox(height: 2),
                  Text(dayCountLabel(product.validityDays),
                      style: AppTypography.caption(color: soft)),
                  if (planShape(product) == PlanShape.dayPass)
                    Text(dayPassTotalLabel(product),
                        key: ValueKey('daypass-total-${product.id}'),
                        textAlign: TextAlign.center,
                        style: AppTypography.caption(color: soft)),
                  if (note != null) ...[
                    const SizedBox(height: 4),
                    Text(note!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(color: fg)),
                  ],
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(priceText,
                        maxLines: 1,
                        style: AppTypography.label(
                            color: selected
                                ? AppColors.surface
                                : AppColors.primary)),
                  ),
                  if (product.isFeatured) ...[
                    const SizedBox(height: 6),
                    // FR-204's real `is_featured` pick, as a filled promo
                    // chip (white on promo is 4.7:1; Design_System §1).
                    DecoratedBox(
                      key: ValueKey('plan-recommended-${product.id}'),
                      decoration: BoxDecoration(
                        color: AppColors.promo,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        child: Text('Recommended',
                            style: AppTypography.caption(
                                color: AppColors.surface)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRows extends StatelessWidget {
  const _InfoRows(
      {required this.product, required this.country, this.validityDays});

  final Product product;
  final Country country;

  /// FR-F06b: the custom day count bought (the row's own when null).
  final int? validityDays;

  @override
  Widget build(BuildContext context) {
    final coverage = product.coverageCountries;
    final multi = coverage != null && coverage.isNotEmpty;
    return IconTileGroup(
      children: [
        IconTileRow(
          key: const ValueKey('plan-info-coverage'),
          icon: Icons.place_outlined,
          title: 'Coverage',
          subtitle: multi ? '${coverage.length} countries' : country.nameEn,
          showChevron: multi,
          onTap: multi
              ? () => showCoverageSheet(context,
                  iso2: country.iso2, name: country.nameEn)
              : null,
        ),
        IconTileRow(
          key: const ValueKey('plan-info-validity'),
          icon: Icons.event_available_outlined,
          accent: AppColors.sky,
          title: 'Validity',
          subtitle: dayCountLabel(validityDays ?? product.validityDays),
          showChevron: false,
        ),
        IconTileRow(
          key: const ValueKey('plan-info-type'),
          icon: Icons.data_usage_rounded,
          accent: AppColors.promo,
          title: 'Plan type',
          subtitle: planTypeLabel(product),
          showChevron: false,
        ),
        IconTileRow(
          key: ValueKey('plan-details-${product.id}'),
          icon: Icons.info_outline,
          accent: AppColors.success,
          title: 'Plan details',
          onTap: () => showPlanDetailSheet(context,
              product: product, countryName: country.nameEn),
        ),
      ],
    );
  }
}
