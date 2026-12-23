import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/today/today_logic.dart';
import 'package:cutroute/features/weight/weight_logic.dart';
import 'package:cutroute/features/weight/weight_models.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

Routine _routine(String id, String name, List<MuscleGroup> muscles) => Routine(
  id: id,
  name: name,
  exercises: [
    for (var i = 0; i < muscles.length; i++)
      RoutineExercise(
        id: 're-$id-$i',
        exerciseId: 'ex-$id-$i',
        name: 'Ex $i',
        muscleGroup: muscles[i],
        sortOrder: i,
        targetSets: 3,
        targetRepsMin: 8,
        targetRepsMax: 12,
      ),
  ],
);

MuscleRecovery _rec(MuscleGroup g, double pct, {DateTime? lastTrainedAt}) =>
    MuscleRecovery(
      muscleGroup: g,
      recoveryPct: pct,
      lastTrainedAt: lastTrainedAt,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48.0,
    );

DailySummary _summary({
  int? calTarget = 2100,
  int? proTarget = 180,
  int eatenCal = 1460,
  double eatenPro = 118,
  bool cardioAdds = false,
  int cardioKcal = 0,
}) => DailySummary(
  date: '2026-12-15',
  targets: calTarget == null
      ? null
      : MealTargets(
          dailyCalorieTarget: calTarget,
          dailyProteinTargetG: proTarget,
        ),
  consumed: MealConsumed(
    calories: eatenCal,
    proteinG: eatenPro,
    carbsG: 150,
    fatG: 40,
    fiberG: 20,
  ),
  cardioAddsToBudget: cardioAdds,
  cardioKcal: cardioKcal,
);

void main() {
  final today = DateTime(2026, 12, 15);
  final yesterday = DateTime(2026, 12, 14);

  group('Evening review prominence cutoff', () {
    test('17:59 is not evening, 18:00 is evening', () {
      expect(isEveningReviewPrimary(DateTime(2026, 12, 15, 17, 59)), isFalse);
      expect(isEveningReviewPrimary(DateTime(2026, 12, 15, 18, 0)), isTrue);
      expect(isEveningReviewPrimary(DateTime(2026, 12, 15, 23, 59)), isTrue);
    });
  });

  group('resolveNextMealType', () {
    Meal mealOn(String date, MealType? type) => Meal(
      id: 'm-$date-${type?.wire}',
      userId: 'u',
      name: 'Food',
      calories: 400,
      mealType: type,
      date: date,
      source: MealSource.manual,
      createdAt: DateTime(2026, 12, 15, 19),
      updatedAt: DateTime(2026, 12, 15, 19),
    );

    test('dinner logged at 19:00 returns snack', () {
      expect(
        resolveNextMealType(
          localNow: DateTime(2026, 12, 15, 19, 0),
          today: today,
          meals: [mealOn('2026-12-15', MealType.dinner)],
        ),
        MealType.snack,
      );
    });

    test('only another meal type logged keeps dinner', () {
      expect(
        resolveNextMealType(
          localNow: DateTime(2026, 12, 15, 19, 0),
          today: today,
          meals: [mealOn('2026-12-15', MealType.lunch)],
        ),
        MealType.dinner,
      );
    });

    test('yesterday dinner does not count today', () {
      expect(
        resolveNextMealType(
          localNow: DateTime(2026, 12, 15, 19, 0),
          today: today,
          meals: [mealOn('2026-12-14', MealType.dinner)],
        ),
        MealType.dinner,
      );
    });

    test('past midnight uses the new day', () {
      expect(
        resolveNextMealType(
          localNow: DateTime(2026, 12, 16, 0, 5),
          today: DateTime(2026, 12, 16),
          meals: [mealOn('2026-12-15', MealType.breakfast)],
        ),
        MealType.breakfast,
      );
    });

    test('null meals (loading or failed) keeps time-of-day type', () {
      expect(
        resolveNextMealType(
          localNow: DateTime(2026, 12, 15, 19, 0),
          today: today,
          meals: null,
        ),
        MealType.dinner,
      );
    });
  });

  group('Workout slot recovery hint', () {
    final push = _routine('r1', 'Push Day A', [
      MuscleGroup.chest,
      MuscleGroup.shoulders,
      MuscleGroup.triceps,
    ]);

    test('returns base count when recovery is null or unestimated', () {
      expect(
        formatWorkoutRecoveryHint(routine: push, recovery: null),
        '3 exercises',
      );
      expect(
        formatWorkoutRecoveryHint(
          routine: push,
          recovery: [
            _rec(MuscleGroup.chest, 100),
            _rec(MuscleGroup.shoulders, 100),
            _rec(MuscleGroup.triceps, 100),
          ],
        ),
        '3 exercises',
      );
    });

    test('says all muscles ready when all estimated routine muscles > 80%', () {
      final t = DateTime.utc(2026, 12, 12, 10);
      expect(
        formatWorkoutRecoveryHint(
          routine: push,
          recovery: [
            _rec(MuscleGroup.chest, 92, lastTrainedAt: t),
            _rec(MuscleGroup.shoulders, 85, lastTrainedAt: t),
            _rec(MuscleGroup.triceps, 100),
          ],
        ),
        '3 exercises, all muscles ready',
      );
    });

    test('names least recovered non-ready muscle', () {
      final t = DateTime.utc(2026, 12, 14, 10);
      expect(
        formatWorkoutRecoveryHint(
          routine: push,
          recovery: [
            _rec(MuscleGroup.chest, 47.4, lastTrainedAt: t),
            _rec(MuscleGroup.shoulders, 65.0, lastTrainedAt: t),
            _rec(MuscleGroup.triceps, 95.0, lastTrainedAt: t),
          ],
        ),
        '3 exercises, chest is 47% recovered',
      );
    });
  });

  group('Next meal subtitle', () {
    test('handles under, over, cardio budget, and no targets', () {
      expect(
        formatNextMealSubtitle(_summary(eatenCal: 1460, eatenPro: 118)),
        '640 kcal and 62 g protein left',
      );
      expect(
        formatNextMealSubtitle(
          _summary(
            eatenCal: 1460,
            eatenPro: 118,
            cardioAdds: true,
            cardioKcal: 140,
          ),
        ),
        '780 kcal and 62 g protein left',
      );
      expect(
        formatNextMealSubtitle(_summary(eatenCal: 2220, eatenPro: 118)),
        '120 kcal over, 62 g protein left',
      );
      expect(
        formatNextMealSubtitle(_summary(eatenCal: 1460, eatenPro: 192)),
        '640 kcal left, 12 g protein over',
      );
      expect(
        formatNextMealSubtitle(_summary(eatenCal: 2220, eatenPro: 192)),
        '120 kcal and 12 g protein over',
      );
      expect(formatNextMealSubtitle(_summary(calTarget: null)), isNull);
    });
  });

  group('Next steps row', () {
    test('formats logged under goal, reached, no goal, and empty states', () {
      final under = buildTodayStepsNext(
        today: today,
        steps: [
          StepDay(
            id: 's1',
            userId: 'u',
            stepCount: 6240,
            date: '2026-12-15',
            createdAt: DateTime.utc(2026, 12, 15),
            updatedAt: DateTime.utc(2026, 12, 15),
          ),
        ],
        stepGoal: 10000,
      );
      expect(under.title, '6,240 steps');
      expect(under.subtitle, '3,760 to your goal of 10,000');
      expect(under.progress, closeTo(0.624, 0.001));

      final reached = buildTodayStepsNext(
        today: today,
        steps: [
          StepDay(
            id: 's1',
            userId: 'u',
            stepCount: 10500,
            date: '2026-12-15',
            createdAt: DateTime.utc(2026, 12, 15),
            updatedAt: DateTime.utc(2026, 12, 15),
          ),
        ],
        stepGoal: 10000,
      );
      expect(reached.title, '10,500 steps');
      expect(reached.subtitle, 'Goal of 10,000 reached');
      expect(reached.progress, 1.0);

      final noGoal = buildTodayStepsNext(
        today: today,
        steps: [
          StepDay(
            id: 's1',
            userId: 'u',
            stepCount: 4000,
            date: '2026-12-15',
            createdAt: DateTime.utc(2026, 12, 15),
            updatedAt: DateTime.utc(2026, 12, 15),
          ),
        ],
        stepGoal: null,
      );
      expect(noGoal.title, '4,000 steps');
      expect(noGoal.subtitle, isNull);
      expect(noGoal.progress, isNull);

      final emptyWithGoal = buildTodayStepsNext(
        today: today,
        steps: const [],
        stepGoal: 10000,
      );
      expect(emptyWithGoal.title, 'Steps');
      expect(emptyWithGoal.subtitle, 'Goal 10,000');
      expect(emptyWithGoal.progress, isNull);

      final emptyNoGoal = buildTodayStepsNext(
        today: today,
        steps: const [],
        stepGoal: null,
      );
      expect(emptyNoGoal.title, 'Steps');
      expect(emptyNoGoal.subtitle, isNull);
    });
  });

  group('Next weigh-in row', () {
    test('hidden when today has an entry, shows last otherwise', () {
      expect(
        buildTodayWeighInNext(
          today: today,
          history: [
            WeightLogEntry(
              id: 'w1',
              weightKg: 82.4,
              date: today,
              createdAt: DateTime.utc(2026, 12, 15, 7, 10),
              updatedAt: DateTime.utc(2026, 12, 15, 7, 10),
            ),
          ],
          latest: null,
        ),
        isNull,
      );

      final showYesterday = buildTodayWeighInNext(
        today: today,
        history: [
          WeightLogEntry(
            id: 'w1',
            weightKg: 82.4,
            date: yesterday,
            createdAt: DateTime.utc(2026, 12, 14, 7, 10),
            updatedAt: DateTime.utc(2026, 12, 14, 7, 10),
          ),
        ],
        latest: null,
      );
      expect(showYesterday?.subtitle, 'Last: 82.4 kg yesterday');

      final neverWeighed = buildTodayWeighInNext(
        today: today,
        history: const [],
        latest: null,
      );
      expect(neverWeighed?.subtitle, isNull);
    });
  });

  group('Next workout row', () {
    final push = _routine('r1', 'Push Day A', [MuscleGroup.chest]);
    final pull = _routine('r2', 'Pull Day A', [MuscleGroup.back]);

    test('returns resume when active session exists', () {
      final active = WorkoutSession(
        id: 'w-act',
        routineId: 'r1',
        startTime: DateTime.utc(2026, 12, 15, 9),
        status: 'in_progress',
        localDate: '2026-12-15',
      );
      final data = buildTodayWorkoutNext(
        today: today,
        routines: [push, pull],
        history: const [],
        activeSession: active,
        recovery: null,
      );
      expect(data?.kind, TodayWorkoutNextKind.resume);
      expect(data?.title, 'Push Day A');
    });

    test('returns null when workout completed today', () {
      final done = WorkoutSession(
        id: 'w-done',
        routineId: 'r1',
        startTime: DateTime.utc(2026, 12, 15, 9),
        endTime: DateTime.utc(2026, 12, 15, 10),
        status: 'completed',
        localDate: '2026-12-15',
      );
      final data = buildTodayWorkoutNext(
        today: today,
        routines: [push, pull],
        history: [done],
        activeSession: null,
        recovery: null,
      );
      expect(data, isNull);
    });

    test('picks next routine and handles empty routines', () {
      final prev = WorkoutSession(
        id: 'w-prev',
        routineId: 'r1',
        startTime: DateTime.utc(2026, 12, 13, 9),
        endTime: DateTime.utc(2026, 12, 13, 10),
        status: 'completed',
        localDate: '2026-12-13',
      );
      final next = buildTodayWorkoutNext(
        today: today,
        routines: [push, pull],
        history: [prev],
        activeSession: null,
        recovery: null,
      );
      expect(next?.kind, TodayWorkoutNextKind.start);
      expect(next?.routine?.id, 'r2');

      final empty = buildTodayWorkoutNext(
        today: today,
        routines: const [],
        history: const [],
        activeSession: null,
        recovery: null,
      );
      expect(empty?.kind, TodayWorkoutNextKind.buildRoutine);
    });
  });

  group('buildTodayLoggedItems', () {
    test('sorts by local time with timeless cardio last', () {
      final trend = WeightTrend(
        points: [
          WeightTrendPoint(date: today, weightKg: 82.4, trendKg: 82.7),
          WeightTrendPoint(date: yesterday, weightKg: 82.6, trendKg: 82.9),
        ],
        trendKg: 82.7,
        latestWeightKg: 82.4,
        latestDate: today,
        stale: false,
        weeklyRateKg: -0.5,
        changes: const [],
        targetReached: false,
        projection: const WeightProjection(),
      );
      final items = buildTodayLoggedItems(
        selectedDay: today,
        today: today,
        weightHistory: [
          WeightLogEntry(
            id: 'w1',
            weightKg: 82.4,
            date: today,
            createdAt: DateTime(2026, 12, 15, 7, 10),
            updatedAt: DateTime(2026, 12, 15, 7, 10),
          ),
        ],
        weightTrend: trend,
        meals: [
          Meal(
            id: 'm1',
            userId: 'u',
            name: 'Oats, whey, banana',
            calories: 520,
            proteinG: 42,
            mealType: MealType.breakfast,
            date: '2026-12-15',
            source: MealSource.photo,
            loggedAt: DateTime(2026, 12, 15, 8, 5),
            createdAt: DateTime(2026, 12, 15, 8, 5),
            updatedAt: DateTime(2026, 12, 15, 8, 5),
          ),
          Meal(
            id: 'm2',
            userId: 'u',
            name: 'Apple',
            calories: 95,
            date: '2026-12-15',
            source: MealSource.manual,
            loggedAt: null,
            createdAt: DateTime(2026, 12, 15, 11, 0),
            updatedAt: DateTime(2026, 12, 15, 11, 0),
          ),
        ],
        workouts: [
          WorkoutSession(
            id: 'wo-done',
            routineName: 'Push Day A',
            startTime: DateTime(2026, 12, 15, 17, 30),
            endTime: DateTime(2026, 12, 15, 18, 22),
            status: 'completed',
            localDate: '2026-12-15',
            durationMinutes: 52,
          ),
          WorkoutSession(
            id: 'wo-open',
            routineName: 'Ignored',
            startTime: DateTime(2026, 12, 15, 18, 0),
            status: 'in_progress',
            localDate: '2026-12-15',
          ),
        ],
        workoutDetails: {
          'wo-done': WorkoutDetail(
            id: 'wo-done',
            routineName: 'Push Day A',
            startTime: DateTime(2026, 12, 15, 17, 30),
            endTime: DateTime(2026, 12, 15, 18, 22),
            status: 'completed',
            localDate: '2026-12-15',
            durationMinutes: 52,
            effort: 7,
            sets: [
              for (var i = 0; i < 3; i++)
                WorkoutDetailSet(
                  id: 's$i',
                  exerciseId: 'ex1',
                  exerciseName: 'Bench',
                  setNumber: i + 1,
                  reps: 8,
                  weightKg: 80,
                ),
            ],
          ),
        },
        cardioSessions: [
          CardioSession(
            id: 'c-other-day',
            userId: 'u',
            activityType: CardioType.running,
            intensity: CardioIntensity.moderate,
            durationMinutes: 30,
            distanceKm: 5.0,
            caloriesBurned: 320,
            date: '2026-12-15',
            createdAt: DateTime(2026, 12, 16, 9, 0),
            updatedAt: DateTime(2026, 12, 16, 9, 0),
          ),
          CardioSession(
            id: 'c-same-day',
            userId: 'u',
            activityType: CardioType.cycling,
            durationMinutes: 20,
            date: '2026-12-15',
            createdAt: DateTime(2026, 12, 15, 12, 15),
            updatedAt: DateTime(2026, 12, 15, 12, 15),
          ),
        ],
      );

      expect(items.length, 6);
      expect(items[0].title, '82.4 kg');
      expect(items[0].subtitle, 'Trend 82.7, down 0.5 kg a week');
      expect(items[1].title, 'Breakfast, 520 kcal');
      expect(items[1].subtitle, 'Oats, whey, banana, 42 g protein');
      expect(items[1].isEstimate, isTrue);
      expect(items[2].title, 'Meal, 95 kcal');
      expect(items[2].subtitle, 'Apple');
      expect(items[2].isEstimate, isFalse);
      expect(items[3].title, 'Cycling, 20 min');
      expect(items[3].time, DateTime(2026, 12, 15, 12, 15));
      expect(items[4].title, 'Push Day A');
      expect(items[4].subtitle, '3 sets, 52 min, effort 7');
      expect(items[5].title, 'Running, 30 min');
      expect(items[5].subtitle, 'Moderate, 5 km, 320 kcal');
      expect(items[5].time, isNull);
    });

    test('past day weigh-in shows that day trend point only', () {
      final trend = WeightTrend(
        points: [
          WeightTrendPoint(date: today, weightKg: 82.4, trendKg: 82.7),
          WeightTrendPoint(date: yesterday, weightKg: 82.6, trendKg: 82.9),
        ],
        trendKg: 82.7,
        latestWeightKg: 82.4,
        latestDate: today,
        stale: false,
        weeklyRateKg: -0.5,
        changes: const [],
        targetReached: false,
        projection: const WeightProjection(),
      );
      final items = buildTodayLoggedItems(
        selectedDay: yesterday,
        today: today,
        weightHistory: [
          WeightLogEntry(
            id: 'w0',
            weightKg: 82.6,
            date: yesterday,
            createdAt: DateTime(2026, 12, 14, 7, 15),
            updatedAt: DateTime(2026, 12, 14, 7, 15),
          ),
        ],
        weightTrend: trend,
        meals: const [],
        workouts: const [],
        workoutDetails: const {},
        cardioSessions: const [],
      );
      expect(items.single.subtitle, 'Trend 82.9');
    });
  });

  group('Weight sheet day helpers', () {
    test('shouldUpdateProfileWeight checks date and latest fetch failure', () {
      final newer = WeightLogEntry(
        id: 'w-new',
        weightKg: 82.4,
        date: today,
        createdAt: DateTime(2026, 12, 15, 7, 0),
        updatedAt: DateTime(2026, 12, 15, 7, 0),
      );
      expect(
        shouldUpdateProfileWeight(
          savedDay: yesterday,
          today: today,
          latest: newer,
        ),
        isFalse,
      );
      expect(
        shouldUpdateProfileWeight(savedDay: today, today: today, latest: newer),
        isTrue,
      );
      expect(
        shouldUpdateProfileWeight(
          savedDay: yesterday,
          today: today,
          latest: WeightLogEntry(
            id: 'w-old',
            weightKg: 83.0,
            date: DateTime(2026, 12, 12),
            createdAt: DateTime(2026, 12, 12, 7, 0),
            updatedAt: DateTime(2026, 12, 12, 7, 0),
          ),
        ),
        isTrue,
      );
      expect(
        shouldUpdateProfileWeight(
          savedDay: yesterday,
          today: today,
          latest: null,
        ),
        isTrue,
      );
      expect(
        shouldUpdateProfileWeight(
          savedDay: yesterday,
          today: today,
          latest: null,
          latestFetchFailed: true,
        ),
        isFalse,
      );
      expect(
        shouldUpdateProfileWeight(
          savedDay: today,
          today: today,
          latest: null,
          latestFetchFailed: true,
        ),
        isTrue,
      );
    });

    test('resolveWeightSheetPrefill uses target day else latest before it', () {
      final history = [
        WeightLogEntry(
          id: 'w3',
          weightKg: 82.4,
          date: DateTime(2026, 12, 15),
          createdAt: DateTime(2026, 12, 15, 7),
          updatedAt: DateTime(2026, 12, 15, 7),
        ),
        WeightLogEntry(
          id: 'w2',
          weightKg: 82.8,
          date: DateTime(2026, 12, 13),
          createdAt: DateTime(2026, 12, 13, 7),
          updatedAt: DateTime(2026, 12, 13, 7),
        ),
        WeightLogEntry(
          id: 'w1',
          weightKg: 83.5,
          date: DateTime(2026, 12, 10),
          createdAt: DateTime(2026, 12, 10, 7),
          updatedAt: DateTime(2026, 12, 10, 7),
        ),
      ];
      expect(
        resolveWeightSheetPrefill(
          targetDay: DateTime(2026, 12, 13),
          history: history,
          trend: null,
          latest: history.first,
          profile: const Profile(weightKg: 80.0),
        ),
        82.8,
      );
      expect(
        resolveWeightSheetPrefill(
          targetDay: DateTime(2026, 12, 12),
          history: history,
          trend: null,
          latest: history.first,
          profile: const Profile(weightKg: 80.0),
        ),
        83.5,
      );
    });
  });
}
