const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _shortWeekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _shortMonthNames = [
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

const _monthNames = [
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

DateTime stripTime(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Formats a local calendar date as `yyyy-MM-dd` without UTC conversion.
String formatWireDate(DateTime localDate) {
  final y = localDate.year.toString().padLeft(4, '0');
  final m = localDate.month.toString().padLeft(2, '0');
  final d = localDate.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseWireDate(String yyyyMmDd) {
  final parts = yyyyMmDd.split('-');
  if (parts.length != 3) {
    throw FormatException('Expected yyyy-MM-dd date, got "$yyyyMmDd"');
  }
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Steps by calendar days using `DateTime(y, m, d + delta)` to avoid DST
/// 23/25-hour duration shifts.
DateTime stepCalendarDay(DateTime day, int delta) =>
    DateTime(day.year, day.month, day.day + delta);

String formatFullDayName(DateTime day) {
  final d = stripTime(day);
  return '${_weekdayNames[d.weekday - 1]} ${d.day} ${_monthNames[d.month - 1]}';
}

String formatShortDayName(DateTime day) {
  final d = stripTime(day);
  return '${_shortWeekdayNames[d.weekday - 1]} ${d.day}';
}

String formatShortWeekdayDayMonth(DateTime day) {
  final d = stripTime(day);
  return '${_shortWeekdayNames[d.weekday - 1]} ${d.day} ${_shortMonthNames[d.month - 1]}';
}

String formatDayLabel(DateTime day, DateTime today) {
  final d = stripTime(day);
  final t = stripTime(today);
  if (d == t) return 'Today';
  if (d == stepCalendarDay(t, -1)) return 'Yesterday';
  final base = formatFullDayName(d);
  if (d.year != t.year) {
    return '$base ${d.year}';
  }
  return base;
}

String _formatMidSentenceDay(DateTime day, DateTime today) {
  final label = formatDayLabel(day, today);
  if (label == 'Today') return 'today';
  if (label == 'Yesterday') return 'yesterday';
  return label;
}

String formatForDayLabel(DateTime day, DateTime today) =>
    'For ${_formatMidSentenceDay(day, today)}';

String formatStepsForDayLabel(DateTime day, DateTime today) =>
    'Steps for ${_formatMidSentenceDay(day, today)}';

String formatCommaInt(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) {
      buf.write(',');
    }
    buf.write(digits[i]);
  }
  return negative ? '-$buf' : buf.toString();
}
