import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/platform/platform_providers.dart';
import 'package:triptel/features/catalog/presentation/home_esim_support_card.dart';
import 'package:triptel/features/compatibility/application/compatibility_providers.dart';
import 'package:triptel/features/compatibility/application/esim_verdict.dart';
import 'package:triptel/features/compatibility/application/home_esim_card.dart';

EsimVerdict _v(EsimVerdictKind kind) =>
    EsimVerdict(kind: kind, deviceLabel: 'vivo V2344', reason: 'test');

Future<List<String>> _pump(WidgetTester tester,
    {required Future<EsimVerdict> Function() verdict,
    bool isAndroid = true}) async {
  final pushed = <String>[];
  final router = GoRouter(initialLocation: '/home', routes: [
    GoRoute(
        path: '/home',
        builder: (c, s) =>
            const Scaffold(body: Center(child: HomeEsimSupportCard()))),
    for (final p in [
      '/adapter-order',
      '/compatibility',
      '/compatibility/result'
    ])
      GoRoute(
          path: p,
          builder: (c, s) {
            pushed.add(p);
            return Text('page $p');
          }),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      esimVerdictProvider.overrideWith((ref) => verdict()),
      isAndroidProvider.overrideWithValue(isAndroid),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return pushed;
}

void main() {
  group('FR-G06 rule', () {
    test('loading shows nothing; each verdict maps to its card', () {
      expect(homeEsimCard(null, loading: true, isAndroid: true),
          HomeEsimCard.hidden);
      expect(
          homeEsimCard(_v(EsimVerdictKind.supported),
              loading: false, isAndroid: true),
          HomeEsimCard.supported);
      expect(
          homeEsimCard(_v(EsimVerdictKind.notSupported),
              loading: false, isAndroid: true),
          HomeEsimCard.notSupportedAdapter);
      // The adapter is Android-only: no offer on iOS.
      expect(
          homeEsimCard(_v(EsimVerdictKind.notSupported),
              loading: false, isAndroid: false),
          HomeEsimCard.notSupported);
      expect(
          homeEsimCard(_v(EsimVerdictKind.unknown),
              loading: false, isAndroid: true),
          HomeEsimCard.unknown);
      // A failed check is "couldn't confirm", never "not supported".
      expect(homeEsimCard(null, loading: false, isAndroid: true),
          HomeEsimCard.unknown);
    });
  });

  testWidgets('FR-G06: supported shows the tick and the device',
      (tester) async {
    final pushed =
        await _pump(tester, verdict: () async => _v(EsimVerdictKind.supported));
    expect(find.text('Your phone supports eSIM'), findsOneWidget);
    expect(find.text('vivo V2344'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-esim-supported')));
    await tester.pumpAndSettle();
    expect(pushed, ['/compatibility/result']);
  });

  testWidgets('FR-G06: not supported offers the Triptel eSIM adapter',
      (tester) async {
    final pushed = await _pump(tester,
        verdict: () async => _v(EsimVerdictKind.notSupported));
    expect(find.text("Your phone doesn't support eSIM"), findsOneWidget);
    expect(find.text('Get the adapter'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-esim-not-supported')));
    await tester.pumpAndSettle();
    expect(pushed, ['/adapter-order']);
  });

  testWidgets('FR-G06: a failed check says "couldn\'t confirm" and opens it',
      (tester) async {
    final pushed =
        await _pump(tester, verdict: () async => throw Exception('channel'));
    expect(find.text("We couldn't confirm eSIM support"), findsOneWidget);
    expect(find.text("Your phone doesn't support eSIM"), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-esim-unknown')));
    await tester.pumpAndSettle();
    expect(pushed, ['/compatibility']);
  });
}
