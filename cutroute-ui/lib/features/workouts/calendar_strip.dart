import 'package:flutter/material.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/typography.dart';

const double calendarItemWidth = 44;
const double calendarItemGap = 8;

/// Scroll position that puts [dayOfMonth] in the middle of the viewport,
/// without scrolling past either end of the month.
double calendarScrollOffset({
  required int dayOfMonth,
  required int daysInMonth,
  required double viewportWidth,
  double itemWidth = calendarItemWidth,
}) {
  final step = itemWidth + calendarItemGap;
  final target = (dayOfMonth - 1) * step + itemWidth / 2 - viewportWidth / 2;
  final maxExtent =
      daysInMonth * itemWidth +
      (daysInMonth - 1) * calendarItemGap -
      viewportWidth;
  return target.clamp(0.0, maxExtent < 0 ? 0.0 : maxExtent);
}

/// One row of day chips for the month of [today], opened scrolled to today.
class WorkoutCalendarStrip extends StatefulWidget {
  const WorkoutCalendarStrip({
    super.key,
    required this.today,
    required this.workoutDays,
  });

  final DateTime today;
  final Set<int> workoutDays;

  @override
  State<WorkoutCalendarStrip> createState() => _WorkoutCalendarStripState();
}

class _WorkoutCalendarStripState extends State<WorkoutCalendarStrip> {
  ScrollController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  static String _weekdayInitial(int weekday) =>
      const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][weekday - 1];

  static const _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// "Tuesday 9 December, workout done" (or "no workout"): the same facts the
  /// day chip shows with a dot, said in words.
  static String dayLabel(DateTime date, {required bool hasWorkout}) =>
      '${_weekdayNames[date.weekday - 1]} ${date.day} '
      '${_monthNames[date.month - 1]}, '
      '${hasWorkout ? 'workout done' : 'no workout'}';

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    final daysInMonth = DateTime(today.year, today.month + 1, 0).day;
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1.0).clamp(1.0, 2.0);
    final itemWidth = calendarItemWidth * (textScale > 1.3 ? 1.5 : 1.0);
    final stripHeight = 64.0 + (textScale - 1.0) * 60.0;

    return SizedBox(
      height: stripHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Created once, on the first layout, when the viewport width is known.
          final controller = _controller ??= ScrollController(
            initialScrollOffset: calendarScrollOffset(
              dayOfMonth: today.day,
              daysInMonth: daysInMonth,
              viewportWidth: constraints.maxWidth,
              itemWidth: itemWidth,
            ),
          );

          return ListView.separated(
            controller: controller,
            scrollDirection: Axis.horizontal,
            itemCount: daysInMonth,
            separatorBuilder: (_, _) => const SizedBox(width: calendarItemGap),
            itemBuilder: (context, index) {
              final day = index + 1;
              final date = DateTime(today.year, today.month, day);
              final isToday = day == today.day;
              final hasWorkout = widget.workoutDays.contains(day);

              return Semantics(
                container: true,
                excludeSemantics: true,
                label: dayLabel(date, hasWorkout: hasWorkout),
                hint: isToday ? 'Today' : null,
                child: Container(
                  width: itemWidth,
                  decoration: BoxDecoration(
                    color: isToday
                        ? AppColors.primaryContainer.withValues(alpha: 0.3)
                        : AppColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                    border: isToday
                        ? Border.all(color: AppColors.primary, width: 1.5)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _weekdayInitial(date.weekday),
                        style: AppTypography.labelSmall.copyWith(
                          fontSize: 10,
                          color: isToday
                              ? AppColors.primary
                              : AppColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$day',
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: isToday
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isToday
                              ? AppColors.primary
                              : AppColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (hasWorkout)
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        )
                      else
                        const SizedBox(height: 5),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
