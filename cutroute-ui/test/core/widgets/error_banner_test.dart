import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import '../../test_utils/layout_harness.dart';
import '../../test_utils/wcag_contrast.dart';

void main() {
  test('old error pair (onError on errorContainer) fails WCAG 4.5:1', () {
    final oldRatio = contrastRatio(AppColors.onError, AppColors.errorContainer);
    expect(oldRatio, lessThan(4.5));
  });

  testWidgets(
    'ErrorBanner meets 4.5:1 contrast, liveRegion, >=14px text, and 48dp Try again',
    (tester) async {
      var retried = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrangeTheme.data,
          home: Scaffold(
            body: Center(
              child: ErrorBanner(
                'No connection. Check your internet and try again.',
                onRetry: () => retried = true,
              ),
            ),
          ),
        ),
      );

      final textFinder = find.text(
        'No connection. Check your internet and try again.',
      );
      expect(textFinder, findsOneWidget);

      final textWidget = tester.widget<Text>(textFinder);
      final textColor = textWidget.style?.color ?? Colors.transparent;
      expect(textWidget.style?.fontSize ?? 14.0, greaterThanOrEqualTo(14.0));

      // Find the nearest ancestor Container/DecoratedBox with a non-transparent background color.
      Color? backgroundColor;
      final ancestors = find.ancestor(
        of: textFinder,
        matching: find.byType(DecoratedBox),
      );
      for (final element in ancestors.evaluate()) {
        final box = element.widget as DecoratedBox;
        final decoration = box.decoration;
        if (decoration is BoxDecoration &&
            decoration.color != null &&
            decoration.color != Colors.transparent) {
          backgroundColor = decoration.color;
          break;
        }
      }

      expect(backgroundColor, isNotNull);
      final ratio = contrastRatio(textColor, backgroundColor!);
      expect(ratio, greaterThanOrEqualTo(4.5));

      final iconWidget = tester.widget<Icon>(
        find.descendant(
          of: find.byType(ErrorBanner),
          matching: find.byType(Icon),
        ),
      );
      expect(
        contrastRatio(iconWidget.color!, backgroundColor),
        greaterThanOrEqualTo(4.5),
      );

      final liveRegion = find.ancestor(
        of: textFinder,
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true,
        ),
      );
      expect(liveRegion, findsOneWidget);

      final retryFinder = find.widgetWithText(TextButton, 'Try again');
      expect(retryFinder, findsOneWidget);
      final retrySize = tester.getSize(retryFinder);
      expect(retrySize.width, greaterThanOrEqualTo(48.0));
      expect(retrySize.height, greaterThanOrEqualTo(48.0));

      await tester.tap(retryFinder);
      expect(retried, isTrue);
    },
  );

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets(
      'ErrorBanner with Try again holds at 360 dp wide and ${scale}x text',
      (tester) async {
        await pumpAtScale(
          tester,
          const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(24),
              child: ErrorBanner(
                'No connection. Check your internet and try again.',
                onRetry: _noop,
              ),
            ),
          ),
          textScale: scale,
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Try again'),
        );
        // The message keeps a readable width (it is not squeezed to a sliver).
        final width = tester
            .getSize(
              find.text('No connection. Check your internet and try again.'),
            )
            .width;
        expect(width, greaterThan(120));
      },
    );
  }
}

void _noop() {}
