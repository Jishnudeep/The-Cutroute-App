class User {
  final String userId;
  final String email;
  final String name;
  final String gender;
  final int age;
  final double heightCm;
  final double weightKg;
  final String goalType; // tracking_only | goal_oriented
  final double? targetWeightKg;
  final String? goal; // lose_fat | lose_weight | hypertrophy | maintenance
  final String? activityLevel; // sedentary | lightly_active | moderately_active | very_active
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
  final String mealType; // breakfast | snack | lunch | dinner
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
}

class CardioSession {
  final String cardioId;
  final String userId;
  final DateTime date;
  final String activityType; // walking | running | cycling | swimming | other
  final int durationMinutes;
  final String intensity; // low | moderate | high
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
  final String reviewType; // daily_workout | daily_meal | weekly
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
    goalType: 'goal_oriented',
    targetWeightKg: 75.0,
    goal: 'lose_fat',
    activityLevel: 'very_active',
    maintenanceCalories: 2600,
    dailyCalorieTarget: 2200,
    createdAt: DateTime.now().subtract(const Duration(days: 30)),
  );

  static final List<WeightLog> weightHistory = [
    WeightLog(weightLogId: 'w1', userId: 'user_123', weightKg: 80.0, date: DateTime.now().subtract(const Duration(days: 14)), loggedAt: DateTime.now()),
    WeightLog(weightLogId: 'w2', userId: 'user_123', weightKg: 79.2, date: DateTime.now().subtract(const Duration(days: 7)), loggedAt: DateTime.now()),
    WeightLog(weightLogId: 'w3', userId: 'user_123', weightKg: 78.5, date: DateTime.now(), loggedAt: DateTime.now()),
  ];

  static final List<Routine> routines = [
    Routine(
      routineId: 'r1',
      userId: 'user_123',
      name: 'Push Day (Hypertrophy)',
      createdAt: DateTime.now().subtract(const Duration(days: 20)),
      exercises: [
        Exercise(exerciseId: 'e1', routineId: 'r1', name: 'Incline DB Press', muscleGroup: 'Chest', sets: 4, repsPerSet: 10, baselineWeightKg: 32.0),
        Exercise(exerciseId: 'e2', routineId: 'r1', name: 'Cable Flyes', muscleGroup: 'Chest', sets: 3, repsPerSet: 15, baselineWeightKg: 15.0),
      ],
    ),
  ];

  static final List<Meal> todayMeals = [
    Meal(
      mealId: 'm1',
      userId: 'user_123',
      date: DateTime.now(),
      mealType: 'breakfast',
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
      mealType: 'lunch',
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
    CardioSession(cardioId: 'c1', userId: 'user_123', date: DateTime.now().subtract(const Duration(days: 1)), activityType: 'running', durationMinutes: 30, intensity: 'moderate', caloriesBurned: 420),
  ];

  static final List<AIReview> reviews = [
    AIReview(
      reviewId: 'rev1',
      userId: 'user_123',
      date: DateTime.now(),
      reviewType: 'daily_workout',
      inputSnapshot: {},
      reviewText: 'Strength output exceeded previous baseline by 4.2%. Your rest intervals during the heavy compounds were optimal, though anaerobic fatigue peaked earlier in the accessory block.',
      generatedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];
}
