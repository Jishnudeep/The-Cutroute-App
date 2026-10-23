import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/screens/dashboard_screen.dart';

void main() {
  for (final width in [360.0, 800.0, 1200.0]) {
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
