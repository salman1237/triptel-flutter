import '../data/models/featured_package.dart';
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
