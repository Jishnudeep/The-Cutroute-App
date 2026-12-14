import 'dart:ui' show Tristate;

import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_utils/wcag_contrast.dart';

void main() {
  void expectGradientButtonContrast(
    WidgetTester tester,
    KineticButtonVariant variant,
  ) {
    final textFinder = find.descendant(
      of: find.byType(KineticButton),
      matching: find.text('Action'),
    );
    expect(textFinder, findsOneWidget);
    final labelText = tester.widget<Text>(textFinder);
    final labelColor = labelText.style?.color;
    expect(labelColor, isNotNull);

    BoxDecoration? gradientDecoration;
    for (final element
        in find
            .descendant(
              of: find.byType(KineticButton),
              matching: find.byType(Container),
            )
            .evaluate()) {
      final container = element.widget as Container;
      final decoration = container.decoration;
      if (decoration is BoxDecoration &&
          decoration.gradient is LinearGradient) {
        gradientDecoration = decoration;
        break;
      }
    }

    expect(gradientDecoration, isNotNull);
    final gradient = gradientDecoration!.gradient! as LinearGradient;
    expect(gradient.colors.length, greaterThanOrEqualTo(2));

    for (final stop in gradient.colors) {
      expect(
        contrastRatio(labelColor!, stop),
        greaterThanOrEqualTo(4.5),
        reason:
            'Variant $variant label $labelColor on stop $stop must be >= 4.5:1',
      );
    }

    final midpoint = Color.lerp(
      gradient.colors.first,
      gradient.colors.last,
      0.5,
    )!;
    expect(
      contrastRatio(labelColor!, midpoint),
      greaterThanOrEqualTo(4.5),
      reason:
          'Variant $variant label $labelColor on midpoint $midpoint must be >= 4.5:1',
    );
  }

  group('KineticButton contrast, loading, semantics, and disabled state', () {
    testWidgets('primary variant label meets 4.5:1 across all gradient stops', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Center(
              child: KineticButton(
                text: 'Action',
                variant: KineticButtonVariant.primary,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );

      expectGradientButtonContrast(tester, KineticButtonVariant.primary);
    });

    testWidgets('cardio variant label meets 4.5:1 across all gradient stops', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Center(
              child: KineticButton(
                text: 'Action',
                variant: KineticButtonVariant.cardio,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );

      expectGradientButtonContrast(tester, KineticButtonVariant.cardio);
    });

    testWidgets(
      'nutrition variant uses AppColors.secondaryGradientEnd and meets 4.5:1 across all gradient stops',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Center(
                child: KineticButton(
                  text: 'Action',
                  variant: KineticButtonVariant.nutrition,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        );

        expectGradientButtonContrast(tester, KineticButtonVariant.nutrition);
        BoxDecoration? gradientDecoration;
        for (final element
            in find
                .descendant(
                  of: find.byType(KineticButton),
                  matching: find.byType(Container),
                )
                .evaluate()) {
          final container = element.widget as Container;
          final decoration = container.decoration;
          if (decoration is BoxDecoration &&
              decoration.gradient is LinearGradient) {
            gradientDecoration = decoration;
            break;
          }
        }
        final gradient = gradientDecoration!.gradient! as LinearGradient;
        expect(gradient.colors, [
          AppColors.secondary,
          AppColors.secondaryGradientEnd,
        ]);
      },
    );

    testWidgets(
      'secondary variant label meets 4.5:1 and border meets 3.0:1 on background',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              backgroundColor: AppColors.background,
              body: Center(
                child: KineticButton(
                  text: 'Secondary',
                  variant: KineticButtonVariant.secondary,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        );

        final label = tester.widget<Text>(find.text('Secondary'));
        expect(
          contrastRatio(label.style!.color!, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );

        BoxDecoration? borderDecoration;
        for (final element
            in find
                .descendant(
                  of: find.byType(KineticButton),
                  matching: find.byType(Container),
                )
                .evaluate()) {
          final container = element.widget as Container;
          final decoration = container.decoration;
          if (decoration is BoxDecoration && decoration.border != null) {
            borderDecoration = decoration;
            break;
          }
        }
        expect(borderDecoration, isNotNull);
        final borderColor = borderDecoration!.border!.top.color;
        expect(
          contrastRatio(borderColor, AppColors.background),
          greaterThanOrEqualTo(3.0),
        );
      },
    );

    testWidgets(
      'loading shows label next to readable spinner and blocks taps',
      (tester) async {
        var taps = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Center(
                child: KineticButton(
                  text: 'Signing In...',
                  isLoading: true,
                  onPressed: () => taps++,
                ),
              ),
            ),
          ),
        );

        final spinnerFinder = find.descendant(
          of: find.byType(KineticButton),
          matching: find.byType(CircularProgressIndicator),
        );
        expect(spinnerFinder, findsOneWidget);

        final textFinder = find.descendant(
          of: find.byType(KineticButton),
          matching: find.text('Signing In...'),
        );
        expect(textFinder, findsOneWidget);

        final labelColor = tester.widget<Text>(textFinder).style!.color!;
        final spinner = tester.widget<CircularProgressIndicator>(spinnerFinder);
        final spinnerColor =
            (spinner.valueColor as AlwaysStoppedAnimation<Color>?)?.value;
        expect(spinnerColor, equals(labelColor));
        expect(
          contrastRatio(spinnerColor!, AppColors.primary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(spinnerColor, AppColors.primaryContainer),
          greaterThanOrEqualTo(4.5),
        );

        await tester.tap(find.byType(KineticButton));
        expect(taps, equals(0));
      },
    );

    testWidgets(
      'exposes merged button Semantics, enabled state, disabled opacity, and >=48dp height',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Column(
                  children: [
                    KineticButton(text: 'Get Started', onPressed: () {}),
                    const SizedBox(height: 16),
                    const KineticButton(text: 'Save Routine', onPressed: null),
                  ],
                ),
              ),
            ),
          );

          final enabledFinder = find.byType(KineticButton).first;
          expect(
            tester.getSize(enabledFinder).height,
            greaterThanOrEqualTo(48.0),
          );

          final enabledSemanticsWidget = tester.widget<Semantics>(
            find.descendant(
              of: enabledFinder,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    w.properties.button == true &&
                    w.properties.label == 'Get Started',
              ),
            ),
          );
          expect(enabledSemanticsWidget.properties.enabled, isTrue);

          final enabledNode = tester.getSemantics(enabledFinder);
          expect(enabledNode.label, equals('Get Started'));
          expect(enabledNode.flagsCollection.isButton, isTrue);
          expect(
            enabledNode.flagsCollection.isEnabled,
            equals(Tristate.isTrue),
          );

          final disabledFinder = find.byType(KineticButton).last;
          final disabledOpacity = tester.widget<Opacity>(
            find.descendant(of: disabledFinder, matching: find.byType(Opacity)),
          );
          expect(disabledOpacity.opacity, lessThan(1.0));

          final disabledNode = tester.getSemantics(disabledFinder);
          expect(disabledNode.flagsCollection.isButton, isTrue);
          expect(
            disabledNode.flagsCollection.isEnabled,
            equals(Tristate.isFalse),
          );

          final disabledSemanticsWidget = tester.widget<Semantics>(
            find.descendant(
              of: disabledFinder,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    w.properties.button == true &&
                    w.properties.label == 'Save Routine',
              ),
            ),
          );
          expect(disabledSemanticsWidget.properties.enabled, isFalse);
        } finally {
          handle.dispose();
        }
      },
    );
  });
}
