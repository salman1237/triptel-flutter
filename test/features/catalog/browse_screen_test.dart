import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/catalog_api.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/features/catalog/data/models/destination.dart';
import 'package:triptel/features/catalog/data/models/featured_package.dart';
import 'package:triptel/features/catalog/data/models/product.dart';
import 'package:triptel/features/catalog/presentation/browse_screen.dart';

const _japan = Country(
    id: 107, iso2: 'JP', nameEn: 'Japan', isActive: true, slug: 'japan');
const _france = Country(
    id: 75, iso2: 'FR', nameEn: 'France', isActive: true, slug: 'france');
const _aukus = Country(
  id: 3,
  iso2: 'AUKUS-3',
  nameEn: 'AUKUS(3 countries)',
  isActive: true,
  slug: 'aukus-3-countries',
  region: 'Regional',
);
const _global = Country(
  id: 9,
  iso2: 'GL-139',
  nameEn: 'Global139',
  isActive: true,
  slug: 'global139',
  region: 'Regional',
);

class _FakeCatalogApi implements CatalogApi {
  final searches = <String?>[];
  bool failSearch = false;

  /// When set, a search for this query waits on the completer, so a test
  /// can make an older request finish after a newer one.
  final held = <String, Completer<void>>{};

  @override
  Future<List<Country>> getCountries({
    String? search,
    bool popularOnly = false,
  }) async {
    searches.add(search);
    if (failSearch && search != null) throw Exception('network down');
    if (held[search] != null) await held[search]!.future;
    const all = [_japan, _france, _aukus, _global];
    if (search != null && search.isNotEmpty) {
      return all
          .where((c) => c.nameEn.toLowerCase().contains(search.toLowerCase()))
          .toList();
    }
    return all;
  }

  @override
  Future<List<FeaturedPackage>> getFeaturedPackages() async => const [];

  @override
  Future<List<String>> getCoverageCountries(String iso2) async =>
      const ['Australia', 'United Kingdom', 'United States'];

  @override
  Future<Destination> getDestination(String slug) => throw UnimplementedError();

  @override
  Future<Product> getProduct(String productId) => throw UnimplementedError();
}

Future<_FakeCatalogApi> _pump(WidgetTester tester,
    {BrowseTab tab = BrowseTab.countries, List<String>? opened}) async {
  final api = _FakeCatalogApi();
  final router = GoRouter(
    initialLocation: '/browse',
    routes: [
      GoRoute(
          path: '/browse', builder: (_, __) => BrowseScreen(initialTab: tab)),
      GoRoute(
        path: '/explore/:slug',
        builder: (_, state) {
          opened?.add(state.pathParameters['slug']!);
          return const Scaffold(body: Text('plans'));
        },
      ),
    ],
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [catalogApiProvider.overrideWithValue(api)],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return api;
}

Finder _row(String slug) => find.byKey(ValueKey('browse-row-$slug'));

void main() {
  testWidgets('FR-R06: Countries tab lists real countries, not regionals',
      (tester) async {
    await _pump(tester);
    expect(find.text('Browse Packages'), findsOneWidget);
    expect(_row('japan'), findsOneWidget);
    expect(_row('france'), findsOneWidget);
    expect(_row('aukus-3-countries'), findsNothing);
    expect(_row('global139'), findsNothing);
  });

  testWidgets('FR-R06: a continent chip filters the Countries tab',
      (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('filter-chip-Europe')));
    await tester.pumpAndSettle();
    expect(_row('france'), findsOneWidget);
    expect(_row('japan'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-All')));
    await tester.pumpAndSettle();
    expect(_row('japan'), findsOneWidget);
  });

  testWidgets('FR-R06: Regional and Global tabs split the regional entries',
      (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('filter-chip-Regional')));
    await tester.pumpAndSettle();
    expect(_row('aukus-3-countries'), findsOneWidget);
    expect(_row('global139'), findsNothing);
    expect(_row('japan'), findsNothing);
    // Continent chips are a Countries-tab thing only.
    expect(find.byKey(const ValueKey('browse-continents')), findsNothing);
    // FR-203's real coverage count, from the products endpoint.
    expect(find.text('3 countries'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Global')));
    await tester.pumpAndSettle();
    expect(_row('global139'), findsOneWidget);
    expect(_row('aukus-3-countries'), findsNothing);
  });

  testWidgets('FR-R06: initialTab opens straight on Global', (tester) async {
    await _pump(tester, tab: BrowseTab.global);
    expect(_row('global139'), findsOneWidget);
    expect(_row('japan'), findsNothing);
  });

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(
        find.byKey(const ValueKey('browse-search-field')), text);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
  }

  testWidgets('FR-R06: search calls the API, narrowed to the selected tab',
      (tester) async {
    final api = await _pump(tester);
    await search(tester, 'a'); // Japan, France, AUKUS, Global139 all match
    expect(api.searches, contains('a'));
    expect(_row('japan'), findsOneWidget);
    expect(_row('france'), findsOneWidget);
    expect(_row('aukus-3-countries'), findsNothing);
    expect(_row('global139'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Global')));
    await tester.pumpAndSettle();
    expect(_row('global139'), findsOneWidget);
    expect(_row('japan'), findsNothing);
  });

  testWidgets(
      'FR-R06: an older search finishing late never replaces newer '
      'results', (tester) async {
    final api = await _pump(tester);
    final slow = api.held['j'] = Completer<void>();
    await tester.enterText(
        find.byKey(const ValueKey('browse-search-field')), 'j');
    await tester.pump(const Duration(milliseconds: 450)); // 'j' in flight
    await search(tester, 'fra');
    expect(_row('france'), findsOneWidget);

    slow.complete(); // 'j' (Japan) lands after 'fra'
    await tester.pumpAndSettle();
    expect(_row('france'), findsOneWidget);
    expect(_row('japan'), findsNothing);
  });

  testWidgets("FR-R06: a new query hides the old query's rows at once",
      (tester) async {
    await _pump(tester);
    await search(tester, 'jap');
    expect(_row('japan'), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('browse-search-field')), 'fra');
    await tester.pump(); // still inside the 400 ms debounce
    expect(_row('japan'), findsNothing);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(_row('france'), findsOneWidget);
  });

  testWidgets('FR-R06: a failed search shows ErrorState, retry recovers',
      (tester) async {
    final api = await _pump(tester);
    api.failSearch = true;
    await tester.enterText(
        find.byKey(const ValueKey('browse-search-field')), 'jap');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(find.text("We couldn't search destinations."), findsOneWidget);

    api.failSearch = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(_row('japan'), findsOneWidget);
  });

  testWidgets('FR-R06: tapping a row opens /explore/<slug>', (tester) async {
    final opened = <String>[];
    await _pump(tester, opened: opened);
    await tester.tap(_row('japan'));
    await tester.pumpAndSettle();
    expect(opened, ['japan']);
  });

  test('FR-R06: BrowseTab.fromQuery falls back to Countries', () {
    expect(BrowseTab.fromQuery('regional'), BrowseTab.regional);
    expect(BrowseTab.fromQuery('global'), BrowseTab.global);
    expect(BrowseTab.fromQuery(null), BrowseTab.countries);
    expect(BrowseTab.fromQuery('nope'), BrowseTab.countries);
  });
}
