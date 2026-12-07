import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import '../../auth/data/models/current_user.dart';
import '../data/models/featured_package.dart';
import '../data/models/product.dart';
import 'catalog_providers.dart';

/// FR-R05: a destination's "From" price -- the lowest real `retail_price`
/// among its active products (EUR). Null when it has none, so the card
/// shows no price rather than an invented one.
Money? minRetailPrice(List<Product> products) {
  Money? min;
  for (final p in products) {
    if (!p.isActive) continue;
    if (min == null || p.retailPrice < min) min = p.retailPrice;
  }
  return min;
}

/// The "From" price for one destination slug, off FR-204's own
/// `GET /catalog/destinations/{slug}` (cached per slug by
/// [destinationProvider], so opening that destination later is instant).
final destinationFromPriceProvider =
    FutureProvider.family<Money?, String>((ref, slug) async {
  final destination = await ref.watch(destinationProvider(slug).future);
  return minRetailPrice(destination.products);
});

/// FR-R05 greeting name: the first word of `full_name`, else `username`;
/// null (→ "Hi there") when signed out or `/auth/me` hasn't loaded.
String? greetingName(CurrentUser? user) {
  if (user == null) return null;
  final first = (user.fullName ?? '').trim().split(RegExp(r'\s+')).first;
  if (first.isNotEmpty) return first;
  final username = user.username.trim();
  return username.isEmpty ? null : username;
}

/// FR-R05 banner: the first featured package that has a real coverage
/// count. Null hides the banner -- never "Global eSIMs for 0+ countries".
FeaturedPackage? bannerPackage(List<FeaturedPackage> packages) {
  for (final p in packages) {
    final count = p.countryCount;
    if (count != null && count > 0) return p;
  }
  return null;
}
