/// Limits the backend enforces on cardio and steps fields
/// (`backend/schemas/common.py`). Keep in step with the backend.
class CardioLimits {
  static const int durationMinutesMin = 1;
  static const int durationMinutesMax = 600;
  static const int caloriesMin = 0;
  static const int caloriesMax = 5000;
  static const double distanceKmMin = 0.0;
  static const double distanceKmMax = 500.0;
  static const int stepsMin = 0;
  static const int stepsMax = 100000;

  const CardioLimits._();
}

/// Closed list of cardio activities matching `CardioType` in
/// `backend/schemas/common.py`.
enum CardioType {
  walking('walking', 'Walking'),
  running('running', 'Running'),
  cycling('cycling', 'Cycling'),
  swimming('swimming', 'Swimming'),
  other('other', 'Other');

  const CardioType(this.wire, this.label);

  final String wire;
  final String label;

  static CardioType? fromWire(Object? value) {
    for (final t in values) {
      if (t.wire == value) return t;
    }
    return null;
  }
}

/// Closed list of intensities matching `Intensity` in
/// `backend/schemas/common.py`.
enum CardioIntensity {
  low('low', 'Low', 'You can chat easily'),
  moderate('moderate', 'Moderate', 'You can talk in short sentences'),
  high('high', 'High', 'You can only say a few words');

  const CardioIntensity(this.wire, this.label, this.description);

  final String wire;
  final String label;
  final String description;

  static CardioIntensity? fromWire(Object? value) {
    for (final i in values) {
      if (i.wire == value) return i;
    }
    return null;
  }
}

/// The database stores 2 decimal places for distance; round before sending
/// and comparing so values like `5.123` match what the server echoes back.
double roundDistanceKm(double value) => double.parse(value.toStringAsFixed(2));

class CardioSession {
  final String id;
  final String userId;
  final CardioType? activityType;
  final CardioIntensity? intensity;
  final int durationMinutes;
  final int? caloriesBurned;
  final double? distanceKm;
  final String date;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CardioSession({
    required this.id,
    required this.userId,
    this.activityType,
    this.intensity,
    required this.durationMinutes,
    this.caloriesBurned,
    this.distanceKm,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
  });

  factory CardioSession.fromJson(Map<String, dynamic> json) {
    return CardioSession(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      activityType: CardioType.fromWire(json['activity_type']),
      intensity: CardioIntensity.fromWire(json['intensity']),
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 0,
      caloriesBurned: (json['calories_burned'] as num?)?.toInt(),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      date: json['date'] as String,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class CardioSessionDraft {
  final String id;
  final CardioType activityType;
  final CardioIntensity intensity;
  final int durationMinutes;
  final int? caloriesBurned;
  final double? distanceKm;
  final String date;

  const CardioSessionDraft({
    required this.id,
    required this.activityType,
    required this.intensity,
    required this.durationMinutes,
    this.caloriesBurned,
    this.distanceKm,
    required this.date,
  });

  double? get normalizedDistanceKm =>
      distanceKm == null ? null : roundDistanceKm(distanceKm!);

  CardioSessionDraft withNewId(String newId) => CardioSessionDraft(
    id: newId,
    activityType: activityType,
    intensity: intensity,
    durationMinutes: durationMinutes,
    caloriesBurned: caloriesBurned,
    distanceKm: distanceKm,
    date: date,
  );

  Map<String, dynamic> toCreateJson() => {
    'id': id,
    'activity_type': activityType.wire,
    'intensity': intensity.wire,
    'duration_minutes': durationMinutes,
    'calories_burned': caloriesBurned,
    'distance_km': normalizedDistanceKm,
    'date': date,
  };

  /// True when the server's returned session matches everything this draft sent
  /// (after 2-decimal rounding on distance).
  bool matchesCreatedSession(CardioSession server) {
    final serverDistance = server.distanceKm == null
        ? null
        : roundDistanceKm(server.distanceKm!);
    return server.activityType == activityType &&
        server.intensity == intensity &&
        server.durationMinutes == durationMinutes &&
        server.caloriesBurned == caloriesBurned &&
        serverDistance == normalizedDistanceKm &&
        server.date == date;
  }
}

class StepDay {
  final String id;
  final String userId;
  final int stepCount;
  final String date;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StepDay({
    required this.id,
    required this.userId,
    required this.stepCount,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
  });

  factory StepDay.fromJson(Map<String, dynamic> json) {
    return StepDay(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      stepCount: (json['step_count'] as num?)?.toInt() ?? 0,
      date: json['date'] as String,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}
