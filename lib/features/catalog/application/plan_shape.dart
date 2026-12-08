export '../../../core/format/day_count.dart';
import '../../../core/format/day_count.dart';
import '../data/models/featured_package.dart';
import '../../../core/money/money.dart';
import '../data/models/product.dart';

/// FR-202b: a featured package's data label -- `GET /catalog/featured`
/// never carries `supplier_period_num`, so Day Pass isn't a representable
/// shape here (unlike [planDataLabel]'s full `Product`-based detection);
/// only Unlimited vs. the plain fixed-size label apply.
String featuredPackageDataLabel(FeaturedPackage package) =>
    package.isUnlimited ? 'Unlimited' : _fixedDataLabel(package.dataAmountGb);

/// FR-202b: "N countries", or nothing when the product has no coverage
/// list at all (API.md §3: `country_count` is null for a plain VivaPe
/// "Global" row -- never show "0 countries" in that case).
String? featuredPackageCoverageLabel(FeaturedPackage package) {
  final count = package.countryCount;
  if (count == null) return null;
  return '$count countries';
}

/// FR-204's plan-shape detection, kept pure/testable (Architecture.md,
/// API.md §3's detection table):
/// Fixed data: `supplier_period_num == null && !is_unlimited`.
/// Day Pass: `supplier_period_num != null`.
/// Unlimited: `is_unlimited == true`.
enum PlanShape { fixed, dayPass, unlimited }

PlanShape planShape(Product product) {
  if (product.isUnlimited) return PlanShape.unlimited;
  if (product.supplierPeriodNum != null) return PlanShape.dayPass;
  return PlanShape.fixed;
}

/// The data-size label per API.md §3: Fixed shows the plan size ("100 MB"
/// below 1 GB, else "{X} GB"); Day Pass shows the PER-DAY share ("{X}
/// GB/day") since `dataAmountGb` on a day pass is the total over all days;
/// Unlimited just says "Unlimited".
String planDataLabel(Product product) => switch (planShape(product)) {
      PlanShape.unlimited => 'Unlimited',
      PlanShape.fixed => _fixedDataLabel(product.dataAmountGb),
      PlanShape.dayPass =>
        '${_trimTrailingZeros(product.dataAmountGb / product.validityDays)} GB/day',
    };

String _fixedDataLabel(double gb) {
  if (gb < 1) return '${(gb * 1000).round()} MB';
  return '${_trimTrailingZeros(gb)} GB';
}

String _trimTrailingZeros(double value) {
  final rounded = (value * 100).round() / 100;
  var text = rounded.toStringAsFixed(2);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  text = text.replaceFirst(RegExp(r'\.$'), '');
  return text;
}

/// Groups [products] by their plan shape, for the Data/Day Pass/Unlimited
/// toggle -- only shapes with at least one product should offer a tab
/// (API.md's plan shapes don't all exist for every destination).
Map<PlanShape, List<Product>> groupByShape(List<Product> products) {
  final groups = <PlanShape, List<Product>>{};
  for (final product in products) {
    (groups[planShape(product)] ??= []).add(product);
  }
  return groups;
}

/// Fixed plans' wheel dimension: distinct data sizes, ascending.
List<double> fixedDataSizes(List<Product> products) =>
    (products.map((p) => p.dataAmountGb).toSet().toList()..sort());

/// Day Pass/Unlimited plans' wheel dimension: distinct validity days,
/// ascending.
List<int> planValidityDays(List<Product> products) =>
    (products.map((p) => p.validityDays).toSet().toList()..sort());

/// FR-204's "coverage" row fact. `GET /catalog/destinations/{slug}` only
/// returns a single country's own products, which are never regional
/// (API.md §3: `coverage_countries` is non-null only for regional
/// products) -- so every plan on this screen covers exactly the one
/// destination country. Falls back to the real coverage list's length on
/// the off chance a product here ever does carry one.
String planCoverageLabel(Product product) {
  final coverage = product.coverageCountries;
  if (coverage != null && coverage.isNotEmpty) {
    return '${coverage.length} countries';
  }
  return '1 country';
}

/// FR-R07: the plan cards for one shape, in browsing order -- by data size
/// (Fixed) or validity (Day Pass/Unlimited), then days, then price.
List<Product> plansInOrder(List<Product> products, PlanShape shape) {
  final plans = products.where((p) => planShape(p) == shape).toList();
  plans.sort((a, b) {
    final byPrimary = shape == PlanShape.fixed
        ? a.dataAmountGb.compareTo(b.dataAmountGb)
        : a.validityDays.compareTo(b.validityDays);
    if (byPrimary != 0) return byPrimary;
    final byDays = a.validityDays.compareTo(b.validityDays);
    if (byDays != 0) return byDays;
    return a.retailPrice.eurCents.compareTo(b.retailPrice.eurCents);
  });
  return plans;
}

/// FR-R07's "Plan type" info row, from the API's own shape fields only
/// (API.md §3) -- never a claim like "no calls & SMS" the API doesn't make.
String planTypeLabel(Product product) => switch (planShape(product)) {
      PlanShape.fixed => 'Data plan · ${planDataLabel(product)} total',
      PlanShape.dayPass => 'Day Pass · ${planDataLabel(product)}',
      PlanShape.unlimited => 'Unlimited data',
    };

/// FR-R07: when two cards would read the same (same data label and days --
/// e.g. Japan's "Unlimited-10Mbps 3Days (KDDI)" vs "No-Throttling-Unlimited
/// 3Days (KDDI)"), the card also shows the supplier's own title, minus the
/// leading country name, so they can be told apart. Null when the card is
/// already unique -- or when the title wouldn't tell it apart either (beta
/// has plans identical even by title; DECISIONS.md 2026-12-07).
String? planCardNote(Product product, List<Product> plans,
    {required String countryName}) {
  final label = planDataLabel(product);
  final clashes = plans
      .where((p) =>
          p.id != product.id &&
          p.validityDays == product.validityDays &&
          planDataLabel(p) == label)
      .toList();
  if (clashes.isEmpty) return null;
  final note = _withoutCountry(product.titleEn, countryName);
  final distinguishes =
      clashes.every((p) => _withoutCountry(p.titleEn, countryName) != note);
  return distinguishes ? note : null;
}

String _withoutCountry(String title, String countryName) {
  final t = title.trim();
  final prefix = '${countryName.trim()} ';
  return t.toLowerCase().startsWith(prefix.toLowerCase())
      ? t.substring(prefix.length).trim()
      : t;
}

/// FR-F01: the destination's admin-featured picks (`is_featured`, API.md
/// §3: the per-country recommended product), in browsing order. Empty
/// means the "Recommended for you" section is hidden.
List<Product> featuredPlans(List<Product> products) => [
      for (final shape in PlanShape.values)
        ...plansInOrder(products, shape).where((p) => p.isFeatured),
    ];

/// FR-F05: how Fixed Data cards can be ordered.
enum PlanSort {
  price('Price'),
  days('Days'),
  data('Data');

  const PlanSort(this.label);
  final String label;
}

/// FR-F05: Fixed Data plans narrowed to [dataGb] / [days] (null = any),
/// then ordered by [sort] (ties: price, then data, then days).
/// FR-F19: [descending] flips only the chosen key -- ties still list the
/// cheapest / smallest first.
List<Product> filterFixedPlans(
  List<Product> plans, {
  double? dataGb,
  int? days,
  PlanSort sort = PlanSort.data,
  bool descending = false,
}) {
  final out = plans
      .where((p) => dataGb == null || p.dataAmountGb == dataGb)
      .where((p) => days == null || p.validityDays == days)
      .toList();
  int price(Product a, Product b) =>
      a.retailPrice.eurCents.compareTo(b.retailPrice.eurCents);
  int data(Product a, Product b) => a.dataAmountGb.compareTo(b.dataAmountGb);
  int byDays(Product a, Product b) => a.validityDays.compareTo(b.validityDays);
  final order = switch (sort) {
    PlanSort.price => [price, data, byDays],
    PlanSort.days => [byDays, price, data],
    PlanSort.data => [data, byDays, price],
  };
  out.sort((a, b) {
    for (var i = 0; i < order.length; i++) {
      final r = order[i](a, b);
      if (r != 0) return i == 0 && descending ? -r : r;
    }
    return 0;
  });
  return out;
}

/// FR-F05: the data-size label for a filter chip ("100 MB", "3 GB").
String fixedSizeLabel(double gb) => _fixedDataLabel(gb);

/// FR-F06: a Day Pass product's per-day allowance, rounded to the label's
/// own precision so "0.49" from 3.42/7 and 7.35/15 group together.
/// A (malformed) zero-day row counts its whole allowance as one day rather
/// than dividing by zero.
double dayPassPerDayGb(Product p) =>
    (p.dataAmountGb / (p.validityDays > 0 ? p.validityDays : 1) * 100).round() /
    100;

/// FR-F06: distinct per-day allowances, ascending.
List<double> dayPassPerDayOptions(List<Product> dayPasses) =>
    (dayPasses.map(dayPassPerDayGb).toSet().toList()..sort());

/// FR-F06: the real day counts on offer for one per-day allowance,
/// ascending -- what the (− days +) stepper steps through.
List<int> dayPassDayOptions(List<Product> dayPasses, double perDayGb) =>
    (dayPasses
        .where((p) => dayPassPerDayGb(p) == perDayGb)
        .map((p) => p.validityDays)
        .toSet()
        .toList()
      ..sort());

/// FR-F06: the products matching a per-day allowance and day count,
/// cheapest first (several suppliers can sell the same shape).
List<Product> dayPassMatches(
        List<Product> dayPasses, double perDayGb, int days) =>
    dayPasses
        .where((p) => dayPassPerDayGb(p) == perDayGb && p.validityDays == days)
        .toList()
      ..sort(
          (a, b) => a.retailPrice.eurCents.compareTo(b.retailPrice.eurCents));

/// FR-F06: "0.49 GB/day" label for a per-day chip.
String perDayLabel(double perDayGb) => '${_trimTrailingZeros(perDayGb)} GB/day';

/// FR-F06: a Day Pass total, e.g. "3.42 GB over 7 days".
String dayPassTotalLabel(Product p) =>
    '${_trimTrailingZeros(p.dataAmountGb)} GB over ${dayCountLabel(p.validityDays)}';

/// FR-F06: the stepper's total, e.g. "3.42 GB total".
String dayPassTotalGbLabel(Product p) =>
    '${_trimTrailingZeros(p.dataAmountGb)} GB total';

/// FR-F06b: the same label for a quoted total (custom days).
String dayPassTotalGbLabelOf(double totalGb) =>
    '${_trimTrailingZeros(totalGb)} GB total';

/// FR-F19: the "Best value" badge -- the Fixed plan with the lowest price
/// per GB (a tie goes to the bigger plan). Null when there is nothing to
/// compare: fewer than two distinct sizes, or every plan costing the same
/// per GB. Day Pass / Unlimited rows never take part (no comparable GB).
/// Ties: the bigger plan, then the longer one, then the id (stable).
String? bestValuePlanId(List<Product> plans) {
  final fixed = [
    for (final p in plans)
      if (planShape(p) == PlanShape.fixed && p.dataAmountGb > 0) p,
  ];
  if (fixed.map((p) => p.dataAmountGb).toSet().length < 2) return null;
  double perGb(Product p) => p.retailPrice.eurCents / p.dataAmountGb;
  final rates = fixed.map(perGb).toList();
  final min = rates.reduce((a, b) => a < b ? a : b);
  final max = rates.reduce((a, b) => a > b ? a : b);
  if ((max - min).abs() < 0.005) return null;
  final best = fixed.where((p) => (perGb(p) - min).abs() < 0.005).toList()
    ..sort((a, b) {
      final byGb = b.dataAmountGb.compareTo(a.dataAmountGb);
      if (byGb != 0) return byGb;
      final byDays = b.validityDays.compareTo(a.validityDays);
      return byDays != 0 ? byDays : a.id.compareTo(b.id);
    });
  return best.first.id;
}

/// FR-F19: a Fixed plan's price per GB (EUR cents, rounded) -- the hint
/// under bigger plans' prices. Null at 1 GB or less (it would just repeat
/// the price) and for Day Pass / Unlimited.
Money? pricePerGb(Product p) {
  if (planShape(p) != PlanShape.fixed || p.dataAmountGb <= 1) return null;
  return Money((p.retailPrice.eurCents / p.dataAmountGb).round());
}

/// FR-F19: the hero's "from" price -- the cheapest of [plans].
Money? lowestPrice(List<Product> plans) => plans.isEmpty
    ? null
    : plans
        .map((p) => p.retailPrice)
        .reduce((a, b) => a.eurCents <= b.eurCents ? a : b);

/// FR-F19: "1 plan" / "12 plans".
String planCountLabel(int n) => n == 1 ? '1 plan' : '$n plans';
