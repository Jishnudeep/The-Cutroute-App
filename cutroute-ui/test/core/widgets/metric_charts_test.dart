import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import '../../test_utils/layout_harness.dart';

// Loads Flutter's bundled Roboto Medium under the Inter_400 family name so the
// chart axis date tests measure realistic (slightly conservative) glyph widths
// rather than Ahem's square boxes.
Future<void> _loadRealisticAxisFont() async {
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  final sep = Platform.pathSeparator;
  final fontFile = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-medium.ttf',
  );
  if (!fontFile.existsSync()) {
    fail('Expected Flutter SDK Roboto Medium font at ${fontFile.path}');
  }
  final bytes = fontFile.readAsBytesSync();
  final family = GoogleFonts.inter(fontWeight: FontWeight.w400).fontFamily!;
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void _expectDateLabelNotTruncated(WidgetTester tester, String label) {
  final finder = find.text(label);
  expect(finder, findsOneWidget, reason: 'Expected date label "$label"');
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  expect(
    paragraph.didExceedMaxLines,
    isFalse,
    reason: 'Date label "$label" exceeded max lines (truncated)',
  );
  final painter = TextPainter(
    text: paragraph.text,
    textDirection: paragraph.textDirection,
    textScaler: paragraph.textScaler,
    locale: paragraph.locale,
    maxLines: null,
  )..layout(maxWidth: double.infinity);
  try {
    expect(
      painter.width,
      lessThanOrEqualTo(paragraph.size.width + 0.5),
      reason:
          'Date label "$label" needs ${painter.width.toStringAsFixed(1)} px '
          'but only got ${paragraph.size.width.toStringAsFixed(1)} px',
    );
    expect(
      painter.computeLineMetrics().length,
      1,
      reason: 'Date label "$label" should stay on one line',
    );
  } finally {
    painter.dispose();
  }
}

void main() {
  group('computeNiceLineScale', () {
    test('matches sketch example: 70..80 gives 65 to 85 in fives', () {
      final scale = computeNiceLineScale([70, 70, 72.5, 75, 77.5, 80, 80]);
      expect(scale.min, 65);
      expect(scale.max, 85);
      expect(scale.interval, 5);
    });

    test('handles single point', () {
      final scale = computeNiceLineScale([80]);
      expect(scale.min, lessThan(80));
      expect(scale.max, greaterThan(80));
      expect(scale.interval, greaterThan(0));
    });

    test('handles all-equal zeros', () {
      final scale = computeNiceLineScale([0, 0, 0]);
      expect(scale.min, 0);
      expect(scale.max, greaterThan(0));
      expect(scale.interval, greaterThan(0));
    });

    test('handles small decimals', () {
      final scale = computeNiceLineScale([12.5, 13.0, 14.5]);
      expect(scale.min, lessThanOrEqualTo(12.5));
      expect(scale.max, greaterThanOrEqualTo(14.5));
      expect(scale.interval, greaterThan(0));
    });
  });

  group('computeNiceBarScale', () {
    test(
      'matches sketch example: ~2000..2320 gives 0 to 3000 in thousands',
      () {
        final scale = computeNiceBarScale([1840, 2000, 2248, 2320]);
        expect(scale.min, 0);
        expect(scale.max, 3000);
        expect(scale.interval, 1000);
      },
    );

    test('handles single value and all zeros', () {
      final single = computeNiceBarScale([15]);
      expect(single.min, 0);
      expect(single.max, greaterThan(15));
      expect(single.interval, greaterThan(0));

      final zero = computeNiceBarScale([0, 0]);
      expect(zero.min, 0);
      expect(zero.max, greaterThan(0));
      expect(zero.interval, greaterThan(0));
    });
  });

  group('MetricLineChart and MetricBarChart widgets', () {
    Widget wrap(Widget child) {
      return OrangeThemeScope(
        child: Scaffold(
          backgroundColor: OrangeColors.background,
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(width: 318, child: child),
          ),
        ),
      );
    }

    for (final count in [1, 2, 11, 120]) {
      testWidgets('MetricLineChart renders $count points with no overflow', (
        tester,
      ) async {
        final base = DateTime(2026, 10, 6);
        final points = [
          for (var i = 0; i < count; i++)
            MetricChartPoint(
              date: DateTime(base.year, base.month, base.day + i * 2),
              value: 70 + (i % 5) * 2.5,
            ),
        ];

        await pumpAtScale(
          tester,
          wrap(
            MetricLineChart(
              points: points,
              formatAxisValue: (v) => v == v.roundToDouble()
                  ? v.round().toString()
                  : v.toStringAsFixed(1),
              formatLatestLabel: (v) =>
                  '${v == v.roundToDouble() ? v.round() : v} kg',
              semanticLabel: 'Heaviest weight, $count sessions',
            ),
          ),
          width: 390,
          height: 844,
        );
        await tester.pump();
        expectNoOverflow(tester);
        expect(find.byType(LineChart), findsOneWidget);
        expect(
          find.bySemanticsLabel('Heaviest weight, $count sessions'),
          findsOneWidget,
        );
      });

      testWidgets('MetricBarChart renders $count points with no overflow', (
        tester,
      ) async {
        final base = DateTime(2026, 10, 6);
        final points = [
          for (var i = 0; i < count; i++)
            MetricChartPoint(
              date: DateTime(base.year, base.month, base.day + i * 2),
              value: 1800 + (i % 6) * 100,
            ),
        ];

        await pumpAtScale(
          tester,
          wrap(
            MetricBarChart(
              points: points,
              formatAxisValue: (v) => v.round().toString(),
              formatLatestLabel: (v) => v.round().toString(),
              semanticLabel: 'Volume, $count sessions',
            ),
          ),
          width: 390,
          height: 844,
        );
        await tester.pump();
        expectNoOverflow(tester);
        expect(find.byType(BarChart), findsOneWidget);
        expect(
          find.bySemanticsLabel('Volume, $count sessions'),
          findsOneWidget,
        );

        final barChart = tester.widget<BarChart>(find.byType(BarChart));
        final groups = barChart.data.barGroups;
        expect(groups, hasLength(count));
        if (count >= 2) {
          expect(groups.first.barRods.single.color, OrangeColors.outline);
        }
        expect(groups.last.barRods.single.color, OrangeColors.accent);
      });
    }

    testWidgets('MetricBarChart supports compact mode without axes', (
      tester,
    ) async {
      final points = [
        MetricChartPoint(date: DateTime(2026, 12, 1), value: 1800),
        MetricChartPoint(date: DateTime(2026, 12, 8), value: 2200),
        MetricChartPoint(date: DateTime(2026, 12, 15), value: 2320),
      ];

      await pumpAtScale(
        tester,
        wrap(
          MetricBarChart(
            points: points,
            showAxes: false,
            height: 48,
            formatAxisValue: (v) => v.round().toString(),
            formatLatestLabel: (v) => v.round().toString(),
            semanticLabel: 'Compact volume, 3 sessions',
          ),
        ),
        width: 390,
        height: 844,
      );
      await tester.pump();
      expectNoOverflow(tester);
      final barChart = tester.widget<BarChart>(find.byType(BarChart));
      expect(barChart.data.titlesData.show, isFalse);
      expect(barChart.data.gridData.show, isFalse);
    });

    testWidgets(
      'latest label sits directly above the latest point when well below max',
      (tester) async {
        final points = [
          MetricChartPoint(date: DateTime(2026, 10, 6), value: 80),
          MetricChartPoint(date: DateTime(2026, 11, 10), value: 75),
          MetricChartPoint(date: DateTime(2026, 12, 15), value: 70),
        ];

        for (final width in [320.0, 350.0]) {
          for (final scale in [1.0, 1.3, 2.0]) {
            await pumpAtScale(
              tester,
              OrangeThemeScope(
                child: Scaffold(
                  backgroundColor: OrangeColors.background,
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SizedBox(
                      width: width,
                      child: MetricLineChart(
                        points: points,
                        formatAxisValue: (v) => v.round().toString(),
                        formatLatestLabel: (v) => '${v.round()} kg',
                        semanticLabel: 'Declining lift',
                      ),
                    ),
                  ),
                ),
              ),
              width: width + 40,
              height: 844,
              textScale: scale,
            );
            await tester.pump();
            expectNoOverflow(tester);

            final chartRect = tester.getRect(find.byType(MetricLineChart));
            final lineChartRect = tester.getRect(find.byType(LineChart));
            final labelRect = tester.getRect(find.text('70 kg'));

            // Kept inside chart edges
            expect(labelRect.left, greaterThanOrEqualTo(chartRect.left - 0.5));
            expect(labelRect.right, lessThanOrEqualTo(chartRect.right + 0.5));
            // Value 70 on scale 65..85 is at y = 75% down from top.
            final expectedY = lineChartRect.top + lineChartRect.height * 0.75;
            expect(
              labelRect.bottom,
              greaterThan(lineChartRect.top + lineChartRect.height * 0.45),
            );
            expect(labelRect.bottom, lessThanOrEqualTo(expectedY));
          }
        }
      },
    );

    testWidgets(
      'bar chart latest label sits above the latest bar when well below max',
      (tester) async {
        final points = [
          MetricChartPoint(date: DateTime(2026, 10, 6), value: 2800),
          MetricChartPoint(date: DateTime(2026, 11, 10), value: 2000),
          MetricChartPoint(date: DateTime(2026, 12, 15), value: 600),
        ];

        await pumpAtScale(
          tester,
          wrap(
            MetricBarChart(
              points: points,
              formatAxisValue: (v) => v.round().toString(),
              formatLatestLabel: (v) => v.round().toString(),
              semanticLabel: 'Volume drop',
            ),
          ),
          width: 390,
          height: 844,
        );
        await tester.pump();
        expectNoOverflow(tester);

        final chartRect = tester.getRect(find.byType(MetricBarChart));
        final barChartRect = tester.getRect(find.byType(BarChart));
        final labelRect = tester.getRect(find.text('600'));

        expect(labelRect.left, greaterThanOrEqualTo(chartRect.left - 0.5));
        expect(labelRect.right, lessThanOrEqualTo(chartRect.right + 0.5));
        // Value 600 on scale 0..3000 is at y = 80% down from top.
        final expectedBarTop = barChartRect.top + barChartRect.height * 0.8;
        expect(
          labelRect.bottom,
          greaterThan(barChartRect.top + barChartRect.height * 0.5),
        );
        expect(labelRect.bottom, lessThanOrEqualTo(expectedBarTop));
      },
    );

    testWidgets('draws top and bottom gridlines at scale min and max', (
      tester,
    ) async {
      final linePoints = [
        MetricChartPoint(date: DateTime(2026, 10, 6), value: 70),
        MetricChartPoint(date: DateTime(2026, 12, 15), value: 80),
      ];
      final barPoints = [
        MetricChartPoint(date: DateTime(2026, 10, 6), value: 2000),
        MetricChartPoint(date: DateTime(2026, 12, 15), value: 2320),
      ];

      await pumpAtScale(
        tester,
        wrap(
          Column(
            children: [
              MetricLineChart(
                points: linePoints,
                formatAxisValue: (v) => v.round().toString(),
                formatLatestLabel: (v) => '${v.round()} kg',
                semanticLabel: 'Line grid',
              ),
              MetricBarChart(
                points: barPoints,
                formatAxisValue: (v) => v.round().toString(),
                formatLatestLabel: (v) => v.round().toString(),
                semanticLabel: 'Bar grid',
              ),
            ],
          ),
        ),
        width: 390,
        height: 844,
      );
      await tester.pump();

      final lineChart = tester.widget<LineChart>(find.byType(LineChart));
      final lineYs = lineChart.data.extraLinesData.horizontalLines
          .map((l) => l.y)
          .toList();
      expect(lineYs, containsAll([65.0, 85.0]));

      final barChart = tester.widget<BarChart>(find.byType(BarChart));
      final barYs = barChart.data.extraLinesData.horizontalLines
          .map((l) => l.y)
          .toList();
      expect(barYs, containsAll([0.0, 3000.0]));
    });

    testWidgets('renders all-equal values and decimal values cleanly', (
      tester,
    ) async {
      final points = [
        MetricChartPoint(date: DateTime(2026, 10, 6), value: 12.5),
        MetricChartPoint(date: DateTime(2026, 11, 10), value: 12.5),
        MetricChartPoint(date: DateTime(2026, 12, 15), value: 12.5),
      ];

      await pumpAtScale(
        tester,
        wrap(
          Column(
            children: [
              MetricLineChart(
                points: points,
                formatAxisValue: (v) => v.toString(),
                formatLatestLabel: (v) => '12.5 kg',
                semanticLabel: 'Steady lift',
              ),
              const SizedBox(height: 16),
              MetricBarChart(
                points: points,
                formatAxisValue: (v) => v.toString(),
                formatLatestLabel: (v) => '12.5',
                semanticLabel: 'Steady volume',
              ),
            ],
          ),
        ),
        width: 390,
        height: 844,
      );
      await tester.pump();
      expectNoOverflow(tester);
      expect(find.text('12.5 kg'), findsOneWidget);
      expect(find.text('6 Oct'), findsWidgets);
      expect(find.text('10 Nov'), findsWidgets);
      expect(find.text('15 Dec'), findsWidgets);
    });

    testWidgets(
      'bar chart y scale reaches targetValue when all bars are well below target',
      (tester) async {
        final slots = [
          MetricBarSlot(date: DateTime(2026, 12, 1), value: 800),
          MetricBarSlot(date: DateTime(2026, 12, 8), value: 1200),
        ];

        await pumpAtScale(
          tester,
          wrap(
            MetricBarChart(
              slots: slots,
              showLatestLabel: false,
              targetValue: 3000,
              formatAxisValue: (v) => v.round().toString(),
              formatLatestLabel: (v) => v.round().toString(),
              semanticLabel: 'Bars well below target',
            ),
          ),
          width: 390,
          height: 844,
        );
        await tester.pump();

        final barChart = tester.widget<BarChart>(find.byType(BarChart));
        expect(barChart.data.maxY, greaterThanOrEqualTo(3000));
        final targetLine = barChart.data.extraLinesData.horizontalLines
            .singleWhere((l) => l.dashArray != null);
        expect(targetLine.y, 3000);
        expect(targetLine.y, lessThanOrEqualTo(barChart.data.maxY));
      },
    );

    testWidgets(
      'charts spanning 300 days or more use month and year labels; shorter spans keep day and month',
      (tester) async {
        // 357 days apart (2025-12-29 .. 2026-12-21, mid 2026-06-22)
        final longStart = DateTime(2025, 12, 29);
        final longMid = DateTime(2026, 6, 22);
        final longEnd = DateTime(2026, 12, 21);
        // Exactly 300 days apart (2026-02-24 .. 2026-12-21)
        final boundary300Start = DateTime(2026, 2, 24);
        // 299 days apart (2026-02-25 .. 2026-12-21)
        final boundary299Start = DateTime(2026, 2, 25);

        await pumpAtScale(
          tester,
          OrangeThemeScope(
            child: Scaffold(
              backgroundColor: OrangeColors.background,
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    MetricBarChart(
                      key: const Key('bar-long'),
                      slots: [
                        MetricBarSlot(date: longStart, value: 2000),
                        MetricBarSlot(date: longMid, value: 2100),
                        MetricBarSlot(date: longEnd, value: 2200),
                      ],
                      showLatestLabel: false,
                      formatAxisValue: (v) => v.round().toString(),
                      formatLatestLabel: (v) => v.round().toString(),
                      semanticLabel: 'Bar long range',
                    ),
                    MetricLineChart(
                      key: const Key('line-300'),
                      points: [
                        MetricChartPoint(date: boundary300Start, value: 70),
                        MetricChartPoint(date: longMid, value: 75),
                        MetricChartPoint(date: longEnd, value: 80),
                      ],
                      formatAxisValue: (v) => v.round().toString(),
                      formatLatestLabel: (v) => '${v.round()} kg',
                      semanticLabel: 'Line 300 days',
                    ),
                    MetricLineChart(
                      key: const Key('line-299'),
                      points: [
                        MetricChartPoint(date: boundary299Start, value: 70),
                        MetricChartPoint(date: longMid, value: 75),
                        MetricChartPoint(date: longEnd, value: 80),
                      ],
                      formatAxisValue: (v) => v.round().toString(),
                      formatLatestLabel: (v) => '${v.round()} kg',
                      semanticLabel: 'Line 299 days',
                    ),
                    WeightTrendChart(
                      key: const Key('weight-long'),
                      points: [
                        WeightChartDatum(
                          date: longStart,
                          weightKg: 88,
                          trendKg: 88,
                        ),
                        WeightChartDatum(
                          date: longEnd,
                          weightKg: 82,
                          trendKg: 82,
                        ),
                      ],
                      targetWeightKg: null,
                      showTargetLine: false,
                      semanticLabel: 'Weight long range',
                    ),
                  ],
                ),
              ),
            ),
          ),
          width: 390,
          height: 844,
        );
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const Key('bar-long')),
            matching: find.text('Dec 2025'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('bar-long')),
            matching: find.text('Jun 2026'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('bar-long')),
            matching: find.text('Dec 2026'),
          ),
          findsOneWidget,
        );

        expect(
          find.descendant(
            of: find.byKey(const Key('line-300')),
            matching: find.text('Feb 2026'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('line-300')),
            matching: find.text('Dec 2026'),
          ),
          findsOneWidget,
        );

        expect(
          find.descendant(
            of: find.byKey(const Key('line-299')),
            matching: find.text('25 Feb'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('line-299')),
            matching: find.text('21 Dec'),
          ),
          findsOneWidget,
        );

        expect(
          find.descendant(
            of: find.byKey(const Key('weight-long')),
            matching: find.text('Dec 2025'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('weight-long')),
            matching: find.text('Jun 2026'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('weight-long')),
            matching: find.text('Dec 2026'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'date axis labels are never truncated at 360 wide and 2.0 text with Roboto Medium',
      (tester) async {
        await _loadRealisticAxisFont();

        final cases = <(String, Widget, List<String>)>[
          (
            'MetricBarChart short dates',
            MetricBarChart(
              slots: [
                MetricBarSlot(date: DateTime(2026, 11, 24), value: 2000),
                MetricBarSlot(date: DateTime(2026, 12, 7), value: 2100),
                MetricBarSlot(date: DateTime(2026, 12, 21), value: 2200),
              ],
              showLatestLabel: false,
              formatAxisValue: (v) => v.round().toString(),
              formatLatestLabel: (v) => v.round().toString(),
              semanticLabel: 'Food short dates',
            ),
            ['24 Nov', '7 Dec', '21 Dec'],
          ),
          (
            'MetricBarChart long dates',
            MetricBarChart(
              slots: [
                MetricBarSlot(date: DateTime(2025, 12, 29), value: 2000),
                MetricBarSlot(date: DateTime(2026, 6, 22), value: 2100),
                MetricBarSlot(date: DateTime(2026, 12, 21), value: 2200),
              ],
              showLatestLabel: false,
              formatAxisValue: (v) => v.round().toString(),
              formatLatestLabel: (v) => v.round().toString(),
              semanticLabel: 'Food long dates',
            ),
            ['Dec 2025', 'Jun 2026', 'Dec 2026'],
          ),
          (
            'MetricLineChart short dates',
            MetricLineChart(
              points: [
                MetricChartPoint(date: DateTime(2026, 11, 24), value: 70),
                MetricChartPoint(date: DateTime(2026, 12, 7), value: 75),
                MetricChartPoint(date: DateTime(2026, 12, 21), value: 80),
              ],
              formatAxisValue: (v) => v.round().toString(),
              formatLatestLabel: (v) => '${v.round()} kg',
              semanticLabel: 'Lift short dates',
            ),
            ['24 Nov', '7 Dec', '21 Dec'],
          ),
          (
            'WeightTrendChart long dates',
            WeightTrendChart(
              points: [
                WeightChartDatum(
                  date: DateTime(2025, 12, 29),
                  weightKg: 88,
                  trendKg: 88,
                ),
                WeightChartDatum(
                  date: DateTime(2026, 12, 21),
                  weightKg: 82,
                  trendKg: 82,
                ),
              ],
              targetWeightKg: null,
              showTargetLine: false,
              semanticLabel: 'Weight long dates',
            ),
            ['Dec 2025', 'Jun 2026', 'Dec 2026'],
          ),
        ];

        for (final (name, chart, labels) in cases) {
          await pumpAtScale(
            tester,
            OrangeThemeScope(
              child: Scaffold(
                backgroundColor: OrangeColors.background,
                body: SingleChildScrollView(
                  // Matches Progress screen card inner width at 360:
                  // 20 px outer margin + 16 px card padding on each side.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 36,
                    vertical: 20,
                  ),
                  child: chart,
                ),
              ),
            ),
            width: 360,
            height: 640,
            textScale: 2.0,
          );
          await tester.pump();
          expectNoOverflow(tester);

          // First and last labels must always be present and untruncated.
          _expectDateLabelNotTruncated(tester, labels.first);
          _expectDateLabelNotTruncated(tester, labels.last);
          // If the middle label is shown, it must also be untruncated.
          if (find.text(labels[1]).evaluate().isNotEmpty) {
            _expectDateLabelNotTruncated(tester, labels[1]);
          }
          expect(
            tester.takeException(),
            isNull,
            reason: '$name threw an exception',
          );
        }
      },
    );

    testWidgets(
      'bar chart middle date is centred under its own bar for 4, 12, and 28 bars',
      (tester) async {
        await _loadRealisticAxisFont();

        for (final count in [4, 12, 28]) {
          final base = DateTime(2026, 11, 30);
          final slots = [
            for (var i = 0; i < count; i++)
              MetricBarSlot(
                date: count == 28
                    ? DateTime(base.year, base.month, base.day + i)
                    : DateTime(base.year, base.month, base.day + i * 7),
                value: 2000 + (i % 4) * 200,
              ),
          ];
          final midIndex = (count - 1) ~/ 2;
          final spanDays = slots.last.date.difference(slots.first.date).inDays;
          final midLabel = formatMetricChartAxisDate(
            slots[midIndex].date,
            spanDays: spanDays,
          );

          await pumpAtScale(
            tester,
            OrangeThemeScope(
              child: Scaffold(
                backgroundColor: OrangeColors.background,
                body: Padding(
                  padding: const EdgeInsets.all(36),
                  child: MetricBarChart(
                    slots: slots,
                    showLatestLabel: false,
                    lastAxisLabel: count == 28 ? null : 'This week',
                    formatAxisValue: (v) => v.round().toString(),
                    formatLatestLabel: (v) => v.round().toString(),
                    semanticLabel: 'Bars $count',
                  ),
                ),
              ),
            ),
            width: 390,
            height: 844,
          );
          await tester.pump();
          expectNoOverflow(tester);

          final midFinder = find.text(midLabel);
          expect(
            midFinder,
            findsOneWidget,
            reason: 'Expected middle label "$midLabel" for $count bars',
          );

          final barChartRect = tester.getRect(find.byType(BarChart));
          const reservedLeft = 44.0;
          final plotWidth = barChartRect.width - reservedLeft;
          final slotWidth = plotWidth / count;
          final barWidth = (slotWidth * 0.62).clamp(1.5, 22.0);
          final expectedBarCenterX =
              barChartRect.left +
              reservedLeft +
              barWidth / 2 +
              (midIndex / (count - 1)) * (plotWidth - barWidth);
          final actualLabelCenterX = tester.getCenter(midFinder).dx;
          expect(
            (actualLabelCenterX - expectedBarCenterX).abs(),
            lessThanOrEqualTo(1.5),
            reason:
                'For $count bars, "$midLabel" centered at '
                '${actualLabelCenterX.toStringAsFixed(1)} instead of bar '
                '$midIndex center ${expectedBarCenterX.toStringAsFixed(1)}',
          );
        }
      },
    );
  });
}
