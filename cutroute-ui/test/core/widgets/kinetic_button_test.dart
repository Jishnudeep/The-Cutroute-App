import 'dart:ui' show Tristate;

import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_utils/wcag_contrast.dart';

void main() {
  group('KineticButton contrast, loading, semantics, and disabled state', () {
    testWidgets(
      'primary variant is filled orange stadium button meeting 4.5:1',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: OrangeTheme.data,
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

        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(KineticButton),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, OrangeColors.accent);
        expect(material.shape, isA<StadiumBorder>());

        final labelText = tester.widget<Text>(
          find.descendant(
            of: find.byType(KineticButton),
            matching: find.text('Action'),
          ),
        );
        expect(labelText.style?.color, OrangeColors.onAccent);
        expect(
          contrastRatio(labelText.style!.color!, material.color!),
          greaterThanOrEqualTo(4.5),
        );
      },
    );

    testWidgets(
      'secondary variant label meets 4.5:1 and border meets 3.0:1 on background',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: OrangeTheme.data,
            home: Scaffold(
              backgroundColor: OrangeColors.background,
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
        expect(label.style?.color, OrangeColors.text);
        expect(
          contrastRatio(label.style!.color!, OrangeColors.background),
          greaterThanOrEqualTo(4.5),
        );

        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(KineticButton),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.shape, isA<StadiumBorder>());
        final borderColor = (material.shape! as StadiumBorder).side.color;
        expect(borderColor, OrangeColors.outline);
        expect(
          contrastRatio(borderColor, OrangeColors.background),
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
            theme: OrangeTheme.data,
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
          contrastRatio(spinnerColor!, OrangeColors.accent),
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
              theme: OrangeTheme.data,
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
