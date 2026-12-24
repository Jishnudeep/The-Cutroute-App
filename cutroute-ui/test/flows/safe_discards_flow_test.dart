import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/core/widgets/kinetic_card.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workout_overview_sheet.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _MockRoutineRepo extends Mock implements RoutineRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

WorkoutSession _session(String id, {int sets = 3}) => WorkoutSession(
  id: id,
  routineId: 'r1',
  startTime: DateTime.now().subtract(const Duration(minutes: 10)),
  status: 'in_progress',
  localDate: '2026-12-12',
  sets: [
    for (var i = 1; i <= sets; i++)
      LoggedSet(
        clientId: 'c$i',
        exerciseId: 'ex1',
        setNumber: i,
        reps: 10,
        weightKg: 40,
      ),
  ],
);

const _routine = Routine(
  id: 'r1',
  name: 'Push Day',
  exercises: [
    RoutineExercise(
      id: 're1',
      exerciseId: 'ex1',
      name: 'Bench Press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 40,
    ),
  ],
);

FinishResult _finishResult(int sets) => FinishResult(
  session: _session('s1', sets: sets),
  setsLogged: sets,
  durationMinutes: 30,
  muscleGroups: const [MuscleGroup.chest],
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  late _MockWorkoutRepo workoutRepo;
  late _MockRoutineRepo routineRepo;

  setUp(() {
    workoutRepo = _MockWorkoutRepo();
    routineRepo = _MockRoutineRepo();
    when(() => routineRepo.list()).thenAnswer((_) async => [_routine]);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.previous(any())).thenAnswer((_) async => null);
  });

  group('Resume card Discard', () {
    Future<void> pumpHome(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            routineRepositoryProvider.overrideWithValue(routineRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
          child: MaterialApp(
            home: const WorkoutsRoutinesScreen(),
            routes: {
              '/active-workout': (_) =>
                  const Scaffold(body: Text('ACTIVE SCREEN')),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('needs a second tap, and Cancel keeps the workout', (
      tester,
    ) async {
      when(() => workoutRepo.active()).thenAnswer((_) async => _session('s1'));
      when(() => workoutRepo.discard('s1')).thenAnswer((_) async {});
      await pumpHome(tester);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this workout?'), findsOneWidget);
      expect(
        find.text("You have logged 3 sets. This can't be undone."),
        findsOneWidget,
      );
      verifyNever(() => workoutRepo.discard(any()));

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Resume workout'), findsOneWidget);
      verifyNever(() => workoutRepo.discard(any()));
    });

    testWidgets('confirming deletes once and clears the card', (tester) async {
      var discarded = false;
      when(
        () => workoutRepo.active(),
      ).thenAnswer((_) async => discarded ? null : _session('s1'));
      when(() => workoutRepo.discard('s1')).thenAnswer((_) async {
        discarded = true;
      });
      await pumpHome(tester);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();

      verify(() => workoutRepo.discard('s1')).called(1);
      expect(find.text('Resume workout'), findsNothing);
    });

    testWidgets('a failing discard shows the message and keeps the card', (
      tester,
    ) async {
      when(() => workoutRepo.active()).thenAnswer((_) async => _session('s1'));
      when(
        () => workoutRepo.discard('s1'),
      ).thenAnswer((_) async => throw const ApiException.offline());
      await pumpHome(tester);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();

      expect(find.text('Resume workout'), findsOneWidget);
      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(
        find.text(const ApiException.offline().userMessage),
        findsOneWidget,
      );
    });

    testWidgets('Discard sits outside the tappable card', (tester) async {
      when(() => workoutRepo.active()).thenAnswer((_) async => _session('s1'));
      await pumpHome(tester);

      expect(
        find.ancestor(
          of: find.text('Discard'),
          matching: find.byType(KineticCard),
        ),
        findsNothing,
      );
      // Tapping the card itself never discards.
      await tester.tap(find.text('Resume workout'));
      await tester.pumpAndSettle();
      expect(find.text('ACTIVE SCREEN'), findsOneWidget);
      verifyNever(() => workoutRepo.discard(any()));
    });
  });

  group('End workout sheet', () {
    late GoRouter router;

    Future<ProviderContainer> pumpActive(WidgetTester tester) async {
      when(() => workoutRepo.active()).thenAnswer((_) async => null);
      when(
        () => workoutRepo.start(
          clientId: any(named: 'clientId'),
          routineId: any(named: 'routineId'),
        ),
      ).thenAnswer((_) async => _session('s1', sets: 0));
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(_routine);
      router = GoRouter(
        initialLocation: '/active-workout',
        routes: [
          GoRoute(
            path: '/active-workout',
            builder: (_, _) => const ActiveWorkoutScreen(),
          ),
          GoRoute(
            path: '/workout-feedback',
            builder: (_, _) => const Scaffold(body: Text('RATING SCREEN')),
          ),
          GoRoute(
            path: '/workouts',
            builder: (_, _) => const Scaffold(body: Text('WORKOUTS HOME')),
          ),
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('ROOT')),
          ),
        ],
      );
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets(
      'Finish keeps the sheet open with a spinner, and a second tap sends one request',
      (tester) async {
        final gate = Completer<FinishResult>();
        when(() => workoutRepo.finish('s1')).thenAnswer((_) => gate.future);
        await pumpActive(tester);

        await tester.tap(find.text('Finish workout'));
        await tester.pump();

        expect(find.text('End Workout?'), findsOneWidget);
        expect(find.text('Finishing...'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final button = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Finishing...').first,
        );
        expect(button.onPressed, isNull);

        await tester.tap(find.text('Finishing...'), warnIfMissed: false);
        await tester.pump();
        verify(() => workoutRepo.finish('s1')).called(1);
        // Nothing else on the sheet can be tapped either.
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Keep going'),
              )
              .onPressed,
          isNull,
        );

        gate.complete(_finishResult(0));
        await tester.pumpAndSettle();
        expect(find.text('RATING SCREEN'), findsOneWidget);
      },
    );

    testWidgets(
      'a failed Finish shows the plain message inside the sheet and Try again works',
      (tester) async {
        var calls = 0;
        when(() => workoutRepo.finish('s1')).thenAnswer((_) async {
          calls++;
          if (calls == 1) throw const ApiException.offline();
          return _finishResult(0);
        });
        await pumpActive(tester);

        await tester.tap(find.text('Finish workout'));
        await tester.pumpAndSettle();

        expect(find.text('End Workout?'), findsOneWidget);
        expect(
          find.text(const ApiException.offline().userMessage),
          findsOneWidget,
        );
        expect(find.text('RATING SCREEN'), findsNothing);

        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.text('RATING SCREEN'), findsOneWidget);
      },
    );

    testWidgets('Discard asks first; Cancel changes nothing', (tester) async {
      when(() => workoutRepo.discard('s1')).thenAnswer((_) async {});
      await pumpActive(tester);

      await tester.tap(find.text('Discard workout'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this workout?'), findsOneWidget);
      verifyNever(() => workoutRepo.discard(any()));

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('End Workout?'), findsOneWidget);
      verifyNever(() => workoutRepo.discard(any()));

      await tester.tap(find.text('Discard workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();
      verify(() => workoutRepo.discard('s1')).called(1);
    });

    testWidgets('a failed Discard keeps the workout and says why', (
      tester,
    ) async {
      when(
        () => workoutRepo.discard('s1'),
      ).thenAnswer((_) async => throw const ApiException.offline());
      final container = await pumpActive(tester);

      await tester.tap(find.text('Discard workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();

      expect(find.text('End Workout?'), findsOneWidget);
      expect(
        find.text(const ApiException.offline().userMessage),
        findsOneWidget,
      );
      expect(container.read(activeWorkoutControllerProvider).value, isNotNull);
    });
  });

  group('Rating screen with no sets', () {
    Future<void> pumpRating(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workoutRepositoryProvider.overrideWithValue(workoutRepo)],
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: _finishResult(0)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Discard asks first and Cancel keeps the workout', (
      tester,
    ) async {
      when(() => workoutRepo.discard('s1')).thenAnswer((_) async {});
      await pumpRating(tester);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();
      expect(
        find.text("You didn't log any sets. This can't be undone."),
        findsOneWidget,
      );
      verifyNever(() => workoutRepo.discard(any()));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(() => workoutRepo.discard(any()));

      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Discard workout').last,
      );
      await tester.pumpAndSettle();
      verify(() => workoutRepo.discard('s1')).called(1);
    });

    testWidgets('a failing discard shows the message and stays', (
      tester,
    ) async {
      when(
        () => workoutRepo.discard('s1'),
      ).thenAnswer((_) async => throw const ApiException.offline());
      await pumpRating(tester);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard workout'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Discard workout').last,
      );
      await tester.pumpAndSettle();

      expect(
        find.text(const ApiException.offline().userMessage),
        findsOneWidget,
      );
      expect(find.text('No sets logged'), findsOneWidget);
    });
  });

  group('"1 set" wording', () {
    testWidgets('the rating screen says 1 set, not 1 sets', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workoutRepositoryProvider.overrideWithValue(workoutRepo)],
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: _finishResult(1)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('set'), findsOneWidget);
      expect(find.text('sets'), findsNothing);
    });

    testWidgets('the Resume card says 1 set logged', (tester) async {
      when(
        () => workoutRepo.active(),
      ).thenAnswer((_) async => _session('s1', sets: 1));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            routineRepositoryProvider.overrideWithValue(routineRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
          child: const MaterialApp(home: WorkoutsRoutinesScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 set logged'), findsOneWidget);
    });

    testWidgets('the overview sheet says 0/1 set for a one-set exercise', (
      tester,
    ) async {
      final oneSet = _routine.exercises.first.copyWith(targetSets: 1);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkoutOverviewSheet(
              exercises: [ExerciseProgress(exercise: oneSet)],
              currentIndex: 0,
              onSelectExercise: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('0/1 set'), findsOneWidget);
    });
  });

  group('Routine editor: Remove with Undo', () {
    testWidgets(
      'Undo puts the exercise back in the same place with its targets',
      (tester) async {
        final container = ProviderContainer(
          overrides: [routineRepositoryProvider.overrideWithValue(routineRepo)],
        );
        addTearDown(container.dispose);
        final editor = container.read(routineEditorControllerProvider.notifier);
        for (final (id, name) in [
          ('e1', 'Bench Press'),
          ('e2', 'Overhead Press'),
          ('e3', 'Triceps Pushdown'),
        ]) {
          editor.addExercise(
            Exercise(id: id, name: name, muscleGroup: MuscleGroup.chest),
          );
        }
        editor.setTargets(1, sets: 5, repsMin: 6, repsMax: 8);

        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: RoutineEditorScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Remove exercise').at(1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Removed Overhead Press'), findsOneWidget);
        expect(
          container
              .read(routineEditorControllerProvider)
              .exercises
              .map((e) => e.name),
          ['Bench Press', 'Triceps Pushdown'],
        );

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        final restored = container
            .read(routineEditorControllerProvider)
            .exercises;
        expect(restored.map((e) => e.name), [
          'Bench Press',
          'Overhead Press',
          'Triceps Pushdown',
        ]);
        expect(restored.map((e) => e.sortOrder), [1, 2, 3]);
        expect(restored[1].targetSets, 5);
        expect(restored[1].targetRepsMin, 6);
        expect(restored[1].targetRepsMax, 8);
      },
    );
  });
}
