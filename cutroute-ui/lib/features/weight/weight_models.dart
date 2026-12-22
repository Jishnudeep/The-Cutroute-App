import '../../core/utils/date_formatting.dart';

class WeightTrendPoint {
  final DateTime date;
  final double weightKg;
  final double trendKg;

  const WeightTrendPoint({
    required this.date,
    required this.weightKg,
    required this.trendKg,
  });

  factory WeightTrendPoint.fromJson(Map<String, dynamic> json) {
    return WeightTrendPoint(
      date: parseWireDate(json['date'] as String),
      weightKg: (json['weight_kg'] as num).toDouble(),
      trendKg: (json['trend_kg'] as num).toDouble(),
    );
  }
}

class WeightChange {
  final int days;
  final double changeKg;

  const WeightChange({required this.days, required this.changeKg});

  factory WeightChange.fromJson(Map<String, dynamic> json) {
    return WeightChange(
      days: (json['days'] as num).toInt(),
      changeKg: (json['change_kg'] as num).toDouble(),
    );
  }
}

enum WeightPaceStatus {
  onPace('on_pace'),
  ahead('ahead'),
  behind('behind');

  final String wire;
  const WeightPaceStatus(this.wire);

  static WeightPaceStatus? fromWire(Object? value) {
    for (final s in values) {
      if (s.wire == value) return s;
    }
    return null;
  }
}

class WeightPace {
  final WeightPaceStatus? status;
  final double plannedWeeklyRateKg;

  const WeightPace({this.status, required this.plannedWeeklyRateKg});

  factory WeightPace.fromJson(Map<String, dynamic> json) {
    return WeightPace(
      status: WeightPaceStatus.fromWire(json['status']),
      plannedWeeklyRateKg: (json['planned_weekly_rate_kg'] as num).toDouble(),
    );
  }
}

enum WeightProjectionReason {
  stale('stale'),
  noTarget('no_target'),
  reached('reached'),
  needWeighIns('need_weigh_ins'),
  needDays('need_days'),
  notHeading('not_heading'),
  tooFar('too_far');

  final String wire;
  const WeightProjectionReason(this.wire);

  static WeightProjectionReason? fromWire(Object? value) {
    for (final r in values) {
      if (r.wire == value) return r;
    }
    return null;
  }
}

class WeightProjection {
  final DateTime? date;
  final WeightProjectionReason? reason;
  final int weighInsNeeded;
  final int daysNeeded;

  const WeightProjection({
    this.date,
    this.reason,
    this.weighInsNeeded = 0,
    this.daysNeeded = 0,
  });

  factory WeightProjection.fromJson(Map<String, dynamic> json) {
    final rawDate = json['date'];
    return WeightProjection(
      date: rawDate is String && rawDate.isNotEmpty
          ? parseWireDate(rawDate)
          : null,
      reason: WeightProjectionReason.fromWire(json['reason']),
      weighInsNeeded: (json['weigh_ins_needed'] as num?)?.toInt() ?? 0,
      daysNeeded: (json['days_needed'] as num?)?.toInt() ?? 0,
    );
  }
}

class WeightTrend {
  final List<WeightTrendPoint> points;
  final double? trendKg;
  final double? latestWeightKg;
  final DateTime? latestDate;
  final bool stale;
  final double? average7dKg;
  final double? weeklyRateKg;
  final List<WeightChange> changes;
  final double? targetWeightKg;
  final double? toTargetKg;
  final bool targetReached;
  final WeightPace? pace;
  final WeightProjection projection;

  const WeightTrend({
    required this.points,
    this.trendKg,
    this.latestWeightKg,
    this.latestDate,
    required this.stale,
    this.average7dKg,
    this.weeklyRateKg,
    required this.changes,
    this.targetWeightKg,
    this.toTargetKg,
    required this.targetReached,
    this.pace,
    required this.projection,
  });

  bool get isEmpty => points.isEmpty;

  factory WeightTrend.fromJson(Map<String, dynamic> json) {
    final rawLatestDate = json['latest_date'];
    final rawPace = json['pace'];
    final rawProjection = json['projection'];
    final rawPoints = json['points'];
    final rawChanges = json['changes'];

    return WeightTrend(
      points: rawPoints is List
          ? [
              for (final p in rawPoints)
                WeightTrendPoint.fromJson(Map<String, dynamic>.from(p as Map)),
            ]
          : const [],
      trendKg: (json['trend_kg'] as num?)?.toDouble(),
      latestWeightKg: (json['latest_weight_kg'] as num?)?.toDouble(),
      latestDate: rawLatestDate is String && rawLatestDate.isNotEmpty
          ? parseWireDate(rawLatestDate)
          : null,
      stale: json['stale'] == true,
      average7dKg: (json['average_7d_kg'] as num?)?.toDouble(),
      weeklyRateKg: (json['weekly_rate_kg'] as num?)?.toDouble(),
      changes: rawChanges is List
          ? [
              for (final c in rawChanges)
                WeightChange.fromJson(Map<String, dynamic>.from(c as Map)),
            ]
          : const [],
      targetWeightKg: (json['target_weight_kg'] as num?)?.toDouble(),
      toTargetKg: (json['to_target_kg'] as num?)?.toDouble(),
      targetReached: json['target_reached'] == true,
      pace: rawPace is Map
          ? WeightPace.fromJson(Map<String, dynamic>.from(rawPace))
          : null,
      projection: rawProjection is Map
          ? WeightProjection.fromJson(Map<String, dynamic>.from(rawProjection))
          : const WeightProjection(),
    );
  }
}

class WeightLogEntry {
  final String id;
  final double weightKg;
  final DateTime date;
  final DateTime createdAt;
  final DateTime updatedAt;

  const WeightLogEntry({
    required this.id,
    required this.weightKg,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
  });

  factory WeightLogEntry.fromJson(Map<String, dynamic> json) {
    return WeightLogEntry(
      id: json['id']?.toString() ?? '',
      weightKg: (json['weight_kg'] as num).toDouble(),
      date: parseWireDate(json['date'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}
