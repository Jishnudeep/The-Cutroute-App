// Screen-reader behaviour, checked through the semantics tree only. Nothing
// here was heard on a real device with TalkBack or VoiceOver.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/cardio/cardio_repository.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/reviews/review_models.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/reviews/review_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/calendar_strip.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/ai_reviews_hub_screen.dart';
import 'package:cutroute/screens/cardio_session_form_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/daily_targets_screen.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/review_detail_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import 'package:cutroute/screens/your_details_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockMealRepository extends Mock implements MealRepository {}

class _MockCardioRepository extends Mock implements CardioRepository {}

class _MockReviewRepository extends Mock implements ReviewRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

class _SilentAuthRepository implements AuthRepository {
  @override
  TokenStore get tokenStore => InMemoryTokenStore();
  @override
  Future<void> signIn(String email, String password) async {}
  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const ConfirmationRequired(email: 'a@example.com');
  @override
  Future<void> signOut() async {}
  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;
}

/// The text a screen reader would say for the field's node.
String _labelOf(WidgetTester tester, Finder field) =>
    tester.getSemantics(field).label;

Routine _routine(int exercises) => Routine(
  id: 'r',
  name: 'Push Day',
  exercises: [
    for (var i = 0; i < exercises; i++)
      RoutineExercise(
        id: 're-$i',
        exerciseId: 'ex-$i',
        name: i == 2 ? 'Bench press' : 'Lift $i',
        muscleGroup: MuscleGroup.chest,
        sortOrder: i + 1,
        targetSets: i == 2 ? 3 : 4,
        targetRepsMin: 8,
        startWeightKg: 40,
      ),
  ],
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  late _MockWorkoutRepository workoutRepo;
  late _MockRoutineRepository routineRepo;
  late _MockMealRepository mealRepo;
  late _MockCardioRepository cardioRepo;

  setUp(() {
    workoutRepo = _MockWorkoutRepository();
    routineRepo = _MockRoutineRepository();
    mealRepo = _MockMealRepository();
    cardioRepo = _MockCardioRepository();
    when(() => cardioRepo.listSessions(days: any(named: 'days'))).thenAnswer(
      (_) async => [
        CardioSession(
          id: 'cs1',
          userId: 'u1',
          activityType: CardioType.running,
          intensity: CardioIntensity.moderate,
          durationMinutes: 30,
          date: '2026-12-08',
          createdAt: DateTime.utc(2026, 12, 8, 9),
          updatedAt: DateTime.utc(2026, 12, 8, 9),
        ),
      ],
    );
    when(() => cardioRepo.listSteps(days: any(named: 'days'))).thenAnswer(
      (_) async => [
        StepDay(
          id: 'st1',
          userId: 'u1',
          stepCount: 8420,
          date: '2026-12-08',
          createdAt: DateTime.utc(2026, 12, 8, 9),
          updatedAt: DateTime.utc(2026, 12, 8, 9),
        ),
      ],
    );
    when(() => mealRepo.listForDate(any())).thenAnswer(
      (_) async => [
        Meal(
          id: 'm1',
          userId: 'u1',
          name: 'Oats',
          calories: 350,
          proteinG: 20,
          carbsG: 45,
          fatG: 8,
          mealType: MealType.breakfast,
          date: '2026-12-14',
          source: MealSource.manual,
          createdAt: DateTime.utc(2026, 12, 14),
          updatedAt: DateTime.utc(2026, 12, 14),
        ),
      ],
    );
    when(() => mealRepo.summaryForDate(any())).thenAnswer(
      (_) async => const DailySummary(
        date: '2026-12-14',
        targets: null,
        consumed: MealConsumed(
          calories: 350,
          proteinG: 20,
          carbsG: 45,
          fatG: 8,
          fiberG: 0,
        ),
      ),
    );
    when(
      () => mealRepo.recent(limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => workoutRepo.active()).thenAnswer((_) async => null);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.previous(any())).thenAnswer((_) async => null);
    when(() => workoutRepo.recovery()).thenAnswer((_) async => []);
    when(() => routineRepo.list()).thenAnswer((_) async => [_routine(3)]);
    when(
      () => routineRepo.searchExercises(any()),
    ).thenAnswer((_) async => const []);
    when(
      () => workoutRepo.start(
        clientId: any(named: 'clientId'),
        routineId: any(named: 'routineId'),
      ),
    ).thenAnswer(
      (_) async => WorkoutSession(
        id: 's',
        routineId: 'r',
        startTime: DateTime.now(),
        status: 'in_progress',
        localDate: '2026-12-12',
      ),
    );
    when(() => workoutRepo.logSet(any(), any())).thenAnswer(
      (_) async => const LoggedSet(
        clientId: 'c',
        exerciseId: 'ex-0',
        setNumber: 1,
        weightKg: 40,
        reps: 8,
      ),
    );
  });

  group('text fields have a name a screen reader says', () {
    testWidgets('sign-in email and password', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        const SignInScreen(),
        overrides: [
          authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
        ],
      );
      final fields = find.byType(TextField);
      expect(_labelOf(tester, fields.at(0)), contains('Email'));
      expect(_labelOf(tester, fields.at(1)), contains('Password'));
      handle.dispose();
    });

    testWidgets('sign-up email, password and confirm password', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        const SignUpScreen(),
        overrides: [
          authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
        ],
      );
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(3));
      expect(_labelOf(tester, fields.at(0)), contains('Email'));
      expect(_labelOf(tester, fields.at(1)), contains('Password'));
      expect(_labelOf(tester, fields.at(2)), contains('Confirm Password'));
      handle.dispose();
    });

    testWidgets('routine name, notes, number fields and exercise search', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      when(() => routineRepo.searchExercises(any())).thenAnswer(
        (_) async => const [
          Exercise(
            id: 'ex-1',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
          ),
        ],
      );
      await pumpAtScale(
        tester,
        const RoutineEditorScreen(),
        overrides: [routineRepositoryProvider.overrideWithValue(routineRepo)],
      );
      expect(
        _labelOf(tester, find.byType(TextField).at(0)),
        contains('Routine name'),
      );
      expect(_labelOf(tester, find.byType(TextField).at(1)), contains('Notes'));

      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      expect(
        _labelOf(tester, find.byType(TextField).last),
        contains('Search or type an exercise name'),
      );
      await tester.tap(find.text('Bench Press'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      expect(_labelOf(tester, fields.at(2)), contains('Sets for Bench Press'));
      expect(
        _labelOf(tester, fields.at(3)),
        contains('Minimum reps for Bench Press'),
      );
      expect(
        _labelOf(tester, fields.at(4)),
        contains('Maximum reps for Bench Press'),
      );
      expect(
        _labelOf(tester, fields.at(5)),
        contains('Starting weight in kilograms for Bench Press'),
      );
      handle.dispose();
    });

    testWidgets('rating notes and the stepper edit dialog', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        WorkoutFeedbackScreen(
          finishResult: FinishResult(
            session: WorkoutSession(
              id: 's',
              startTime: DateTime.now(),
              status: 'completed',
              localDate: '2026-12-12',
            ),
            setsLogged: 3,
            durationMinutes: 20,
            muscleGroups: const [MuscleGroup.chest],
          ),
        ),
        height: 1600,
        overrides: [workoutRepositoryProvider.overrideWithValue(workoutRepo)],
      );
      await tester.pumpAndSettle();
      expect(
        _labelOf(tester, find.byType(TextField)),
        contains('Private notes'),
      );
      handle.dispose();
    });

    testWidgets('the stepper edit dialog field is named', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        Scaffold(
          body: NumberStepper(
            label: 'Weight',
            value: 62.5,
            unit: 'kg',
            step: 2.5,
            onChanged: (_) {},
          ),
        ),
      );
      await tester.tap(find.text('62.5'));
      await tester.pumpAndSettle();
      expect(_labelOf(tester, find.byType(TextField)), contains('Weight'));
      handle.dispose();
    });

    testWidgets('a sign-in field error is announced (live region)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        const SignInScreen(),
        overrides: [
          authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
        ],
      );
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      // The error under the field is a live region, so a screen reader says
      // it when it appears without the user hunting for it.
      final live = find.semantics.byPredicate((n) {
        final data = n.getSemanticsData();
        return data.flagsCollection.isLiveRegion &&
            data.label.contains('Enter your email');
      });
      final announced = live.evaluate().isNotEmpty;
      expect(announced, isTrue);
      handle.dispose();
    });
  });

  group('icon buttons have a tooltip (name for a screen reader)', () {
    void expectEveryIconButtonHasTooltip(WidgetTester tester, String screen) {
      final buttons = find.byType(IconButton);
      for (final element in buttons.evaluate()) {
        final b = element.widget as IconButton;
        expect(
          b.tooltip,
          isNotNull,
          reason: '$screen has an IconButton without a tooltip: ${b.icon}',
        );
        expect(b.tooltip, isNotEmpty);
      }
    }

    testWidgets('sign-in and sign-up (including the password toggle)', (
      tester,
    ) async {
      for (final screen in [const SignInScreen(), const SignUpScreen()]) {
        await pumpAtScale(
          tester,
          screen,
          overrides: [
            authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
          ],
        );
        await tester.pumpAndSettle();
        expect(find.byType(IconButton), findsWidgets);
        expectEveryIconButtonHasTooltip(tester, screen.runtimeType.toString());
      }
    });

    testWidgets('workouts home, recovery, rating and the routine editor', (
      tester,
    ) async {
      final overrides = [
        workoutRepositoryProvider.overrideWithValue(workoutRepo),
        routineRepositoryProvider.overrideWithValue(routineRepo),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      ];
      final screens = <String, Widget>{
        'WorkoutsRoutinesScreen': const WorkoutsRoutinesScreen(),
        'MuscleRecoveryScreen': const MuscleRecoveryScreen(),
        'RoutineEditorScreen': const RoutineEditorScreen(),
        'WorkoutFeedbackScreen': WorkoutFeedbackScreen(
          finishResult: FinishResult(
            session: WorkoutSession(
              id: 's',
              startTime: DateTime.now(),
              status: 'completed',
              localDate: '2026-12-12',
            ),
            setsLogged: 3,
            durationMinutes: 20,
            muscleGroups: const [MuscleGroup.chest],
          ),
        ),
      };
      for (final entry in screens.entries) {
        await pumpAtScale(tester, entry.value, overrides: overrides);
        await tester.pumpAndSettle();
        expectEveryIconButtonHasTooltip(tester, entry.key);
      }
    });

    testWidgets('the editor with an exercise (delete) and the active workout', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(_routine(3));
      await pumpAtScale(
        tester,
        const ActiveWorkoutScreen(),
        container: container,
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Overview'), findsOneWidget);
      expectEveryIconButtonHasTooltip(tester, 'ActiveWorkoutScreen');
      await tester.tap(find.text('Log set 1'));
      await tester.pumpAndSettle();
      expectEveryIconButtonHasTooltip(tester, 'ActiveWorkoutScreen (resting)');
      container.read(activeWorkoutControllerProvider.notifier).skipRest();
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('NumberStepper is one adjustable control', () {
    testWidgets('value, increase and decrease for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final changes = <num>[];
      await pumpAtScale(
        tester,
        Scaffold(
          body: NumberStepper(
            label: 'Weight',
            value: 62.5,
            unit: 'kg',
            spokenUnit: 'kilograms',
            step: 2.5,
            onChanged: changes.add,
          ),
        ),
      );

      final node = tester.getSemantics(find.byType(NumberStepper));
      final data = node.getSemanticsData();
      expect(data.label, 'Weight');
      expect(data.value, '62.5 kilograms');
      expect(data.increasedValue, '65.0 kilograms');
      expect(data.decreasedValue, '60.0 kilograms');
      expect(data.hasAction(SemanticsAction.increase), isTrue);
      expect(data.hasAction(SemanticsAction.decrease), isTrue);

      tester.semantics.performAction(
        find.semantics.byLabel('Weight'),
        SemanticsAction.increase,
      );
      tester.semantics.performAction(
        find.semantics.byLabel('Weight'),
        SemanticsAction.decrease,
      );
      expect(changes, [65, 60]);

      // The + and - buttons are not separate items (nothing read twice).
      expect(find.bySemanticsLabel(RegExp('Increase')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Decrease')), findsNothing);
      handle.dispose();
    });

    testWidgets('no decrease action at the minimum', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        Scaffold(
          body: NumberStepper(
            label: 'Reps',
            value: 0,
            unit: 'reps',
            min: 0,
            max: 100,
            onChanged: (_) {},
          ),
        ),
      );
      final data = tester
          .getSemantics(find.byType(NumberStepper))
          .getSemanticsData();
      expect(data.hasAction(SemanticsAction.decrease), isFalse);
      expect(data.hasAction(SemanticsAction.increase), isTrue);
      handle.dispose();
    });

    testWidgets('the +/- buttons still work for fingers', (tester) async {
      final changes = <num>[];
      await pumpAtScale(
        tester,
        Scaffold(
          body: NumberStepper(
            label: 'Reps',
            value: 8,
            unit: 'reps',
            onChanged: changes.add,
            plusKey: const Key('plus'),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('plus')));
      expect(changes, [9]);
    });
  });

  group('state is said in words, not only shown', () {
    testWidgets('exercise chips and set dots on the active workout', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(_routine(6));
      container.read(activeWorkoutControllerProvider.notifier).jumpTo(2);
      await pumpAtScale(
        tester,
        const ActiveWorkoutScreen(),
        container: container,
        height: 900,
      );
      await tester.pumpAndSettle();

      // Chip 3 is the current one (Bench press, 3 sets target, none done).
      final chip3 = tester
          .getSemantics(find.byKey(const Key('exercise-chip-3')))
          .getSemanticsData();
      expect(chip3.label, 'Exercise 3 of 6: Bench press, 0 of 3 sets done');
      expect(chip3.flagsCollection.isSelected, Tristate.isTrue);
      final chip1 = tester
          .getSemantics(find.byKey(const Key('exercise-chip-1')))
          .getSemanticsData();
      expect(chip1.label, 'Exercise 1 of 6: Lift 0, 0 of 4 sets done');
      expect(chip1.flagsCollection.isSelected, isNot(Tristate.isTrue));

      expect(
        find.bySemanticsLabel(RegExp('Set 1, last time .*, current set')),
        findsOneWidget,
      );

      await tester.tap(find.text('Log set 1'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('Set 2, last time .*, current set')),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(find.byKey(const Key('exercise-chip-3')))
            .getSemanticsData()
            .label,
        'Exercise 3 of 6: Bench press, 1 of 3 sets done',
      );
      container.read(activeWorkoutControllerProvider.notifier).skipRest();
      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });

    testWidgets('calendar days say the day and whether there was a workout', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpAtScale(
        tester,
        Scaffold(
          body: WorkoutCalendarStrip(
            today: DateTime(2026, 12, 9),
            workoutDays: const {9, 10},
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Wednesday 9 December, workout done'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Thursday 10 December, workout done'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Tuesday 8 December, no workout'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('each body-map region has a text label', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => workoutRepo.recovery()).thenAnswer(
        (_) async => [
          for (final g in MuscleGroup.values)
            MuscleRecovery(
              muscleGroup: g,
              recoveryPct: g == MuscleGroup.chest ? 35.0 : 90.0,
              baseRecoveryHours: 48,
              effectiveRecoveryHours: 48,
              lastTrainedAt: g == MuscleGroup.quads
                  ? null
                  : DateTime.now().subtract(const Duration(hours: 10)),
            ),
        ],
      );
      when(
        () => workoutRepo.history(days: any(named: 'days')),
      ).thenAnswer((_) async => []);
      await pumpAtScale(
        tester,
        const MuscleRecoveryScreen(),
        height: 1400,
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
        ],
      );
      await tester.pumpAndSettle();

      expect(
        find.semantics.byLabel('Chest, 35 percent recovered'),
        findsNWidgets(2),
      );
      expect(
        find.semantics.byLabel('Lats, 90 percent recovered'),
        findsNWidgets(2),
      );
      expect(
        find.semantics.byLabel('Quads, no estimate yet'),
        findsNWidgets(2),
      );
      handle.dispose();
    });

    testWidgets(
      'nutrition day view and meal form expose field names, tooltips and selected type',
      (tester) async {
        final handle = tester.ensureSemantics();
        final fixedNow = DateTime(2026, 12, 14, 9, 0);

        await pumpAtScale(
          tester,
          const NutritionTrackingScreen(),
          overrides: [
            mealRepositoryProvider.overrideWithValue(mealRepo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        for (final element in find.byType(IconButton).evaluate()) {
          final b = element.widget as IconButton;
          expect(b.tooltip, isNotNull);
          expect(b.tooltip, isNotEmpty);
        }

        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          height: 1200,
          overrides: [
            mealRepositoryProvider.overrideWithValue(mealRepo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(6));
        expect(_labelOf(tester, fields.at(0)), contains('What did you eat?'));
        expect(_labelOf(tester, fields.at(1)), contains('Calories'));
        expect(_labelOf(tester, fields.at(2)), contains('Protein'));
        expect(_labelOf(tester, fields.at(3)), contains('Carbs'));
        expect(_labelOf(tester, fields.at(4)), contains('Fat'));
        expect(_labelOf(tester, fields.at(5)), contains('Fiber (optional)'));

        final breakfast = tester
            .getSemantics(find.byKey(const Key('meal-type-breakfast')))
            .getSemanticsData();
        expect(breakfast.flagsCollection.isSelected, Tristate.isTrue);
        final dinner = tester
            .getSemantics(find.byKey(const Key('meal-type-dinner')))
            .getSemanticsData();
        expect(dinner.flagsCollection.isSelected, isNot(Tristate.isTrue));

        expect(find.bySemanticsLabel('Take a photo'), findsOneWidget);
        expect(find.bySemanticsLabel('Choose a photo'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Estimate from this description'),
          findsOneWidget,
        );

        // Live regions on MealFormScreen errors
        await tester.ensureVisible(find.text('Save meal'));
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();
        final mealNameErrorLive = find.semantics.byPredicate((n) {
          final data = n.getSemanticsData();
          return data.flagsCollection.isLiveRegion &&
              data.label.contains('Enter what you ate.');
        });
        expect(mealNameErrorLive.evaluate().isNotEmpty, isTrue);

        // Live region on NutritionTrackingScreen load error
        when(() => mealRepo.listForDate(any())).thenThrow(Exception('boom'));
        await pumpAtScale(
          tester,
          const NutritionTrackingScreen(),
          overrides: [
            mealRepositoryProvider.overrideWithValue(mealRepo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();
        final nutritionLoadErrorLive = find.semantics.byPredicate((n) {
          final data = n.getSemanticsData();
          return data.flagsCollection.isLiveRegion &&
              data.label.contains('Something went wrong');
        });
        expect(nutritionLoadErrorLive.evaluate().isNotEmpty, isTrue);

        handle.dispose();
      },
    );

    testWidgets(
      'cardio tab, steps sheet and session form expose readable day labels, tooltips, field names and live error regions',
      (tester) async {
        final handle = tester.ensureSemantics();
        final fixedNow = DateTime(2026, 12, 14, 9, 0);

        await pumpAtScale(
          tester,
          const CardioTrackingScreen(),
          height: 1200,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(cardioRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Tuesday 8 December: 30 minutes, 8,420 steps'),
          findsOneWidget,
        );
        for (final element in find.byType(IconButton).evaluate()) {
          final b = element.widget as IconButton;
          expect(b.tooltip, isNotNull);
          expect(b.tooltip, isNotEmpty);
        }

        await tester.tap(find.text('Add steps'));
        await tester.pumpAndSettle();
        expect(
          _labelOf(tester, find.byType(TextField).last),
          contains('Steps'),
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        final stepsErrorLive = find.semantics.byPredicate((n) {
          final data = n.getSemanticsData();
          return data.flagsCollection.isLiveRegion &&
              data.label.contains('Enter steps from 0 to 100,000.');
        });
        expect(stepsErrorLive.evaluate().isNotEmpty, isTrue);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await pumpAtScale(
          tester,
          const CardioSessionFormScreen(),
          height: 1400,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(cardioRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        for (final element in find.byType(IconButton).evaluate()) {
          final b = element.widget as IconButton;
          expect(b.tooltip, isNotNull);
          expect(b.tooltip, isNotEmpty);
        }

        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(3));
        expect(_labelOf(tester, fields.at(0)), contains('Minutes'));
        expect(_labelOf(tester, fields.at(1)), contains('Distance (optional)'));
        expect(
          _labelOf(tester, fields.at(2)),
          contains('Calories burned (optional)'),
        );

        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        for (final msg in [
          'Choose an activity.',
          'Choose an intensity.',
          'Enter minutes from 1 to 600.',
        ]) {
          final live = find.semantics.byPredicate((n) {
            final data = n.getSemanticsData();
            return data.flagsCollection.isLiveRegion &&
                data.label.contains(msg);
          });
          expect(
            live.evaluate().isNotEmpty,
            isTrue,
            reason: 'Expected live region for "$msg"',
          );
        }

        handle.dispose();
      },
    );

    testWidgets(
      'DailyTargetsScreen, ProfileScreen and YourDetailsScreen name fields and merge target metrics',
      (tester) async {
        final handle = tester.ensureSemantics();
        const profile = Profile(
          email: 'a@example.com',
          gender: Gender.male,
          age: 30,
          heightCm: 180,
          weightKg: 80,
          activityLevel: ProfileActivityLevel.moderatelyActive,
          goal: ProfileGoal.loseFat,
          maintenanceCalories: 2310,
          dailyCalorieTarget: 1810,
          dailyProteinTargetG: 160,
          dailyCarbsTargetG: 180,
          dailyFatTargetG: 50,
          floorApplied: false,
          onboardingCompleted: true,
        );
        final profileRepo = FakeProfileRepository(profile);

        await pumpAtScale(
          tester,
          const DailyTargetsScreen(initialProfile: profile),
          overrides: [
            authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
            profileRepositoryProvider.overrideWithValue(profileRepo),
          ],
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('1,810 kcal\nper day'), findsOneWidget);
        expect(find.bySemanticsLabel('Protein\n160 g'), findsOneWidget);

        await pumpAtScale(
          tester,
          const ProfileScreen(),
          overrides: [
            authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
            profileRepositoryProvider.overrideWithValue(profileRepo),
          ],
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('1,810 kcal\nper day'), findsOneWidget);

        await pumpAtScale(
          tester,
          const YourDetailsScreen(),
          height: 1600,
          overrides: [
            authRepositoryProvider.overrideWithValue(_SilentAuthRepository()),
            profileRepositoryProvider.overrideWithValue(profileRepo),
          ],
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(4));
        expect(_labelOf(tester, fields.at(0)), contains('Age'));
        expect(_labelOf(tester, fields.at(1)), contains('Height (cm)'));
        expect(_labelOf(tester, fields.at(2)), contains('Weight (kg)'));
        expect(_labelOf(tester, fields.at(3)), contains('Target weight (kg)'));

        handle.dispose();
      },
    );

    testWidgets(
      'AiReviewsHubScreen exposes row names, Last 30 days heading, and live notice',
      (tester) async {
        final handle = tester.ensureSemantics();
        final reviewRepo = _MockReviewRepository();
        final fixedNow = DateTime(2026, 12, 14, 12, 0);
        final sampleReview = Review(
          id: 'rev-1',
          reviewType: ReviewType.dailyWorkout,
          date: '2026-12-13',
          reviewText:
              'Good work.\n\nWhat went well\n• Steady lifts.\n\nTry next\n• Keep logging.',
          createdAt: DateTime.utc(2026, 12, 13, 18),
          updatedAt: DateTime.utc(2026, 12, 13, 18),
        );
        when(
          () => reviewRepo.list(days: 30),
        ).thenAnswer((_) async => [sampleReview]);
        when(() => reviewRepo.quota()).thenAnswer(
          (_) async => const ReviewQuota(dailyLimit: 10, remaining: 7),
        );
        when(
          () => reviewRepo.create(
            type: ReviewType.dailyWorkout,
            date: '2026-12-14',
            redo: false,
          ),
        ).thenThrow(
          const ApiException.validation(
            'No workouts logged today. Log one, then come back for a review.',
          ),
        );

        await pumpAtScale(
          tester,
          const AiReviewsHubScreen(),
          height: 1200,
          overrides: [
            reviewRepositoryProvider.overrideWithValue(reviewRepo),
            reviewsClockProvider.overrideWithValue(() => fixedNow),
            reviewConsentStoreProvider.overrideWithValue(
              InMemoryConsentStore(accepted: true),
            ),
          ],
        );
        await tester.pumpAndSettle();

        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isButton &&
                d.label.contains("Review today's workout") &&
                d.label.contains('Looks at the sets you logged') &&
                RegExp(
                      RegExp.escape("Review today's workout"),
                    ).allMatches(d.label).length ==
                    1;
          }),
          findsOneWidget,
        );
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isButton &&
                d.label.contains("Review today's meals") &&
                RegExp(
                      RegExp.escape("Review today's meals"),
                    ).allMatches(d.label).length ==
                    1;
          }),
          findsOneWidget,
        );
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isButton &&
                d.label.contains('Review this week') &&
                RegExp(
                      RegExp.escape('Review this week'),
                    ).allMatches(d.label).length ==
                    1;
          }),
          findsOneWidget,
        );
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isHeader && d.label == 'Last 30 days';
          }),
          findsOneWidget,
        );
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isButton &&
                d.label.contains('Workout review') &&
                d.label.contains('Yesterday') &&
                RegExp(
                      RegExp.escape('Workout review'),
                    ).allMatches(d.label).length ==
                    1;
          }),
          findsOneWidget,
        );

        // Live region announces when generating starts.
        final holdCreate = Completer<void>();
        when(
          () => reviewRepo.create(
            type: ReviewType.dailyMeal,
            date: '2026-12-14',
            redo: false,
          ),
        ).thenAnswer((_) async {
          await holdCreate.future;
          throw const ApiException.offline();
        });
        await tester.tap(find.text("Review today's meals"));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isLiveRegion &&
                d.label.contains(
                  'Writing your review. This can take up to 20 seconds.',
                );
          }),
          findsOneWidget,
        );
        holdCreate.complete();
        await tester.pumpAndSettle();

        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isLiveRegion &&
                d.label.contains('No workouts logged today.');
          }),
          findsOneWidget,
        );
        for (final element in find.byType(IconButton).evaluate()) {
          final b = element.widget as IconButton;
          expect(b.tooltip, isNotNull);
          expect(b.tooltip, isNotEmpty);
        }

        handle.dispose();
      },
    );

    testWidgets(
      'ReviewDetailScreen exposes section headings and IconButton tooltips',
      (tester) async {
        final handle = tester.ensureSemantics();
        final reviewRepo = _MockReviewRepository();
        final fixedNow = DateTime(2026, 12, 14, 12, 0);
        final sampleReview = Review(
          id: 'rev-1',
          reviewType: ReviewType.dailyWorkout,
          date: '2026-12-13',
          reviewText:
              'Good work.\n\nWhat went well\n• Steady lifts.\n\nTry next\n• Keep logging.',
          createdAt: DateTime.utc(2026, 12, 13, 18),
          updatedAt: DateTime.utc(2026, 12, 13, 18),
        );
        when(
          () => reviewRepo.list(days: 30),
        ).thenAnswer((_) async => [sampleReview]);
        when(() => reviewRepo.quota()).thenAnswer(
          (_) async => const ReviewQuota(dailyLimit: 10, remaining: 7),
        );

        await pumpAtScale(
          tester,
          ReviewDetailScreen(review: sampleReview),
          height: 1200,
          overrides: [
            reviewRepositoryProvider.overrideWithValue(reviewRepo),
            reviewsClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isHeader && d.label == 'What went well';
          }),
          findsOneWidget,
        );
        expect(
          find.semantics.byPredicate((n) {
            final d = n.getSemanticsData();
            return d.flagsCollection.isHeader && d.label == 'Try next';
          }),
          findsOneWidget,
        );
        for (final element in find.byType(IconButton).evaluate()) {
          final b = element.widget as IconButton;
          expect(b.tooltip, isNotNull);
          expect(b.tooltip, isNotEmpty);
        }

        handle.dispose();
      },
    );
  });
}
