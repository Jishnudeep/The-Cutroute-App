import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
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

  group('Shared widgets use orange theme', () {
    testWidgets('ErrorBanner uses orange tokens on OrangeTheme.data', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: OrangeTheme.data,
          home: Scaffold(body: ErrorBanner('Could not load.', onRetry: () {})),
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
          theme: OrangeTheme.data,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  showOrangeModalBottomSheet<void>(
                    context: context,
                    builder: (sheetCtx) {
                      sheetPrimary = Theme.of(sheetCtx).colorScheme.primary;
                      return const SizedBox(height: 100, child: Text('Sheet'));
                    },
                  );
                },
                child: const Text('Open'),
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

  group('Orange theme button padding', () {
    test('no button theme in OrangeTheme.data sets a foregroundBuilder', () {
      final theme = OrangeTheme.data;
      expect(theme.textButtonTheme.style?.foregroundBuilder, isNull);
      expect(theme.elevatedButtonTheme.style?.foregroundBuilder, isNull);
      expect(theme.outlinedButtonTheme.style?.foregroundBuilder, isNull);
      expect(theme.filledButtonTheme.style?.foregroundBuilder, isNull);
    });

    Widget buildButtons(double textScale, ThemeData theme) {
      return MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton(
                key: const Key('tb'),
                onPressed: () {},
                child: const Text('Add'),
              ),
              TextButton.icon(
                key: const Key('tbi'),
                onPressed: () {},
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Add'),
              ),
              ElevatedButton(
                key: const Key('eb'),
                onPressed: () {},
                child: const Text('Add'),
              ),
              ElevatedButton.icon(
                key: const Key('ebi'),
                onPressed: () {},
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Add'),
              ),
              OutlinedButton(
                key: const Key('ob'),
                onPressed: () {},
                child: const Text('Add exercise'),
              ),
              OutlinedButton.icon(
                key: const Key('obi'),
                onPressed: () {},
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add exercise'),
              ),
              FilledButton(
                key: const Key('fb'),
                onPressed: () {},
                child: const Text('Save'),
              ),
              FilledButton.icon(
                key: const Key('fbi'),
                onPressed: () {},
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Save'),
              ),
            ],
          ),
        ),
      );
    }

    ThemeData withoutForegroundBuilder(ThemeData base) {
      ButtonStyle strip(ButtonStyle? s) => ButtonStyle(
        foregroundColor: s?.foregroundColor,
        backgroundColor: s?.backgroundColor,
        minimumSize: s?.minimumSize,
        shape: s?.shape,
        textStyle: s?.textStyle,
      );
      return base.copyWith(
        textButtonTheme: TextButtonThemeData(
          style: strip(base.textButtonTheme.style),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: strip(base.elevatedButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: strip(base.outlinedButtonTheme.style),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: strip(base.filledButtonTheme.style),
        ),
      );
    }

    testWidgets(
      'matches pre-padding button sizes and horizontal paddings at 1x',
      (tester) async {
        final theme = OrangeTheme.data;
        final baselineTheme = withoutForegroundBuilder(theme);
        final keys = ['tb', 'tbi', 'eb', 'ebi', 'ob', 'obi', 'fb', 'fbi'];

        await tester.pumpWidget(buildButtons(1.0, baselineTheme));
        final baselineSizes = <String, Size>{
          for (final k in keys) k: tester.getSize(find.byKey(Key(k))),
        };
        final baselinePaddings = <String, EdgeInsetsGeometry>{
          for (final k in keys)
            k: tester
                .widget<Padding>(
                  find
                      .descendant(
                        of: find.byKey(Key(k)),
                        matching: find.byType(Padding),
                      )
                      .first,
                )
                .padding,
        };

        await tester.pumpWidget(buildButtons(1.0, theme));
        for (final k in keys) {
          expect(
            tester.getSize(find.byKey(Key(k))),
            baselineSizes[k],
            reason: 'Button $k size changed at 1x',
          );
          final pad = tester
              .widget<Padding>(
                find
                    .descendant(
                      of: find.byKey(Key(k)),
                      matching: find.byType(Padding),
                    )
                    .first,
              )
              .padding;
          expect(
            pad,
            baselinePaddings[k],
            reason: 'Button $k padding changed at 1x',
          );
        }
      },
    );

    testWidgets(
      'keeps elevated, outlined and filled buttons with tall row content at 48 dp at 1x',
      (tester) async {
        const iconRow = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star, size: 24),
            SizedBox(width: 8),
            Text('Go'),
          ],
        );
        final pad = const EdgeInsets.symmetric(horizontal: 16, vertical: 12);
        const minSize = Size(48, 48);

        await tester.pumpWidget(
          MaterialApp(
            theme: OrangeTheme.data,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.0)),
              child: child!,
            ),
            home: Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ElevatedButton(
                    key: const Key('tall-eb'),
                    style: ElevatedButton.styleFrom(
                      padding: pad,
                      minimumSize: minSize,
                    ),
                    onPressed: () {},
                    child: iconRow,
                  ),
                  OutlinedButton(
                    key: const Key('tall-ob'),
                    style: OutlinedButton.styleFrom(
                      padding: pad,
                      minimumSize: minSize,
                    ),
                    onPressed: () {},
                    child: iconRow,
                  ),
                  FilledButton(
                    key: const Key('tall-fb'),
                    style: FilledButton.styleFrom(
                      padding: pad,
                      minimumSize: minSize,
                    ),
                    onPressed: () {},
                    child: iconRow,
                  ),
                ],
              ),
            ),
          ),
        );

        for (final key in ['tall-eb', 'tall-ob', 'tall-fb']) {
          expect(
            tester.getSize(find.byKey(Key(key))).height,
            48.0,
            reason: '$key should be 48 dp tall at 1x',
          );
        }
      },
    );

    testWidgets(
      'gives wrapped TextButton label >= 8 dp vertical room at 2x text',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OrangeTheme.data,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundBuilder: roomForWrappedLabel,
                  ),
                  onPressed: () {},
                  child: const Text('Estimate from this description'),
                ),
              ),
            ),
          ),
        );

        final btn = find.byType(TextButton);
        final label = find.descendant(
          of: btn,
          matching: find.text('Estimate from this description'),
        );
        final btnRect = tester.getRect(btn);
        final labelRect = tester.getRect(label);
        expect(labelRect.top - btnRect.top, greaterThanOrEqualTo(8.0));
        expect(btnRect.bottom - labelRect.bottom, greaterThanOrEqualTo(8.0));
      },
    );
  });
}
