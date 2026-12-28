import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/features/routines/routine_validation.dart';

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

    group('card identity and replaceExercise', () {
      const bench = Exercise(
        id: 'ex-bench',
        name: 'Bench Press',
        muscleGroup: MuscleGroup.chest,
      );
      const squat = Exercise(
        id: 'ex-squat',
        name: 'Squat',
        muscleGroup: MuscleGroup.quads,
      );
      const incline = Exercise(
        id: 'ex-incline',
        name: 'Incline Dumbbell Press',
        muscleGroup: MuscleGroup.chest,
      );
      const row = Exercise(
        id: 'ex-row',
        name: 'Barbell Row',
        muscleGroup: MuscleGroup.back,
      );

      Routine savedRoutine() => const Routine(
        id: 'r-1',
        name: 'Push A',
        exercises: [
          RoutineExercise(
            id: 're-1',
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 4,
            targetRepsMin: 6,
            targetRepsMax: 8,
            startWeightKg: 62.5,
          ),
          RoutineExercise(
            id: 're-2',
            exerciseId: 'ex-squat',
            name: 'Squat',
            muscleGroup: MuscleGroup.quads,
            sortOrder: 2,
            targetSets: 3,
            targetRepsMin: 8,
            targetRepsMax: 12,
            startWeightKg: 100.0,
          ),
        ],
      );

      test(
        'cardId is unique, never reused across drafts, and excluded from ==/hashCode/toJson',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.addExercise(bench);
          controller.addExercise(squat);
          final firstId = controller.state.exercises[0].cardId;
          final secondId = controller.state.exercises[1].cardId;
          expect(firstId, isNotNull);
          expect(secondId, isNotNull);
          expect(firstId, isNot(secondId));

          // copyWith, reorder, removeAt, insertAt all preserve cardId.
          final copied = controller.state.exercises[0].copyWith(targetSets: 5);
          expect(copied.cardId, firstId);

          controller.reorder(0, 1);
          expect(controller.state.exercises[0].cardId, secondId);
          expect(controller.state.exercises[1].cardId, firstId);

          final removed = controller.removeAt(1)!;
          expect(removed.cardId, firstId);
          expect(controller.state.exercises.single.cardId, secondId);

          controller.insertAt(1, removed);
          expect(controller.state.exercises[1].cardId, firstId);

          // New draft or reloaded draft never reuses earlier cardIds.
          controller.loadForEdit(savedRoutine());
          final loaded1 = controller.state.exercises
              .map((e) => e.cardId)
              .toSet();
          expect(loaded1.contains(firstId), isFalse);
          expect(loaded1.contains(secondId), isFalse);

          controller.loadForEdit(savedRoutine());
          final loaded2 = controller.state.exercises
              .map((e) => e.cardId)
              .toSet();
          expect(loaded1.intersection(loaded2), isEmpty);

          // Equal drafts built differently compare equal and have equal hashCode.
          final a = RoutineExerciseDraft(
            cardId: RoutineExerciseDraft.nextCardId(),
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 3,
          );
          final b = const RoutineExerciseDraft(
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 3,
          );
          expect(a, b);
          expect(a.hashCode, b.hashCode);
          expect(a.toJson().containsKey('cardId'), isFalse);
          expect(a.toJson().containsKey('card_id'), isFalse);
        },
      );

      test(
        'draft inserted without a cardId receives one so it can be replaced',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.insertAt(
            0,
            const RoutineExerciseDraft(
              exerciseId: 'ex-bench',
              name: 'Bench Press',
              muscleGroup: MuscleGroup.chest,
              sortOrder: 1,
              targetSets: 3,
            ),
          );

          final cardId = controller.state.exercises.single.cardId;
          expect(cardId, isNotNull);
          final result = controller.replaceExercise(cardId!, incline);
          expect(result.status, ReplaceExerciseStatus.replaced);
          expect(controller.state.exercises.single.exerciseId, 'ex-incline');
        },
      );

      test(
        'replaceExercise swaps only exercise identity and keeps targets/invalidInput',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.loadForEdit(savedRoutine());
          controller.setTargetText(0, RoutineNumberField.sets, '25');
          final cardId = controller.state.exercises[0].cardId!;
          final otherCard = controller.state.exercises[1];

          final result = controller.replaceExercise(cardId, incline);

          expect(result.status, ReplaceExerciseStatus.replaced);
          expect(result.change, isNotNull);
          expect(controller.isDirty, isTrue);

          final updated = controller.state.exercises[0];
          expect(updated.cardId, cardId);
          expect(updated.exerciseId, 'ex-incline');
          expect(updated.name, 'Incline Dumbbell Press');
          expect(updated.muscleGroup, MuscleGroup.chest);
          expect(updated.sortOrder, 1);
          expect(updated.targetSets, 4);
          expect(updated.targetRepsMin, 6);
          expect(updated.targetRepsMax, 8);
          expect(updated.startWeightKg, 62.5);
          expect(updated.invalidInput, {RoutineNumberField.sets: '25'});
          expect(controller.state.exercises[1], otherCard);
        },
      );

      test('replaceExercise refuses duplicates and missing cards', () {
        final controller = container.read(
          routineEditorControllerProvider.notifier,
        );
        controller.loadForEdit(savedRoutine());
        final cardId = controller.state.exercises[0].cardId!;

        // Duplicate: another exercise already in routine.
        final dupOther = controller.replaceExercise(cardId, squat);
        expect(dupOther.status, ReplaceExerciseStatus.duplicate);
        expect(dupOther.change, isNull);
        expect(controller.isDirty, isFalse);
        expect(controller.state.exercises[0].exerciseId, 'ex-bench');

        // Duplicate: same exercise already on this card.
        final dupSelf = controller.replaceExercise(cardId, bench);
        expect(dupSelf.status, ReplaceExerciseStatus.duplicate);
        expect(dupSelf.change, isNull);
        expect(controller.isDirty, isFalse);

        // Missing cardId.
        final missing = controller.replaceExercise(-999, incline);
        expect(missing.status, ReplaceExerciseStatus.missing);
        expect(missing.change, isNull);
        expect(controller.isDirty, isFalse);
      });

      test(
        'undoExerciseChange restores old exercise, keeps edits, and clears dirty when otherwise unchanged',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.loadForEdit(savedRoutine());
          final cardId = controller.state.exercises[0].cardId!;

          final swap = controller.replaceExercise(cardId, incline);
          expect(controller.isDirty, isTrue);

          final undoResult = controller.undoExerciseChange(swap.change!);
          expect(undoResult, UndoExerciseChangeStatus.undone);
          expect(controller.state.exercises[0].exerciseId, 'ex-bench');
          expect(controller.state.exercises[0].name, 'Bench Press');
          expect(controller.state.exercises[0].muscleGroup, MuscleGroup.chest);
          expect(controller.isDirty, isFalse);

          // With a number edit made after swap, Undo keeps the new number.
          final swap2 = controller.replaceExercise(cardId, row);
          controller.setTargetText(0, RoutineNumberField.sets, '5');
          controller.setTargetText(0, RoutineNumberField.repsMin, '150');
          final undo2 = controller.undoExerciseChange(swap2.change!);
          expect(undo2, UndoExerciseChangeStatus.undone);
          final card = controller.state.exercises[0];
          expect(card.exerciseId, 'ex-bench');
          expect(card.targetSets, 5);
          expect(card.invalidInput, {RoutineNumberField.repsMin: '150'});
          expect(controller.isDirty, isTrue);
        },
      );

      test(
        'undoExerciseChange handles reorder, removal, duplicate, and draft changes',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.loadForEdit(savedRoutine());
          final card0Id = controller.state.exercises[0].cardId!;

          // Reorder then Undo acts on the right card (now at index 1).
          final swap = controller.replaceExercise(card0Id, incline);
          controller.reorder(0, 1);
          expect(controller.state.exercises[1].cardId, card0Id);
          expect(
            controller.undoExerciseChange(swap.change!),
            UndoExerciseChangeStatus.undone,
          );
          expect(controller.state.exercises[0].exerciseId, 'ex-squat');
          expect(controller.state.exercises[1].exerciseId, 'ex-bench');

          // Remove card then Undo does nothing.
          final swapRemoved = controller.replaceExercise(card0Id, row);
          controller.removeAt(1);
          expect(
            controller.undoExerciseChange(swapRemoved.change!),
            UndoExerciseChangeStatus.missing,
          );
          expect(controller.state.exercises.single.exerciseId, 'ex-squat');

          // Card changed again (A -> B, then B -> C) -> stale Undo(A -> B) does nothing.
          controller.loadForEdit(savedRoutine());
          final replacedTwiceCardId = controller.state.exercises[0].cardId!;
          final firstSwap = controller.replaceExercise(
            replacedTwiceCardId,
            incline,
          );
          final secondSwap = controller.replaceExercise(
            replacedTwiceCardId,
            row,
          );
          expect(secondSwap.status, ReplaceExerciseStatus.replaced);
          expect(
            controller.undoExerciseChange(firstSwap.change!),
            UndoExerciseChangeStatus.missing,
          );
          expect(controller.state.exercises[0].exerciseId, 'ex-row');

          // Old exercise added again -> Undo refuses duplicate.
          controller.loadForEdit(savedRoutine());
          final freshCardId = controller.state.exercises[0].cardId!;
          final swapDup = controller.replaceExercise(freshCardId, incline);
          controller.addExercise(bench);
          expect(
            controller.undoExerciseChange(swapDup.change!),
            UndoExerciseChangeStatus.duplicate,
          );
          expect(controller.state.exercises[0].exerciseId, 'ex-incline');

          // Draft reset / reload same routine -> missing, never mutates new draft.
          controller.loadForEdit(savedRoutine());
          final epochCardId = controller.state.exercises[0].cardId!;
          final swapOldDraft = controller.replaceExercise(epochCardId, incline);

          controller.reset();
          expect(
            controller.undoExerciseChange(swapOldDraft.change!),
            UndoExerciseChangeStatus.missing,
          );
          expect(controller.state.exercises, isEmpty);

          controller.loadForEdit(savedRoutine());
          controller.replaceExercise(
            controller.state.exercises[0].cardId!,
            row,
          );
          expect(
            controller.undoExerciseChange(swapOldDraft.change!),
            UndoExerciseChangeStatus.missing,
          );
          expect(controller.state.exercises[0].exerciseId, 'ex-row');
        },
      );
    });
  });
}
