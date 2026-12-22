import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import '../../test_utils/layout_harness.dart';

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
  });
}
