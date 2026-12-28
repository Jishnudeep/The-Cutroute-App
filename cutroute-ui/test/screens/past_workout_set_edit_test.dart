import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/set_edit_sheet.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_orange_widgets.dart';
import 'package:cutroute/features/workouts/workout_progress_providers.dart';
import 'package:cutroute/screens/past_workout_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

Map<String, dynamic> _workoutSession({
  required String id,
  String routineName = 'Push Day A',
  String exerciseName = 'Bench press',
  String exerciseId = 'ex-bench',
  List<Map<String, dynamic>>? sets,
}) => {
  'id': id,
  'routine_id': 'rt-1',
  'routine_name': routineName,
  'start_time': '2026-12-15T17:40:00',
  'end_time': '2026-12-15T18:42:00',
  'status': 'completed',
  'local_date': '2026-12-15',
  'duration_minutes': 62,
  'effort': 8,
  'effort_label': 'Very Hard',
  'record_exercise_ids': [exerciseId],
  'sets':
      sets ??
      [
        {
          'id': '$id-s1',
          'exercise_id': exerciseId,
          'exercise_name': exerciseName,
          'set_number': 1,
          'reps': 8,
          'weight_kg': 80.0,
        },
        {
          'id': '$id-s2',
          'exercise_id': exerciseId,
          'exercise_name': exerciseName,
          'set_number': 2,
          'reps': 8,
          'weight_kg': 80.0,
        },
      ],
};

void main() {
  setUpAll(() async {
    await loadSdkFonts();
  });

  final today = DateTime(2026, 12, 15, 19, 0);

  Future<ProviderContainer> pumpPastWorkout(
    WidgetTester tester,
    FakeBackend backend, {
    String workoutId = 'w-1',
    double width = 390,
    double height = 844,
    double textScale = 1.0,
    String accessToken = 'tok-a',
  }) async {
    final store = InMemoryTokenStore(
      Tokens(access: accessToken, refresh: 'refresh-$accessToken'),
    );
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        workoutsClockProvider.overrideWithValue(() => today),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = backend;

    await pumpAtScale(
      tester,
      PastWorkoutScreen(workoutId: workoutId),
      width: width,
      height: height,
      textScale: textScale,
      container: container,
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets(
    'open exercise, edit set, save updates set row, exercise total, workout total, keeps exercise open, no delete button, and sends right PATCH',
    (tester) async {
      final handle = tester.ensureSemantics();
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [_workoutSession(id: 'w-1')],
      );
      final backend = FakeBackend([user]);
      await pumpPastWorkout(tester, backend);

      expect(find.text('Tap an exercise to fix its sets.'), findsOneWidget);

      final exRow = find.byKey(const Key('exercise-row-ex-bench'));
      expectMinTapTarget(tester, exRow, 48.0);
      expect(tester.getSemantics(exRow).flagsCollection.isButton, isTrue);
      expect(
        tester.getSemantics(exRow).flagsCollection.isExpanded,
        Tristate.isFalse,
      );
      expect(find.byKey(const Key('past-set-row-w-1-s1')), findsNothing);

      await tester.tap(exRow);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(exRow).flagsCollection.isExpanded,
        Tristate.isTrue,
      );

      final set1Row = find.byKey(const Key('past-set-row-w-1-s1'));
      expect(set1Row, findsOneWidget);
      expectMinTapTarget(tester, set1Row, 48.0);
      final set1Semantics = tester.getSemantics(set1Row);
      expect(set1Semantics.flagsCollection.isButton, isTrue);
      expect(set1Semantics.label, contains('Set 1, 80 kilograms times 8'));
      expect(set1Semantics.hintOverrides?.onTapHint, 'edit this set');

      await tester.tap(set1Row);
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsOneWidget);
      expect(find.text('Edit set 1'), findsOneWidget);
      expect(find.text('Bench press'), findsWidgets);
      expect(find.text('Delete set'), findsNothing);

      await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
      await tester.tap(find.byKey(const Key('edit-set-reps-plus')));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsNothing);
      expect(backend.workoutSetUpdateCalls, hasLength(1));
      expect(backend.workoutSetUpdateCalls.single.sessionId, 'w-1');
      expect(backend.workoutSetUpdateCalls.single.setId, 'w-1-s1');
      expect(backend.workoutSetUpdateCalls.single.body, {
        'weight_kg': 82.5,
        'reps': 9,
      });

      // Exercise stays open with updated set row.
      expect(find.byKey(const Key('past-set-row-w-1-s1')), findsOneWidget);
      expect(find.text('82.5 × 9'), findsOneWidget);

      // New volume: 82.5 * 9 + 80 * 8 = 742.5 + 640 = 1382.5 -> 1,383 kg
      expect(find.text('1,383 kg'), findsNWidgets(2));
      handle.dispose();
    },
  );

  testWidgets(
    'Save failure keeps sheet open and values with error; screen behind unchanged; retry works',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [_workoutSession(id: 'w-1')],
      );
      final backend = FakeBackend([user])..failWorkoutSetUpdate = true;
      await pumpPastWorkout(tester, backend);

      await tester.tap(find.byKey(const Key('exercise-row-ex-bench')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('past-set-row-w-1-s1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsOneWidget);
      expect(find.text('82.5'), findsOneWidget);
      expect(
        find.text(
          'Something went wrong on our side. Please try again in a moment.',
        ),
        findsOneWidget,
      );
      // Screen behind unchanged.
      expect(find.text('1,280 kg'), findsNWidgets(2));

      backend.failWorkoutSetUpdate = false;
      await tester.tap(find.widgetWithText(TextButton, 'Try again'));
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsNothing);
      expect(find.text('82.5 × 8'), findsOneWidget);
      expect(find.text('1,300 kg'), findsNWidgets(2));
    },
  );

  testWidgets(
    'double tap Save sends one request; sheet stays open with spinner and no skeleton flash until detail reload completes',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [_workoutSession(id: 'w-1')],
      );
      final holdSave = Completer<void>();
      final holdReload = Completer<void>();
      final backend = FakeBackend([user])..holdWorkoutSetUpdate = holdSave;
      await pumpPastWorkout(tester, backend);

      await tester.tap(find.byKey(const Key('exercise-row-ex-bench')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('past-set-row-w-1-s1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
      await tester.pumpAndSettle();

      final saveBtn = find.widgetWithText(ElevatedButton, 'Save');
      await tester.tap(saveBtn);
      await tester.tap(saveBtn, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(backend.workoutSetUpdateCalls, hasLength(1));
      expect(find.byType(SetEditSheet), findsOneWidget);

      // Hold the detail reload after save succeeds.
      backend.holdWorkoutDetail = holdReload;
      holdSave.complete();
      // Pump enough frames for the save future to finish and for any modal
      // close animation (if the sheet erroneously popped) to complete.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }

      // Sheet is still open with spinner, and no loading skeleton flashed behind.
      expect(find.byType(SetEditSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SetEditSheet),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.byType(OrangeSkeletonCard), findsNothing);

      holdReload.complete();
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsNothing);
      expect(find.text('82.5 × 8'), findsOneWidget);
    },
  );

  testWidgets(
    'when only the reload fails after save, sheet closes and screen shows error with retry',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [_workoutSession(id: 'w-1')],
      );
      final backend = FakeBackend([user]);
      await pumpPastWorkout(tester, backend);

      await tester.tap(find.byKey(const Key('exercise-row-ex-bench')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('past-set-row-w-1-s1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
      await tester.pumpAndSettle();

      backend.failWorkoutDetail = true;
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsNothing);
      expect(find.text('Try again'), findsOneWidget);

      backend.failWorkoutDetail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('82.5 × 8'), findsOneWidget);
    },
  );

  testWidgets(
    'after save, liftHistory, liftsList, workoutStats, workoutDetail (all entries), and active workout previous are reloaded',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [
          _workoutSession(id: 'w-1'),
          _workoutSession(id: 'w-other'),
        ],
      );
      var prevCall = 0;
      final backend = FakeBackend([user])
        ..previousBuilder = (exId) {
          prevCall++;
          if (prevCall == 1) {
            return {
              'local_date': '2026-12-15',
              'sets': [
                {'set_number': 1, 'reps': 8, 'weight_kg': 80.0},
              ],
            };
          }
          return {
            'local_date': '2026-12-15',
            'sets': [
              {'set_number': 1, 'reps': 8, 'weight_kg': 82.5},
            ],
          };
        };

      final container = await pumpPastWorkout(tester, backend);

      // Keep derived providers listened to so invalidations trigger re-fetches.
      final subHistory = container.listen(
        liftHistoryProvider('ex-bench'),
        (_, _) {},
      );
      final subLifts = container.listen(liftsListProvider, (_, _) {});
      final subStats = container.listen(workoutStatsProvider, (_, _) {});
      final subOtherDetail = container.listen(
        workoutDetailProvider('w-other'),
        (_, _) {},
      );
      addTearDown(() {
        subHistory.close();
        subLifts.close();
        subStats.close();
        subOtherDetail.close();
      });

      // Start/resume an active workout in memory holding Bench press.
      final resumeFuture = container
          .read(activeWorkoutControllerProvider.notifier)
          .resume(
            const Routine(
              id: 'rt-1',
              name: 'Push',
              exercises: [
                RoutineExercise(
                  id: 're-bench',
                  exerciseId: 'ex-bench',
                  name: 'Bench press',
                  muscleGroup: MuscleGroup.chest,
                  sortOrder: 1,
                  targetSets: 3,
                  targetRepsMin: 8,
                  startWeightKg: 80,
                ),
              ],
            ),
            WorkoutSession(
              id: 'ws-live',
              routineId: 'rt-1',
              startTime: today,
              status: 'in_progress',
              localDate: '2026-12-15',
            ),
          );
      await tester.pumpAndSettle();
      await resumeFuture;
      expect(
        container
            .read(activeWorkoutControllerProvider)
            .value!
            .exercises
            .single
            .previous!
            .sets
            .single
            .weightKg,
        80.0,
      );

      final detailCallsBefore = backend.workoutDetailCallCount;
      final historyCallsBefore = backend.liftHistoryLimitQueries.length;
      final liftsCallsBefore = backend.liftsListCallCount;
      final statsCallsBefore = backend.workoutStatsCallCount;

      await tester.tap(find.byKey(const Key('exercise-row-ex-bench')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('past-set-row-w-1-s1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      // Both w-1 and w-other detail providers fetched again.
      expect(backend.workoutDetailCallCount, detailCallsBefore + 2);
      expect(backend.liftHistoryLimitQueries.length, historyCallsBefore + 1);
      expect(backend.liftsListCallCount, liftsCallsBefore + 1);
      expect(backend.workoutStatsCallCount, statsCallsBefore + 1);
      expect(
        container
            .read(activeWorkoutControllerProvider)
            .value!
            .exercises
            .single
            .previous!
            .sets
            .single
            .weightKg,
        82.5,
      );
    },
  );

  testWidgets(
    'signing out and signing in as another user while a save is held does not refetch for the new user or bring data back',
    (tester) async {
      final userA = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [_workoutSession(id: 'w-1')],
      );
      final userB = FakeUser(
        email: 'b@test.com',
        accessToken: 'tok-b',
        workoutSessions: [_workoutSession(id: 'w-1')],
      );
      final holdSave = Completer<void>();
      final backend = FakeBackend([userA, userB])
        ..holdWorkoutSetUpdate = holdSave;
      final container = await pumpPastWorkout(tester, backend);

      final subLifts = container.listen(liftsListProvider, (_, _) {});
      final subStats = container.listen(workoutStatsProvider, (_, _) {});
      addTearDown(() {
        subLifts.close();
        subStats.close();
      });
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('exercise-row-ex-bench')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('past-set-row-w-1-s1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-set-weight-plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(backend.workoutSetUpdateCalls, hasLength(1));

      final detailCallsBeforeSwitch = backend.workoutDetailCallCount;
      final liftsCallsBeforeSwitch = backend.liftsListCallCount;
      final statsCallsBeforeSwitch = backend.workoutStatsCallCount;

      unawaited(container.read(authControllerProvider.notifier).signOut());
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      unawaited(
        container
            .read(authControllerProvider.notifier)
            .signIn('b@test.com', 'password'),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(container.read(authControllerProvider), AuthState.signedIn);

      final detailCallsAfterSwitch = backend.workoutDetailCallCount;
      final liftsCallsAfterSwitch = backend.liftsListCallCount;
      final statsCallsAfterSwitch = backend.workoutStatsCallCount;
      // Sanity check that the second user is signed in and fetched fresh data.
      expect(detailCallsAfterSwitch, greaterThan(detailCallsBeforeSwitch));
      expect(liftsCallsAfterSwitch, greaterThan(liftsCallsBeforeSwitch));
      expect(statsCallsAfterSwitch, greaterThan(statsCallsBeforeSwitch));

      holdSave.complete();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(backend.workoutDetailCallCount, detailCallsAfterSwitch);
      expect(backend.liftsListCallCount, liftsCallsAfterSwitch);
      expect(backend.workoutStatsCallCount, statsCallsAfterSwitch);
      expect(container.read(activeWorkoutControllerProvider).value, isNull);
    },
  );

  for (final scale in const [1.0, 1.3, 2.0]) {
    testWidgets(
      'open exercise with long name and edit sheet hold at 360x640 @ ${scale}x',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          workoutSessions: [
            _workoutSession(
              id: 'w-long',
              routineName: 'Upper Body Strength and Hypertrophy Session',
              exerciseName: 'Incline Barbell Bench Press With Pause',
              exerciseId: 'ex-incline',
            ),
          ],
        );
        final backend = FakeBackend([user]);
        await pumpPastWorkout(
          tester,
          backend,
          workoutId: 'w-long',
          width: 360,
          height: 640,
          textScale: scale,
        );
        expectNoOverflow(tester);

        final exRow = find.byKey(const Key('exercise-row-ex-incline'));
        await tester.scrollUntilVisible(
          exRow,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(exRow);
        await tester.pumpAndSettle();
        await tester.tap(exRow);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final setRow = find.byKey(const Key('past-set-row-w-long-s1'));
        await tester.scrollUntilVisible(
          setRow,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(setRow);
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, setRow, 48.0);

        await tester.tap(setRow);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.widgetWithText(ElevatedButton, 'Save'),
          48.0,
        );
        expectMinTapTarget(tester, find.byTooltip('Close'), 48.0);
        expect(find.text('Delete set'), findsNothing);
      },
    );
  }
}
