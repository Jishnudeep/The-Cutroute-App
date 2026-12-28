import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/set_edit_sheet.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _FakeLiftRepo implements LiftRepository {
  final List<LiftHistoryPoint> points;
  const _FakeLiftRepo(this.points);

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async => points;

  @override
  Future<List<LiftListItem>> lifts() async => const [];
}

class _FakeLoggedSet extends Fake implements LoggedSet {}

void main() {
  setUpAll(() async {
    registerFallbackValue(_FakeLoggedSet());
    await loadSdkFonts();
  });

  final today = DateTime(2026, 12, 15, 18, 0);

  const benchEx = RoutineExercise(
    id: 're-bench',
    exerciseId: 'ex-bench',
    name: 'Bench press',
    muscleGroup: MuscleGroup.chest,
    sortOrder: 1,
    targetSets: 3,
    targetRepsMin: 8,
    startWeightKg: 80,
  );

  final benchHistory = [
    LiftHistoryPoint(
      sessionId: 'hist-1',
      localDateWire: '2026-12-10',
      localDate: DateTime(2026, 12, 10),
      topWeightKg: 80,
      topReps: 8,
      est1rmKg: 101.33,
      volumeKg: 1280,
      isPr: false,
      sets: const [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
      ],
    ),
  ];

  WorkoutSession makeSession(List<LoggedSet> sets) => WorkoutSession(
    id: 'sess-1',
    routineId: 'rt-1',
    startTime: today.subtract(const Duration(minutes: 10)),
    status: 'in_progress',
    localDate: '2026-12-15',
    sets: sets,
  );

  group('ActiveWorkoutScreen set editing', () {
    late _MockWorkoutRepository workoutRepo;

    setUp(() {
      workoutRepo = _MockWorkoutRepository();
      when(() => workoutRepo.previous(any())).thenAnswer(
        (_) async => const PreviousSets(
          localDate: '2026-12-10',
          sets: [
            PreviousSetItem(setNumber: 1, reps: 8, weightKg: 80),
            PreviousSetItem(setNumber: 2, reps: 8, weightKg: 80),
          ],
        ),
      );
    });

    Future<ProviderContainer> pumpWithSets(
      WidgetTester tester,
      List<LoggedSet> sets, {
      double width = 390,
      double height = 844,
      double textScale = 1.0,
    }) async {
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          liftsClockProvider.overrideWithValue(() => today),
          liftRepositoryProvider.overrideWithValue(_FakeLiftRepo(benchHistory)),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(activeWorkoutControllerProvider.notifier)
          .resume(
            const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
            makeSession(sets),
          );

      await pumpAtScale(
        tester,
        const ActiveWorkoutScreen(),
        width: width,
        height: height,
        textScale: textScale,
        container: container,
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets(
      'tap done row opens pre-filled sheet; Save updates row, volume block, and Best mark',
      (tester) async {
        when(
          () =>
              workoutRepo.updateSet('sess-1', 'srv-1', weightKg: 82.5, reps: 9),
        ).thenAnswer(
          (_) async => const LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 9,
            weightKg: 82.5,
          ),
        );

        await pumpWithSets(tester, const [
          LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
        ]);

        // Initial: 80 x 8 equals history -> no Best mark, volume = 640 kg.
        expect(find.text('Best'), findsNothing);
        expect(find.textContaining('640 kg'), findsOneWidget);

        await tester.tap(find.byKey(const Key('set-row-1')));
        await tester.pumpAndSettle();

        expect(find.byType(SetEditSheet), findsOneWidget);
        expect(find.text('Edit set 1'), findsOneWidget);
        expect(find.text('Bench press'), findsWidgets);
        expect(find.byTooltip('Close'), findsOneWidget);
        expect(find.text('80.0'), findsOneWidget);
        expect(find.text('8'), findsWidgets);

        await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
        await tester.tap(find.byKey(const Key('edit-set-reps-plus')));
        await tester.pumpAndSettle();

        expect(find.text('82.5'), findsOneWidget);
        expect(find.text('9'), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(SetEditSheet), findsNothing);
        expect(find.text('82.5 × 9'), findsOneWidget);
        expect(find.text('Best'), findsOneWidget);
        // 82.5 * 9 = 742.5, rounded by formatVolume to 743 kg
        expect(find.textContaining('743 kg'), findsOneWidget);
      },
    );

    testWidgets(
      'Save failure keeps sheet open, keeps typed values, shows error, leaves row unchanged, and Try again succeeds',
      (tester) async {
        var attempts = 0;
        when(
          () =>
              workoutRepo.updateSet('sess-1', 'srv-1', weightKg: 82.5, reps: 8),
        ).thenAnswer((_) async {
          attempts++;
          if (attempts == 1) {
            throw const ApiException.offline();
          }
          return const LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 82.5,
          );
        });

        await pumpWithSets(tester, const [
          LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
        ]);

        await tester.tap(find.byKey(const Key('set-row-1')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(SetEditSheet), findsOneWidget);
        expect(find.text('82.5'), findsOneWidget);
        expect(
          find.text('No connection. Check your internet and try again.'),
          findsOneWidget,
        );
        // Behind sheet is unchanged.
        expect(find.text('82.5 × 8'), findsNothing);

        await tester.tap(find.widgetWithText(TextButton, 'Try again'));
        await tester.pumpAndSettle();

        expect(attempts, 2);
        expect(find.byType(SetEditSheet), findsNothing);
        expect(find.text('82.5 × 8'), findsOneWidget);
      },
    );

    testWidgets(
      'double tapping Save sends one request and tapping outside while saving does not close',
      (tester) async {
        final hold = Completer<LoggedSet>();
        var calls = 0;
        when(
          () => workoutRepo.updateSet(
            any(),
            any(),
            weightKg: any(named: 'weightKg'),
            reps: any(named: 'reps'),
          ),
        ).thenAnswer((_) {
          calls++;
          return hold.future;
        });

        await pumpWithSets(tester, const [
          LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
        ]);

        await tester.tap(find.byKey(const Key('set-row-1')));
        await tester.pumpAndSettle();

        final saveBtn = find.widgetWithText(ElevatedButton, 'Save');
        await tester.tap(saveBtn);
        await tester.tap(saveBtn, warnIfMissed: false);
        await tester.pump();
        expect(calls, 1);

        // Tap outside barrier while saving.
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(SetEditSheet), findsOneWidget);

        // System back button while saving.
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(SetEditSheet), findsOneWidget);

        hold.complete(
          const LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SetEditSheet), findsNothing);
      },
    );

    testWidgets(
      'Delete set confirms, cancel keeps set, confirm removes set, and double tap sends one request',
      (tester) async {
        final hold = Completer<List<LoggedSet>>();
        var deleteCalls = 0;
        when(() => workoutRepo.deleteSet('sess-1', 'srv-1')).thenAnswer((_) {
          deleteCalls++;
          return hold.future;
        });

        await pumpWithSets(tester, const [
          LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
          LoggedSet(
            id: 'srv-2',
            clientId: 'c2',
            exerciseId: 'ex-bench',
            setNumber: 2,
            reps: 7,
            weightKg: 80,
          ),
        ]);

        await tester.tap(find.byKey(const Key('set-row-1')));
        await tester.pumpAndSettle();

        // Tap Delete set -> Cancel -> nothing deleted.
        await tester.tap(find.widgetWithText(TextButton, 'Delete set'));
        await tester.pumpAndSettle();
        expect(find.text('Delete set 1?'), findsOneWidget);
        expect(
          find.text(
            "This removes 80 kg × 8 from Bench press. This can't be undone.",
          ),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        verifyNever(() => workoutRepo.deleteSet(any(), any()));

        // Double tap Delete set -> only one dialog opens -> double tap confirm.
        final deleteBtn = find.widgetWithText(TextButton, 'Delete set');
        await tester.tap(deleteBtn);
        await tester.tap(deleteBtn, warnIfMissed: false);
        await tester.pumpAndSettle();

        final confirmBtn = find.widgetWithText(ElevatedButton, 'Delete set');
        expect(confirmBtn, findsOneWidget);
        await tester.tap(confirmBtn);
        await tester.tap(confirmBtn, warnIfMissed: false);
        await tester.pump();
        expect(deleteCalls, 1);

        hold.complete(const [
          LoggedSet(
            id: 'srv-2',
            clientId: 'c2',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 7,
            weightKg: 80,
          ),
        ]);
        await tester.pumpAndSettle();

        expect(find.byType(SetEditSheet), findsNothing);
        expect(find.text('80 × 7'), findsOneWidget);
        expect(find.text('Log set 2'), findsOneWidget);
      },
    );

    testWidgets(
      'undone rows open nothing and are not buttons; done row is 48 dp button',
      (tester) async {
        final handle = tester.ensureSemantics();

        await pumpWithSets(tester, const [
          LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
        ]);

        // Done row is at least 48 dp and exposed as a button with onTapHint.
        final doneRow = find.byKey(const Key('set-row-1'));
        expectMinTapTarget(tester, doneRow, 48.0);
        final doneSemantics = tester.getSemantics(doneRow);
        expect(doneSemantics.flagsCollection.isButton, isTrue);
        expect(doneSemantics.hintOverrides?.onTapHint, 'edit this set');

        // Current (undone) row is not a button and tapping opens nothing.
        final undoneRow = find.byKey(const Key('set-row-2'));
        expect(
          tester.getSemantics(undoneRow).flagsCollection.isButton,
          isFalse,
        );
        await tester.tap(undoneRow);
        await tester.pumpAndSettle();
        expect(find.byType(SetEditSheet), findsNothing);
        handle.dispose();
      },
    );

    testWidgets(
      'tapping done row without server id or while logging opens nothing',
      (tester) async {
        final holdLog = Completer<LoggedSet>();
        when(
          () => workoutRepo.logSet(any(), any()),
        ).thenAnswer((_) => holdLog.future);

        final container = await pumpWithSets(tester, const [
          LoggedSet(
            clientId: 'c-no-id',
            exerciseId: 'ex-bench',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
          LoggedSet(
            id: 'srv-2',
            clientId: 'c-with-id',
            exerciseId: 'ex-bench',
            setNumber: 2,
            reps: 8,
            weightKg: 80,
          ),
        ]);

        // Row without server id does nothing.
        await tester.tap(find.byKey(const Key('set-row-1')));
        await tester.pumpAndSettle();
        expect(find.byType(SetEditSheet), findsNothing);

        // Start logging set 3; while isLogging is true, row with server id does nothing
        // and the pencil icon stays at OrangeColors.textSecondary (does not dim).
        await tester.tap(find.widgetWithText(ElevatedButton, 'Log set 3'));
        await tester.pump();
        expect(
          container.read(activeWorkoutControllerProvider).value!.isLogging,
          isTrue,
        );
        final editIcons = tester.widgetList<Icon>(
          find.descendant(
            of: find.byKey(const Key('set-row-2')),
            matching: find.byIcon(Icons.edit_outlined),
          ),
        );
        expect(editIcons.single.color, OrangeColors.textSecondary);
        await tester.tap(find.byKey(const Key('set-row-2')));
        await tester.pump();
        expect(find.byType(SetEditSheet), findsNothing);

        holdLog.complete(
          const LoggedSet(
            id: 'srv-3',
            clientId: 'c-3',
            exerciseId: 'ex-bench',
            setNumber: 3,
            reps: 8,
            weightKg: 80,
          ),
        );
        await tester.pumpAndSettle();
        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'sheet stays open with plain message and retry when onSave returns false',
      (tester) async {
        var calls = 0;
        await pumpAtScale(
          tester,
          Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showSetEditSheet(
                  context: ctx,
                  setNumber: 2,
                  exerciseName: 'Bench press',
                  initialWeightKg: 80,
                  initialReps: 8,
                  onSave: (_, _) async {
                    calls++;
                    return calls >= 2;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
          width: 390,
          height: 844,
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // No delete button when onDelete is null.
        expect(find.text('Delete set'), findsNothing);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.byType(SetEditSheet), findsOneWidget);
        expect(
          find.text("Couldn't save this set right now. Please try again."),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(TextButton, 'Try again'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.byType(SetEditSheet), findsNothing);
      },
    );

    testWidgets('bodyweight delete confirm message omits weight unit', (
      tester,
    ) async {
      await pumpAtScale(
        tester,
        Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showSetEditSheet(
                context: ctx,
                setNumber: 1,
                exerciseName: 'Pull up',
                initialWeightKg: 0,
                initialReps: 8,
                onSave: (_, _) async => true,
                onDelete: () async => true,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
        width: 390,
        height: 844,
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete set'));
      await tester.pumpAndSettle();
      expect(
        find.text("This removes 8 reps from Pull up. This can't be undone."),
        findsOneWidget,
      );
    });

    testWidgets(
      'edit sheet checks double-tap does not miss error state and keeps values on delete failure',
      (tester) async {
        var deleteCalls = 0;
        await pumpAtScale(
          tester,
          Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showSetEditSheet(
                  context: ctx,
                  setNumber: 2,
                  exerciseName: 'Bench press',
                  initialWeightKg: 80,
                  initialReps: 8,
                  onSave: (_, _) async => true,
                  onDelete: () async {
                    deleteCalls++;
                    if (deleteCalls == 1) {
                      throw const ApiException.server('boom');
                    }
                    return true;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
          width: 390,
          height: 844,
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
        await tester.pumpAndSettle();
        expect(find.text('82.5'), findsOneWidget);

        await tester.tap(find.widgetWithText(TextButton, 'Delete set'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete set'));
        await tester.pumpAndSettle();

        expect(find.byType(SetEditSheet), findsOneWidget);
        expect(find.text('82.5'), findsOneWidget);
        expect(
          find.text(
            'Something went wrong on our side. Please try again in a moment.',
          ),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(TextButton, 'Try again'));
        await tester.pumpAndSettle();
        expect(deleteCalls, 2);
        expect(find.byType(SetEditSheet), findsNothing);
      },
    );

    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets(
        'table with done rows and edit sheet with error hold at 360x640 @ ${scale}x',
        (tester) async {
          when(
            () => workoutRepo.updateSet(
              any(),
              any(),
              weightKg: any(named: 'weightKg'),
              reps: any(named: 'reps'),
            ),
          ).thenThrow(const ApiException.offline());

          await pumpWithSets(
            tester,
            const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-bench',
                setNumber: 1,
                reps: 8,
                weightKg: 82.5,
              ),
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-bench',
                setNumber: 2,
                reps: 8,
                weightKg: 82.5,
              ),
            ],
            width: 360,
            height: 640,
            textScale: scale,
          );
          expectNoOverflow(tester);
          expectMinTapTarget(tester, find.byKey(const Key('set-row-1')), 48.0);

          await tester.tap(find.byKey(const Key('set-row-1')));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(
            find.text('No connection. Check your internet and try again.'),
            findsOneWidget,
          );
          expectMinTapTarget(
            tester,
            find.widgetWithText(ElevatedButton, 'Save'),
            48.0,
          );
          expectMinTapTarget(
            tester,
            find.widgetWithText(TextButton, 'Delete set'),
            48.0,
          );
          expectMinTapTarget(tester, find.byTooltip('Close'), 48.0);
        },
      );
    }
  });
}
