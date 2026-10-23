import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/screens/dashboard_screen.dart';

void main() {
  // Wide windows (web, tablets) switch the hero card to a Row. Phone widths are not
  // tested here because the test font makes every glyph a full square, which
  // overflows text rows that fit with the real fonts.
  for (final width in [800.0, 1200.0]) {
    testWidgets('dashboard lays out without errors at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(const MaterialApp(home: DashboardScreen()));
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('Update Weight'), findsOneWidget);
    });
  }
}
