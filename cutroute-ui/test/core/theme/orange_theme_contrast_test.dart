import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import '../../test_utils/wcag_contrast.dart';

void main() {
  group('Orange theme WCAG AA contrast', () {
    final pairs = <(String, Color, Color)>[
      ('text on background', OrangeColors.text, OrangeColors.background),
      ('text on card', OrangeColors.text, OrangeColors.card),
      ('text on raised', OrangeColors.text, OrangeColors.raised),
      (
        'textSecondary on background',
        OrangeColors.textSecondary,
        OrangeColors.background,
      ),
      ('textSecondary on card', OrangeColors.textSecondary, OrangeColors.card),
      (
        'textSecondary on raised',
        OrangeColors.textSecondary,
        OrangeColors.raised,
      ),
      ('onAccent on accent', OrangeColors.onAccent, OrangeColors.accent),
      (
        'text on onAccent (Log set button)',
        OrangeColors.text,
        OrangeColors.onAccent,
      ),
      (
        'onAccent on text (selected chip)',
        OrangeColors.onAccent,
        OrangeColors.text,
      ),
      ('accent on card', OrangeColors.accent, OrangeColors.card),
      ('accent on background', OrangeColors.accent, OrangeColors.background),
      ('error on card', OrangeColors.error, OrangeColors.card),
      ('error on background', OrangeColors.error, OrangeColors.background),
      (
        'outline on card (non-text 3:1)',
        OrangeColors.outline,
        OrangeColors.card,
      ),
    ];

    for (final (label, fg, bg) in pairs) {
      test('$label meets WCAG contrast threshold', () {
        final ratio = contrastRatio(fg, bg);
        final minRatio = label.contains('non-text') ? 3.0 : 4.5;
        expect(
          ratio,
          greaterThanOrEqualTo(minRatio),
          reason:
              '$label contrast ratio ${ratio.toStringAsFixed(2)} < $minRatio',
        );
      });
    }
  });

  group('Shared widgets follow ambient Theme', () {
    testWidgets('ErrorBanner stays blue on AppTheme.darkTheme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: ErrorBanner('Could not load.', onRetry: () {})),
        ),
      );
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Try again'),
      );
      final fg = button.style?.foregroundColor?.resolve({});
      expect(fg, AppColors.primary);

      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(ErrorBanner),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (box.decoration as BoxDecoration).color,
        AppColors.surfaceContainerHigh,
      );
    });

    testWidgets('ErrorBanner uses orange on OrangeThemeScope', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: OrangeThemeScope(
            child: Scaffold(
              body: ErrorBanner('Could not load.', onRetry: () {}),
            ),
          ),
        ),
      );
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Try again'),
      );
      final fg = button.style?.foregroundColor?.resolve({});
      expect(fg, OrangeColors.accent);

      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(ErrorBanner),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).color, OrangeColors.card);
    });

    testWidgets('showOrangeModalBottomSheet applies orange theme to sheet', (
      tester,
    ) async {
      Color? sheetPrimary;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: OrangeThemeScope(
            child: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    showOrangeModalBottomSheet<void>(
                      context: context,
                      builder: (sheetCtx) {
                        sheetPrimary = Theme.of(sheetCtx).colorScheme.primary;
                        return const SizedBox(
                          height: 100,
                          child: Text('Sheet'),
                        );
                      },
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(sheetPrimary, OrangeColors.accent);
    });
  });

  group('Orange theme typography letter spacing', () {
    test('every OrangeTypography style sets explicit letterSpacing', () {
      final zeroSpaced = <String, TextStyle>{
        'screenTitle': OrangeTypography.screenTitle,
        'heroStat': OrangeTypography.heroStat,
        'heroBody': OrangeTypography.heroBody,
        'heroStatLabel': OrangeTypography.heroStatLabel,
        'cardTitle': OrangeTypography.cardTitle,
        'cardSubtitle': OrangeTypography.cardSubtitle,
        'rowTitle': OrangeTypography.rowTitle,
        'rowSubtitle': OrangeTypography.rowSubtitle,
        'rowValue': OrangeTypography.rowValue,
        'body': OrangeTypography.body,
        'bodyMuted': OrangeTypography.bodyMuted,
        'chip': OrangeTypography.chip,
        'badge': OrangeTypography.badge,
        'chartAxis': OrangeTypography.chartAxis,
        'chartLatest': OrangeTypography.chartLatest,
      };
      for (final entry in zeroSpaced.entries) {
        expect(
          entry.value.letterSpacing,
          0.0,
          reason: '${entry.key} must set letterSpacing: 0',
        );
      }
      expect(OrangeTypography.heroNumber.letterSpacing, -0.88);
    });

    test(
      'OrangeTheme textTheme, buttons, chips, and inputs use letterSpacing 0',
      () {
        final theme = OrangeTheme.data;
        final tt = theme.textTheme;
        final slots = <String, TextStyle?>{
          'displayMedium': tt.displayMedium,
          'displaySmall': tt.displaySmall,
          'headlineLarge': tt.headlineLarge,
          'headlineMedium': tt.headlineMedium,
          'headlineSmall': tt.headlineSmall,
          'titleLarge': tt.titleLarge,
          'titleMedium': tt.titleMedium,
          'titleSmall': tt.titleSmall,
          'bodyLarge': tt.bodyLarge,
          'bodyMedium': tt.bodyMedium,
          'bodySmall': tt.bodySmall,
          'labelLarge': tt.labelLarge,
          'labelMedium': tt.labelMedium,
          'labelSmall': tt.labelSmall,
        };
        for (final entry in slots.entries) {
          expect(
            entry.value?.letterSpacing,
            0.0,
            reason: 'textTheme.${entry.key} must have letterSpacing: 0',
          );
        }
        expect(
          theme.textButtonTheme.style?.textStyle?.resolve({})?.letterSpacing,
          0.0,
        );
        expect(
          theme.elevatedButtonTheme.style?.textStyle
              ?.resolve({})
              ?.letterSpacing,
          0.0,
        );
        expect(
          theme.outlinedButtonTheme.style?.textStyle
              ?.resolve({})
              ?.letterSpacing,
          0.0,
        );
        expect(
          theme.filledButtonTheme.style?.textStyle?.resolve({})?.letterSpacing,
          0.0,
        );
        expect(theme.chipTheme.labelStyle?.letterSpacing, 0.0);
        expect(theme.inputDecorationTheme.labelStyle?.letterSpacing, 0.0);
        expect(theme.inputDecorationTheme.hintStyle?.letterSpacing, 0.0);
      },
    );
  });
}
