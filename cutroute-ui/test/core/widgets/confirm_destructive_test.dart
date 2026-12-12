import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/confirm_destructive.dart';
import '../../test_utils/layout_harness.dart';
import '../../test_utils/wcag_contrast.dart';

class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          children: [
            ElevatedButton(
              onPressed: () async {
                final r = await confirmDestructive(
                  context,
                  title: 'Discard this workout?',
                  message: "You have logged 3 sets. This can't be undone.",
                  confirmLabel: 'Discard workout',
                );
                setState(() => result = r);
              },
              child: const Text('Open'),
            ),
            Text('result: $result'),
          ],
        ),
      ),
    );
  }
}

void main() {
  Future<void> open(WidgetTester tester, {double scale = 1.0}) async {
    await pumpAtScale(tester, const _Host(), textScale: scale);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows title, message and both buttons', (tester) async {
    await open(tester);
    expect(find.text('Discard this workout?'), findsOneWidget);
    expect(
      find.text("You have logged 3 sets. This can't be undone."),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Discard workout'), findsOneWidget);
  });

  testWidgets('Cancel has the focus by default and resolves false', (
    tester,
  ) async {
    await open(tester);
    final cancel = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Cancel'),
    );
    expect(cancel.autofocus, isTrue);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('result: false'), findsOneWidget);
  });

  testWidgets('tapping outside resolves false', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('result: false'), findsOneWidget);
  });

  testWidgets('the destructive button resolves true', (tester) async {
    await open(tester);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
    await tester.pumpAndSettle();
    expect(find.text('result: true'), findsOneWidget);
  });

  testWidgets('both buttons are 48 dp and the label is readable', (
    tester,
  ) async {
    await open(tester);
    expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Cancel'));
    final confirm = find.widgetWithText(ElevatedButton, 'Discard workout');
    expectMinTapTarget(tester, confirm);
    final style = tester.widget<ElevatedButton>(confirm).style!;
    final fg = style.foregroundColor!.resolve({})!;
    final bg = style.backgroundColor!.resolve({})!;
    expect(contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
    // Visibly different from Cancel.
    expect(bg, isNot(AppColors.surfaceContainer));
    expect(AppTheme.darkTheme, isNotNull);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('holds at 360x640 and ${scale}x text', (tester) async {
      await open(tester, scale: scale);
      expectNoOverflow(tester);
      expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Cancel'));
      expectMinTapTarget(
        tester,
        find.widgetWithText(ElevatedButton, 'Discard workout'),
      );
    });
  }
}
