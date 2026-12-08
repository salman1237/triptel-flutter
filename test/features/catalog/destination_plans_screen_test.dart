import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/features/catalog/application/day_pass_providers.dart';
import 'package:triptel/features/catalog/data/models/day_pass_quote.dart';
import 'package:triptel/features/catalog/data/day_pass_api.dart';
import 'package:triptel/core/theme/tokens.dart';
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

Product _dayPass(String id,
        {required double totalGb, required int days, int cents = 1000}) =>
    Product(
      id: id,
      countryId: 107,
      titleEn: 'Japan $id',
      dataAmountGb: totalGb,
      validityDays: days,
      retailPrice: Money(cents),
      isUnlimited: false,
      isActive: true,
      isFeatured: false,
      supplierPeriodNum: days,
    );

Product _featuredFixed(
        {required double gb, required int days, int cents = 900}) =>
    Product(
      id: 'featured-$gb-$days',
      countryId: 107,
      titleEn: 'Japan ${gb}GB ${days}Days',
      dataAmountGb: gb,
      validityDays: days,
      retailPrice: Money(cents),
      isUnlimited: false,
      isActive: true,
      isFeatured: true,
    );

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

Widget _app(List<Product> products,
    {EsimVerdict verdict = _supportedVerdict,
    String currency = 'EUR',
    double rate = 1.0,
    double textScale = 1.0,
    Country country = _country,
    DayPassApi? dayPassApi}) {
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
        (ref) async => Destination(country: country, products: products),
      ),
      selectedCurrencyRateProvider.overrideWith((ref) async => rate),
      currencyPreferenceProvider.overrideWith(() => _FixedCurrency(currency)),
      esimVerdictProvider.overrideWith((ref) async => verdict),
      coverageCountriesProvider('JP')
          .overrideWith((ref) async => const ['Japan', 'Korea', 'China']),
      dayPassApiProvider.overrideWithValue(dayPassApi ?? _FakeDayPassApi()),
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

/// FR-F06b: answers like beta's quote -- per-day x days, priced per day
/// at 1.23 EUR (the real bands live on the server; the app never computes
/// a quote, so any consistent fake is fine here).
class _FakeDayPassApi implements DayPassApi {
  _FakeDayPassApi({this.error, this.failTimes = 0});
  final ApiException? error;

  /// Fail this many times with a connection error, then answer.
  int failTimes;
  final calls = <({String productId, int days})>[];

  @override
  Future<DayPassQuote> quote(String productId, int days) async {
    calls.add((productId: productId, days: days));
    if (error != null) throw error!;
    if (failTimes > 0) {
      failTimes--;
      throw const ApiException(statusCode: null, message: 'offline');
    }
    return DayPassQuote(
      productId: productId,
      days: days,
      totalDataGb: (0.49 * days * 100).round() / 100,
      retailPrice: Money(123 * days),
    );
  }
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
      'FR-R07/F19: the country on the hero, one plan row, no shape switch '
      'for a single shape; coverage, validity and type in the details sheet',
      (tester) async {
    await tester.pumpWidget(_app([_fixed(gb: 1, days: 7)]));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(find.byKey(const ValueKey('plans-title'))).data,
        'Japan');
    expect(find.byKey(const ValueKey('plan-shape-switch')), findsNothing);
    expect(card('fixed-1.0-7'), findsOneWidget);
    expect(
        find.descendant(
            of: card('fixed-1.0-7'), matching: find.textContaining('1 GB')),
        findsOneWidget);
    // The info card is gone from the page...
    expect(find.text('Validity'), findsNothing);
    expect(find.text('Coverage'), findsNothing);
    // ...and lives in the details sheet.
    await tester.ensureVisible(find.byKey(const ValueKey('plan-details-link')));
    await tester.tap(find.byKey(const ValueKey('plan-details-link')));
    await tester.pumpAndSettle();
    expect(find.text('Japan · 1 country'), findsOneWidget);
    expect(find.text('7-day validity'), findsOneWidget);
    expect(find.text('Data plan · 1 GB total'), findsOneWidget);
    // p04's Network / Hotspot rows aren't in the API -- not shown.
    expect(find.text('Network'), findsNothing);
    expect(find.textContaining('Hotspot'), findsNothing);
  });

  testWidgets('FR-R07/F19: the segmented switch offers the shapes that exist',
      (tester) async {
    await tester
        .pumpWidget(_app([_fixed(gb: 1, days: 7), _unlimited(days: 3)]));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('plan-shape-switch')), findsOneWidget);
    expect(find.byKey(const ValueKey('segmented-pill-Data')), findsOneWidget);
    expect(find.byKey(const ValueKey('segmented-pill-Day Pass')), findsNothing);
    expect(card('fixed-1.0-7'), findsOneWidget);
    expect(card('unlimited-3-1000'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('segmented-pill-Unlimited')));
    await tester.pumpAndSettle();
    expect(card('unlimited-3-1000'), findsOneWidget);
    expect(card('fixed-1.0-7'), findsNothing);
  });

  testWidgets(
      'FR-R07/F19: the first row starts selected; tapping another updates '
      'the bar, which names what Buy Now buys', (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 3, days: 7, cents: 500),
      _fixed(gb: 1, days: 7, cents: 200),
    ]));
    await tester.pumpAndSettle();

    String bar(String key) =>
        tester.widget<Text>(find.byKey(ValueKey(key))).data!;
    expect(bar('sticky-total-text'), '€2.00'); // 1 GB sorts first
    expect(bar('sticky-total-summary'), '1 GB · 7 days');
    await tester.tap(card('fixed-3.0-7'));
    await tester.pumpAndSettle();
    expect(bar('sticky-total-text'), '€5.00');
    expect(bar('sticky-total-summary'), '3 GB · 7 days');
  });

  testWidgets(
      'FR-R07: rows that would read the same show the supplier title; the '
      "page never shows the selected plan's raw title", (tester) async {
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
    expect(find.text('Japan Unlimited-10Mbps 3Days (KDDI)'), findsNothing);
  });

  testWidgets(
      'FR-R07: prices are converted to the display currency on the rows, '
      'the hero "from" price and the sticky total', (tester) async {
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
            .widget<Text>(find.byKey(const ValueKey('plans-from-price')))
            .data,
        'eSIM plans from ৳240.00');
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

  testWidgets("FR-R07/F19: a regional plan's details sheet lists its countries",
      (tester) async {
    await tester.pumpWidget(_app([
      _fixed(gb: 1, days: 7, coverage: const ['Japan', 'Korea', 'China']),
    ]));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('plan-details-link')));
    await tester.tap(find.byKey(const ValueKey('plan-details-link')));
    await tester.pumpAndSettle();
    expect(find.text('3 countries'), findsOneWidget);
    expect(find.text('Korea'), findsOneWidget);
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
    // (FR-F19: the one "Plan details" row is the only way in.)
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

  group('feedback round 1', () {
    Finder card(String id) => find.byKey(ValueKey('plan-card-$id'));

    testWidgets(
        'F01/F19: the featured pick wears a Recommended badge on its own row '
        '-- no separate section', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7),
        _featuredFixed(gb: 5, days: 30),
      ]));
      await tester.pumpAndSettle();
      expect(find.text('Recommended for you'), findsNothing);
      expect(
          find.descendant(
              of: card('featured-5.0-30'),
              matching: find
                  .byKey(const ValueKey('plan-recommended-featured-5.0-30'))),
          findsOneWidget);
    });

    testWidgets(
        'F01/F19: a pick on another tab gets a one-line link that opens '
        'that tab with it selected; none while it is on screen',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 100),
        _unlimited(days: 3, featured: true),
      ]));
      await tester.pumpAndSettle();
      final link =
          find.byKey(const ValueKey('recommended-link-unlimited-3-1000'));
      expect(link, findsOneWidget);
      expect(card('unlimited-3-1000'), findsNothing);

      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(card('unlimited-3-1000'), findsOneWidget);
      expect(link, findsNothing, reason: 'the badge shows it now');
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('sticky-total-summary')))
              .data,
          'Unlimited · 3 days');
    });

    testWidgets(
        'F01/F19: a pick hidden by the trip-length filter: the link clears '
        'the filter and selects it', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 100),
        _fixed(gb: 3, days: 7, cents: 300),
        _featuredFixed(gb: 5, days: 30, cents: 900),
      ]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recommended-link-featured-5.0-30')),
          findsNothing);
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-days-filter')),
          matching: find.text('7 days')));
      await tester.pumpAndSettle();
      expect(card('featured-5.0-30'), findsNothing);

      await tester
          .tap(find.byKey(const ValueKey('recommended-link-featured-5.0-30')));
      await tester.pumpAndSettle();
      expect(card('featured-5.0-30'), findsOneWidget);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('sticky-total-summary')))
              .data,
          '5 GB · 30 days');
    });

    testWidgets(
        'F19: the cheapest per GB wears "Best value"; bigger plans '
        'show a per-GB price', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 300), // 3.00/GB
        _fixed(gb: 5, days: 30, cents: 1000), // 2.00/GB
        _fixed(gb: 10, days: 30, cents: 2500), // 2.50/GB
      ]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plan-best-value-fixed-5.0-30')),
          findsOneWidget);
      expect(find.text('Best value'), findsOneWidget);
      expect(
          tester
              .widget<Text>(
                  find.byKey(const ValueKey('plan-per-gb-fixed-10.0-30')))
              .data,
          '€2.50/GB');
      // 1 GB: the per-GB price would only repeat the price.
      expect(
          find.byKey(const ValueKey('plan-per-gb-fixed-1.0-7')), findsNothing);
    });

    testWidgets(
        'F02/F19: plans are a vertical list; the selected row has a '
        'primary border and a tick', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7),
        _fixed(gb: 3, days: 7),
      ]));
      await tester.pumpAndSettle();
      final first = tester.getRect(card('fixed-1.0-7'));
      final second = tester.getRect(card('fixed-3.0-7'));
      expect(second.top, greaterThan(first.bottom), reason: 'stacked');
      expect(second.left, first.left);
      BorderSide side(String id) => (tester
              .widget<Material>(find
                  .ancestor(of: card(id), matching: find.byType(Material))
                  .first)
              .shape! as RoundedRectangleBorder)
          .side;
      expect(side('fixed-1.0-7').color, AppColors.primary);
      expect(side('fixed-3.0-7').color, AppColors.line);
      expect(find.byKey(const ValueKey('plan-tick-fixed-1.0-7-true')),
          findsOneWidget);

      await tester.tap(card('fixed-3.0-7'));
      await tester.pumpAndSettle();
      expect(side('fixed-3.0-7').color, AppColors.primary);
      expect(find.byKey(const ValueKey('plan-tick-fixed-3.0-7-true')),
          findsOneWidget);
    });

    testWidgets('F04: Share and currency stay pinned while scrolling',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        for (var i = 1; i <= 6; i++) _fixed(gb: i.toDouble(), days: 7),
      ]));
      await tester.pumpAndSettle();
      final appBar = tester
          .widget<SliverAppBar>(find.byKey(const ValueKey('plans-app-bar')));
      expect(appBar.pinned, isTrue);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('share-destination-button')).hitTestable(),
          findsOneWidget);
    });

    testWidgets(
        'F05/F19: one trip-length chip row; data size and sort live in the '
        'Sort sheet', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 300),
        _fixed(gb: 1, days: 30, cents: 500),
        _fixed(gb: 5, days: 7, cents: 200),
      ]));
      await tester.pumpAndSettle();
      expect(find.text('How long is your trip?'), findsOneWidget);
      expect(find.byKey(const ValueKey('fixed-data-filter')), findsNothing);
      expect(find.text('3 plans'), findsOneWidget);

      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-days-filter')),
          matching: find.text('30 days')));
      await tester.pumpAndSettle();
      expect(card('fixed-1.0-30'), findsOneWidget);
      expect(card('fixed-1.0-7'), findsNothing);
      expect(card('fixed-5.0-7'), findsNothing);
      expect(find.text('1 plan'), findsOneWidget);

      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-days-filter')),
          matching: find.text('All')));
      await tester.pumpAndSettle();

      // Sort by price in the sheet: rows reorder top to bottom.
      await tester.tap(find.byKey(const ValueKey('plan-sort-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-sort')),
          matching: find.text('Price')));
      await tester.pumpAndSettle();
      // Data size in the same sheet.
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-data-filter')),
          matching: find.text('1 GB')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plan-sort-done')));
      await tester.pumpAndSettle();
      expect(find.text('Sort: Price'), findsOneWidget);
      expect(card('fixed-5.0-7'), findsNothing);
      expect(
          tester.getTopLeft(card('fixed-1.0-7')).dy <
              tester.getTopLeft(card('fixed-1.0-30')).dy,
          isTrue,
          reason: 'cheapest first: 300, 500');

      // The active size shows as a chip; clearing it brings 5 GB back.
      await tester.tap(find.byKey(const ValueKey('fixed-data-active')));
      await tester.pumpAndSettle();
      expect(card('fixed-5.0-7'), findsOneWidget);
      final ys = [
        for (final id in ['fixed-5.0-7', 'fixed-1.0-7', 'fixed-1.0-30'])
          tester.getTopLeft(card(id)).dy
      ];
      expect(ys[0] < ys[1] && ys[1] < ys[2], isTrue,
          reason: 'cheapest first: 200, 300, 500');
    });

    testWidgets(
        'F19: sort order -- arrow down = ascending (default), arrow up = '
        'descending, which reverses the rows', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 300),
        _fixed(gb: 3, days: 7, cents: 500),
        _fixed(gb: 5, days: 7, cents: 700),
      ]));
      await tester.pumpAndSettle();
      double y(String id) => tester.getTopLeft(card(id)).dy;
      Finder buttonArrow(IconData icon) => find.descendant(
          of: find.byKey(const ValueKey('plan-sort-button')),
          matching: find.byIcon(icon));
      expect(find.byKey(const ValueKey('plan-sort-direction-asc')),
          findsOneWidget);
      expect(buttonArrow(Icons.arrow_downward_rounded), findsOneWidget);
      expect(y('fixed-1.0-7') < y('fixed-5.0-7'), isTrue);

      await tester.tap(find.byKey(const ValueKey('plan-sort-button')));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('fixed-sort-order')),
              matching: find.byIcon(Icons.arrow_downward_rounded)),
          findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-sort-order')),
          matching: find.text('Descending')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plan-sort-done')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('plan-sort-direction-desc')),
          findsOneWidget);
      expect(buttonArrow(Icons.arrow_upward_rounded), findsOneWidget);
      expect(
          y('fixed-5.0-7') < y('fixed-3.0-7') &&
              y('fixed-3.0-7') < y('fixed-1.0-7'),
          isTrue,
          reason: 'biggest first');
    });

    testWidgets(
        'F19 review: the active size pill is a 48 dp target that screen '
        'readers can activate', (tester) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 300),
        _fixed(gb: 5, days: 7, cents: 200),
        _fixed(gb: 5, days: 30, cents: 400),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plan-sort-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-data-filter')),
          matching: find.text('1 GB')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plan-sort-done')));
      await tester.pumpAndSettle();

      final pill = find.byKey(const ValueKey('fixed-data-active'));
      expect(tester.getSize(pill).height, greaterThanOrEqualTo(48));
      final node = find.bySemanticsLabel(RegExp('Showing 1 GB plans'));
      expect(tester.getSemantics(node),
          containsSemantics(isButton: true, hasTapAction: true));
      tester.semantics
          .tap(find.semantics.byLabel(RegExp('Showing 1 GB plans')));
      await tester.pumpAndSettle();
      expect(card('fixed-5.0-7'), findsOneWidget, reason: 'filter cleared');
      semantics.dispose();
    });

    testWidgets(
        'F19 review: "N days" never splits across lines (non-breaking space)',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _dayPass('dp1x15', totalGb: 15, days: 15, cents: 3000),
      ]));
      await tester.pumpAndSettle();
      final rich = tester.widget<Text>(find.descendant(
          of: card('dp1x15'),
          matching: find.byWidgetPredicate((w) =>
              w is Text &&
              (w.textSpan?.toPlainText() ?? '').contains('GB/day'))));
      expect(rich.textSpan!.toPlainText(), contains('·\u00A015\u00A0days'));
    });

    testWidgets(
        'F19 review: segmented labels stay on one line at 360 dp / 1.3 with '
        'three shapes and the sort sheet open', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 300),
        _fixed(gb: 3, days: 7, cents: 500),
        _fixed(gb: 5, days: 30, cents: 700),
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
        _unlimited(days: 3),
      ], textScale: 1.3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      void oneLine(String label) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.maxLines, 1, reason: label);
        expect(
            find.ancestor(
                of: find.text(label), matching: find.byType(FittedBox)),
            findsWidgets,
            reason: label);
      }

      for (final l in ['Data', 'Day Pass', 'Unlimited']) {
        oneLine(l);
      }
      await tester.tap(find.byKey(const ValueKey('plan-sort-button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final l in ['Ascending', 'Descending']) {
        oneLine(l);
      }
    });

    testWidgets('F19 review: the recommended link scrolls its pick into view',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        for (var i = 1; i <= 8; i++) _fixed(gb: i.toDouble(), days: 7),
        _featuredFixed(gb: 50, days: 30),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-days-filter')),
          matching: find.text('7 days')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey('recommended-link-featured-50.0-30')));
      await tester.pumpAndSettle();
      final row = tester.getRect(card('featured-50.0-30'));
      final bar = tester.getRect(find.byType(StickyTotalBar));
      expect(row.top, greaterThanOrEqualTo(0));
      expect(row.bottom, lessThanOrEqualTo(bar.top),
          reason: 'visible above the sticky bar');
    });

    testWidgets(
        'F19 review: Best value is the whole shape\'s -- filtering it out '
        'gives no other row the badge', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 300),
        _fixed(gb: 2, days: 7, cents: 500),
        _fixed(gb: 10, days: 30, cents: 1000), // best: 1.00/GB
      ]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plan-best-value-fixed-10.0-30')),
          findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('fixed-days-filter')),
          matching: find.text('7 days')));
      await tester.pumpAndSettle();
      expect(find.text('Best value'), findsNothing);
    });

    testWidgets('F19: trip-length chips say "1 day", never "1 days"',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 1),
        _fixed(gb: 1, days: 7),
      ]));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('fixed-days-filter')),
              matching: find.text('1 day')),
          findsOneWidget);
    });

    testWidgets(
        'F06/F06b: Day Pass -- GB/day choice, then a 1-365 days stepper: a '
        'synced row when one matches, else the server quote', (tester) async {
      _tall(tester);
      final api = _FakeDayPassApi();
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
        _dayPass('dp049x15', totalGb: 7.35, days: 15, cents: 2700),
        _dayPass('dp1x7', totalGb: 7, days: 7, cents: 1770),
      ], dayPassApi: api));
      await tester.pumpAndSettle();
      expect(find.text('0.49 GB/day'), findsWidgets);
      String daysText() =>
          tester.widget<Text>(find.byKey(const ValueKey('days-value'))).data!;
      expect(daysText(), '7 days');
      expect(card('dp049x7'), findsOneWidget); // the synced row itself

      // +1 day: no synced 8-day row -> the server quote, after the debounce.
      await tester.tap(find.byKey(const ValueKey('days-plus')));
      await tester.pump();
      expect(daysText(), '8 days');
      expect(
          find.byKey(const ValueKey('daypass-custom-loading')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(api.calls.single, (productId: 'dp049x7', days: 8));
      expect(find.text('3.92 GB total over 8 days'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('daypass-custom-price')), findsOneWidget);
      expect(
          tester.widget<Text>(find.byKey(const ValueKey('days-summary'))).data,
          startsWith('3.92 GB total · '));

      // Typing 15 lands on the synced 15-day row (no quote needed).
      await tester.tap(find.byKey(const ValueKey('days-value-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('days-dialog-field')), '15');
      await tester.tap(find.byKey(const ValueKey('days-dialog-ok')));
      await tester.pumpAndSettle();
      expect(daysText(), '15 days');
      expect(card('dp049x15'), findsOneWidget);
      expect(find.text('7.35 GB over 15 days'), findsOneWidget);
      expect(api.calls, hasLength(1));
    });

    testWidgets('F06b: tapping + quickly asks the server once (debounced)',
        (tester) async {
      _tall(tester);
      final api = _FakeDayPassApi();
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ], dayPassApi: api));
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const ValueKey('days-plus')));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(api.calls, [(productId: 'dp049x7', days: 12)]);
    });

    testWidgets(
        "F06b: a refused quote shows the server's reason and Buy stays off",
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ],
          dayPassApi: _FakeDayPassApi(
              error: const ApiException(
                  statusCode: 400,
                  message: 'This package can only be bought for its own 7 '
                      'days.'))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('days-plus')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('This package can only be bought for its own 7 days.'),
          findsOneWidget);
      final buy = tester.widget<PillButton>(find.ancestor(
          of: find.text('Buy Now'), matching: find.byType(PillButton)));
      expect(buy.onPressed, isNull);
      // FR-F19: the bar names no plan it cannot buy.
      expect(find.byKey(const ValueKey('sticky-total-summary')), findsNothing);
    });

    testWidgets('F06b: Buy Now on a quoted day count carries the quote',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('days-minus')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await buyNow(tester);
      expect(find.byType(CheckoutReviewScreen), findsOneWidget);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('checkout-plan-line')))
              .data,
          startsWith('2.94 GB total · 6 days'));
    });
    testWidgets(
        'F19: a featured, best-value row with a 5-figure BDT price fits '
        '360 dp at text scale 1.3', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app([
        _fixed(gb: 1, days: 7, cents: 99999),
        _featuredFixed(gb: 50, days: 30, cents: 99999),
      ], currency: 'BDT', rate: 130, textScale: 1.3));
      await tester.pumpAndSettle();
      await tester.ensureVisible(card('featured-50.0-30'));
      expect(find.byKey(const ValueKey('plan-recommended-featured-50.0-30')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('plan-best-value-featured-50.0-30')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'F19: the hero name fades into the toolbar once the hero has '
        'scrolled away', (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        for (var i = 1; i <= 8; i++) _fixed(gb: i.toDouble(), days: 7),
      ]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plans-collapsed-title')), findsNothing);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('plans-collapsed-title')), findsOneWidget);
    });

    testWidgets('a destination with no active plans keeps the no-plans copy',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([_fixed(gb: 1, days: 7, active: false)]));
      await tester.pumpAndSettle();
      expect(find.text('No plans available for this destination.'),
          findsOneWidget);
      expect(find.text('No plans match. Try another filter.'), findsNothing);
    });
  });
  group('FR-F03 destination photo header', () {
    const withPhoto = Country(
      id: 107,
      iso2: 'JP',
      nameEn: 'Japan',
      isActive: true,
      slug: 'japan',
      flagUrl: 'https://flagcdn.com/w80/jp.png',
      imageUrl:
          'https://beta.triptel.co/api/v1/uploads/destinations/jp-abc.webp',
    );

    testWidgets('an admin-set photo fills the header over the gradient',
        (tester) async {
      _tall(tester);
      await tester
          .pumpWidget(_app([_fixed(gb: 1, days: 7)], country: withPhoto));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plans-hero-photo')), findsOneWidget);
      // The gradient stays underneath: a failed load shows the purple header.
      expect(find.byKey(const ValueKey('plans-hero-gradient')), findsOneWidget);
    });

    testWidgets(
        'the scrim keeps >= 0.5 night through the toolbar band (top 40% of '
        'the short hero), so white '
        'Back/Share stay >= 3:1 over a bright photo', (tester) async {
      _tall(tester);
      await tester
          .pumpWidget(_app([_fixed(gb: 1, days: 7)], country: withPhoto));
      await tester.pumpAndSettle();
      final scrim = tester
          .widget<DecoratedBox>(find.byKey(const ValueKey('plans-hero-scrim')));
      final g = (scrim.decoration as BoxDecoration).gradient! as LinearGradient;
      for (var i = 0; i < g.colors.length; i++) {
        if (g.stops![i] <= 0.4) {
          expect(g.colors[i].a, greaterThanOrEqualTo(0.5),
              reason: 'stop ${g.stops![i]}');
        }
      }
      expect(g.stops, contains(0.4));
    });

    testWidgets('no photo: the purple header, no image request',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([_fixed(gb: 1, days: 7)]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plans-hero-photo')), findsNothing);
      expect(find.byKey(const ValueKey('plans-hero-gradient')), findsOneWidget);
    });
  });
  group('FR-F06b review round', () {
    Future<void> settle(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    testWidgets('fits 360 dp at text scale 1.3 while pricing and priced',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ], textScale: 1.3));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('days-plus')));
      await tester.tap(find.byKey(const ValueKey('days-plus')));
      await tester.pump();
      expect(
          find.byKey(const ValueKey('daypass-custom-loading')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a connection failure offers Retry, which asks again',
        (tester) async {
      _tall(tester);
      final api = _FakeDayPassApi(failTimes: 1);
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ], dayPassApi: api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('days-plus')));
      await settle(tester);
      expect(find.text("We couldn't price 8 days right now."), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('daypass-custom-retry')));
      await tester.pumpAndSettle();
      expect(api.calls, hasLength(2));
      expect(
          find.byKey(const ValueKey('daypass-custom-price')), findsOneWidget);
    });

    testWidgets('bounds: no fewer than 1 day, no more than 365',
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ]));
      await tester.pumpAndSettle();
      IconButton btn(String k) =>
          tester.widget<IconButton>(find.byKey(ValueKey(k)));

      Future<void> typeDays(String text) async {
        await tester.tap(find.byKey(const ValueKey('days-value-edit')));
        await tester.pumpAndSettle();
        await tester.enterText(
            find.byKey(const ValueKey('days-dialog-field')), text);
        await tester.tap(find.byKey(const ValueKey('days-dialog-ok')));
        await tester.pumpAndSettle();
      }

      await typeDays('1');
      expect(find.text('1 day'), findsWidgets); // singular
      expect(btn('days-minus').onPressed, isNull);

      await typeDays('365');
      expect(btn('days-plus').onPressed, isNull);

      // 366 is refused with a visible reason; the dialog stays open.
      await tester.tap(find.byKey(const ValueKey('days-value-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('days-dialog-field')), '366');
      await tester.tap(find.byKey(const ValueKey('days-dialog-ok')));
      await tester.pumpAndSettle();
      expect(find.text('Choose between 1 and 365 days.'), findsOneWidget);
      expect(find.byKey(const ValueKey('days-dialog')), findsOneWidget);
    });

    testWidgets("Validity shows the custom day count, not the row's own",
        (tester) async {
      _tall(tester);
      await tester.pumpWidget(_app([
        _dayPass('dp049x7', totalGb: 3.42, days: 7, cents: 1362),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('days-plus')));
      await settle(tester);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('sticky-total-summary')))
              .data,
          '0.49 GB/day · 8 days');
      await tester
          .ensureVisible(find.byKey(const ValueKey('plan-details-link')));
      await tester.tap(find.byKey(const ValueKey('plan-details-link')));
      await tester.pumpAndSettle();
      expect(find.text('8-day validity'), findsOneWidget);
      expect(find.text('7-day validity'), findsNothing);
      // The base row's supplier title would say 7 days: not shown.
      expect(
          find.descendant(
              of: find.byType(PlanDetailSheet),
              matching: find.text('0.49 GB/day · 8 days')),
          findsOneWidget);
      expect(find.text('Japan dp049x7'), findsNothing);
    });

    testWidgets(
        'quotes from the package the customer was on, not another variant '
        'with the same GB/day', (tester) async {
      _tall(tester);
      final api = _FakeDayPassApi();
      await tester.pumpWidget(_app([
        _dayPass('cheap-A', totalGb: 3.42, days: 7, cents: 1300),
        _dayPass('variant-B', totalGb: 3.42, days: 7, cents: 1500),
      ], dayPassApi: api));
      await tester.pumpAndSettle();
      await tester.tap(card('variant-B'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('days-plus')));
      await settle(tester);
      expect(api.calls.single.productId, 'variant-B');
    });
  });
}
