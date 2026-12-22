import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../theme/orange_theme.dart';

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const int _monthYearLabelSpanDays = 300;

String formatMetricChartDate(DateTime date) =>
    '${date.day} ${_shortMonths[date.month - 1]}';

String formatMetricChartMonthYear(DateTime date) =>
    '${_shortMonths[date.month - 1]} ${date.year}';

String formatMetricChartAxisDate(DateTime date, {required int spanDays}) =>
    spanDays >= _monthYearLabelSpanDays
    ? formatMetricChartMonthYear(date)
    : formatMetricChartDate(date);

int _calendarSpanDays(DateTime first, DateTime last) {
  final a = DateTime.utc(first.year, first.month, first.day);
  final b = DateTime.utc(last.year, last.month, last.day);
  return b.difference(a).inDays.abs();
}

class MetricChartPoint {
  final DateTime date;
  final double value;

  const MetricChartPoint({required this.date, required this.value});
}

class ChartScale {
  final double min;
  final double max;
  final double interval;

  const ChartScale({
    required this.min,
    required this.max,
    required this.interval,
  });
}

double _niceStep(double roughStep) {
  if (roughStep <= 0 || !roughStep.isFinite) return 1.0;
  final exp = (math.log(roughStep) / math.ln10).floor();
  final pow10 = math.pow(10.0, exp).toDouble();
  final fraction = roughStep / pow10;
  final double niceFraction;
  if (fraction <= 1.0) {
    niceFraction = 1.0;
  } else if (fraction <= 2.0) {
    niceFraction = 2.0;
  } else if (fraction <= 2.5) {
    niceFraction = 2.5;
  } else if (fraction <= 5.0) {
    niceFraction = 5.0;
  } else {
    niceFraction = 10.0;
  }
  return niceFraction * pow10;
}

double _floorToStep(double value, double step) {
  final raw = (value / step).floor() * step;
  return _cleanFloat(raw);
}

double _ceilToStep(double value, double step) {
  final raw = (value / step).ceil() * step;
  return _cleanFloat(raw);
}

double _cleanFloat(double value) {
  final rounded = (value * 10000).roundToDouble() / 10000;
  return rounded == -0.0 ? 0.0 : rounded;
}

/// Computes nice round y-axis bounds and step for line charts (e.g. 70..80 ->
/// 65..85 in steps of 5).
ChartScale computeNiceLineScale(List<double> values) {
  if (values.isEmpty) {
    return const ChartScale(min: 0, max: 10, interval: 5);
  }
  var minVal = values.first;
  var maxVal = values.first;
  for (final v in values) {
    if (v < minVal) minVal = v;
    if (v > maxVal) maxVal = v;
  }

  if (minVal == maxVal) {
    if (minVal == 0) {
      return const ChartScale(min: 0, max: 10, interval: 5);
    }
    final step = _niceStep(minVal.abs() / 4);
    final paddedMin = minVal >= 0
        ? math.max(0.0, _floorToStep(minVal - step, step))
        : _floorToStep(minVal - step, step);
    final paddedMax = _ceilToStep(maxVal + step, step);
    return ChartScale(min: paddedMin, max: paddedMax, interval: step);
  }

  final span = maxVal - minVal;
  final step = _niceStep(span / 3);
  var niceMin = _floorToStep(minVal, step);
  var niceMax = _ceilToStep(maxVal, step);

  // Give the line breathing room from the top/bottom gridlines (matches sketch).
  if (niceMin == minVal) {
    niceMin = minVal >= 0
        ? math.max(0.0, _cleanFloat(niceMin - step))
        : _cleanFloat(niceMin - step);
  }
  if (niceMax == maxVal) {
    niceMax = _cleanFloat(niceMax + step);
  }
  return ChartScale(min: niceMin, max: niceMax, interval: step);
}

/// Computes nice round y-axis bounds and step starting at 0 for bar charts
/// (e.g. ~2000..2320 -> 0..3000 in steps of 1000).
ChartScale computeNiceBarScale(List<double> values) {
  if (values.isEmpty) {
    return const ChartScale(min: 0, max: 10, interval: 5);
  }
  var maxVal = 0.0;
  for (final v in values) {
    if (v > maxVal) maxVal = v;
  }
  if (maxVal <= 0) {
    return const ChartScale(min: 0, max: 10, interval: 5);
  }
  final step = _niceStep(maxVal / 3);
  var niceMax = _ceilToStep(maxVal, step);
  if (niceMax == maxVal) {
    niceMax = _cleanFloat(niceMax + step);
  }
  return ChartScale(min: 0, max: niceMax, interval: step);
}

/// Line chart with dots, nice round y-axis steps, first/middle/last date
/// labels, a bold value label on the latest point, and one screen-reader label.
class MetricLineChart extends StatelessWidget {
  final List<MetricChartPoint> points;
  final String Function(double) formatAxisValue;
  final String Function(double) formatLatestLabel;
  final String semanticLabel;
  final double height;

  const MetricLineChart({
    super.key,
    required this.points,
    required this.formatAxisValue,
    required this.formatLatestLabel,
    required this.semanticLabel,
    this.height = 172,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();

    final scale = computeNiceLineScale([for (final p in points) p.value]);
    final lastIndex = points.length - 1;
    final midIndex = points.length >= 3 ? lastIndex ~/ 2 : -1;
    final spanDays = _calendarSpanDays(points.first.date, points.last.date);
    final latestValue = points.last.value;
    final latestLabel = formatLatestLabel(latestValue);

    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final reservedLeft = (40.0 * textScale.clamp(1.0, 1.8)).clamp(36.0, 76.0);
    final effectiveHeight =
        height + (textScale > 1.2 ? (textScale - 1.0) * 28 : 0);
    final dense = points.length > 40;
    final dotRadius = dense ? 3.5 : 4.0;

    final maxX = points.length == 1 ? 2.0 : lastIndex.toDouble();
    final spots = points.length == 1
        ? [FlSpot(1.0, points.first.value)]
        : [
            for (var i = 0; i < points.length; i++)
              FlSpot(i.toDouble(), points[i].value),
          ];

    final effectiveLabelStyle = DefaultTextStyle.of(
      context,
    ).style.merge(OrangeTypography.chartLatest);
    final labelSize = _measureText(
      latestLabel,
      effectiveLabelStyle,
      textScaler,
    );
    final topPad = labelSize.height + 6.0;
    final totalHeight = topPad + effectiveHeight;
    final chartMinX = -0.15;
    final chartMaxX = maxX + 0.15;
    final xFrac = (spots.last.x - chartMinX) / (chartMaxX - chartMinX);
    final ySpan = scale.max - scale.min;
    final yFrac = ySpan <= 0 ? 0.0 : (scale.max - latestValue) / ySpan;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final plotWidth = math.max(1.0, totalWidth - reservedLeft);
          final pointX = reservedLeft + xFrac * plotWidth;
          final pointY = topPad + yFrac * effectiveHeight;
          final labelLeft = (pointX - labelSize.width / 2)
              .clamp(0.0, math.max(0.0, totalWidth - labelSize.width))
              .toDouble();
          final labelTop = (pointY - dotRadius - 6.0 - labelSize.height)
              .clamp(0.0, math.max(0.0, totalHeight - labelSize.height))
              .toDouble();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: totalHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: topPad,
                      height: effectiveHeight,
                      child: LineChart(
                        LineChartData(
                          minX: chartMinX,
                          maxX: chartMaxX,
                          minY: scale.min,
                          maxY: scale.max,
                          clipData: const FlClipData.none(),
                          lineTouchData: const LineTouchData(enabled: false),
                          borderData: FlBorderData(show: false),
                          extraLinesData: ExtraLinesData(
                            extraLinesOnTop: false,
                            horizontalLines: [
                              HorizontalLine(
                                y: scale.min,
                                color: OrangeColors.divider,
                                strokeWidth: 1,
                              ),
                              HorizontalLine(
                                y: scale.max,
                                color: OrangeColors.divider,
                                strokeWidth: 1,
                              ),
                            ],
                          ),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: scale.interval,
                            getDrawingHorizontalLine: (_) => const FlLine(
                              color: OrangeColors.divider,
                              strokeWidth: 1,
                            ),
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: reservedLeft,
                                interval: scale.interval,
                                getTitlesWidget: (value, meta) {
                                  if (!_isOnStep(value, scale)) {
                                    return const SizedBox.shrink();
                                  }
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 8,
                                    child: Text(
                                      formatAxisValue(value),
                                      style: OrangeTypography.chartAxis,
                                      textAlign: TextAlign.right,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: const AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: false,
                                reservedSize: 0,
                              ),
                            ),
                          ),
                          lineBarsData: [
                            LineChartBarData(
                              spots: spots,
                              isCurved: false,
                              color: OrangeColors.accent,
                              barWidth: dense ? 1.75 : 2.0,
                              isStrokeCapRound: true,
                              dotData: FlDotData(
                                show: true,
                                checkToShowDot: (spot, _) {
                                  if (!dense) return true;
                                  return spot.x == spots.last.x;
                                },
                                getDotPainter: (spot, _, _, _) =>
                                    FlDotCirclePainter(
                                      radius: dotRadius,
                                      color: OrangeColors.accent,
                                      strokeWidth: 2.0,
                                      strokeColor: OrangeColors.card,
                                    ),
                              ),
                              belowBarData: BarAreaData(show: false),
                            ),
                          ],
                        ),
                        duration: Duration.zero,
                      ),
                    ),
                    Positioned(
                      left: labelLeft,
                      top: labelTop,
                      child: Text(
                        latestLabel,
                        style: effectiveLabelStyle,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: EdgeInsets.only(left: reservedLeft),
                child: _DateAxisRow(
                  first: formatMetricChartAxisDate(
                    points.first.date,
                    spanDays: spanDays,
                  ),
                  middle: midIndex >= 0
                      ? formatMetricChartAxisDate(
                          points[midIndex].date,
                          spanDays: spanDays,
                        )
                      : null,
                  last: points.length >= 2
                      ? formatMetricChartAxisDate(
                          points.last.date,
                          spanDays: spanDays,
                        )
                      : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One bar slot for [MetricBarChart.slots]. A null [value] renders a gap
/// while preserving horizontal spacing.
class MetricBarSlot {
  final DateTime date;
  final double? value;
  final bool highlighted;

  const MetricBarSlot({
    required this.date,
    required this.value,
    this.highlighted = false,
  });
}

/// Legend entry showing a short dashed horizontal swatch matching
/// [MetricBarChart]'s target line, followed by [label].
class MetricChartDashedLegend extends StatelessWidget {
  final String label;
  final Color color;
  final List<int> dashArray;
  final double strokeWidth;

  const MetricChartDashedLegend({
    super.key,
    required this.label,
    this.color = OrangeColors.text,
    this.dashArray = const [6, 4],
    this.strokeWidth = 1.5,
  });

  @override
  Widget build(BuildContext context) {
    final swatchWidth = dashArray.length >= 2
        ? (dashArray[0] * 2 + dashArray[1]).toDouble()
        : 16.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            width: swatchWidth,
            height: 12,
            child: CustomPaint(
              painter: _DashedLineSwatchPainter(
                color: color,
                dashArray: dashArray,
                strokeWidth: strokeWidth,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: OrangeTypography.cardSubtitle)),
      ],
    );
  }
}

class _DashedLineSwatchPainter extends CustomPainter {
  final Color color;
  final List<int> dashArray;
  final double strokeWidth;

  const _DashedLineSwatchPainter({
    required this.color,
    required this.dashArray,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    final y = size.height / 2;
    if (dashArray.isEmpty) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    var x = 0.0;
    var index = 0;
    while (x < size.width) {
      final segLen = dashArray[index % dashArray.length].toDouble();
      if (segLen <= 0) break;
      final end = math.min(size.width, x + segLen);
      if (index.isEven) {
        canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      }
      x += segLen;
      index++;
    }
  }

  @override
  bool shouldRepaint(_DashedLineSwatchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.dashArray != dashArray;
}

/// Bar chart where earlier bars are grey and the latest (or highlighted) bars
/// are orange. Supports [showAxes] = false for compact sparkline use, nullable
/// [slots] for gaps, and an optional dashed [targetValue] line included in the
/// y scale.
class MetricBarChart extends StatelessWidget {
  final List<MetricChartPoint> points;
  final List<MetricBarSlot>? slots;
  final String Function(double) formatAxisValue;
  final String Function(double) formatLatestLabel;
  final String semanticLabel;
  final bool showAxes;
  final bool showLatestLabel;
  final bool labelHighlightedBar;
  final String? lastAxisLabel;
  final double? targetValue;
  final double height;

  const MetricBarChart({
    super.key,
    this.points = const [],
    this.slots,
    required this.formatAxisValue,
    required this.formatLatestLabel,
    required this.semanticLabel,
    this.showAxes = true,
    this.showLatestLabel = true,
    this.labelHighlightedBar = false,
    this.lastAxisLabel,
    this.targetValue,
    this.height = 152,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveSlots =
        slots ??
        [
          for (var i = 0; i < points.length; i++)
            MetricBarSlot(
              date: points[i].date,
              value: points[i].value,
              highlighted: i == points.length - 1,
            ),
        ];
    if (effectiveSlots.isEmpty) return const SizedBox.shrink();

    final scaleValues = <double>[
      for (final s in effectiveSlots) ?s.value,
      ?targetValue,
    ];
    final scale = computeNiceBarScale(scaleValues);
    final lastIndex = effectiveSlots.length - 1;
    final midIndex = effectiveSlots.length >= 3 ? lastIndex ~/ 2 : -1;
    final spanDays = _calendarSpanDays(
      effectiveSlots.first.date,
      effectiveSlots.last.date,
    );
    final highlightedIndex = labelHighlightedBar
        ? effectiveSlots.lastIndexWhere((s) => s.highlighted && s.value != null)
        : lastIndex;
    final labelSlotIndex = highlightedIndex >= 0 ? highlightedIndex : lastIndex;
    final labelSlotValue = effectiveSlots[labelSlotIndex].value;
    final hasLatestOverlay =
        (showLatestLabel || labelHighlightedBar) && labelSlotValue != null;
    final latestLabel = hasLatestOverlay
        ? formatLatestLabel(labelSlotValue)
        : '';

    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final reservedLeft = showAxes
        ? (44.0 * textScale.clamp(1.0, 1.8)).clamp(40.0, 82.0)
        : 0.0;
    final effectiveHeight = showAxes
        ? height + (textScale > 1.2 ? (textScale - 1.0) * 28 : 0)
        : height;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final plotWidth = math.max(24.0, totalWidth - reservedLeft);
          final slotWidth = plotWidth / effectiveSlots.length;
          final barWidth = (slotWidth * 0.62).clamp(1.5, 22.0);
          final radius = barWidth >= 6 ? 4.0 : (barWidth / 2).clamp(0.5, 4.0);

          final barGroups = [
            for (var i = 0; i < effectiveSlots.length; i++)
              if (effectiveSlots[i].value == null)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: 0,
                      width: barWidth,
                      color: Colors.transparent,
                    ),
                  ],
                )
              else
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: effectiveSlots[i].value!,
                      width: barWidth,
                      color: effectiveSlots[i].highlighted
                          ? OrangeColors.accent
                          : OrangeColors.outline,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(radius),
                      ),
                    ),
                  ],
                ),
          ];

          final chart = SizedBox(
            height: effectiveHeight,
            child: BarChart(
              BarChartData(
                minY: scale.min,
                maxY: scale.max,
                alignment: effectiveSlots.length == 1
                    ? BarChartAlignment.center
                    : BarChartAlignment.spaceBetween,
                barTouchData: BarTouchData(enabled: false),
                borderData: FlBorderData(show: false),
                extraLinesData: showAxes
                    ? ExtraLinesData(
                        extraLinesOnTop: targetValue != null,
                        horizontalLines: [
                          HorizontalLine(
                            y: scale.min,
                            color: OrangeColors.divider,
                            strokeWidth: 1,
                          ),
                          HorizontalLine(
                            y: scale.max,
                            color: OrangeColors.divider,
                            strokeWidth: 1,
                          ),
                          if (targetValue != null)
                            HorizontalLine(
                              y: targetValue!,
                              color: OrangeColors.text,
                              strokeWidth: 1.5,
                              dashArray: [6, 4],
                            ),
                        ],
                      )
                    : const ExtraLinesData(),
                gridData: FlGridData(
                  show: showAxes,
                  drawVerticalLine: false,
                  horizontalInterval: scale.interval,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: OrangeColors.divider, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  show: showAxes,
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: showAxes,
                      reservedSize: reservedLeft,
                      interval: scale.interval,
                      getTitlesWidget: (value, meta) {
                        if (!_isOnStep(value, scale)) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 8,
                          child: Text(
                            formatAxisValue(value),
                            style: OrangeTypography.chartAxis,
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            softWrap: false,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: barGroups,
              ),
              duration: Duration.zero,
            ),
          );

          if (!showAxes) {
            return chart;
          }

          final effectiveLabelStyle = DefaultTextStyle.of(
            context,
          ).style.merge(OrangeTypography.chartLatest);
          final labelSize = hasLatestOverlay
              ? _measureText(latestLabel, effectiveLabelStyle, textScaler)
              : Size.zero;
          final topPad = hasLatestOverlay ? labelSize.height + 6.0 : 0.0;
          final totalHeight = topPad + effectiveHeight;
          final barCenterX = effectiveSlots.length == 1
              ? reservedLeft + plotWidth / 2
              : reservedLeft +
                    barWidth / 2 +
                    (labelSlotIndex / lastIndex) * (plotWidth - barWidth);
          final ySpan = scale.max - scale.min;
          final yFrac = (labelSlotValue == null || ySpan <= 0)
              ? 0.0
              : (scale.max - labelSlotValue) / ySpan;
          final barTopY = topPad + yFrac * effectiveHeight;
          final labelLeft = (barCenterX - labelSize.width / 2)
              .clamp(0.0, math.max(0.0, totalWidth - labelSize.width))
              .toDouble();
          final labelTop = (barTopY - 6.0 - labelSize.height)
              .clamp(0.0, math.max(0.0, totalHeight - labelSize.height))
              .toDouble();
          final midCenterX = midIndex >= 0
              ? barWidth / 2 + (midIndex / lastIndex) * (plotWidth - barWidth)
              : null;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: totalHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: topPad,
                      height: effectiveHeight,
                      child: chart,
                    ),
                    if (hasLatestOverlay)
                      Positioned(
                        left: labelLeft,
                        top: labelTop,
                        child: Text(
                          latestLabel,
                          style: effectiveLabelStyle,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: EdgeInsets.only(left: reservedLeft),
                child: _DateAxisRow(
                  first: formatMetricChartAxisDate(
                    effectiveSlots.first.date,
                    spanDays: spanDays,
                  ),
                  middle: midIndex >= 0
                      ? formatMetricChartAxisDate(
                          effectiveSlots[midIndex].date,
                          spanDays: spanDays,
                        )
                      : null,
                  middleCenterX: midCenterX,
                  last: effectiveSlots.length >= 2
                      ? (lastAxisLabel ??
                            formatMetricChartAxisDate(
                              effectiveSlots.last.date,
                              spanDays: spanDays,
                            ))
                      : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Size _measureText(
  String text,
  TextStyle style,
  TextScaler textScaler, {
  TextDirection textDirection = TextDirection.ltr,
  Locale? locale,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: textDirection,
    textScaler: textScaler,
    locale: locale,
    maxLines: 1,
  )..layout();
  try {
    return painter.size;
  } finally {
    painter.dispose();
  }
}

bool _isOnStep(double value, ChartScale scale) {
  final eps = scale.interval * 0.001;
  final offset = (value - scale.min) / scale.interval;
  return (offset - offset.round()).abs() < 0.01 &&
      value >= scale.min - eps &&
      value <= scale.max + eps;
}

class _DateAxisRow extends StatelessWidget {
  final String first;
  final String? middle;
  final double? middleCenterX;
  final String? last;

  const _DateAxisRow({
    required this.first,
    this.middle,
    this.middleCenterX,
    this.last,
  });

  @override
  Widget build(BuildContext context) {
    final style = OrangeTypography.chartAxis;
    if (last == null) {
      return Center(
        child: Text(first, style: style, textAlign: TextAlign.center),
      );
    }

    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final bold = MediaQuery.maybeBoldTextOf(context) ?? false;
    final measureStyle = DefaultTextStyle.of(
      context,
    ).style.merge(style).copyWith(fontWeight: bold ? FontWeight.w700 : null);

    Size sizeOf(String text) => _measureText(
      text,
      measureStyle,
      textScaler,
      textDirection: textDirection,
      locale: locale,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final firstSize = sizeOf(first);
        final lastSize = sizeOf(last!);
        final firstW = firstSize.width;
        final lastW = lastSize.width;

        if (middle != null) {
          final midSize = sizeOf(middle!);
          final midW = midSize.width;
          if (middleCenterX != null) {
            final midLeft = middleCenterX! - midW / 2;
            final midRight = middleCenterX! + midW / 2;
            if (midLeft >= firstW + 4.0 && midRight <= maxWidth - lastW - 4.0) {
              final rowHeight = math.max(
                firstSize.height,
                math.max(midSize.height, lastSize.height),
              );
              return SizedBox(
                height: rowHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      child: Text(first, style: style),
                    ),
                    Positioned(
                      left: midLeft,
                      top: 0,
                      child: Text(
                        middle!,
                        style: style,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Text(
                        last!,
                        style: style,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              );
            }
          } else if (firstW + midW + lastW + 8.0 <= maxWidth) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(first, style: style),
                Text(middle!, style: style, textAlign: TextAlign.center),
                Text(last!, style: style, textAlign: TextAlign.right),
              ],
            );
          }
        }

        if (firstW + lastW + 8.0 <= maxWidth) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(first, style: style),
              Text(last!, style: style, textAlign: TextAlign.right),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(first, style: style, textAlign: TextAlign.left),
            const SizedBox(height: 2),
            Text(last!, style: style, textAlign: TextAlign.right),
          ],
        );
      },
    );
  }
}

/// Compact axis-free sparkline plotting points by calendar day offset with an
/// orange dot on the latest session.
class LiftSparkline extends StatelessWidget {
  final List<MetricChartPoint> points;
  final double width;
  final double height;

  const LiftSparkline({
    super.key,
    required this.points,
    this.width = 80,
    this.height = 32,
  });

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return const SizedBox.shrink();
    final origin = points.first.date;
    final spots = <FlSpot>[];
    var minY = points.first.value;
    var maxY = points.first.value;
    for (final p in points) {
      final x = weightChartDayOffset(origin, p.date);
      spots.add(FlSpot(x, p.value));
      if (p.value < minY) minY = p.value;
      if (p.value > maxY) maxY = p.value;
    }
    final padY = minY == maxY ? 1.0 : (maxY - minY) * 0.15;
    final lastX = spots.last.x;

    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: LineChart(
          LineChartData(
            minX: spots.first.x,
            maxX: lastX == spots.first.x ? spots.first.x + 1.0 : lastX,
            minY: minY - padY,
            maxY: maxY + padY,
            clipData: const FlClipData.none(),
            lineTouchData: const LineTouchData(enabled: false),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: const FlTitlesData(show: false),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: false,
                color: OrangeColors.outline,
                barWidth: 2,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  show: true,
                  checkToShowDot: (spot, _) =>
                      spot.x == spots.last.x && spot.y == spots.last.y,
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                    radius: 4,
                    color: OrangeColors.accent,
                    strokeWidth: 0,
                    strokeColor: Colors.transparent,
                  ),
                ),
                belowBarData: BarAreaData(show: false),
              ),
            ],
          ),
          duration: Duration.zero,
        ),
      ),
    );
  }
}

class WeightChartDatum {
  final DateTime date;
  final double weightKg;
  final double trendKg;

  const WeightChartDatum({
    required this.date,
    required this.weightKg,
    required this.trendKg,
  });
}

/// Real calendar-day offset between [origin] and [date] (DST-safe).
double weightChartDayOffset(DateTime origin, DateTime date) {
  final a = DateTime.utc(origin.year, origin.month, origin.day);
  final b = DateTime.utc(date.year, date.month, date.day);
  return b.difference(a).inDays.toDouble();
}

String _formatWeightTargetLabel(double kg) {
  final rounded = double.parse(kg.toStringAsFixed(1));
  if (rounded == rounded.roundToDouble()) return rounded.round().toString();
  return rounded.toStringAsFixed(1);
}

/// Weight trend chart: real-time x axis (gaps take real width), grey raw
/// weigh-in dots, orange smoothed trend line with a bigger dot and value label
/// on the latest point, and an optional dashed target line.
class WeightTrendChart extends StatelessWidget {
  final List<WeightChartDatum> points;
  final double? targetWeightKg;
  final bool showTargetLine;
  final String semanticLabel;
  final double height;

  const WeightTrendChart({
    super.key,
    required this.points,
    required this.targetWeightKg,
    required this.showTargetLine,
    required this.semanticLabel,
    this.height = 190,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();

    final firstDate = points.first.date;
    final lastDate = points.last.date;
    final totalSpanDays = weightChartDayOffset(firstDate, lastDate);
    final midDate = DateTime(
      firstDate.year,
      firstDate.month,
      firstDate.day + (totalSpanDays / 2).round(),
    );

    final scaleValues = <double>[
      for (final p in points) ...[p.weightKg, p.trendKg],
      if (showTargetLine && targetWeightKg != null) targetWeightKg!,
    ];
    final scale = computeNiceLineScale(scaleValues);

    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final reservedLeft = (38.0 * textScale.clamp(1.0, 1.8)).clamp(34.0, 74.0);
    final effectiveHeight =
        height + (textScale > 1.2 ? (textScale - 1.0) * 28 : 0);

    final rawSpots = <FlSpot>[
      for (final p in points)
        FlSpot(
          points.length == 1 ? 1.0 : weightChartDayOffset(firstDate, p.date),
          p.weightKg,
        ),
    ];
    final trendSpots = <FlSpot>[
      for (final p in points)
        FlSpot(
          points.length == 1 ? 1.0 : weightChartDayOffset(firstDate, p.date),
          p.trendKg,
        ),
    ];

    final maxX = points.length == 1
        ? 2.0
        : (totalSpanDays <= 0 ? 1.0 : totalSpanDays);
    final xPad = maxX * 0.02;
    final chartMinX = -xPad;
    final chartMaxX = maxX + xPad;

    final latestSpot = trendSpots.last;
    final latestLabel = latestSpot.y.toStringAsFixed(1);
    final effectiveLabelStyle = DefaultTextStyle.of(
      context,
    ).style.merge(OrangeTypography.chartLatest);
    final latestSize = _measureText(
      latestLabel,
      effectiveLabelStyle,
      textScaler,
    );
    final topPad = latestSize.height + 8.0;
    final totalHeight = topPad + effectiveHeight;
    final ySpan = scale.max - scale.min;
    final latestXFrac = (latestSpot.x - chartMinX) / (chartMaxX - chartMinX);
    final latestYFrac = ySpan <= 0 ? 0.0 : (scale.max - latestSpot.y) / ySpan;

    final targetLabel = (showTargetLine && targetWeightKg != null)
        ? 'Target ${_formatWeightTargetLabel(targetWeightKg!)} kg'
        : null;
    final effectiveTargetStyle = DefaultTextStyle.of(
      context,
    ).style.merge(OrangeTypography.chartAxis);
    final targetSize = targetLabel == null
        ? Size.zero
        : _measureText(targetLabel, effectiveTargetStyle, textScaler);
    final targetYFrac = (showTargetLine && targetWeightKg != null && ySpan > 0)
        ? (scale.max - targetWeightKg!) / ySpan
        : 0.0;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final plotWidth = math.max(1.0, totalWidth - reservedLeft);
          final pointX = reservedLeft + latestXFrac * plotWidth;
          final pointY = topPad + latestYFrac * effectiveHeight;
          final labelLeft = (pointX - latestSize.width / 2)
              .clamp(0.0, math.max(0.0, totalWidth - latestSize.width))
              .toDouble();
          final labelTop = (pointY - 11.0 - latestSize.height)
              .clamp(0.0, math.max(0.0, totalHeight - latestSize.height))
              .toDouble();

          final targetLineY = topPad + targetYFrac * effectiveHeight;
          final targetLabelTop = (targetLineY - targetSize.height - 4.0)
              .clamp(topPad, math.max(topPad, totalHeight - targetSize.height))
              .toDouble();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: const Key('weight-chart-plot'),
                height: totalHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: topPad,
                      height: effectiveHeight,
                      child: LineChart(
                        LineChartData(
                          minX: chartMinX,
                          maxX: chartMaxX,
                          minY: scale.min,
                          maxY: scale.max,
                          clipData: const FlClipData.none(),
                          lineTouchData: const LineTouchData(enabled: false),
                          borderData: FlBorderData(show: false),
                          extraLinesData: ExtraLinesData(
                            extraLinesOnTop: false,
                            horizontalLines: [
                              HorizontalLine(
                                y: scale.min,
                                color: OrangeColors.divider,
                                strokeWidth: 1,
                              ),
                              HorizontalLine(
                                y: scale.max,
                                color: OrangeColors.divider,
                                strokeWidth: 1,
                              ),
                              if (showTargetLine && targetWeightKg != null)
                                HorizontalLine(
                                  y: targetWeightKg!,
                                  color: OrangeColors.textSecondary,
                                  strokeWidth: 1.5,
                                  dashArray: [6, 4],
                                ),
                            ],
                          ),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: scale.interval,
                            getDrawingHorizontalLine: (_) => const FlLine(
                              color: OrangeColors.divider,
                              strokeWidth: 1,
                            ),
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: reservedLeft,
                                interval: scale.interval,
                                getTitlesWidget: (value, meta) {
                                  if (!_isOnStep(value, scale)) {
                                    return const SizedBox.shrink();
                                  }
                                  final label = value == value.roundToDouble()
                                      ? value.round().toString()
                                      : value.toStringAsFixed(1);
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 8,
                                    child: Text(
                                      label,
                                      style: OrangeTypography.chartAxis,
                                      textAlign: TextAlign.right,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: const AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: false,
                                reservedSize: 0,
                              ),
                            ),
                          ),
                          lineBarsData: [
                            // Raw weigh-in dots (no connecting line)
                            LineChartBarData(
                              spots: rawSpots,
                              barWidth: 0,
                              color: Colors.transparent,
                              dotData: FlDotData(
                                show: true,
                                getDotPainter: (_, _, _, _) =>
                                    FlDotCirclePainter(
                                      radius: points.length > 40 ? 2.0 : 2.8,
                                      color: OrangeColors.outline,
                                      strokeWidth: 0,
                                    ),
                              ),
                              belowBarData: BarAreaData(show: false),
                            ),
                            // Smoothed trend line with latest dot emphasised
                            LineChartBarData(
                              spots: trendSpots,
                              isCurved: false,
                              color: OrangeColors.accent,
                              barWidth: 2.0,
                              isStrokeCapRound: true,
                              dotData: FlDotData(
                                show: true,
                                checkToShowDot: (spot, _) =>
                                    spot.x == latestSpot.x &&
                                    spot.y == latestSpot.y,
                                getDotPainter: (_, _, _, _) =>
                                    FlDotCirclePainter(
                                      radius: 5.0,
                                      color: OrangeColors.accent,
                                      strokeWidth: 2.0,
                                      strokeColor: OrangeColors.card,
                                    ),
                              ),
                              belowBarData: BarAreaData(show: false),
                            ),
                          ],
                        ),
                        duration: Duration.zero,
                      ),
                    ),
                    if (targetLabel != null)
                      Positioned(
                        left: reservedLeft + 4,
                        top: targetLabelTop,
                        child: Text(
                          targetLabel,
                          key: const Key('weight-chart-target-label'),
                          style: effectiveTargetStyle,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    Positioned(
                      left: labelLeft,
                      top: labelTop,
                      child: Text(
                        latestLabel,
                        key: const Key('weight-chart-latest-label'),
                        style: effectiveLabelStyle,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: EdgeInsets.only(left: reservedLeft),
                child: _DateAxisRow(
                  first: formatMetricChartAxisDate(
                    firstDate,
                    spanDays: totalSpanDays.abs().round(),
                  ),
                  middle: totalSpanDays >= 2
                      ? formatMetricChartAxisDate(
                          midDate,
                          spanDays: totalSpanDays.abs().round(),
                        )
                      : null,
                  last: totalSpanDays >= 1
                      ? formatMetricChartAxisDate(
                          lastDate,
                          spanDays: totalSpanDays.abs().round(),
                        )
                      : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
