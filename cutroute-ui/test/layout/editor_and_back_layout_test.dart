import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/routines/routine_validation.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockRoutineRepo extends Mock implements RoutineRepository {}

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

Routine _routine(int exercises) => Routine(
  id: 'r1',
  name: 'Upper body strength and shoulder stability',
  notes: 'Warm up with band pull-aparts and two light sets first.',
  exercises: [
    for (var i = 0; i < exercises; i++)
      RoutineExercise(
        id: 're$i',
        exerciseId: 'ex$i',
        name: 'Incline dumbbell bench press $i',
        muscleGroup: MuscleGroup.chest,
        sortOrder: i + 1,
        targetSets: 3,
        targetRepsMin: 8,
        targetRepsMax: 12,
        startWeightKg: 62.5,
      ),
  ],
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  for (final scale in [1.0, 1.3, 2.0]) {
    group('at 360x640, text scale $scale', () {
      testWidgets('routine sheet with Edit and Delete and a delete error', (
        tester,
      ) async {
        final routineRepo = _MockRoutineRepo();
        final workoutRepo = _MockWorkoutRepo();
        when(() => routineRepo.list()).thenAnswer((_) async => [_routine(8)]);
        when(
          () => routineRepo.delete(any()),
        ).thenThrow(const ApiException.server());
        when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
        when(() => workoutRepo.active()).thenAnswer((_) async => null);
        await pumpAtScale(
          tester,
          const WorkoutsRoutinesScreen(),
          textScale: scale,
          overrides: [
            routineRepositoryProvider.overrideWithValue(routineRepo),
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
        );
        await tester.pumpAndSettle();
        // Bring the card clear of the bottom navigation bar before tapping.
        final card = find.textContaining('Upper body strength').first;
        await tester.scrollUntilVisible(
          card,
          60,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Upper body strength').first);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        for (final label in ['Edit', 'Delete routine', 'Start workout']) {
          final button = find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate(
              (w) => w is ButtonStyleButton || w is KineticButton,
            ),
          );
          expectMinTapTarget(tester, button.first);
        }

        // Edit and Delete scroll with the details, so scroll to them first.
        await tester.ensureVisible(find.text('Delete routine'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete routine'));
        await tester.pumpAndSettle();
        // The question is scrollable: at 200% its buttons sit below the fold.
        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, 'Delete'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Something went wrong on our side. Please try again in a moment.',
          ),
          findsOneWidget,
        );
        expectNoOverflow(tester);
        // Start workout is still reachable on screen.
        final start = tester.getRect(find.text('Start workout'));
        expect(start.bottom, lessThanOrEqualTo(640));
      });

      testWidgets('editor with number errors and the Discard question', (
        tester,
      ) async {
        final routineRepo = _MockRoutineRepo();
        final container = ProviderContainer(
          overrides: [routineRepositoryProvider.overrideWithValue(routineRepo)],
        );
        addTearDown(container.dispose);
        final notifier = container.read(
          routineEditorControllerProvider.notifier,
        );
        notifier.loadForEdit(_routine(2));
        for (final f in RoutineNumberField.values) {
          notifier.setTargetText(0, f, '9999');
        }

        await pumpAtScale(
          tester,
          const RoutineEditorScreen(routineId: 'r1'),
          textScale: scale,
          container: container,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
        expect(find.text('Use 0 to 100 reps.'), findsNWidgets(2));
        expect(
          find.text('Use 0 to 1000 kg, for example 62.5.'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextFormField).first, 'Other');
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Keep editing'),
        );
        expectMinTapTarget(
          tester,
          find.widgetWithText(ElevatedButton, 'Discard'),
        );
      });

      testWidgets('Leave this workout? dialog', (tester) async {
        final workoutRepo = _MockWorkoutRepo();
        when(() => workoutRepo.active()).thenAnswer((_) async => null);
        when(() => workoutRepo.previous(any())).thenAnswer((_) async => null);
        when(
          () => workoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        ).thenAnswer(
          (_) async => WorkoutSession(
            id: 's1',
            routineId: 'r1',
            startTime: DateTime.now(),
            status: 'in_progress',
            localDate: '2026-12-12',
          ),
        );
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(_routine(3));
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          textScale: scale,
          container: container,
        );
        await tester.pumpAndSettle();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.text('Leave this workout?'), findsOneWidget);
        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Stay'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(ElevatedButton, 'Leave'),
        );
        await tester.tap(find.text('Stay'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      });
    });
  }
}
