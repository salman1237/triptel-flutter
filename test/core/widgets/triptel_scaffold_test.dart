import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/widgets/triptel_scaffold.dart';

void main() {
  testWidgets(
      'scrollable content ends above the system navigation bar (edge to '
      'edge, found on a Galaxy A16 with button navigation)', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 144); // 48 dp @3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: TriptelScaffold(
        body: Column(children: [
          const SizedBox(height: 2000),
          Container(key: const ValueKey('last'), height: 20),
        ]),
      ),
    ));
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -5000));
    await tester.pumpAndSettle();
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(tester.getBottomLeft(find.byKey(const ValueKey('last'))).dy,
        lessThanOrEqualTo(screen.height - 48));
  });
}
