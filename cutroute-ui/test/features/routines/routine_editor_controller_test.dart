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

    test('removeCardAt removes exercise and adjusts sort_order', () {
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

      controller.removeCardAt(0);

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

          // copyWith, reorder, removeCardAt, undoRemove all preserve cardId.
          final copied = controller.state.exercises[0].copyWith(targetSets: 5);
          expect(copied.cardId, firstId);

          controller.reorder(0, 1);
          expect(controller.state.exercises[0].cardId, secondId);
          expect(controller.state.exercises[1].cardId, firstId);

          final removed = controller.removeCardAt(1)!;
          expect(removed.exercise.cardId, firstId);
          expect(controller.state.exercises.single.cardId, secondId);

          expect(controller.undoRemove(removed), UndoRemoveStatus.undone);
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
          controller.addExercise(bench);
          final removed = controller.removeCardAt(0)!;
          final undoStatus = controller.undoRemove(
            RemovedExercise(
              exercise: const RoutineExerciseDraft(
                exerciseId: 'ex-bench',
                name: 'Bench Press',
                muscleGroup: MuscleGroup.chest,
                sortOrder: 1,
                targetSets: 3,
              ),
              index: removed.index,
              prevCardId: removed.prevCardId,
              nextCardId: removed.nextCardId,
              linkedToPrev: removed.linkedToPrev,
              linkedToNext: removed.linkedToNext,
              otherCountOfSameExercise: removed.otherCountOfSameExercise,
              draftEpoch: removed.draftEpoch,
            ),
          );
          expect(undoStatus, UndoRemoveStatus.undone);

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
          controller.removeCardAt(1);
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

    group('supersets, add duplicate refusal, and remove Undo', () {
      const bench = Exercise(
        id: 'ex-bench',
        name: 'Bench Press',
        muscleGroup: MuscleGroup.chest,
      );
      const row = Exercise(
        id: 'ex-row',
        name: 'Barbell Row',
        muscleGroup: MuscleGroup.back,
      );
      const curl = Exercise(
        id: 'ex-curl',
        name: 'Bicep Curl',
        muscleGroup: MuscleGroup.biceps,
      );
      const press = Exercise(
        id: 'ex-press',
        name: 'Overhead Press',
        muscleGroup: MuscleGroup.shoulders,
      );

      List<int?> groupsOf(RoutineEditorController c) =>
          c.state.exercises.map((e) => e.supersetGroup).toList();

      test(
        'model serialization, copyWith, withExercise, withSupersetGroup, ==/hashCode',
        () {
          const re = RoutineExercise(
            id: 're-1',
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 3,
            supersetGroup: 2,
          );
          expect(re.toJson()['superset_group'], 2);
          expect(RoutineExercise.fromJson(re.toJson()).supersetGroup, 2);
          expect(re.copyWith(supersetGroup: 3).supersetGroup, 3);
          expect(re.copyWith(targetSets: 4).supersetGroup, 2);

          const reNull = RoutineExercise(
            id: 're-2',
            exerciseId: 'ex-row',
            name: 'Barbell Row',
            muscleGroup: MuscleGroup.back,
            sortOrder: 2,
            targetSets: 3,
          );
          expect(reNull.toJson().containsKey('superset_group'), isFalse);

          final draftFromRoutine = Routine(
            id: 'r-1',
            name: 'Upper',
            exercises: [re, reNull],
          ).toDraft();
          expect(draftFromRoutine.exercises[0].supersetGroup, 2);
          expect(draftFromRoutine.exercises[1].supersetGroup, isNull);

          const d1 = RoutineExerciseDraft(
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 3,
            supersetGroup: 1,
          );
          const d2 = RoutineExerciseDraft(
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 3,
            supersetGroup: 2,
          );
          expect(d1 == d2, isFalse);
          expect(d1.toJson()['superset_group'], 1);
          expect(d1.withSupersetGroup(null).supersetGroup, isNull);
          expect(
            d1.withSupersetGroup(null).toJson().containsKey('superset_group'),
            isFalse,
          );
          expect(
            d1
                .withExercise(
                  exerciseId: 'ex-row',
                  name: 'Barbell Row',
                  muscleGroup: MuscleGroup.back,
                )
                .supersetGroup,
            1,
          );
        },
      );

      test(
        'loadForEdit normalizes baseline so opening a messy routine is not dirty',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.loadForEdit(
            const Routine(
              id: 'r-messy',
              name: 'Messy',
              exercises: [
                RoutineExercise(
                  id: 're-1',
                  exerciseId: 'ex-bench',
                  name: 'Bench Press',
                  muscleGroup: MuscleGroup.chest,
                  sortOrder: 1,
                  targetSets: 3,
                  supersetGroup: 7,
                ),
                RoutineExercise(
                  id: 're-2',
                  exerciseId: 'ex-row',
                  name: 'Barbell Row',
                  muscleGroup: MuscleGroup.back,
                  sortOrder: 2,
                  targetSets: 3,
                  supersetGroup: 7,
                ),
                RoutineExercise(
                  id: 're-3',
                  exerciseId: 'ex-curl',
                  name: 'Bicep Curl',
                  muscleGroup: MuscleGroup.biceps,
                  sortOrder: 3,
                  targetSets: 3,
                  supersetGroup: 4,
                ),
                RoutineExercise(
                  id: 're-4',
                  exerciseId: 'ex-press',
                  name: 'Overhead Press',
                  muscleGroup: MuscleGroup.shoulders,
                  sortOrder: 4,
                  targetSets: 3,
                  supersetGroup: 9,
                ),
                RoutineExercise(
                  id: 're-5',
                  exerciseId: 'ex-squat',
                  name: 'Squat',
                  muscleGroup: MuscleGroup.quads,
                  sortOrder: 5,
                  targetSets: 3,
                  supersetGroup: 9,
                ),
              ],
            ),
          );
          expect(groupsOf(controller), [1, 1, null, 2, 2]);
          expect(controller.isDirty, isFalse);
        },
      );

      test(
        'linkWithNext and unlinkFromNext update dirty state symmetrically',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          controller.loadForEdit(
            const Routine(
              id: 'r-1',
              name: 'Upper',
              exercises: [
                RoutineExercise(
                  id: 're-1',
                  exerciseId: 'ex-bench',
                  name: 'Bench Press',
                  muscleGroup: MuscleGroup.chest,
                  sortOrder: 1,
                  targetSets: 3,
                ),
                RoutineExercise(
                  id: 're-2',
                  exerciseId: 'ex-row',
                  name: 'Barbell Row',
                  muscleGroup: MuscleGroup.back,
                  sortOrder: 2,
                  targetSets: 3,
                ),
              ],
            ),
          );
          final id0 = controller.state.exercises[0].cardId!;
          expect(controller.isDirty, isFalse);

          expect(controller.linkWithNext(id0), isTrue);
          expect(groupsOf(controller), [1, 1]);
          expect(controller.isDirty, isTrue);

          expect(controller.linkWithNext(id0), isFalse);
          expect(controller.unlinkFromNext(id0), isTrue);
          expect(groupsOf(controller), [null, null]);
          expect(controller.isDirty, isFalse);
        },
      );

      test('addExercise refuses duplicate exercises', () {
        final controller = container.read(
          routineEditorControllerProvider.notifier,
        );
        expect(controller.addExercise(bench), AddExerciseStatus.added);
        expect(controller.addExercise(bench), AddExerciseStatus.duplicate);
        expect(controller.state.exercises, hasLength(1));
      });

      test('reorder normalizes groups cleanly', () {
        final controller = container.read(
          routineEditorControllerProvider.notifier,
        );
        controller.addExercise(bench);
        controller.addExercise(row);
        controller.addExercise(curl);
        final id0 = controller.state.exercises[0].cardId!;
        final id1 = controller.state.exercises[1].cardId!;
        controller.linkWithNext(id0);
        controller.linkWithNext(id1);
        expect(groupsOf(controller), [1, 1, 1]);

        // Add outside exercise and move it between A and B.
        controller.addExercise(press);
        controller.reorder(3, 1);
        // [bench(1), press(null), row(1), curl(1)] -> [null, null, 1, 1]
        expect(groupsOf(controller), [null, null, 1, 1]);
      });

      test('replaceExercise and undoExerciseChange preserve supersetGroup', () {
        final controller = container.read(
          routineEditorControllerProvider.notifier,
        );
        controller.addExercise(bench);
        controller.addExercise(row);
        final id0 = controller.state.exercises[0].cardId!;
        controller.linkWithNext(id0);
        expect(groupsOf(controller), [1, 1]);

        final swapped = controller.replaceExercise(id0, curl);
        expect(swapped.status, ReplaceExerciseStatus.replaced);
        expect(groupsOf(controller), [1, 1]);

        expect(
          controller.undoExerciseChange(swapped.change!),
          UndoExerciseChangeStatus.undone,
        );
        expect(groupsOf(controller), [1, 1]);
      });

      test(
        'removeCardAt and undoRemove restore links for pair, middle of triple, reorder, duplicate, and draft change',
        () {
          final controller = container.read(
            routineEditorControllerProvider.notifier,
          );
          // Pair: remove 1 leaves the other unlinked; undo relinks.
          controller.addExercise(bench);
          controller.addExercise(row);
          final p0 = controller.state.exercises[0].cardId!;
          controller.linkWithNext(p0);
          final removedPair = controller.removeCardAt(1)!;
          expect(groupsOf(controller), [null]);
          expect(controller.undoRemove(removedPair), UndoRemoveStatus.undone);
          expect(groupsOf(controller), [1, 1]);

          // Middle of triple: remove leaves ends linked; undo restores triple.
          controller.startNew();
          controller.addExercise(bench);
          controller.addExercise(row);
          controller.addExercise(curl);
          controller.linkWithNext(controller.state.exercises[0].cardId!);
          controller.linkWithNext(controller.state.exercises[1].cardId!);
          final removedMid = controller.removeCardAt(1)!;
          expect(groupsOf(controller), [1, 1]);
          expect(controller.undoRemove(removedMid), UndoRemoveStatus.undone);
          expect(groupsOf(controller), [1, 1, 1]);

          // Reorder before Undo: only relinks direct neighbours that match.
          controller.startNew();
          controller.addExercise(bench);
          controller.addExercise(row);
          controller.addExercise(curl);
          controller.linkWithNext(controller.state.exercises[0].cardId!);
          controller.linkWithNext(controller.state.exercises[1].cardId!);
          final removedForReorder = controller.removeCardAt(1)!;
          // Swap bench and curl so order is [curl, bench].
          controller.reorder(0, 1);
          expect(
            controller.undoRemove(removedForReorder),
            UndoRemoveStatus.undone,
          );
          // Inserted at index 1 -> [curl, row, bench] (neither neighbour matches).
          expect(groupsOf(controller), [null, null, null]);

          // Duplicate added before Undo: refuses duplicate.
          controller.startNew();
          controller.addExercise(bench);
          controller.addExercise(row);
          final removedBench = controller.removeCardAt(0)!;
          controller.addExercise(bench);
          expect(
            controller.undoRemove(removedBench),
            UndoRemoveStatus.duplicate,
          );
          expect(
            controller.state.exercises.where((e) => e.exerciseId == 'ex-bench'),
            hasLength(1),
          );

          // Routine that already held duplicate: Undo gets it back!
          controller.loadForEdit(
            const Routine(
              id: 'r-dup',
              name: 'Dup',
              exercises: [
                RoutineExercise(
                  id: 're-1',
                  exerciseId: 'ex-bench',
                  name: 'Bench Press',
                  muscleGroup: MuscleGroup.chest,
                  sortOrder: 1,
                  targetSets: 3,
                  supersetGroup: 1,
                ),
                RoutineExercise(
                  id: 're-2',
                  exerciseId: 'ex-bench',
                  name: 'Bench Press',
                  muscleGroup: MuscleGroup.chest,
                  sortOrder: 2,
                  targetSets: 4,
                  supersetGroup: 1,
                ),
              ],
            ),
          );
          final removedDup = controller.removeCardAt(0)!;
          expect(controller.undoRemove(removedDup), UndoRemoveStatus.undone);
          expect(controller.state.exercises, hasLength(2));
          expect(groupsOf(controller), [1, 1]);

          // Stale Undo from another draft does nothing.
          final stale = controller.removeCardAt(0)!;
          controller.startNew();
          controller.addExercise(row);
          expect(controller.undoRemove(stale), UndoRemoveStatus.stale);
          expect(controller.state.exercises.single.exerciseId, 'ex-row');
        },
      );

      test('removeCardAt and undoRemove leaves unrelated user links alone', () {
        final controller = container.read(
          routineEditorControllerProvider.notifier,
        );
        controller.addExercise(bench);
        controller.addExercise(row);
        controller.addExercise(curl);
        controller.addExercise(press);
        controller.linkWithNext(controller.state.exercises[0].cardId!);
        // [bench(1), row(1), curl(null), press(null)]
        final removedRow = controller.removeCardAt(1)!;
        // User links curl and press in the meantime.
        controller.linkWithNext(controller.state.exercises[1].cardId!);
        expect(groupsOf(controller), [null, 1, 1]);

        expect(controller.undoRemove(removedRow), UndoRemoveStatus.undone);
        expect(groupsOf(controller), [1, 1, 2, 2]);
      });
    });
  });
}
