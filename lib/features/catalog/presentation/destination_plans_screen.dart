import 'package:flutter/material.dart';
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
import '../application/plan_shape.dart';
import '../application/share_destination.dart';
import '../data/models/country.dart';
import '../data/models/destination.dart';
import '../data/models/product.dart';
import 'coverage_sheet.dart';
import 'plan_detail_sheet.dart';

/// FR-204 / FR-R07 (screenbook p04): package details at `/explore/<slug>`.
/// Gradient hero with the flag (the API has no destination photos),
/// "{Country} eSIM", plan-shape chips (only shapes that exist), horizontal
/// plan cards, info rows (Coverage, Validity, Plan type, Plan details) and
/// a sticky "Buy Now" that runs FR-301's compatibility gate before FR-302's
/// checkout. No Network/Hotspot rows: `coverage_networks` isn't carrier
/// names and hotspot isn't in the API (API.md §3).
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
            onShapeChanged: (shape) => setState(() {
              _shape = shape;
              _selectedProductId = null;
            }),
            onProductSelected: (id) => setState(() => _selectedProductId = id),
            onBuy: (product) => runPreCheckoutCompatibilityGate(
              context,
              ref,
              onContinue: () => context.push(
                '/checkout/review',
                extra: CheckoutReviewArgs(
                  product: product,
                  countryName: value.country.nameEn,
                  flagUrl: value.country.flagUrl,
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
    required this.onShapeChanged,
    required this.onProductSelected,
    required this.onBuy,
  });

  final Destination destination;
  final PlanShape? shape;
  final String? selectedProductId;
  final ValueChanged<PlanShape> onShapeChanged;
  final ValueChanged<String> onProductSelected;
  final ValueChanged<Product> onBuy;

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
    final plans = plansInOrder(active, effectiveShape);
    // The first card is selected until the user picks another, so "Buy Now"
    // always names a real plan (p04 opens with one selected).
    final selected = plans.isEmpty
        ? null
        : plans.firstWhere((p) => p.id == selectedProductId,
            orElse: () => plans.first);

    final rate = ref.watch(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.watch(currencyPreferenceProvider).valueOrNull;
    String price(Product p) => (rate == null || code == null)
        ? ''
        : formatMoney(p.retailPrice, currencyCode: code, rateToBase: rate);

    final country = destination.country;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _Hero(country: country),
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
                          style:
                              AppTypography.headline(color: AppColors.primary)),
                  ],
                ),
              ),
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.gutter, 6, AppSpacing.gutter, 0),
                  // The supplier's own title: the one field that tells
                  // otherwise-identical plans apart (e.g. "10Mbps" vs
                  // "No-Throttling" unlimited).
                  child: Text(selected.titleEn,
                      key: const ValueKey('plans-selected-title'),
                      style: AppTypography.caption(color: AppColors.inkMuted)),
                ),
              if (shapes.length > 1) ...[
                const SizedBox(height: 16),
                FilterChips(
                  key: const ValueKey('plan-shape-chips'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                  options: [for (final s in shapes) _shapeLabels[s]!],
                  selectedIndex: shapes.indexOf(effectiveShape),
                  onChanged: (i) => onShapeChanged(shapes[i]),
                ),
              ],
              const SizedBox(height: 16),
              if (plans.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.gutter),
                  child: EmptyState(
                    icon: Icons.sim_card_outlined,
                    message: 'No plans available for this destination.',
                  ),
                )
              else
                // The row is as tall as its tallest card (notes, the
                // Recommended chip and large font scales all fit -- NFR
                // text scale 1.3), and every card stretches to match.
                // A destination has a few dozen plans at most, so building
                // them all at once is fine.
                SingleChildScrollView(
                  key: const ValueKey('plan-cards'),
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < plans.length; i++) ...[
                          if (i > 0) const SizedBox(width: 12),
                          _PlanCard(
                            product: plans[i],
                            priceText: price(plans[i]),
                            note: planCardNote(plans[i], plans,
                                countryName: country.nameEn),
                            selected: plans[i].id == selected?.id,
                            onTap: () => onProductSelected(plans[i].id),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.gutter, 20, AppSpacing.gutter, 24),
                  child: _InfoRows(product: selected, country: country),
                ),
            ],
          ),
        ),
        StickyTotalBar(
          totalText: selected == null ? 'No plan selected' : price(selected),
          ctaLabel: 'Buy Now',
          onPressed: selected == null ? null : () => onBuy(selected),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.country});

  final Country country;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        borderRadius:
            BorderRadius.vertical(bottom: Radius.circular(AppRadius.sheet)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.night, AppColors.primary, AppColors.bannerSky],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, AppSpacing.gutter, 28),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon:
                        const Icon(Icons.arrow_back, color: AppColors.surface),
                  ),
                  const Spacer(),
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
                  const CurrencyPillSwitcher(),
                ],
              ),
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 4),
                  boxShadow: const [appCardShadow],
                ),
                child: FlagAvatar(flagUrl: country.flagUrl, size: 96),
              ),
            ],
          ),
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
    return Semantics(
      selected: selected,
      button: true,
      child: Container(
        width: 128,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [appCardShadow],
        ),
        child: Material(
          color: selected ? AppColors.lilac100 : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? AppColors.primary : AppColors.line,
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
                        maxLines: 1, style: AppTypography.headline()),
                  ),
                  const SizedBox(height: 2),
                  Text('${product.validityDays} days',
                      // inkMuted on the lilac selected fill is under 4.5:1.
                      style: AppTypography.caption(
                          color:
                              selected ? AppColors.ink : AppColors.inkMuted)),
                  if (note != null) ...[
                    const SizedBox(height: 4),
                    Text(note!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(color: AppColors.ink)),
                  ],
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(priceText,
                        maxLines: 1,
                        style: AppTypography.label(color: AppColors.primary)),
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
  const _InfoRows({required this.product, required this.country});

  final Product product;
  final Country country;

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
          subtitle: '${product.validityDays} days',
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
