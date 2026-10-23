import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';

class MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const RoutineDraft(name: 'fallback'));
  });

  group('RoutineEditorController', () {
    late MockRoutineRepository mockRepo;
    late ProviderContainer container;

    setUp(() {
      mockRepo = MockRoutineRepository();
      container = ProviderContainer(
        overrides: [routineRepositoryProvider.overrideWithValue(mockRepo)],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test('refuses to save with no exercises (throws StateError)', () async {
      final controller = container.read(
        routineEditorControllerProvider.notifier,
      );
      controller.setName('My Routine');

      expect(() => controller.save(), throwsA(isA<StateError>()));
      verifyNever(() => mockRepo.create(any()));
    });

    test('refuses to save with empty name (throws StateError)', () async {
      final controller = container.read(
        routineEditorControllerProvider.notifier,
      );
      controller.addExercise(
        const Exercise(
          id: 'ex-1',
          name: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
        ),
      );

      expect(() => controller.save(), throwsA(isA<StateError>()));
      verifyNever(() => mockRepo.create(any()));
    });

    test('reordering updates sort_order correctly', () {
      final controller = container.read(
        routineEditorControllerProvider.notifier,
      );
      controller.setName('Push');
      controller.addExercise(
        const Exercise(
          id: 'ex-1',
          name: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
        ),
      );
      controller.addExercise(
        const Exercise(
          id: 'ex-2',
          name: 'Incline Press',
          muscleGroup: MuscleGroup.chest,
        ),
      );

      expect(controller.state.exercises[0].exerciseId, 'ex-1');
      expect(controller.state.exercises[0].sortOrder, 1);
      expect(controller.state.exercises[1].exerciseId, 'ex-2');
      expect(controller.state.exercises[1].sortOrder, 2);

      // Reorder index 0 to index 1
      controller.reorder(0, 1);

      expect(controller.state.exercises[0].exerciseId, 'ex-2');
      expect(controller.state.exercises[0].sortOrder, 1);
      expect(controller.state.exercises[1].exerciseId, 'ex-1');
      expect(controller.state.exercises[1].sortOrder, 2);
    });

    test('removeAt removes exercise and adjusts sort_order', () {
      final controller = container.read(
        routineEditorControllerProvider.notifier,
      );
      controller.addExercise(
        const Exercise(
          id: 'ex-1',
          name: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
        ),
      );
      controller.addExercise(
        const Exercise(
          id: 'ex-2',
          name: 'Overhead Press',
          muscleGroup: MuscleGroup.shoulders,
        ),
      );

      controller.removeAt(0);

      expect(controller.state.exercises.length, 1);
      expect(controller.state.exercises.first.exerciseId, 'ex-2');
      expect(controller.state.exercises.first.sortOrder, 1);
    });

    test('setTargets updates targets for an exercise', () {
      final controller = container.read(
        routineEditorControllerProvider.notifier,
      );
      controller.addExercise(
        const Exercise(
          id: 'ex-1',
          name: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
        ),
      );

      controller.setTargets(
        0,
        sets: 5,
        repsMin: 6,
        repsMax: 8,
        startWeightKg: 80.0,
      );

      final ex = controller.state.exercises.first;
      expect(ex.targetSets, 5);
      expect(ex.targetRepsMin, 6);
      expect(ex.targetRepsMax, 8);
      expect(ex.startWeightKg, 80.0);
    });

    test(
      'save calls repository.create once and returns created routine',
      () async {
        final controller = container.read(
          routineEditorControllerProvider.notifier,
        );
        controller.setName('Leg Day');
        controller.addExercise(
          const Exercise(
            id: 'ex-squat',
            name: 'Squat',
            muscleGroup: MuscleGroup.quads,
          ),
        );

        when(() => mockRepo.create(any())).thenAnswer(
          (_) async => const Routine(id: 'r-created', name: 'Leg Day'),
        );

        final result = await controller.save();

        expect(result.id, 'r-created');
        expect(result.name, 'Leg Day');
        verify(() => mockRepo.create(any())).called(1);
      },
    );
  });
}
