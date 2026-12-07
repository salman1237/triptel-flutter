import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/compatibility/presentation/compatibility_intro_screen.dart';

Widget _app() => MaterialApp.router(
      routerConfig: GoRouter(initialLocation: '/compatibility', routes: [
        GoRoute(
            path: '/compatibility',
            builder: (_, __) => const CompatibilityIntroScreen()),
        GoRoute(
            path: '/compatibility/result',
            builder: (_, __) => const Text('result-placeholder')),
        GoRoute(
            path: '/compatibility/devices',
            builder: (_, __) => const Text('devices-placeholder')),
      ]),
    );

void main() {
  testWidgets('FR-R19: p20 intro -- question, check, browse; no adapter row',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Does your device support eSIM?'), findsOneWidget);
    expect(find.text('Check My Device'), findsOneWidget);
    expect(find.text('Browse Compatible Devices'), findsOneWidget);
    expect(find.textContaining('Adapter'), findsNothing); // rested
  });

  testWidgets('FR-R19: Check My Device opens the FR-951 result',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compatibility-check-button')));
    await tester.pumpAndSettle();
    expect(find.text('result-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R19: Browse Compatible Devices opens the FR-952 list',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('compatibility-browse-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compatibility-browse-row')));
    await tester.pumpAndSettle();
    expect(find.text('devices-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R19: back from the result returns to the intro',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compatibility-check-button')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compatibility-intro-screen')),
        findsOneWidget);
  });
}
