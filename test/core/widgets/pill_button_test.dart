import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/widgets/widgets.dart';

/// FR-F18: a pill's label shrinks to fit instead of overflowing -- e.g.
/// "Continue with Google" (with its logo) in the narrow auth card at a
/// large system font.
void main() {
  Future<void> pump(WidgetTester tester, Widget button,
      {double width = 200}) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: Scaffold(
          body: Center(child: SizedBox(width: width, child: button)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final variant in PillButtonVariant.values) {
    testWidgets('$variant with a leading logo scales its label down',
        (tester) async {
      await pump(
        tester,
        PillButton(
          label: 'Continue with Google',
          variant: variant,
          leading: const GoogleLogo(),
          onPressed: () {},
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Continue with Google'), findsOneWidget);
      // The label really is inside the button's width.
      final button = tester.getRect(find.byType(PillButton));
      final label = tester.getRect(find.text('Continue with Google'));
      expect(label.right, lessThanOrEqualTo(button.right + 0.5));
    });
  }

  testWidgets('without a leading icon a long label still fits', (tester) async {
    await pump(
      tester,
      PillButton(label: 'Create a free account today', onPressed: () {}),
      width: 160,
    );
    expect(tester.takeException(), isNull);
  });
}
