enum GoalType {
  trackingOnly('tracking_only'),
  goalOriented('goal_oriented');

  final String value;
  const GoalType(this.value);

  String toDbString() => value;

  static GoalType fromDbString(String val) {
    return GoalType.values.firstWhere(
      (e) => e.value == val,
      orElse: () => GoalType.trackingOnly,
    );
  }
}

enum Goal {
  loseFat('lose_fat'),
  loseWeight('lose_weight'),
  hypertrophy('hypertrophy'),
  maintenance('maintenance');

  final String value;
  const Goal(this.value);

  String toDbString() => value;

  static Goal fromDbString(String val) {
    return Goal.values.firstWhere(
      (e) => e.value == val,
      orElse: () => Goal.loseFat,
    );
  }
}

enum ActivityLevel {
  sedentary('sedentary'),
  lightlyActive('lightly_active'),
  moderatelyActive('moderately_active'),
  veryActive('very_active'),
  athlete('athlete');

  final String value;
  const ActivityLevel(this.value);

  String toDbString() => value;

  static ActivityLevel fromDbString(String val) {
    return ActivityLevel.values.firstWhere(
      (e) => e.value == val,
      orElse: () => ActivityLevel.veryActive,
    );
  }
}

enum ActivityType {
  walking('walking'),
  running('running'),
  cycling('cycling'),
  swimming('swimming'),
  other('other');

  final String value;
  const ActivityType(this.value);

  String toDbString() => value;

  static ActivityType fromDbString(String val) {
    return ActivityType.values.firstWhere(
      (e) => e.value == val,
      orElse: () => ActivityType.other,
    );
  }
}

enum Intensity {
  low('low'),
  moderate('moderate'),
  high('high');

  final String value;
  const Intensity(this.value);

  String toDbString() => value;

  static Intensity fromDbString(String val) {
    return Intensity.values.firstWhere(
      (e) => e.value == val,
      orElse: () => Intensity.moderate,
    );
  }
}

enum ReviewType {
  dailyWorkout('daily_workout'),
  dailyMeal('daily_meal'),
  weekly('weekly');

  final String value;
  const ReviewType(this.value);

  String toDbString() => value;

  static ReviewType fromDbString(String val) {
    return ReviewType.values.firstWhere(
      (e) => e.value == val,
      orElse: () => ReviewType.dailyWorkout,
    );
  }
}

class User {
  final String userId;
  final String email;
  final String name;
  final String gender;
  final int age;
  final double heightCm;
  final double weightKg;
  final GoalType goalType; // tracking_only | goal_oriented
  final double? targetWeightKg;
  final Goal? goal; // lose_fat | lose_weight | hypertrophy | maintenance
  final ActivityLevel?
  activityLevel; // sedentary | lightly_active | moderately_active | very_active
  final int? maintenanceCalories;
  final int? dailyCalorieTarget;
  final DateTime createdAt;

  User({
    required this.userId,
    required this.email,
    required this.name,
    required this.gender,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.goalType,
    this.targetWeightKg,
    this.goal,
    this.activityLevel,
    this.maintenanceCalories,
    this.dailyCalorieTarget,
    required this.createdAt,
  });

  User copyWith({
    String? userId,
    String? email,
    String? name,
    String? gender,
    int? age,
    double? heightCm,
    double? weightKg,
    GoalType? goalType,
    double? targetWeightKg,
    Goal? goal,
    ActivityLevel? activityLevel,
    int? maintenanceCalories,
    int? dailyCalorieTarget,
    DateTime? createdAt,
  }) {
    return User(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      name: name ?? this.name,
      gender: gender ?? this.gender,
      age: age ?? this.age,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      goalType: goalType ?? this.goalType,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      goal: goal ?? this.goal,
      activityLevel: activityLevel ?? this.activityLevel,
      maintenanceCalories: maintenanceCalories ?? this.maintenanceCalories,
      dailyCalorieTarget: dailyCalorieTarget ?? this.dailyCalorieTarget,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is User &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          email == other.email &&
          name == other.name &&
          gender == other.gender &&
          age == other.age &&
          heightCm == other.heightCm &&
          weightKg == other.weightKg &&
          goalType == other.goalType &&
          targetWeightKg == other.targetWeightKg &&
          goal == other.goal &&
          activityLevel == other.activityLevel &&
          maintenanceCalories == other.maintenanceCalories &&
          dailyCalorieTarget == other.dailyCalorieTarget &&
          createdAt == other.createdAt;

  @override
  int get hashCode =>
      userId.hashCode ^
      email.hashCode ^
      name.hashCode ^
      gender.hashCode ^
      age.hashCode ^
      heightCm.hashCode ^
      weightKg.hashCode ^
      goalType.hashCode ^
      targetWeightKg.hashCode ^
      goal.hashCode ^
      activityLevel.hashCode ^
      maintenanceCalories.hashCode ^
      dailyCalorieTarget.hashCode ^
      createdAt.hashCode;
}

class WeightLog {
  final String weightLogId;
  final String userId;
  final double weightKg;
  final DateTime date;
  final DateTime loggedAt;

  WeightLog({
    required this.weightLogId,
    required this.userId,
    required this.weightKg,
    required this.date,
    required this.loggedAt,
  });
}

class CardioSession {
  final String cardioId;
  final String userId;
  final DateTime date;
  final ActivityType
  activityType; // walking | running | cycling | swimming | other
  final int durationMinutes;
  final Intensity intensity; // low | moderate | high
  final int caloriesBurned;

  CardioSession({
    required this.cardioId,
    required this.userId,
    required this.date,
    required this.activityType,
    required this.durationMinutes,
    required this.intensity,
    required this.caloriesBurned,
  });

  CardioSession copyWith({
    String? cardioId,
    String? userId,
    DateTime? date,
    ActivityType? activityType,
    int? durationMinutes,
    Intensity? intensity,
    int? caloriesBurned,
  }) {
    return CardioSession(
      cardioId: cardioId ?? this.cardioId,
      userId: userId ?? this.userId,
      date: date ?? this.date,
      activityType: activityType ?? this.activityType,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      intensity: intensity ?? this.intensity,
      caloriesBurned: caloriesBurned ?? this.caloriesBurned,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardioSession &&
          runtimeType == other.runtimeType &&
          cardioId == other.cardioId &&
          userId == other.userId &&
          date == other.date &&
          activityType == other.activityType &&
          durationMinutes == other.durationMinutes &&
          intensity == other.intensity &&
          caloriesBurned == other.caloriesBurned;

  @override
  int get hashCode =>
      cardioId.hashCode ^
      userId.hashCode ^
      date.hashCode ^
      activityType.hashCode ^
      durationMinutes.hashCode ^
      intensity.hashCode ^
      caloriesBurned.hashCode;
}

class StepLog {
  final String stepId;
  final String userId;
  final DateTime date;
  final int stepCount;

  StepLog({
    required this.stepId,
    required this.userId,
    required this.date,
    required this.stepCount,
  });
}

class AIReview {
  final String reviewId;
  final String userId;
  final DateTime date;
  final ReviewType reviewType; // daily_workout | daily_meal | weekly
  final Map<String, dynamic> inputSnapshot;
  final String reviewText;
  final DateTime generatedAt;

  AIReview({
    required this.reviewId,
    required this.userId,
    required this.date,
    required this.reviewType,
    required this.inputSnapshot,
    required this.reviewText,
    required this.generatedAt,
  });

  AIReview copyWith({
    String? reviewId,
    String? userId,
    DateTime? date,
    ReviewType? reviewType,
    Map<String, dynamic>? inputSnapshot,
    String? reviewText,
    DateTime? generatedAt,
  }) {
    return AIReview(
      reviewId: reviewId ?? this.reviewId,
      userId: userId ?? this.userId,
      date: date ?? this.date,
      reviewType: reviewType ?? this.reviewType,
      inputSnapshot: inputSnapshot ?? this.inputSnapshot,
      reviewText: reviewText ?? this.reviewText,
      generatedAt: generatedAt ?? this.generatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AIReview &&
          runtimeType == other.runtimeType &&
          reviewId == other.reviewId &&
          userId == other.userId &&
          date == other.date &&
          reviewType == other.reviewType &&
          inputSnapshot == other.inputSnapshot &&
          reviewText == other.reviewText &&
          generatedAt == other.generatedAt;

  @override
  int get hashCode =>
      reviewId.hashCode ^
      userId.hashCode ^
      date.hashCode ^
      reviewType.hashCode ^
      inputSnapshot.hashCode ^
      reviewText.hashCode ^
      generatedAt.hashCode;
}

class WorkoutFeedback {
  final String feedbackId;
  final String sessionId;
  final String userId;
  final int rpe;
  final String rpeDescriptor;
  final String? privateNote;
  final List<String> affectedMuscleGroups;
  final DateTime submittedAt;

  WorkoutFeedback({
    required this.feedbackId,
    required this.sessionId,
    required this.userId,
    required this.rpe,
    required this.rpeDescriptor,
    this.privateNote,
    required this.affectedMuscleGroups,
    required this.submittedAt,
  });
}

// Mock Data Singleton for the App
class MockData {
  static final User currentUser = User(
    userId: 'user_123',
    email: 'alex@obsidian.ai',
    name: 'Alex Rivera',
    gender: 'male',
    age: 28,
    heightCm: 182.0,
    weightKg: 78.5,
    goalType: GoalType.goalOriented,
    targetWeightKg: 75.0,
    goal: Goal.loseFat,
    activityLevel: ActivityLevel.veryActive,
    maintenanceCalories: 2600,
    dailyCalorieTarget: 2200,
    createdAt: DateTime.now().subtract(const Duration(days: 30)),
  );

  static final List<WeightLog> weightHistory = [
    WeightLog(
      weightLogId: 'w1',
      userId: 'user_123',
      weightKg: 80.0,
      date: DateTime.now().subtract(const Duration(days: 14)),
      loggedAt: DateTime.now(),
    ),
    WeightLog(
      weightLogId: 'w2',
      userId: 'user_123',
      weightKg: 79.2,
      date: DateTime.now().subtract(const Duration(days: 7)),
      loggedAt: DateTime.now(),
    ),
    WeightLog(
      weightLogId: 'w3',
      userId: 'user_123',
      weightKg: 78.5,
      date: DateTime.now(),
      loggedAt: DateTime.now(),
    ),
  ];

  static final List<CardioSession> recentCardio = [
    CardioSession(
      cardioId: 'c1',
      userId: 'user_123',
      date: DateTime.now().subtract(const Duration(days: 1)),
      activityType: ActivityType.running,
      durationMinutes: 30,
      intensity: Intensity.moderate,
      caloriesBurned: 420,
    ),
  ];

  static final List<AIReview> reviews = [
    AIReview(
      reviewId: 'rev1',
      userId: 'user_123',
      date: DateTime.now(),
      reviewType: ReviewType.dailyWorkout,
      inputSnapshot: {},
      reviewText:
          'Strength output exceeded previous baseline by 4.2%. Your rest intervals during the heavy compounds were optimal, though anaerobic fatigue peaked earlier in the accessory block.',
      generatedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];
}
