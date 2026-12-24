/// Limits the backend enforces on profile fields
/// (`backend/schemas/common.py`). Keep in step with the backend: the client
/// checks them first so people get a plain message instead of a server error.
class ProfileLimits {
  static const int ageMin = 18;
  static const int ageMax = 100;
  static const double heightCmMin = 120.0;
  static const double heightCmMax = 230.0;
  static const double weightKgMin = 35.0;
  static const double weightKgMax = 300.0;
  static const int stepGoalMin = 1;
  static const int stepGoalMax = 100000;

  const ProfileLimits._();
}

/// Wire values are exactly what `PUT /api/profiles/me` accepts.
enum Gender {
  male('male', 'Male'),
  female('female', 'Female');

  const Gender(this.wire, this.label);
  final String wire;
  final String label;

  static Gender? fromWire(Object? value) {
    for (final g in values) {
      if (g.wire == value) return g;
    }
    return null;
  }
}

enum ProfileGoal {
  loseFat('lose_fat'),
  loseWeight('lose_weight'),
  hypertrophy('hypertrophy'),
  maintenance('maintenance');

  const ProfileGoal(this.wire);
  final String wire;

  static ProfileGoal? fromWire(Object? value) {
    for (final g in values) {
      if (g.wire == value) return g;
    }
    return null;
  }
}

enum ProfileActivityLevel {
  sedentary('sedentary'),
  lightlyActive('lightly_active'),
  moderatelyActive('moderately_active'),
  veryActive('very_active'),
  athlete('athlete');

  const ProfileActivityLevel(this.wire);
  final String wire;

  static ProfileActivityLevel? fromWire(Object? value) {
    for (final a in values) {
      if (a.wire == value) return a;
    }
    return null;
  }
}

/// What the user has saved about themselves. Every field except
/// [onboardingCompleted] can be missing.
class Profile {
  /// The person's display name, if saved.
  final String? name;

  /// The address the person signed up with. Null when the server sent none.
  final String? email;
  final Gender? gender;
  final int? age;
  final double? heightCm;
  final double? weightKg;
  final ProfileGoal? goal;
  final double? targetWeightKg;
  final ProfileActivityLevel? activityLevel;
  final double? weeklyRateKg;
  final int? maintenanceCalories;
  final int? dailyCalorieTarget;
  final int? dailyProteinTargetG;
  final int? dailyCarbsTargetG;
  final int? dailyFatTargetG;
  final int? stepGoal;
  final bool cardioAddsToBudget;
  final bool? floorApplied;
  final bool onboardingCompleted;

  const Profile({
    this.name,
    this.email,
    this.gender,
    this.age,
    this.heightCm,
    this.weightKg,
    this.goal,
    this.targetWeightKg,
    this.activityLevel,
    this.weeklyRateKg,
    this.maintenanceCalories,
    this.dailyCalorieTarget,
    this.dailyProteinTargetG,
    this.dailyCarbsTargetG,
    this.dailyFatTargetG,
    this.stepGoal,
    this.cardioAddsToBudget = false,
    this.floorApplied,
    this.onboardingCompleted = false,
  });

  /// Returns the details missing from the six required to work out daily
  /// targets, in the same order the server checks them.
  List<String> get missingPlanDetails => [
    if (gender == null) 'gender',
    if (age == null) 'age',
    if (heightCm == null) 'height',
    if (weightKg == null) 'weight',
    if (activityLevel == null) 'activity level',
    if (goal == null) 'goal',
  ];

  bool get hasDailyTargets => dailyCalorieTarget != null;

  bool hasSameTargetsAs(Profile other) =>
      dailyCalorieTarget != null &&
      maintenanceCalories == other.maintenanceCalories &&
      dailyCalorieTarget == other.dailyCalorieTarget &&
      dailyProteinTargetG == other.dailyProteinTargetG &&
      dailyCarbsTargetG == other.dailyCarbsTargetG &&
      dailyFatTargetG == other.dailyFatTargetG;

  Profile withFloorApplied(bool? floorApplied) => Profile(
    name: name,
    email: email,
    gender: gender,
    age: age,
    heightCm: heightCm,
    weightKg: weightKg,
    goal: goal,
    targetWeightKg: targetWeightKg,
    activityLevel: activityLevel,
    weeklyRateKg: weeklyRateKg,
    maintenanceCalories: maintenanceCalories,
    dailyCalorieTarget: dailyCalorieTarget,
    dailyProteinTargetG: dailyProteinTargetG,
    dailyCarbsTargetG: dailyCarbsTargetG,
    dailyFatTargetG: dailyFatTargetG,
    stepGoal: stepGoal,
    cardioAddsToBudget: cardioAddsToBudget,
    floorApplied: floorApplied,
    onboardingCompleted: onboardingCompleted,
  );

  factory Profile.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final email = json['email'];
    return Profile(
      name: name is String && name.trim().isNotEmpty ? name.trim() : null,
      email: email is String && email.trim().isNotEmpty ? email.trim() : null,
      gender: Gender.fromWire(json['gender']),
      age: (json['age'] as num?)?.toInt(),
      heightCm: (json['height_cm'] as num?)?.toDouble(),
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      goal: ProfileGoal.fromWire(json['goal']),
      targetWeightKg: (json['target_weight_kg'] as num?)?.toDouble(),
      activityLevel: ProfileActivityLevel.fromWire(json['activity_level']),
      weeklyRateKg: (json['weekly_rate_kg'] as num?)?.toDouble(),
      maintenanceCalories: (json['maintenance_calories'] as num?)?.toInt(),
      dailyCalorieTarget: (json['daily_calorie_target'] as num?)?.toInt(),
      dailyProteinTargetG: (json['daily_protein_target_g'] as num?)?.toInt(),
      dailyCarbsTargetG: (json['daily_carbs_target_g'] as num?)?.toInt(),
      dailyFatTargetG: (json['daily_fat_target_g'] as num?)?.toInt(),
      stepGoal: (json['step_goal'] as num?)?.toInt(),
      cardioAddsToBudget: json['cardio_adds_to_budget'] == true,
      floorApplied: json['floor_applied'] is bool
          ? json['floor_applied'] as bool
          : null,
      onboardingCompleted: json['onboarding_completed'] == true,
    );
  }
}

/// Formats missing plan details into a plain-language sentence.
String formatMissingDetailsMessage(List<String> missing) {
  if (missing.isEmpty) return '';
  final String joined;
  if (missing.length == 1) {
    joined = missing.first;
  } else if (missing.length == 2) {
    joined = '${missing[0]} and ${missing[1]}';
  } else {
    joined =
        '${missing.sublist(0, missing.length - 1).join(', ')} and ${missing.last}';
  }
  return 'To work out your daily targets we also need your $joined.';
}
