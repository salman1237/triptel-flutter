import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/app/router.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/guides/application/esim_setup_guide_content.dart';
import 'package:triptel/features/guides/presentation/esim_setup_guide_screen.dart';

Widget _app({GuidePlatform platform = GuidePlatform.ios}) {
  final router = GoRouter(initialLocation: '/guide', routes: [
    GoRoute(
      path: '/guide',
      builder: (context, state) => const EsimSetupGuideScreen(),
    ),
    GoRoute(
      path: '/guides/install/steps',
      builder: (context, state) =>
          InstallGuideStepsScreen(initialPlatform: platform),
    ),
    GoRoute(
      path: '/compatibility/devices',
      builder: (context, state) =>
          const Scaffold(body: Text('devices-placeholder')),
    ),
  ]);
  return MaterialApp.router(routerConfig: router);
}

Future<void> _openSteps(WidgetTester tester,
    {GuidePlatform platform = GuidePlatform.ios}) async {
  await tester.pumpWidget(_app(platform: platform));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('install-guide-start')));
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('install-guide-next')));
  await tester.pumpAndSettle();
}

/// Every sub-step text shown while walking all four steps.
Future<Set<String>> _walk(WidgetTester tester) async {
  final seen = <String>{};
  for (var i = 0; i < 4; i++) {
    for (final t in tester.widgetList<Text>(find.descendant(
        of: find.byKey(const ValueKey('install-guide-step-body')),
        matching: find.byType(Text)))) {
      if (t.data != null) seen.add(t.data!);
    }
    if (i < 3) await _next(tester);
  }
  return seen;
}

void main() {
  test('FR-R11: the steps re-chunk FR-901 copy -- every real sentence, once',
      () {
    for (final (platform, source) in [
      (GuidePlatform.ios, iosSetupSteps),
      (GuidePlatform.android, androidSetupSteps),
    ]) {
      final steps = installGuideSteps(platform);
      expect([for (final s in steps) s.name],
          ['Install', 'Activate', 'Setup', 'Done']);
      final items = [for (final s in steps) ...s.items];
      expect(items.toSet(), source.toSet());
      expect(items.length, source.length);
    }
  });

  testWidgets(
      'FR-R11 overview (p17): four stages, the install-once warning, and '
      'the step-by-step CTA', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('install-guide-stage-$i')), findsOneWidget);
    }
    expect(find.textContaining('can only be installed once'), findsOneWidget);
    expect(find.byKey(const ValueKey('install-guide-start')), findsOneWidget);
  });

  testWidgets(
      'FR-R11 steps (p18): iPhone walks Install → Done with every real iOS '
      'step, "n of 4", and the troubleshooting tips at the end',
      (tester) async {
    await _openSteps(tester);
    expect(find.text('1 of 4'), findsOneWidget);
    expect(find.text('Step 1: Install the eSIM'), findsOneWidget);

    final seen = await _walk(tester);
    for (final step in iosSetupSteps) {
      expect(seen, contains(step));
    }
    expect(find.text('4 of 4'), findsOneWidget);
    for (final item in setupGuideTroubleshooting) {
      expect(find.text(item), findsOneWidget);
    }
  });

  testWidgets('FR-R11: the Android toggle shows every real Android step',
      (tester) async {
    await _openSteps(tester, platform: GuidePlatform.android);
    final seen = await _walk(tester);
    for (final step in androidSetupSteps) {
      expect(seen, contains(step));
    }
    for (final step in iosSetupSteps) {
      expect(seen, isNot(contains(step)));
    }
  });

  testWidgets('FR-R11: switching platform keeps the step; Back goes back',
      (tester) async {
    await _openSteps(tester);
    await _next(tester);
    expect(find.text('2 of 4'), findsOneWidget);

    await tester.tap(find.text('Android'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 4'), findsOneWidget);
    expect(find.text(androidSetupSteps[3]), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('install-guide-back')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 4'), findsOneWidget);
  });

  testWidgets('tapping "Check device compatibility" navigates to FR-952',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('esim-setup-guide-compatibility-link')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('esim-setup-guide-compatibility-link')));
    await tester.pumpAndSettle();

    expect(find.text('devices-placeholder'), findsOneWidget);
  });

  group('FR-R11 review', () {
    testWidgets('the p17 stage cards say exactly the four stage summaries',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      const bodies = [
        'Choose your destination and complete the payment.',
        'Add the eSIM to your device using a QR code or direct installation.',
        'Turn on the eSIM, enable data roaming, and select it for mobile data.',
        "You're ready! Start using your data abroad.",
      ];
      for (var i = 0; i < 4; i++) {
        expect(
            find.descendant(
                of: find.byKey(ValueKey('install-guide-stage-$i')),
                matching: find.text(bodies[i])),
            findsOneWidget);
      }
    });

    testWidgets(
        'Android step 1 keeps the "menu names vary" note; step 4 '
        'has the troubleshooting tips', (tester) async {
      await _openSteps(tester, platform: GuidePlatform.android);
      expect(find.textContaining('Menu names vary'), findsOneWidget);
      await _next(tester);
      await _next(tester);
      await _next(tester);
      expect(find.text('4 of 4'), findsOneWidget);
      for (final item in setupGuideTroubleshooting) {
        expect(find.text(item), findsOneWidget);
      }
    });

    testWidgets('the StepIndicator follows Next', (tester) async {
      await _openSteps(tester);
      StepIndicator indicator() =>
          tester.widget<StepIndicator>(find.byType(StepIndicator));
      expect(indicator().currentIndex, 0);
      await _next(tester);
      expect(indicator().currentIndex, 1);
    });

    testWidgets('Done on the last step returns to the overview',
        (tester) async {
      await _openSteps(tester);
      for (var i = 0; i < 3; i++) {
        await _next(tester);
      }
      await tester.tap(find.byKey(const ValueKey('install-guide-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('install-guide-steps-screen')),
          findsNothing);
      expect(find.byKey(const ValueKey('esim-setup-guide-screen')),
          findsOneWidget);
    });

    testWidgets(
        'the real app router: the old link redirects to the guide, and '
        '"Start Step-by-Step Guide" opens the steps', (tester) async {
      appRouter.go('/guides/esim-setup-guide');
      // No teardown navigation: it ran after the tree was disposed (a
      // suspected cause of one stalled full-suite run); nothing later in
      // this file uses appRouter.
      await tester.pumpWidget(
          ProviderScope(child: MaterialApp.router(routerConfig: appRouter)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('esim-setup-guide-screen')),
          findsOneWidget);
      expect(appRouter.routerDelegate.currentConfiguration.uri.path,
          '/guides/install');

      await tester.tap(find.byKey(const ValueKey('install-guide-start')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('install-guide-steps-screen')),
          findsOneWidget);
    });

    testWidgets('the platform toggle: 48 dp segments that report selection',
        (tester) async {
      final handle = tester.ensureSemantics();
      await _openSteps(tester);
      for (final label in ['iPhone (iOS)', 'Android']) {
        final seg = find.byKey(ValueKey('segmented-pill-$label'));
        expect(tester.getSize(seg).height, greaterThanOrEqualTo(48));
      }
      expect(
          tester.getSemantics(
              find.byKey(const ValueKey('segmented-pill-iPhone (iOS)'))),
          matchesSemantics(
              isButton: true,
              isSelected: true,
              isInMutuallyExclusiveGroup: true,
              hasTapAction: true,
              label: 'iPhone (iOS)'));
      handle.dispose();
    });
  });
}
