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
  final bool onboardingCompleted;

  const Profile({
    this.email,
    this.gender,
    this.age,
    this.heightCm,
    this.weightKg,
    this.goal,
    this.targetWeightKg,
    this.activityLevel,
    this.weeklyRateKg,
    this.onboardingCompleted = false,
  });

  factory Profile.fromJson(Map<String, dynamic> json) {
    final email = json['email'];
    return Profile(
      email: email is String && email.trim().isNotEmpty ? email.trim() : null,
      gender: Gender.fromWire(json['gender']),
      age: (json['age'] as num?)?.toInt(),
      heightCm: (json['height_cm'] as num?)?.toDouble(),
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      goal: ProfileGoal.fromWire(json['goal']),
      targetWeightKg: (json['target_weight_kg'] as num?)?.toDouble(),
      activityLevel: ProfileActivityLevel.fromWire(json['activity_level']),
      weeklyRateKg: (json['weekly_rate_kg'] as num?)?.toDouble(),
      onboardingCompleted: json['onboarding_completed'] == true,
    );
  }
}
