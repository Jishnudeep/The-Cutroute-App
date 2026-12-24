import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import '../test_utils/fake_lift_repository.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

class FakeLoggedSet extends Fake implements LoggedSet {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeLoggedSet());
  });

  group('ActiveWorkoutScreen', () {
    late MockWorkoutRepository mockRepo;

    final testSession = WorkoutSession(
      id: 'sess-screen-1',
      routineId: 'rot-1',
      startTime: DateTime.now().subtract(const Duration(minutes: 5)),
      status: 'in_progress',
      localDate: '2026-10-23',
      sets: const [],
    );

    final exercises9 = List<RoutineExercise>.generate(
      9,
      (i) => RoutineExercise(
        id: 're-$i',
        exerciseId: 'ex-$i',
        name: 'Exercise ${i + 1}',
        muscleGroup: MuscleGroup.values[i % MuscleGroup.values.length],
        sortOrder: i + 1,
        targetSets: 3,
        targetRepsMin: 10,
        startWeightKg: 20.0 + i * 2.5,
      ),
    );

    final routine9 = Routine(
      id: 'rot-9',
      name: 'Full Body 9',
      exercises: exercises9,
    );

    setUp(() {
      mockRepo = MockWorkoutRepository();
      when(() => mockRepo.active()).thenAnswer((_) async => null);
      when(
        () => mockRepo.start(
          clientId: any(named: 'clientId'),
          routineId: any(named: 'routineId'),
        ),
      ).thenAnswer((_) async => testSession);
      for (var i = 0; i < 9; i++) {
        when(() => mockRepo.previous('ex-$i')).thenAnswer((_) async => null);
      }
      when(() => mockRepo.logSet(any(), any())).thenAnswer(
        (inv) async => LoggedSet(
          clientId: 'c-set',
          exerciseId: 'ex-0',
          setNumber: 1,
          weightKg: 20.0,
          reps: 10,
        ),
      );
    });

    testWidgets(
      'finds 56 dp "Log set 1" button, tapping + raises weight by 2.5, tapping Log set shows rest bar',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockRepo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(routine9);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: ActiveWorkoutScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Check for Log set 1 button
        final logButtonFinder = find.widgetWithText(
          ElevatedButton,
          'Log set 1',
        );
        expect(logButtonFinder, findsOneWidget);

        final buttonSize = tester.getSize(logButtonFinder);
        expect(buttonSize.height, greaterThanOrEqualTo(56.0));

        // Check initial weight text 20 (no trailing .0)
        expect(find.text('20'), findsOneWidget);

        // Tap + button on weight stepper
        final plusWeightFinder = find.byKey(const Key('stepper-weight-plus'));
        expect(plusWeightFinder, findsOneWidget);
        await tester.tap(plusWeightFinder);
        await tester.pumpAndSettle();

        // Now weight is 22.5
        expect(find.text('22.5'), findsOneWidget);

        // Tap "Log set 1"
        await tester.tap(logButtonFinder);
        await tester.pumpAndSettle();

        // Rest bar is visible
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);

        // Clean up timers before test concludes
        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'shows 9 chips in strip and FINISH opens confirmation sheet with true set count',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockRepo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(routine9);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: ActiveWorkoutScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Strip shows 9 exercise chips. Each chip is a 48 dp target, so at
        // 432 dp wide the strip is wider than the screen and scrolls
        // sideways; chips off screen are not built until scrolled into view.
        final strip = find.byType(ListView).first;
        for (var i = 1; i <= 9; i++) {
          final chip = find.byKey(Key('exercise-chip-$i'));
          await tester.scrollUntilVisible(
            chip,
            100,
            scrollable: find.descendant(
              of: strip,
              matching: find.byType(Scrollable),
            ),
          );
          expect(chip, findsOneWidget);
        }

        // Finish is the single way to end; there is no separate close button.
        expect(find.byKey(const Key('active-workout-close')), findsNothing);
        expect(find.text('Finish'), findsOneWidget);
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        // Confirmation sheet opens showing sets logged
        expect(find.textContaining('0 sets logged'), findsOneWidget);
        expect(find.text('Keep going'), findsOneWidget);
        expect(find.text('Discard workout'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('renders cleanly with textScaler 2.0 without overflow errors', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(mockRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(routine9);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
              child: ActiveWorkoutScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Expect no Flutter errors
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    });
  });
}
