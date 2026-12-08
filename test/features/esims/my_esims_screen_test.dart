import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';
import 'package:triptel/features/esims/data/my_esims_api.dart';
import 'package:triptel/features/esims/presentation/my_esims_screen.dart';
import 'dart:convert';
import 'dart:io';

import 'package:triptel/features/esims/application/esim_status_providers.dart';
import 'package:triptel/features/esims/application/esim_usage_shape.dart';
import 'package:triptel/features/esims/data/models/esim_status.dart';
import '../auth/signed_in_override.dart';

MyEsim _esim(String id,
        {String status = 'RELEASED',
        bool isBeneficiary = false,
        String title = 'Japan 100MB 7Days',
        DateTime? activatedAt,
        DateTime? expiresAt}) =>
    MyEsim(
      id: id,
      orderNo: 'ORD-$id',
      productTitle: title,
      dataAmountGb: 0.1,
      isUnlimited: false,
      validityDays: 7,
      iccid: '',
      lpaString: '',
      qrCodeData: '',
      smdpAddress: '',
      status: status,
      isMockFallback: false,
      // Noon UTC: the same calendar day in every timezone the tests run in.
      createdAt: DateTime.utc(2026, 1, 1, 12),
      activatedAt: activatedAt,
      expiresAt: expiresAt,
      isBeneficiary: isBeneficiary,
    );

class _FakeMyEsimsApi implements MyEsimsApi {
  _FakeMyEsimsApi(this._result);
  final Object _result; // List<MyEsim> or Exception.
  var calls = 0;

  @override
  Future<List<MyEsim>> getMyEsims() async {
    calls++;
    final result = _result;
    if (result is Exception) throw result;
    return result as List<MyEsim>;
  }
}

final _now = DateTime.utc(2026, 12, 7, 12);

const _japan = Country(
  id: 107,
  iso2: 'JP',
  nameEn: 'Japan',
  isActive: true,
  slug: 'japan',
  flagUrl: 'https://flagcdn.com/w80/jp.png',
);

Widget _app(Object apiResult,
    {EsimStatus? status, void Function(String id)? onStatusFetch}) {
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => ProviderScope(
        overrides: [
          signedInOverride(),
          myEsimsApiProvider.overrideWithValue(_FakeMyEsimsApi(apiResult)),
          allCountriesProvider.overrideWith((ref) async => const [_japan]),
          if (status != null)
            esimStatusProvider.overrideWith((ref, id) async {
              onStatusFetch?.call(id);
              return status;
            }),
        ],
        child: MyEsimsScreen(clock: () => _now),
      ),
    ),
    GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home screen'))),
    GoRoute(
      path: '/my-esims/:id',
      builder: (context, state) =>
          Scaffold(body: Text('eSIM detail for ${state.pathParameters['id']}')),
    ),
  ]);
  return MaterialApp.router(routerConfig: router);
}

void main() {
  testWidgets(
      'FR-R09: cards show "{Country} eSIM" from the catalog match, data · '
      'days, a status chip, the footer and ownership', (tester) async {
    await tester.pumpWidget(_app([
      _esim('1', isBeneficiary: true),
      _esim('2',
          activatedAt: DateTime.utc(2026, 12, 1),
          expiresAt: DateTime.utc(2026, 12, 17, 12)),
      _esim('3', title: 'Mystery Plan 1GB'),
    ]));
    await tester.pumpAndSettle();

    expect(find.text('Japan eSIM'), findsNWidgets(2));
    // No catalog match: the real title, never a guessed country.
    expect(find.text('Mystery Plan 1GB'), findsOneWidget);
    expect(find.text('100 MB · 7 days'), findsNWidgets(3));
    expect(find.text('Upcoming'), findsNWidgets(3)); // 2 chips + the tab
    expect(find.text('Ready to install'), findsNWidgets(2));
    expect(find.text('10 days left'), findsOneWidget);
    expect(find.text('Bought for me'), findsOneWidget);
    expect(find.text('Bought by me'), findsNWidgets(2));
  });

  testWidgets(
      'FR-R09: the filter chips split All / Active / Upcoming / Expired',
      (tester) async {
    await tester.pumpWidget(_app([
      _esim('up'),
      _esim('act',
          activatedAt: DateTime.utc(2026, 12, 1),
          expiresAt: DateTime.utc(2026, 12, 20)),
      _esim('old',
          activatedAt: DateTime.utc(2026, 11, 1),
          expiresAt: DateTime.utc(2026, 11, 8)),
    ]));
    await tester.pumpAndSettle();
    Finder card(String id) => find.byKey(ValueKey('esim-card-$id'));

    expect(card('up'), findsOneWidget);
    expect(card('act'), findsOneWidget);
    expect(card('old'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Active')));
    await tester.pumpAndSettle();
    expect(card('act'), findsOneWidget);
    expect(card('up'), findsNothing);
    expect(card('old'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Expired')));
    await tester.pumpAndSettle();
    expect(card('old'), findsOneWidget);
    expect(find.textContaining('Expired on'), findsOneWidget);
    expect(card('act'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-chip-Upcoming')));
    await tester.pumpAndSettle();
    expect(card('up'), findsOneWidget);
    expect(card('act'), findsNothing);
  });

  testWidgets(
      'FR-R09: a matched eSIM gets its catalog flag; an unmatched one a '
      'neutral SIM icon, never the regional globe', (tester) async {
    await tester.pumpWidget(_app([
      _esim('jp'),
      _esim('x', title: 'Mystery Plan 1GB'),
    ]));
    await tester.pumpAndSettle();

    final flag = tester
        .widget<FlagAvatar>(find.byKey(const ValueKey('esim-card-flag-jp')));
    expect(flag.flagUrl, 'https://flagcdn.com/w80/jp.png');
    expect(find.byKey(const ValueKey('esim-card-no-flag')), findsOneWidget);
  });

  testWidgets('FR-R09: a suspended eSIM shows under All only', (tester) async {
    await tester.pumpWidget(_app([_esim('s', status: 'SUSPENDED')]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('esim-card-s')), findsOneWidget);
    expect(find.text('Ready to install'), findsNothing);
    for (final tab in ['Active', 'Upcoming', 'Expired']) {
      await tester.tap(find.byKey(ValueKey('filter-chip-$tab')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('esim-card-s')), findsNothing);
    }
  });

  testWidgets('FR-R09: an empty filter says so', (tester) async {
    await tester.pumpWidget(_app([_esim('up')]));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('filter-chip-Expired')));
    await tester.pumpAndSettle();
    expect(find.text('No expired eSIMs right now.'), findsOneWidget);
  });

  testWidgets('tapping a card navigates to /my-esims/<id>', (tester) async {
    await tester.pumpWidget(_app([_esim('42')]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('esim-card-42')));
    await tester.pumpAndSettle();

    expect(find.text('eSIM detail for 42'), findsOneWidget);
  });

  testWidgets('empty state shows the explore CTA and navigates to /home',
      (tester) async {
    await tester.pumpWidget(_app(const <MyEsim>[]));
    await tester.pumpAndSettle();

    expect(find.textContaining("haven't bought"), findsOneWidget);
    await tester.tap(find.text('Explore destinations'));
    await tester.pumpAndSettle();

    expect(find.text('Home screen'), findsOneWidget);
  });

  testWidgets('FR-902: empty state\'s "New to eSIM?" link opens the sheet',
      (tester) async {
    await tester.pumpWidget(_app(const <MyEsim>[]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('my-esims-new-to-esim-link')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('new-to-esim-sheet')), findsOneWidget);
  });

  testWidgets('a load error shows ErrorState with a working retry',
      (tester) async {
    await tester.pumpWidget(_app(Exception('Network error')));
    await tester.pumpAndSettle();

    expect(find.text("We couldn't load your eSIMs."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('tapping Retry after a load error fetches again', (tester) async {
    final api = _FakeMyEsimsApi(Exception('Network error'));
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => ProviderScope(
          overrides: [
            signedInOverride(),
            myEsimsApiProvider.overrideWithValue(api),
            allCountriesProvider.overrideWith((ref) async => const []),
          ],
          child: const MyEsimsScreen(),
        ),
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(api.calls, 1);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(api.calls, 2);
  });

  testWidgets('pull to refresh re-fetches the list', (tester) async {
    final api = _FakeMyEsimsApi([_esim('1')]);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => ProviderScope(
          overrides: [
            signedInOverride(),
            myEsimsApiProvider.overrideWithValue(api),
            allCountriesProvider.overrideWith((ref) async => const []),
          ],
          child: const MyEsimsScreen(),
        ),
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(api.calls, 1);

    await tester.fling(find.byType(ListView).last, const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(api.calls, 2);
  });
  group('FR-F13 dates and data left', () {
    EsimStatus fixture() => EsimStatus.fromJson(
        jsonDecode(File('test/fixtures/esim_status.json').readAsStringSync())
            as Map<String, dynamic>);

    testWidgets('an upcoming eSIM: bought date, not activated, live data left',
        (tester) async {
      final status = fixture();
      await tester.pumpWidget(_app([_esim('1')], status: status));
      await tester.pumpAndSettle();

      Finder cell(String k) => find.byKey(ValueKey('esim-card-$k-1'));
      expect(
          find.descendant(
              of: cell('bought'), matching: find.text('Jan 1, 2026')),
          findsOneWidget);
      expect(
          find.descendant(
              of: cell('activated'), matching: find.text('Not activated yet')),
          findsOneWidget);
      expect(
          find.descendant(
              of: cell('ends'), matching: find.text('Starts on install')),
          findsOneWidget);
      final left = usageSideLabels(status.usage);
      expect(
          find.descendant(
              of: cell('data-left'),
              matching: find.text('${left.headline} ${left.detail}')),
          findsOneWidget);
    });

    testWidgets('an expired eSIM shows its dates but never fetches data left',
        (tester) async {
      await tester.pumpWidget(_app([
        _esim('9',
            status: 'EXPIRED',
            activatedAt: DateTime.utc(2026, 11, 1),
            expiresAt: DateTime.utc(2026, 11, 8)),
      ], status: fixture()));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('esim-card-activated-9')), findsOneWidget);
      expect(find.text('Nov 8, 2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('esim-card-data-left-9')), findsNothing);
    });

    testWidgets(
        'cancelled in the supplier console: not Upcoming -- "Cancelled", '
        'in Expired, no data row', (tester) async {
      final json =
          jsonDecode(File('test/fixtures/esim_status.json').readAsStringSync())
              as Map<String, dynamic>;
      (json['status'] as Map<String, dynamic>)['supplier_status'] = 'CANCEL';
      (json['status'] as Map<String, dynamic>)['label'] = 'Cancelled';
      await tester
          .pumpWidget(_app([_esim('1')], status: EsimStatus.fromJson(json)));
      await tester.pumpAndSettle();

      final cardFinder = find.byKey(const ValueKey('esim-card-1'));
      expect(find.descendant(of: cardFinder, matching: find.text('Cancelled')),
          findsWidgets);
      expect(find.descendant(of: cardFinder, matching: find.text('Upcoming')),
          findsNothing);
      expect(find.byKey(const ValueKey('esim-card-data-left-1')), findsNothing);

      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('my-esims-filter')),
          matching: find.text('Upcoming')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('esim-card-1')), findsNothing);
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('my-esims-filter')),
          matching: find.text('Expired')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('esim-card-1')), findsOneWidget);
    });

    testWidgets('a 1-day Day Pass reads "1 day", never "1 days"',
        (tester) async {
      final one = MyEsim(
        id: 'tr1',
        orderNo: 'ORD-1',
        productTitle: 'Turkey 0.49GB 1Days',
        dataAmountGb: 0.49,
        isUnlimited: false,
        validityDays: 1,
        iccid: '',
        lpaString: '',
        qrCodeData: '',
        smdpAddress: '',
        status: 'RELEASED',
        isMockFallback: false,
        createdAt: DateTime.utc(2026, 12, 8, 12),
        activatedAt: null,
        expiresAt: null,
        isBeneficiary: true,
      );
      await tester.pumpWidget(_app([one]));
      await tester.pumpAndSettle();
      expect(find.textContaining('· 1 day'), findsOneWidget);
      expect(find.textContaining('1 days'), findsNothing);
    });

    testWidgets('no live status yet: dates from the list, no data row',
        (tester) async {
      await tester.pumpWidget(_app([_esim('1')]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('esim-card-bought-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('esim-card-data-left-1')), findsNothing);
    });
    testWidgets('live status dates win on the card (fresh after a top-up)',
        (tester) async {
      final base = fixture();
      final json =
          jsonDecode(File('test/fixtures/esim_status.json').readAsStringSync())
              as Map<String, dynamic>;
      json['validity'] = {
        'days': 21,
        'activated_at': '2026-12-01T12:00:00Z',
        'expires_at': '2026-12-22T12:00:00Z',
        'note': '',
      };
      final live = EsimStatus.fromJson(json);
      expect(base.validity.expiresAt, isNull);
      await tester.pumpWidget(_app([
        _esim('1',
            status: 'ACTIVE',
            activatedAt: DateTime.utc(2026, 12, 1, 12),
            expiresAt: DateTime.utc(2026, 12, 8, 12, 30)),
      ], status: live));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('esim-card-ends-1')),
              matching: find.text('Dec 22, 2026')),
          findsOneWidget);
    });

    testWidgets('pull to refresh also refreshes the live status',
        (tester) async {
      var fetches = 0;
      await tester.pumpWidget(_app([_esim('1')],
          status: fixture(), onStatusFetch: (_) => fetches++));
      await tester.pumpAndSettle();
      expect(fetches, 1);

      await tester.fling(find.byKey(const ValueKey('esim-card-1')),
          const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(fetches, 2);
    });
  });
}
