import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/widgets/status_chip.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final tone in StatusTone.values) {
    testWidgets('StatusChip ${tone.name} text clears 4.5:1 on its own tint',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: StatusChip(label: 'Pending', tone: tone))));
      final box = tester.widget<Container>(find.descendant(
          of: find.byType(StatusChip), matching: find.byType(Container)));
      final tint = (box.decoration! as BoxDecoration).color!;
      // The tint is translucent: composite it over the white card.
      final bg = Color.alphaBlend(tint, Colors.white);
      final ink = tester.widget<Text>(find.text('Pending')).style!.color!;
      expect(_contrast(ink, bg), greaterThanOrEqualTo(4.5));
    });
  }
}
