import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.darkTheme,
    home: Scaffold(body: Center(child: child)),
  );

  group('NumberStepper edit dialog', () {
    testWidgets(
      'keeps dialog open with plain message on NaN, Infinity, unreadable, and out-of-range',
      (tester) async {
        final changes = <num>[];
        await tester.pumpWidget(
          wrap(
            NumberStepper(
              label: 'Weight',
              value: 60.0,
              unit: 'kg',
              step: 2.5,
              min: 0,
              max: 1000,
              onChanged: changes.add,
            ),
          ),
        );

        await tester.tap(find.text('60.0'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Weight'), findsOneWidget);

        for (final bad in const [
          'NaN',
          'Infinity',
          '-Infinity',
          '1e999',
          'abc',
          '-1',
          '1000.5',
        ]) {
          await tester.enterText(find.byType(TextField), bad);
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();

          expect(find.text('Edit Weight'), findsOneWidget);
          expect(
            find.text('Enter a number between 0 and 1000.'),
            findsOneWidget,
          );
          expect(changes, isEmpty);
        }

        // Valid comma decimal closes dialog and passes parsed value
        await tester.enterText(find.byType(TextField), '62,5');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Weight'), findsNothing);
        expect(changes, [62.5]);
      },
    );

    testWidgets(
      'whole-number stepper rejects decimals and out-of-range values with plain message',
      (tester) async {
        final changes = <num>[];
        await tester.pumpWidget(
          wrap(
            NumberStepper(
              label: 'Reps',
              value: 10,
              unit: 'reps',
              step: 1,
              min: 0,
              max: 100,
              onChanged: changes.add,
            ),
          ),
        );

        await tester.tap(find.text('10'));
        await tester.pumpAndSettle();

        for (final bad in const ['8.5', '101', '-1', 'NaN']) {
          await tester.enterText(find.byType(TextField), bad);
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();

          expect(find.text('Edit Reps'), findsOneWidget);
          expect(
            find.text('Enter a number between 0 and 100.'),
            findsOneWidget,
          );
          expect(changes, isEmpty);
        }

        await tester.enterText(find.byType(TextField), '12');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Reps'), findsNothing);
        expect(changes, [12]);
      },
    );
  });
}
