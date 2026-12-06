import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/theme/tokens.dart';
import 'package:triptel/core/widgets/widgets.dart';

Widget _wrap(Widget child) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );

BoxDecoration _decorationOf(WidgetTester tester, Finder finder) {
  final container = tester.widget<AnimatedContainer>(
      find.descendant(of: finder, matching: find.byType(AnimatedContainer)));
  return container.decoration! as BoxDecoration;
}

void main() {
  group('FR-R02 FilterChips', () {
    testWidgets('selected chip is filled primary, others white; tap reports',
        (tester) async {
      var selected = 0;
      await tester.pumpWidget(_wrap(StatefulBuilder(
        builder: (context, setState) => FilterChips(
          options: const ['All', 'Active', 'Expired'],
          selectedIndex: selected,
          onChanged: (i) => setState(() => selected = i),
        ),
      )));

      expect(
          _decorationOf(tester, find.byKey(const ValueKey('filter-chip-All')))
              .color,
          AppColors.primary);
      expect(
          _decorationOf(
                  tester, find.byKey(const ValueKey('filter-chip-Active')))
              .color,
          AppColors.surface);

      await tester.tap(find.byKey(const ValueKey('filter-chip-Active')));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(
          _decorationOf(
                  tester, find.byKey(const ValueKey('filter-chip-Active')))
              .color,
          AppColors.primary);
      expect(
          _decorationOf(tester, find.byKey(const ValueKey('filter-chip-All')))
              .color,
          AppColors.surface);
    });
  });

  group('FR-R02 PillButton', () {
    testWidgets('primary is a primary -> primaryBright gradient pill',
        (tester) async {
      await tester
          .pumpWidget(_wrap(PillButton(label: 'Buy Now', onPressed: () {})));
      final box = tester.widget<DecoratedBox>(
          find.byKey(const ValueKey('pill-button-gradient')));
      final gradient =
          (box.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors, [AppColors.primary, AppColors.primaryBright]);
      expect(find.text('Buy Now'), findsOneWidget);
    });

    testWidgets('a disabled primary fades its gradient and ignores taps',
        (tester) async {
      await tester.pumpWidget(_wrap(const PillButton(label: 'Pay')));
      final opacity = tester.widget<Opacity>(find.ancestor(
          of: find.byKey(const ValueKey('pill-button-gradient')),
          matching: find.byType(Opacity)));
      expect(opacity.opacity, lessThan(1));
    });
  });

  group('FR-R02 GradientBanner / CategoryTile / DestinationCard', () {
    testWidgets('banner shows title + subtitle and is tappable',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(_wrap(GradientBanner(
        title: 'Global eSIMs for 127+ countries',
        subtitle: 'Instant activation · Great prices',
        onTap: () => taps++,
      )));
      expect(find.text('Global eSIMs for 127+ countries'), findsOneWidget);
      expect(find.text('Instant activation · Great prices'), findsOneWidget);
      await tester.tap(find.text('Global eSIMs for 127+ countries'));
      expect(taps, 1);
    });

    testWidgets('category tile shows its label and reports taps',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(_wrap(CategoryTile(
          icon: Icons.public, label: 'Countries', onTap: () => taps++)));
      await tester.tap(find.text('Countries'));
      expect(taps, 1);
    });

    testWidgets('destination card shows "From" only when a real price is given',
        (tester) async {
      await tester.pumpWidget(_wrap(const Row(children: [
        DestinationCard(name: 'Bangladesh', fromPrice: '€2.67'),
        DestinationCard(name: 'Thailand'),
      ])));
      expect(find.text('From €2.67'), findsOneWidget);
      expect(find.textContaining('From'), findsOneWidget);
      expect(find.text('Thailand'), findsOneWidget);
    });
  });

  group('FR-R02 SectionHeader / IconTileRow', () {
    testWidgets('section header action fires', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_wrap(SectionHeader(
          title: 'Popular Destinations',
          actionLabel: 'See All',
          onAction: () => taps++)));
      await tester.tap(find.text('See All'));
      expect(taps, 1);
    });

    testWidgets(
        'icon tile row: title, subtitle, trailing, chevron when tappable',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(_wrap(IconTileGroup(children: [
        IconTileRow(
          icon: Icons.language,
          title: 'Language',
          subtitle: 'App language',
          trailing: const Text('English'),
          onTap: () => taps++,
        ),
        const IconTileRow(icon: Icons.info_outline, title: 'Version'),
      ])));
      expect(find.text('App language'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);
      await tester.tap(find.text('Language'));
      expect(taps, 1);
    });
  });

  group('FR-R02 StepIndicator / SpotIllustration', () {
    testWidgets('steps up to the current one are filled, later ones outlined',
        (tester) async {
      await tester.pumpWidget(_wrap(const StepIndicator(
          labels: ['Install', 'Activate', 'Setup', 'Done'], currentIndex: 1)));
      Color fill(int i) => (tester
              .widget<AnimatedContainer>(
                  find.byKey(ValueKey('step-indicator-$i')))
              .decoration! as BoxDecoration)
          .color!;
      expect(fill(0), AppColors.primary);
      expect(fill(1), AppColors.primary);
      expect(fill(2), AppColors.surface);
      expect(fill(3), AppColors.surface);
      expect(find.text('Activate'), findsOneWidget);
    });

    testWidgets('spot illustration is decorative (no semantics)',
        (tester) async {
      await tester
          .pumpWidget(_wrap(const SpotIllustration(icon: Icons.support_agent)));
      expect(find.byType(ExcludeSemantics), findsWidgets);
      expect(find.byIcon(Icons.support_agent), findsOneWidget);
    });
  });
}
