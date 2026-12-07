import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/features/catalog/data/models/destination.dart';
import 'package:triptel/features/catalog/data/models/product.dart';
import 'package:triptel/features/catalog/presentation/coverage_sheet.dart';
import 'package:triptel/features/catalog/presentation/destination_plans_screen.dart';
import 'package:triptel/features/catalog/presentation/plan_detail_sheet.dart';
import 'package:triptel/features/checkout/presentation/checkout_review_screen.dart';
import 'package:triptel/features/compatibility/application/compatibility_providers.dart';
import 'package:triptel/features/compatibility/application/esim_verdict.dart';

const _supportedVerdict = EsimVerdict(
  kind: EsimVerdictKind.supported,
  deviceLabel: 'Pixel 8',
  reason: 'eSIM is supported and enabled on this device.',
);

class _FakeSharePlatform extends SharePlatform with MockPlatformInterfaceMixin {
  ShareParams? lastParams;

  @override
  Future<ShareResult> share(ShareParams params) async {
    lastParams = params;
    return ShareResult('', ShareResultStatus.success);
  }
}

const _country = Country(
  id: 107,
  iso2: 'JP',
  nameEn: 'Japan',
  isActive: true,
  slug: 'japan',
  flagUrl: 'https://flagcdn.com/w80/jp.png',
);

Product _fixed(
        {required double gb,
        required int days,
        int cents = 200,
        bool active = true,
        List<String>? coverage}) =>
    Product(
      id: 'fixed-$gb-$days',
      countryId: 107,
      titleEn: 'Japan ${gb}GB ${days}Days',
      dataAmountGb: gb,
      validityDays: days,
      retailPrice: Money(cents),
      isUnlimited: false,
      isActive: active,
      isFeatured: false,
      coverageCountries: coverage,
    );

Product _unlimited(
        {required int days,
        int cents = 1000,
        bool featured = false,
        String? title}) =>
    Product(
      id: 'unlimited-$days-$cents',
      countryId: 107,
      titleEn: title ?? 'Japan Unlimited $days' 'Days',
      dataAmountGb: 0,
      validityDays: days,
      retailPrice: Money(cents),
      isUnlimited: true,
      isActive: true,
      isFeatured: featured,
    );

Widget _app(List<Product> products,
    {EsimVerdict verdict = _supportedVerdict,
    String currency = 'EUR',
    double rate = 1.0,
    double textScale = 1.0}) {
  final router = GoRouter(
    initialLocation: '/explore/japan',
    routes: [
      GoRoute(
        path: '/explore/:slug',
        builder: (context, state) => const DestinationPlansScreen(
          slug: 'japan',
        ),
      ),
      GoRoute(
        path: '/checkout/review',
        builder: (context, state) =>
            CheckoutReviewScreen(args: state.extra! as CheckoutReviewArgs),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      destinationProvider('japan').overrideWith(
        (ref) async => Destination(country: _country, products: products),
      ),
      selectedCurrencyRateProvider.overrideWith((ref) async => rate),
      currencyPreferenceProvider.overrideWith(() => _FixedCurrency(currency)),
      esimVerdictProvider.overrideWith((ref) async => verdict),
      coverageCountriesProvider('JP')
          .overrideWith((ref) async => const ['Japan', 'Korea', 'China']),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
  );
}

class _FixedCurrency extends CurrencyPreferenceNotifier {
  _FixedCurrency([this.code = 'EUR']);
  final String code;

  @override
  Future<String> build() async => code;
}

void main() {
  Finder card(String id) => find.byKey(ValueKey('plan-card-$id'));

  Future<void> buyNow(WidgetTester tester) async {
    await tester.tap(find.text('Buy Now'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'FR-R07: "{Country} eSIM", one plan card, no shape chips for a '
      'single shape, real info rows', (tester) async {
    await tester.pumpWidget(_app([_fixed(gb: 1, days: 7)]));
    await tester.pumpAndSettle();

    expect(find.text('Japan eSIM'), findsOneWidget);
    expect(find.byKey(const ValueKey('plan-shape-chips')), findsNothing);
    expect(card('fixed-1.0-7'), findsOneWidget);
    expect(find.text('1 GB'), findsOneWidget);
    expect(find.text('7 days'), findsWidgets);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('plan-info-coverage')),
            matching: find.text('Japan')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('plan-info-validity')),
            matching: find.text('7 days')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('plan-info-type')),
            matching: find.text('Data plan · 1 GB total')),
        findsOneWidget);
    // p04's Network / Hotspot rows aren't in the API -- not shown.
    expect(find.text('Network'), findsNothing);
    expect(find.textContaining('Hotspot'), findsNothing);
  });

  testWidgets('FR-R07: shape chips switch between the shapes that exist',
      (tester) async {
    await tester
        .pumpWidget(_app([_fixed(gb: 1, days: 7), _unlimited(days: 3)]));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('filter-chip-Data')), findsOneWidget);
    expect(find.byKey(const ValueKey('filter-chip-Day Pass')), findsNothing);
    expect(card('fixed-1.0-7'), findsOneWidget);
    expect(card('unlimited-3-1000'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Unlimited')));
    await tester.pumpAndSettle();
    expect(card('unlimited-3-1000'), findsOneWidget);
    expect(card('fixed-1.0-7'), findsNothing);
  });

  testWidgets(
      'FR-R07: the first card starts selected; tapping another updates the '
      'price', (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 3, days: 7, cents: 500),
      _fixed(gb: 1, days: 7, cents: 200),
    ]));
    await tester.pumpAndSettle();

    final price = find.byKey(const ValueKey('plans-selected-price'));
    expect(tester.widget<Text>(price).data, '€2.00'); // 1 GB sorts first
    await tester.tap(card('fixed-3.0-7'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(price).data, '€5.00');
  });

  testWidgets(
      'FR-R07: cards that would read the same show the supplier title, and '
      "the selected plan's title sits under the heading", (tester) async {
    await tester.pumpWidget(_app([
      _unlimited(
          days: 3, cents: 1353, title: 'Japan Unlimited-10Mbps 3Days (KDDI)'),
      _unlimited(
          days: 3,
          cents: 2076,
          title: 'Japan No-Throttling-Unlimited 3Days (KDDI)'),
      _unlimited(
          days: 5, cents: 2331, title: 'Japan Unlimited-10Mbps 5Days (KDDI)'),
    ]));
    await tester.pumpAndSettle();

    // Beta's real Japan titles (API.md §3).
    expect(
        find.descendant(
            of: card('unlimited-3-1353'),
            matching: find.text('Unlimited-10Mbps 3Days (KDDI)')),
        findsOneWidget);
    expect(
        find.descendant(
            of: card('unlimited-3-2076'),
            matching: find.text('No-Throttling-Unlimited 3Days (KDDI)')),
        findsOneWidget);
    // The 5-day plan is unique already: no note.
    expect(
        find.descendant(
            of: card('unlimited-5-2331'),
            matching: find.text('Unlimited-10Mbps 5Days (KDDI)')),
        findsNothing);
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('plans-selected-title')))
            .data,
        'Japan Unlimited-10Mbps 3Days (KDDI)');
  });

  testWidgets(
      'FR-R07: prices are converted to the display currency on the cards, '
      'the heading and the sticky total', (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 1, days: 7, cents: 200),
      _fixed(gb: 3, days: 7, cents: 500),
    ], currency: 'BDT', rate: 120));
    await tester.pumpAndSettle();

    // €2.00 x 120 = ৳240.00 (selected), €5.00 x 120 = ৳600.00.
    expect(
        find.descendant(
            of: card('fixed-1.0-7'), matching: find.text('৳240.00')),
        findsOneWidget);
    expect(
        find.descendant(
            of: card('fixed-3.0-7'), matching: find.text('৳600.00')),
        findsOneWidget);
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('plans-selected-price')))
            .data,
        '৳240.00');
    expect(
        find.descendant(
            of: find.byType(StickyTotalBar), matching: find.text('৳240.00')),
        findsOneWidget);
  });

  testWidgets(
      'FR-R07: at text scale 1.3 a featured card with a note and the '
      'Recommended chip lays out without overflow (NFR)', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app([
      _unlimited(
          days: 15,
          cents: 1500,
          featured: true,
          title: 'Japan No-Throttling-Unlimited 15Days (KDDI)'),
      _unlimited(
          days: 15, cents: 1200, title: 'Japan Unlimited-10Mbps 15Days (KDDI)'),
    ], textScale: 1.3));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('plan-recommended-unlimited-15-1500')),
        findsOneWidget);
  });

  testWidgets('FR-R07: inactive products never get a card', (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 1, days: 7),
      _fixed(gb: 3, days: 7, active: false),
    ]));
    await tester.pumpAndSettle();
    expect(card('fixed-3.0-7'), findsNothing);
  });

  testWidgets('a featured plan shows the Recommended label', (tester) async {
    await tester.pumpWidget(
        _app([_unlimited(days: 3, featured: true), _unlimited(days: 7)]));
    await tester.pumpAndSettle();

    expect(find.text('Recommended'), findsOneWidget);
    expect(find.byKey(const ValueKey('plan-recommended-unlimited-3-1000')),
        findsOneWidget);
  });

  testWidgets(
      'FR-R07: a regional plan\'s Coverage row says "N countries" and opens '
      'the coverage list', (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 1, days: 7, coverage: const ['Japan', 'Korea', 'China']),
    ]));
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('plan-info-coverage'));
    expect(find.descendant(of: row, matching: find.text('3 countries')),
        findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(CoverageSheet), findsOneWidget);
  });

  testWidgets('tapping the share icon shares the public explore URL (FR-206)',
      (tester) async {
    final fakePlatform = _FakeSharePlatform();
    SharePlatform.instance = fakePlatform;
    addTearDown(() => SharePlatform.instance = SharePlatform());

    await tester.pumpWidget(_app([_fixed(gb: 1, days: 7)]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('share-destination-button')));
    await tester.pumpAndSettle();

    expect(fakePlatform.lastParams?.text, 'https://triptel.co/explore/japan');
    expect(fakePlatform.lastParams?.subject, 'Japan');
  });

  testWidgets('the "Plan details" row opens FR-205\'s detail sheet',
      (tester) async {
    await tester.pumpWidget(_app([_fixed(gb: 1, days: 7)]));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Plan details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan details'));
    await tester.pumpAndSettle();

    expect(find.byType(PlanDetailSheet), findsOneWidget);
    expect(find.text('Japan · 1 country', skipOffstage: false), findsOneWidget);
  });

  testWidgets(
      'FR-R07: Buy Now (supported device) opens FR-302 checkout with the '
      'selected plan', (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 1, days: 7, cents: 200),
      _fixed(gb: 3, days: 7, cents: 500),
    ]));
    await tester.pumpAndSettle();

    await tester.tap(card('fixed-3.0-7'));
    await tester.pumpAndSettle();
    await buyNow(tester);

    expect(find.byType(CheckoutReviewScreen), findsOneWidget);
    expect(find.text('Japan 3.0GB 7Days'), findsOneWidget);
    // FR-R08's product card flag comes from this destination.
    expect(
        tester
            .widget<CheckoutReviewScreen>(find.byType(CheckoutReviewScreen))
            .args
            .flagUrl,
        'https://flagcdn.com/w80/jp.png');
  });

  testWidgets(
      'FR-953b: an unsupported device shows the "Buy Now, Use Later" gate '
      'instead of navigating straight to checkout', (tester) async {
    await tester.pumpWidget(_app(
      [_fixed(gb: 1, days: 7)],
      verdict: const EsimVerdict(
          kind: EsimVerdictKind.notSupported,
          deviceLabel: 'Old Phone',
          reason: 'No eSIM hardware'),
    ));
    await tester.pumpAndSettle();

    await buyNow(tester);

    expect(
        find.byKey(const ValueKey('buy-now-use-later-dialog')), findsOneWidget);
    expect(find.byType(CheckoutReviewScreen), findsNothing);

    await tester.tap(find.byKey(const ValueKey('gate-dialog-primary')));
    await tester.pumpAndSettle();

    expect(find.byType(CheckoutReviewScreen), findsOneWidget);
  });

  testWidgets(
      'FR-953b: a supported device goes straight to checkout, never gated',
      (tester) async {
    await tester.pumpWidget(_app([_fixed(gb: 1, days: 7)]));
    await tester.pumpAndSettle();

    await buyNow(tester);

    expect(
        find.byKey(const ValueKey('buy-now-use-later-dialog')), findsNothing);
    expect(find.byType(CheckoutReviewScreen), findsOneWidget);
  });

  testWidgets(
      'shows an error state with retry when the destination fails to load',
      (tester) async {
    final container = ProviderContainer(overrides: [
      destinationProvider('japan')
          .overrideWith((ref) async => throw Exception('boom')),
      selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
      currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: DestinationPlansScreen(slug: 'japan'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("We couldn't load this destination."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
