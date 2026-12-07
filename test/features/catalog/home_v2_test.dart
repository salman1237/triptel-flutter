import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/features/catalog/application/home_v2.dart';
import 'package:triptel/features/catalog/data/models/featured_package.dart';
import 'package:triptel/features/catalog/data/models/product.dart';

Product _p(int cents, {bool active = true}) => Product(
      id: 'p$cents',
      countryId: 1,
      titleEn: 'x',
      dataAmountGb: 1,
      validityDays: 7,
      retailPrice: Money(cents),
      isUnlimited: false,
      isActive: active,
      isFeatured: false,
    );

CurrentUser _u({String username = 'alice', String? fullName}) => CurrentUser(
      id: 'u',
      email: 'a@example.com',
      username: username,
      role: 'USER',
      status: 'ACTIVE',
      fullName: fullName,
    );

FeaturedPackage _f(int? count, String slug) => FeaturedPackage(
      productId: slug,
      title: slug,
      retailPrice: const Money(100),
      dataAmountGb: 1,
      validityDays: 7,
      isUnlimited: false,
      countryCount: count,
      countryIso2: slug,
      countryName: slug,
      countrySlug: slug,
      flagUrl: null,
    );

void main() {
  test('FR-R05: minRetailPrice is the lowest active product price', () {
    expect(minRetailPrice([_p(499), _p(249), _p(999)]), const Money(249));
    expect(minRetailPrice([_p(100, active: false), _p(300)]), const Money(300));
  });

  test('FR-R05: minRetailPrice is null with no active products', () {
    expect(minRetailPrice(const []), isNull);
    expect(minRetailPrice([_p(100, active: false)]), isNull);
  });

  test('FR-R05: greetingName prefers the first word of full_name', () {
    expect(greetingName(_u(fullName: '  Sharif  Ahmed ')), 'Sharif');
    expect(greetingName(_u(fullName: '')), 'alice');
    expect(greetingName(_u(fullName: null, username: 'bob')), 'bob');
    expect(greetingName(_u(username: ' ')), isNull);
    expect(greetingName(null), isNull);
  });

  test('FR-R05: bannerPackage skips packages with no real coverage count', () {
    expect(
        bannerPackage([_f(null, 'a'), _f(0, 'b'), _f(127, 'c')])!.countrySlug,
        'c');
    expect(bannerPackage([_f(null, 'a')]), isNull);
    expect(bannerPackage(const []), isNull);
  });
}
