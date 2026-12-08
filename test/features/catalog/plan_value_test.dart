import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/catalog/application/plan_shape.dart';
import 'package:triptel/features/catalog/data/models/product.dart';

Product _p(String id,
        {double gb = 1,
        int days = 7,
        int cents = 100,
        int? period,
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
      isFeatured: false,
      supplierPeriodNum: period,
    );

void main() {
  group('FR-F19 bestValuePlanId', () {
    test('the Fixed plan with the lowest price per GB', () {
      // 1 GB @ 3.00 = 3.00/GB, 5 GB @ 10.00 = 2.00/GB, 10 GB @ 25.00 = 2.50/GB.
      final plans = [
        _p('1gb', gb: 1, cents: 300),
        _p('5gb', gb: 5, cents: 1000),
        _p('10gb', gb: 10, cents: 2500),
      ];
      expect(bestValuePlanId(plans), '5gb');
    });

    test('a tie goes to the bigger plan', () {
      final plans = [
        _p('2gb', gb: 2, cents: 400),
        _p('4gb', gb: 4, cents: 800),
        _p('1gb', gb: 1, cents: 500),
      ];
      expect(bestValuePlanId(plans), '4gb');
    });

    test('a same-size tie is stable: the longer plan, then the id', () {
      final plans = [
        _p('5gb7', gb: 5, days: 7, cents: 1000),
        _p('5gb30', gb: 5, days: 30, cents: 1000),
        _p('1gb', gb: 1, cents: 500),
      ];
      expect(bestValuePlanId(plans), '5gb30');
      expect(bestValuePlanId(plans.reversed.toList()), '5gb30');
    });

    test('no badge with fewer than two sizes to compare', () {
      expect(bestValuePlanId([_p('only', gb: 3, cents: 300)]), isNull);
      // Same size twice is not a value comparison either.
      expect(
          bestValuePlanId([
            _p('a', gb: 3, days: 7, cents: 300),
            _p('b', gb: 3, days: 30, cents: 500),
          ]),
          isNull);
    });

    test('no badge when every plan costs the same per GB', () {
      expect(
          bestValuePlanId([
            _p('a', gb: 1, cents: 200),
            _p('b', gb: 2, cents: 400),
          ]),
          isNull);
    });

    test('Day Pass, Unlimited and zero-GB rows are never compared', () {
      expect(
          bestValuePlanId([
            _p('dp', gb: 7, cents: 100, period: 7),
            _p('unl', gb: 0, cents: 100, unlimited: true),
            _p('zero', gb: 0, cents: 50),
            _p('fixed', gb: 1, cents: 300),
          ]),
          isNull);
    });
  });

  group('FR-F19 pricePerGb', () {
    test('Fixed plans over 1 GB: price / GB in EUR cents, rounded', () {
      expect(pricePerGb(_p('a', gb: 3, cents: 1000)), const Money(333));
      expect(pricePerGb(_p('b', gb: 1.5, cents: 300)), const Money(200));
    });

    test('nothing for 1 GB or less (it would repeat the price)', () {
      expect(pricePerGb(_p('a', gb: 1, cents: 300)), isNull);
      expect(pricePerGb(_p('b', gb: 0.5, cents: 300)), isNull);
    });

    test('nothing for Day Pass or Unlimited', () {
      expect(pricePerGb(_p('dp', gb: 7, cents: 700, period: 7)), isNull);
      expect(pricePerGb(_p('u', gb: 0, cents: 700, unlimited: true)), isNull);
    });
  });

  group('FR-F19 lowestPrice / planCountLabel', () {
    test('the cheapest active price, or null when there are none', () {
      expect(lowestPrice([_p('a', cents: 500), _p('b', cents: 300)]),
          const Money(300));
      expect(lowestPrice(const []), isNull);
    });

    test('"1 plan", "N plans"', () {
      expect(planCountLabel(1), '1 plan');
      expect(planCountLabel(0), '0 plans');
      expect(planCountLabel(12), '12 plans');
    });
  });
}
