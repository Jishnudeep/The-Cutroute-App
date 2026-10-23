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

enum MealType {
  breakfast('breakfast'),
  snack('snack'),
  lunch('lunch'),
  dinner('dinner');

  final String value;
  const MealType(this.value);

  String toDbString() => value;

  static MealType fromDbString(String val) {
    return MealType.values.firstWhere(
      (e) => e.value == val,
      orElse: () => MealType.snack,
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

class Routine {
  final String routineId;
  final String userId;
  final String name;
  final DateTime createdAt;
  final List<Exercise> exercises;

  Routine({
    required this.routineId,
    required this.userId,
    required this.name,
    required this.createdAt,
    this.exercises = const [],
  });
}

class Exercise {
  final String exerciseId;
  final String routineId;
  final String name;
  final String muscleGroup;
  final int sets;
  final int repsPerSet;
  final double baselineWeightKg;

  Exercise({
    required this.exerciseId,
    required this.routineId,
    required this.name,
    required this.muscleGroup,
    required this.sets,
    required this.repsPerSet,
    required this.baselineWeightKg,
  });
}

class WorkoutSession {
  final String sessionId;
  final String userId;
  final String routineId;
  final DateTime startTime;
  final DateTime endTime;
  final int durationMinutes;

  WorkoutSession({
    required this.sessionId,
    required this.userId,
    required this.routineId,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
  });
}

class WorkoutSetLogged {
  final String setLogId;
  final String sessionId;
  final String exerciseId;
  final int setNumber;
  final int repsCompleted;
  final double weightLiftedKg;
  final int restTimeSeconds;

  WorkoutSetLogged({
    required this.setLogId,
    required this.sessionId,
    required this.exerciseId,
    required this.setNumber,
    required this.repsCompleted,
    required this.weightLiftedKg,
    required this.restTimeSeconds,
  });
}

class Meal {
  final String mealId;
  final String userId;
  final DateTime date;
  final MealType mealType; // breakfast | snack | lunch | dinner
  final String name;
  final int calories;
  final int proteinG;
  final int carbsG;
  final int fatG;
  final int fiberG;
  final DateTime loggedAt;

  Meal({
    required this.mealId,
    required this.userId,
    required this.date,
    required this.mealType,
    required this.name,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
    required this.loggedAt,
  });

  Meal copyWith({
    String? mealId,
    String? userId,
    DateTime? date,
    MealType? mealType,
    String? name,
    int? calories,
    int? proteinG,
    int? carbsG,
    int? fatG,
    int? fiberG,
    DateTime? loggedAt,
  }) {
    return Meal(
      mealId: mealId ?? this.mealId,
      userId: userId ?? this.userId,
      date: date ?? this.date,
      mealType: mealType ?? this.mealType,
      name: name ?? this.name,
      calories: calories ?? this.calories,
      proteinG: proteinG ?? this.proteinG,
      carbsG: carbsG ?? this.carbsG,
      fatG: fatG ?? this.fatG,
      fiberG: fiberG ?? this.fiberG,
      loggedAt: loggedAt ?? this.loggedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Meal &&
          runtimeType == other.runtimeType &&
          mealId == other.mealId &&
          userId == other.userId &&
          date == other.date &&
          mealType == other.mealType &&
          name == other.name &&
          calories == other.calories &&
          proteinG == other.proteinG &&
          carbsG == other.carbsG &&
          fatG == other.fatG &&
          fiberG == other.fiberG &&
          loggedAt == other.loggedAt;

  @override
  int get hashCode =>
      mealId.hashCode ^
      userId.hashCode ^
      date.hashCode ^
      mealType.hashCode ^
      name.hashCode ^
      calories.hashCode ^
      proteinG.hashCode ^
      carbsG.hashCode ^
      fatG.hashCode ^
      fiberG.hashCode ^
      loggedAt.hashCode;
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

class MuscleRecoveryState {
  final String? stateId;
  final String userId;
  final String muscleGroup;
  final String? lastSessionId;
  final DateTime? lastTrainedAt;
  final int? lastRpe;
  final DateTime? fullRecoveryAt;
  final int baseRecoveryHours;
  final double effectiveRecoveryHours;
  final double recoveryPct;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  MuscleRecoveryState({
    this.stateId,
    required this.userId,
    required this.muscleGroup,
    this.lastSessionId,
    this.lastTrainedAt,
    this.lastRpe,
    this.fullRecoveryAt,
    required this.baseRecoveryHours,
    required this.effectiveRecoveryHours,
    required this.recoveryPct,
    this.createdAt,
    this.updatedAt,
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

  static final List<Routine> routines = [
    Routine(
      routineId: 'r1',
      userId: 'user_123',
      name: 'Push Day (Hypertrophy)',
      createdAt: DateTime.now().subtract(const Duration(days: 20)),
      exercises: [
        Exercise(
          exerciseId: 'e1',
          routineId: 'r1',
          name: 'Incline DB Press',
          muscleGroup: 'Chest',
          sets: 4,
          repsPerSet: 10,
          baselineWeightKg: 32.0,
        ),
        Exercise(
          exerciseId: 'e2',
          routineId: 'r1',
          name: 'Cable Flyes',
          muscleGroup: 'Chest',
          sets: 3,
          repsPerSet: 15,
          baselineWeightKg: 15.0,
        ),
      ],
    ),
  ];

  static final List<Meal> todayMeals = [
    Meal(
      mealId: 'm1',
      userId: 'user_123',
      date: DateTime.now(),
      mealType: MealType.breakfast,
      name: 'Avocado Toast & Eggs',
      calories: 420,
      proteinG: 24,
      carbsG: 32,
      fatG: 18,
      fiberG: 8,
      loggedAt: DateTime.now().subtract(const Duration(hours: 6)),
    ),
    Meal(
      mealId: 'm2',
      userId: 'user_123',
      date: DateTime.now(),
      mealType: MealType.lunch,
      name: 'Grilled Chicken Bowl',
      calories: 560,
      proteinG: 48,
      carbsG: 52,
      fatG: 14,
      fiberG: 12,
      loggedAt: DateTime.now().subtract(const Duration(hours: 1)),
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

  static final List<MuscleRecoveryState> muscleRecoveryStates = [
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Chest',
      recoveryPct: 88.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 62)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 62))
          .add(const Duration(hours: 48)),
      lastRpe: 8,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.2,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Lats',
      recoveryPct: 62.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 30)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 30))
          .add(const Duration(hours: 48)),
      lastRpe: 7,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Traps',
      recoveryPct: 46.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 30)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 30))
          .add(const Duration(hours: 48)),
      lastRpe: 8,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.2,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Shoulders',
      recoveryPct: 56.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 30)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 30))
          .add(const Duration(hours: 48)),
      lastRpe: 7,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Rear Delts',
      recoveryPct: 56.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 30)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 30))
          .add(const Duration(hours: 48)),
      lastRpe: 7,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Lower Back',
      recoveryPct: 76.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 38)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 38))
          .add(const Duration(hours: 48)),
      lastRpe: 7,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Glutes',
      recoveryPct: 88.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 54)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 54))
          .add(const Duration(hours: 48)),
      lastRpe: 8,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48 * 1.2,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Quads',
      recoveryPct: 98.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 78)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 78))
          .add(const Duration(hours: 72)),
      lastRpe: 8,
      baseRecoveryHours: 72,
      effectiveRecoveryHours: 72 * 1.2,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Hamstrings',
      recoveryPct: 93.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 54)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 54))
          .add(const Duration(hours: 72)),
      lastRpe: 8,
      baseRecoveryHours: 72,
      effectiveRecoveryHours: 72 * 1.2,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Biceps',
      recoveryPct: 67.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 14)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 14))
          .add(const Duration(hours: 24)),
      lastRpe: 6,
      baseRecoveryHours: 24,
      effectiveRecoveryHours: 24 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Triceps',
      recoveryPct: 72.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 14)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 14))
          .add(const Duration(hours: 24)),
      lastRpe: 6,
      baseRecoveryHours: 24,
      effectiveRecoveryHours: 24 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Forearms',
      recoveryPct: 93.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 38)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 38))
          .add(const Duration(hours: 24)),
      lastRpe: 4,
      baseRecoveryHours: 24,
      effectiveRecoveryHours: 24 * 0.85,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Abs',
      recoveryPct: 74.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 18)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 18))
          .add(const Duration(hours: 24)),
      lastRpe: 7,
      baseRecoveryHours: 24,
      effectiveRecoveryHours: 24 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Obliques',
      recoveryPct: 85.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 18)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 18))
          .add(const Duration(hours: 24)),
      lastRpe: 7,
      baseRecoveryHours: 24,
      effectiveRecoveryHours: 24 * 1.0,
    ),
    MuscleRecoveryState(
      userId: 'user_123',
      muscleGroup: 'Calves',
      recoveryPct: 95.0,
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 54)),
      fullRecoveryAt: DateTime.now()
          .subtract(const Duration(hours: 54))
          .add(const Duration(hours: 24)),
      lastRpe: 5,
      baseRecoveryHours: 24,
      effectiveRecoveryHours: 24 * 0.85,
    ),
  ];
}
