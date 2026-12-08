import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/catalog/application/plan_shape.dart';
import 'package:triptel/features/catalog/data/models/product.dart';

Product _p(String id,
        {double gb = 1,
        int days = 7,
        int cents = 100,
        int? period,
        bool featured = false,
        bool unlimited = false}) =>
    Product(
      id: id,
      countryId: 1,
      titleEn: id,
      dataAmountGb: gb,
      validityDays: days,
      retailPrice: Money(cents),
      isUnlimited: unlimited,
      isActive: true,
      isFeatured: featured,
      supplierPeriodNum: period,
    );

void main() {
  group('FR-F01 featuredPlans', () {
    test('only is_featured products, in browsing order', () {
      final plans = [
        _p('a', gb: 3),
        _p('b', gb: 1, featured: true),
        _p('c', unlimited: true, gb: 0, featured: true),
      ];
      expect(featuredPlans(plans).map((p) => p.id), ['b', 'c']);
    });
    test('none featured -> empty (section hidden)', () {
      expect(featuredPlans([_p('a'), _p('b')]), isEmpty);
    });
  });

  group('FR-F05 filterFixedPlans', () {
    final plans = [
      _p('1gb7', gb: 1, days: 7, cents: 300),
      _p('1gb30', gb: 1, days: 30, cents: 500),
      _p('5gb7', gb: 5, days: 7, cents: 200),
      _p('5gb30', gb: 5, days: 30, cents: 900),
    ];
    test('filters by data size and/or days', () {
      expect(filterFixedPlans(plans, dataGb: 1).map((p) => p.id),
          ['1gb7', '1gb30']);
      expect(filterFixedPlans(plans, days: 30).map((p) => p.id),
          ['1gb30', '5gb30']);
      expect(filterFixedPlans(plans, dataGb: 5, days: 7).map((p) => p.id),
          ['5gb7']);
    });
    test('sorts by price, days or data', () {
      expect(filterFixedPlans(plans, sort: PlanSort.price).map((p) => p.id),
          ['5gb7', '1gb7', '1gb30', '5gb30']);
      expect(filterFixedPlans(plans, sort: PlanSort.days).map((p) => p.id),
          ['5gb7', '1gb7', '1gb30', '5gb30']);
      expect(filterFixedPlans(plans, sort: PlanSort.data).map((p) => p.id),
          ['1gb7', '1gb30', '5gb7', '5gb30']);
    });
    test('FR-F19: descending flips the chosen key; ties stay cheapest first',
        () {
      List<String> desc(PlanSort s) =>
          filterFixedPlans(plans, sort: s, descending: true)
              .map((p) => p.id)
              .toList();
      expect(desc(PlanSort.price), ['5gb30', '1gb30', '1gb7', '5gb7']);
      expect(desc(PlanSort.days), ['1gb30', '5gb30', '5gb7', '1gb7']);
      expect(desc(PlanSort.data), ['5gb7', '5gb30', '1gb7', '1gb30']);
    });
  });

  group('FR-F06 day pass options', () {
    // China-like: 3.42 GB / 7 d and 7.35 GB / 15 d are both 0.49 GB/day.
    final passes = [
      _p('049x7', gb: 3.42, days: 7, period: 7, cents: 1362),
      _p('049x15', gb: 7.35, days: 15, period: 15, cents: 2700),
      _p('1x7', gb: 7, days: 7, period: 7, cents: 1770),
      _p('049x7b', gb: 3.42, days: 7, period: 7, cents: 1417),
    ];
    test('per-day allowances group equal labels', () {
      expect(dayPassPerDayOptions(passes), [0.49, 1.0]);
      expect(perDayLabel(0.49), '0.49 GB/day');
    });
    test('day counts on offer for one allowance', () {
      expect(dayPassDayOptions(passes, 0.49), [7, 15]);
      expect(dayPassDayOptions(passes, 1.0), [7]);
    });
    test('matches are the products of that allowance + days, cheapest first',
        () {
      expect(dayPassMatches(passes, 0.49, 7).map((p) => p.id),
          ['049x7', '049x7b']);
      expect(dayPassMatches(passes, 0.49, 15).map((p) => p.id), ['049x15']);
    });
    test('total label', () {
      expect(dayPassTotalLabel(passes.first), '3.42 GB over 7 days');
    });
  });
}
