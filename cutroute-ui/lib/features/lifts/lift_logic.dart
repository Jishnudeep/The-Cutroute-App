import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import 'lift_models.dart';

enum LiftRange {
  fourWeeks(28, '4 weeks'),
  twelveWeeks(84, '12 weeks'),
  oneYear(365, '1 year');

  final int days;
  final String label;

  const LiftRange(this.days, this.label);
}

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

String formatDayMonth(DateTime date, DateTime today) {
  final d = stripTime(date);
  final t = stripTime(today);
  final base = '${d.day} ${_shortMonths[d.month - 1]}';
  return d.year == t.year ? base : '$base ${d.year}';
}

/// Formats kg without a trailing `.0` (e.g. `80`, `82.5`, `82.25`).
String formatWeight(double kg) {
  if (kg == kg.roundToDouble()) {
    return kg.round().toString();
  }
  var text = kg.toStringAsFixed(2);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

/// Formats volume as whole kg with commas (e.g. `2,320`).
String formatVolume(double kg) => formatCommaInt(kg.round());

/// Returns sessions whose calendar day falls within [range.days] back from
/// [today] (inclusive).
List<LiftHistoryPoint> filterPointsByRange(
  List<LiftHistoryPoint> points,
  LiftRange range,
  DateTime today,
) {
  final cutoff = stepCalendarDay(stripTime(today), -range.days);
  return [
    for (final p in points)
      if (!stripTime(p.localDate).isBefore(cutoff)) p,
  ];
}

/// True only when [points] is non-empty and every logged set is 0 kg.
bool isBodyweightHistory(List<LiftHistoryPoint> points) {
  if (points.isEmpty) return false;
  for (final p in points) {
    if (p.sets.isEmpty) {
      if (p.topWeightKg != 0) return false;
    } else {
      for (final s in p.sets) {
        if (s.weightKg != 0) return false;
      }
    }
  }
  return true;
}

/// Formats a session's sets:
/// - Bodyweight: `"12, 10, 8 reps"` (or `"1 rep"` for a single rep)
/// - Weighted: `"80 kg × 8, 8, 7, 6"`, grouping neighbours when weights differ
///   (`"80 kg × 8, 8; 75 kg × 7"`).
String formatSetGroups(List<LiftSet> sets, {required bool isBodyweight}) {
  if (sets.isEmpty) return '';
  if (isBodyweight) {
    if (sets.length == 1 && sets.first.reps == 1) {
      return '1 rep';
    }
    return '${sets.map((s) => s.reps).join(', ')} reps';
  }
  final groups = <(double, List<int>)>[];
  for (final s in sets) {
    if (groups.isNotEmpty && groups.last.$1 == s.weightKg) {
      groups.last.$2.add(s.reps);
    } else {
      groups.add((s.weightKg, [s.reps]));
    }
  }
  return groups
      .map((g) => '${formatWeight(g.$1)} kg × ${g.$2.join(', ')}')
      .join('; ');
}

int sessionTotalReps(List<LiftSet> sets) =>
    sets.fold(0, (sum, s) => sum + s.reps);

class LiftLeadSummary {
  final bool isBodyweight;
  final int bestEst1rmWholeKg;
  final String leadSubtitle;
  final double heaviestWeightKg;
  final double mostVolumeKg;
  final int mostRepsInSet;
  final int mostRepsInSession;
  final int sessionCount;

  const LiftLeadSummary({
    required this.isBodyweight,
    required this.bestEst1rmWholeKg,
    required this.leadSubtitle,
    required this.heaviestWeightKg,
    required this.mostVolumeKg,
    required this.mostRepsInSet,
    required this.mostRepsInSession,
    required this.sessionCount,
  });
}

LiftLeadSummary summarizeLiftRange(
  List<LiftHistoryPoint> inRange,
  DateTime today,
) {
  if (inRange.isEmpty) {
    return const LiftLeadSummary(
      isBodyweight: false,
      bestEst1rmWholeKg: 0,
      leadSubtitle: 'best estimated one-rep max',
      heaviestWeightKg: 0,
      mostVolumeKg: 0,
      mostRepsInSet: 0,
      mostRepsInSession: 0,
      sessionCount: 0,
    );
  }

  final bw = isBodyweightHistory(inRange);
  if (bw) {
    var mostSet = 0;
    var mostSession = 0;
    for (final p in inRange) {
      if (p.topReps > mostSet) mostSet = p.topReps;
      final repsTotal = sessionTotalReps(p.sets);
      if (repsTotal > mostSession) mostSession = repsTotal;
    }
    return LiftLeadSummary(
      isBodyweight: true,
      bestEst1rmWholeKg: 0,
      leadSubtitle: 'most reps in a set',
      heaviestWeightKg: 0,
      mostVolumeKg: 0,
      mostRepsInSet: mostSet,
      mostRepsInSession: mostSession,
      sessionCount: inRange.length,
    );
  }

  var bestIndex = 0;
  var heaviest = inRange.first.topWeightKg;
  var mostVolume = inRange.first.volumeKg;
  for (var i = 0; i < inRange.length; i++) {
    final p = inRange[i];
    if (p.est1rmKg >= inRange[bestIndex].est1rmKg) {
      bestIndex = i;
    }
    if (p.topWeightKg > heaviest) heaviest = p.topWeightKg;
    if (p.volumeKg > mostVolume) mostVolume = p.volumeKg;
  }

  final first = inRange.first;
  final latest = inRange.last;
  final best = inRange[bestIndex];
  final bestWhole = best.est1rmKg.round();
  final firstWhole = first.est1rmKg.round();

  String subtitle;
  if (bestIndex == inRange.length - 1 && bestWhole - firstWhole >= 1) {
    final diff = bestWhole - firstWhole;
    final days =
        DateTime.utc(
              latest.localDate.year,
              latest.localDate.month,
              latest.localDate.day,
            )
            .difference(
              DateTime.utc(
                first.localDate.year,
                first.localDate.month,
                first.localDate.day,
              ),
            )
            .inDays;
    final weeks = days ~/ 7;
    if (weeks >= 1) {
      subtitle =
          'estimated one-rep max, up ${formatCommaInt(diff)} kg in ${pluralize(weeks, 'week')}';
    } else {
      subtitle = 'estimated one-rep max, up ${formatCommaInt(diff)} kg';
    }
  } else if (bestIndex != inRange.length - 1) {
    subtitle =
        'best estimated one-rep max, on ${formatDayMonth(best.localDate, today)}';
  } else {
    subtitle = 'best estimated one-rep max';
  }

  return LiftLeadSummary(
    isBodyweight: false,
    bestEst1rmWholeKg: bestWhole,
    leadSubtitle: subtitle,
    heaviestWeightKg: heaviest,
    mostVolumeKg: mostVolume,
    mostRepsInSet: 0,
    mostRepsInSession: 0,
    sessionCount: inRange.length,
  );
}
