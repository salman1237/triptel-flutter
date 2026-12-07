import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/catalog/application/plan_shape.dart';
import 'package:triptel/features/catalog/data/models/featured_package.dart';
import 'package:triptel/features/catalog/data/models/product.dart';

FeaturedPackage _featured({
  double gb = 10,
  int days = 30,
  bool isUnlimited = false,
  int? countryCount = 127,
}) =>
    FeaturedPackage(
      productId: 'p',
      title: 'Global139 10GB 30Days',
      retailPrice: const Money(11172),
      dataAmountGb: gb,
      validityDays: days,
      isUnlimited: isUnlimited,
      countryCount: countryCount,
      countryIso2: 'GL-139',
      countryName: 'Global139',
      countrySlug: 'global139',
      flagUrl: null,
    );

Product _fixed({double gb = 1, int days = 7}) => Product(
      id: 'f',
      countryId: 1,
      titleEn: 'Fixed',
      dataAmountGb: gb,
      validityDays: days,
      retailPrice: const Money(100),
      isUnlimited: false,
      isActive: true,
      isFeatured: false,
    );

Product _dayPass({double totalGb = 3.5, int days = 7}) => Product(
      id: 'd',
      countryId: 1,
      titleEn: 'Day pass',
      dataAmountGb: totalGb,
      validityDays: days,
      retailPrice: const Money(100),
      isUnlimited: false,
      isActive: true,
      isFeatured: false,
      supplierPeriodNum: days,
    );

Product _unlimited({int days = 3}) => Product(
      id: 'u',
      countryId: 1,
      titleEn: 'Unlimited',
      dataAmountGb: 0,
      validityDays: days,
      retailPrice: const Money(100),
      isUnlimited: true,
      isActive: true,
      isFeatured: false,
    );

void main() {
  group('planShape', () {
    test('supplier_period_num == null && !is_unlimited -> fixed', () {
      expect(planShape(_fixed()), PlanShape.fixed);
    });

    test('supplier_period_num != null -> dayPass', () {
      expect(planShape(_dayPass()), PlanShape.dayPass);
    });

    test('is_unlimited == true -> unlimited, even with a supplier_period_num',
        () {
      final product = Product(
        id: 'x',
        countryId: 1,
        titleEn: 'x',
        dataAmountGb: 0,
        validityDays: 3,
        retailPrice: const Money(100),
        isUnlimited: true,
        isActive: true,
        isFeatured: false,
        supplierPeriodNum: 3,
      );
      expect(planShape(product), PlanShape.unlimited);
    });
  });

  group('planDataLabel', () {
    test('fixed under 1GB shows MB (API.md: 0.10 -> "100 MB")', () {
      expect(planDataLabel(_fixed(gb: 0.10)), '100 MB');
    });

    test('fixed at or above 1GB shows GB', () {
      expect(planDataLabel(_fixed(gb: 3)), '3 GB');
    });

    test('day pass shows the PER-DAY share, not the total', () {
      // total 3.42 GB over 7 days = 0.488... -> rounds to 0.49 GB/day.
      expect(planDataLabel(_dayPass(totalGb: 3.42, days: 7)), '0.49 GB/day');
    });

    test('unlimited always says Unlimited', () {
      expect(planDataLabel(_unlimited()), 'Unlimited');
    });
  });

  group('groupByShape', () {
    test('buckets products by their detected shape', () {
      final groups =
          groupByShape([_fixed(), _dayPass(), _unlimited(), _fixed(gb: 2)]);

      expect(groups[PlanShape.fixed], hasLength(2));
      expect(groups[PlanShape.dayPass], hasLength(1));
      expect(groups[PlanShape.unlimited], hasLength(1));
    });
  });

  group('planCoverageLabel', () {
    test(
        'a product with no coverage_countries (this screen\'s normal case, '
        'single-country destinations) says "1 country"', () {
      expect(planCoverageLabel(_fixed()), '1 country');
    });

    test('a product that does carry coverage_countries uses its real length',
        () {
      final product = Product(
        id: 'r',
        countryId: 1,
        titleEn: 'Regional',
        dataAmountGb: 1,
        validityDays: 7,
        retailPrice: const Money(100),
        isUnlimited: false,
        isActive: true,
        isFeatured: false,
        coverageCountries: const ['Australia', 'United Kingdom'],
      );
      expect(planCoverageLabel(product), '2 countries');
    });
  });

  group('fixedDataSizes / planValidityDays', () {
    test('fixedDataSizes returns distinct sizes, ascending', () {
      final sizes =
          fixedDataSizes([_fixed(gb: 3), _fixed(gb: 1), _fixed(gb: 1)]);
      expect(sizes, [1, 3]);
    });

    test('planValidityDays returns distinct days, ascending', () {
      final days = planValidityDays(
          [_unlimited(days: 10), _unlimited(days: 3), _unlimited(days: 3)]);
      expect(days, [3, 10]);
    });
  });

  group('featuredPackageDataLabel', () {
    test('unlimited shows "Unlimited"', () {
      expect(
          featuredPackageDataLabel(_featured(isUnlimited: true)), 'Unlimited');
    });

    test('fixed shows GB for >= 1 GB', () {
      expect(featuredPackageDataLabel(_featured(gb: 10)), '10 GB');
    });

    test('fixed shows MB for < 1 GB', () {
      expect(featuredPackageDataLabel(_featured(gb: 0.1)), '100 MB');
    });
  });

  group('featuredPackageCoverageLabel', () {
    test('a real country count shows "N countries"', () {
      expect(featuredPackageCoverageLabel(_featured(countryCount: 127)),
          '127 countries');
    });

    test(
        'a null country count (no coverage list at all) omits the line '
        'instead of showing "0 countries"', () {
      expect(
          featuredPackageCoverageLabel(_featured(countryCount: null)), isNull);
    });
  });

  group('FR-R07', () {
    Product p(String id, double gb, int days, int cents,
            {bool unlimited = false, int? period}) =>
        Product(
          id: id,
          countryId: 1,
          titleEn: id,
          dataAmountGb: gb,
          validityDays: days,
          retailPrice: Money(cents),
          isUnlimited: unlimited,
          isActive: true,
          isFeatured: false,
          supplierPeriodNum: period,
        );

    test('plansInOrder: fixed plans by size, then days, then price', () {
      final plans = plansInOrder([
        p('5gb', 5, 30, 900),
        p('1gb-30', 1, 30, 300),
        p('1gb-7b', 1, 7, 250),
        p('1gb-7a', 1, 7, 200),
        p('unl', 0, 3, 500, unlimited: true),
      ], PlanShape.fixed);
      expect(plans.map((x) => x.id), ['1gb-7a', '1gb-7b', '1gb-30', '5gb']);
    });

    test('plansInOrder: unlimited plans by validity days', () {
      final plans = plansInOrder([
        p('u7', 0, 7, 900, unlimited: true),
        p('u3', 0, 3, 500, unlimited: true),
        p('fixed', 1, 1, 100),
      ], PlanShape.unlimited);
      expect(plans.map((x) => x.id), ['u3', 'u7']);
    });

    test('planCardNote: only clashing cards get the supplier title', () {
      final a =
          p('Japan Unlimited-10Mbps 3Days (KDDI)', 0, 3, 1353, unlimited: true);
      final b = p('Japan No-Throttling-Unlimited 3Days (KDDI)', 0, 3, 2076,
          unlimited: true);
      final c =
          p('Japan Unlimited-10Mbps 5Days (KDDI)', 0, 5, 2331, unlimited: true);
      final plans = [a, b, c];
      expect(planCardNote(a, plans, countryName: 'Japan'),
          'Unlimited-10Mbps 3Days (KDDI)');
      expect(planCardNote(b, plans, countryName: 'Japan'),
          'No-Throttling-Unlimited 3Days (KDDI)');
      expect(planCardNote(c, plans, countryName: 'Japan'), isNull);
    });

    test('planCardNote: no note when even the titles are identical', () {
      final a = p('Japan 3.42GB 7Days', 3.42, 7, 966, period: 7);
      final b = p('Japan 3.42GB 7Days ', 3.42, 7, 966, period: 7);
      final c = p('Japan 3.42GB 7Days (IIJ)', 3.42, 7, 1200, period: 7);
      // a and b can't be told apart by title; c can, from both of them --
      // but a/b would still read the same as each other, so they get none.
      expect(planCardNote(a, [a, b], countryName: 'Japan'), isNull);
      expect(planCardNote(c, [a, b, c], countryName: 'Japan'),
          '3.42GB 7Days (IIJ)');
      expect(planCardNote(a, [a, b, c], countryName: 'Japan'), isNull);
    });

    test('planTypeLabel only states what the API fields say', () {
      expect(planTypeLabel(_fixed(gb: 3)), 'Data plan · 3 GB total');
      expect(
          planTypeLabel(_dayPass(totalGb: 7, days: 7)), 'Day Pass · 1 GB/day');
      expect(planTypeLabel(_unlimited()), 'Unlimited data');
    });
  });
}
