import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/workout_overview_sheet.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/layout_harness.dart';

Routine _supersetRoutine323() => const Routine(
  id: 'r-ss',
  name: 'Upper Supersets',
  exercises: [
    RoutineExercise(
      id: 're-a',
      exerciseId: 'ex-a',
      name: 'Bench press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 80,
      supersetGroup: 1,
    ),
    RoutineExercise(
      id: 're-b',
      exerciseId: 'ex-b',
      name: 'Barbell row',
      muscleGroup: MuscleGroup.back,
      sortOrder: 2,
      targetSets: 2,
      targetRepsMin: 10,
      startWeightKg: 70,
      supersetGroup: 1,
    ),
    RoutineExercise(
      id: 're-c',
      exerciseId: 'ex-c',
      name: 'Lateral raise',
      muscleGroup: MuscleGroup.shoulders,
      sortOrder: 3,
      targetSets: 3,
      targetRepsMin: 12,
      startWeightKg: 10,
      supersetGroup: 1,
    ),
    RoutineExercise(
      id: 're-d',
      exerciseId: 'ex-d',
      name: 'Plank',
      muscleGroup: MuscleGroup.abs,
      sortOrder: 4,
      targetSets: 2,
      targetRepsMin: 1,
      startWeightKg: 0,
    ),
  ],
);

Routine _overviewRoutine() => const Routine(
  id: 'r-ov',
  name: 'Overview Supersets',
  exercises: [
    RoutineExercise(
      id: 're-a',
      exerciseId: 'ex-a',
      name: 'Bench press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 80,
      supersetGroup: 1,
    ),
    RoutineExercise(
      id: 're-b',
      exerciseId: 'ex-b',
      name: 'Chest-supported dumbbell row',
      muscleGroup: MuscleGroup.back,
      sortOrder: 2,
      targetSets: 2,
      targetRepsMin: 10,
      startWeightKg: 30,
      supersetGroup: 1,
    ),
    RoutineExercise(
      id: 're-c',
      exerciseId: 'ex-c',
      name: 'Lateral raise',
      muscleGroup: MuscleGroup.shoulders,
      sortOrder: 3,
      targetSets: 3,
      targetRepsMin: 12,
      startWeightKg: 10,
      supersetGroup: 1,
    ),
    RoutineExercise(
      id: 're-d',
      exerciseId: 'ex-d',
      name: 'Plank',
      muscleGroup: MuscleGroup.abs,
      sortOrder: 4,
      targetSets: 2,
      targetRepsMin: 1,
      startWeightKg: 0,
    ),
  ],
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadSdkFonts();
  });

  late FakeBackend backend;
  late FakeUser user;
  late ProviderContainer container;

  Future<void> setupApp({
    Map<String, dynamic>? activeSession,
    Map<String, dynamic>? Function(String)? previousBuilder,
  }) async {
    user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      activeSession: activeSession,
    );
    backend = FakeBackend([user])..previousBuilder = previousBuilder;
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(
          InMemoryTokenStore(const Tokens(access: 'tok-a', refresh: 'ref-a')),
        ),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
      ],
    );
    container.read(apiClientProvider).dio.httpClientAdapter = backend;
  }

  tearDown(() {
    container.dispose();
  });

  Future<void> pumpWorkout(
    WidgetTester tester, {
    double width = 390,
    double height = 844,
    double textScale = 1.0,
    bool disableAnimations = false,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: OrangeTheme.data,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const ActiveWorkoutScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('ActiveWorkoutScreen supersets', () {
    testWidgets(
      'full 3,2,3 superset logs A B C rest A B C rest A C rest next with rest_seconds and superset_group',
      (tester) async {
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(_supersetRoutine323()),
        );
        await tester.pumpAndSettle();

        // Expect header bar + small line + chip labels + continuous bar.
        expect(find.byKey(const Key('superset-header-bar')), findsOneWidget);
        expect(find.text('A1 superset · Chest'), findsOneWidget);
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);
        expect(find.text('C1'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
        expect(find.byKey(const Key('superset-chip-bar-0')), findsOneWidget);
        expect(find.byKey(const Key('superset-chip-bar-1')), findsOneWidget);
        expect(find.byKey(const Key('superset-chip-bar-2')), findsOneWidget);
        expect(find.byKey(const Key('superset-chip-bar-3')), findsNothing);

        // Bar segments overlap slightly to avoid fractional-pixel hairlines and are 3 dp tall.
        final bar0 = tester.getRect(
          find.byKey(const Key('superset-chip-bar-0')),
        );
        final bar1 = tester.getRect(
          find.byKey(const Key('superset-chip-bar-1')),
        );
        final bar2 = tester.getRect(
          find.byKey(const Key('superset-chip-bar-2')),
        );
        expect(bar0.height, 3.0);
        expect(bar0.right - bar1.left, closeTo(1.0, 0.01));
        expect(bar1.right - bar2.left, closeTo(1.0, 0.01));

        final expected =
            <
              ({
                String beforeName,
                int setNum,
                int restSeconds,
                int? group,
                String afterName,
                bool restVisible,
              })
            >[
              (
                beforeName: 'Bench press',
                setNum: 1,
                restSeconds: 0,
                group: 1,
                afterName: 'Barbell row',
                restVisible: false,
              ),
              (
                beforeName: 'Barbell row',
                setNum: 1,
                restSeconds: 0,
                group: 1,
                afterName: 'Lateral raise',
                restVisible: false,
              ),
              (
                beforeName: 'Lateral raise',
                setNum: 1,
                restSeconds: 60,
                group: 1,
                afterName: 'Bench press',
                restVisible: true,
              ),
              (
                beforeName: 'Bench press',
                setNum: 2,
                restSeconds: 0,
                group: 1,
                afterName: 'Barbell row',
                restVisible: false,
              ),
              (
                beforeName: 'Barbell row',
                setNum: 2,
                restSeconds: 0,
                group: 1,
                afterName: 'Lateral raise',
                restVisible: false,
              ),
              (
                beforeName: 'Lateral raise',
                setNum: 2,
                restSeconds: 60,
                group: 1,
                afterName: 'Bench press',
                restVisible: true,
              ),
              (
                beforeName: 'Bench press',
                setNum: 3,
                restSeconds: 0,
                group: 1,
                afterName: 'Lateral raise',
                restVisible: false,
              ),
              (
                beforeName: 'Lateral raise',
                setNum: 3,
                restSeconds: 60,
                group: 1,
                afterName: 'Plank',
                restVisible: true,
              ),
            ];

        for (var i = 0; i < expected.length; i++) {
          final step = expected[i];
          expect(
            find.text(step.beforeName),
            findsOneWidget,
            reason: 'step $i before',
          );
          await tapAndSettle(
            tester,
            find.widgetWithText(ElevatedButton, 'Log set ${step.setNum}'),
          );

          final sent = backend.workoutSetLogCalls.last.body;
          expect(
            sent['rest_seconds'],
            step.restSeconds,
            reason: 'step $i rest_seconds',
          );
          expect(
            sent['superset_group'],
            step.group,
            reason: 'step $i superset_group',
          );
          expect(sent['drop_index'], 0, reason: 'step $i drop_index');
          expect(
            find.text(step.afterName),
            findsOneWidget,
            reason: 'step $i after',
          );
          expect(
            find.byKey(const Key('rest-bar')),
            step.restVisible ? findsOneWidget : findsNothing,
            reason: 'step $i rest-bar',
          );
        }

        // Now on Plank (not in a superset): no header bar, superset_group omitted.
        expect(find.byKey(const Key('superset-header-bar')), findsNothing);
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        final plankBody = backend.workoutSetLogCalls.last.body;
        expect(plankBody['rest_seconds'], 60);
        expect(plankBody.containsKey('superset_group'), isFalse);

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'going out of order: A, tap A, A again -> B no rest, B rest, B rest, A',
      (tester) async {
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(
                const Routine(
                  id: 'r-2',
                  name: 'Pair',
                  exercises: [
                    RoutineExercise(
                      id: 're-a',
                      exerciseId: 'ex-a',
                      name: 'Bench press',
                      muscleGroup: MuscleGroup.chest,
                      sortOrder: 1,
                      targetSets: 3,
                      targetRepsMin: 8,
                      startWeightKg: 80,
                      supersetGroup: 1,
                    ),
                    RoutineExercise(
                      id: 're-b',
                      exerciseId: 'ex-b',
                      name: 'Barbell row',
                      muscleGroup: MuscleGroup.back,
                      sortOrder: 2,
                      targetSets: 3,
                      targetRepsMin: 8,
                      startWeightKg: 70,
                      supersetGroup: 1,
                    ),
                  ],
                ),
              ),
        );
        await tester.pumpAndSettle();

        // Log A1 -> B, no rest
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsNothing);

        // Tap A chip, log A2 -> B, no rest
        await tester.tap(find.byKey(const Key('exercise-chip-1')));
        await tester.pumpAndSettle();
        expect(find.text('Bench press'), findsOneWidget);
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 2'),
        );
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsNothing);

        // Log B1 -> B, rest
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);

        // Log B2 -> A, rest
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 2'),
        );
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'resume lands mid-round when uneven and between rounds when even',
      (tester) async {
        // Mid-round: A=1, B=0, C=0 -> land on B
        final midSession = WorkoutSession.fromJson({
          'id': 'ws-mid',
          'routine_id': 'r-ss',
          'start_time': DateTime.now().toUtc().toIso8601String(),
          'status': 'in_progress',
          'local_date': '2026-12-28',
          'sets': [
            {
              'id': 's1',
              'client_id': 'c1',
              'exercise_id': 'ex-a',
              'set_number': 1,
              'reps': 8,
              'weight_kg': 80,
              'superset_group': 1,
            },
          ],
        });
        await setupApp(activeSession: midSession.toJson());
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .resume(_supersetRoutine323(), midSession),
        );
        await tester.pumpAndSettle();
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.text('B1 superset · Back'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        container.dispose();

        // Between rounds: A=1, B=1, C=1 -> land on A
        final betweenSession = WorkoutSession.fromJson({
          'id': 'ws-btw',
          'routine_id': 'r-ss',
          'start_time': DateTime.now().toUtc().toIso8601String(),
          'status': 'in_progress',
          'local_date': '2026-12-28',
          'sets': [
            {
              'id': 's1',
              'client_id': 'c1',
              'exercise_id': 'ex-a',
              'set_number': 1,
              'reps': 8,
              'weight_kg': 80,
            },
            {
              'id': 's2',
              'client_id': 'c2',
              'exercise_id': 'ex-b',
              'set_number': 1,
              'reps': 10,
              'weight_kg': 70,
            },
            {
              'id': 's3',
              'client_id': 'c3',
              'exercise_id': 'ex-c',
              'set_number': 1,
              'reps': 12,
              'weight_kg': 10,
            },
          ],
        });
        await setupApp(activeSession: betweenSession.toJson());
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .resume(_supersetRoutine323(), betweenSession),
        );
        await tester.pumpAndSettle();
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.text('A1 superset · Chest'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'failed log mid-round restores running rest timer and Try again reuses client_id',
      (tester) async {
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(_supersetRoutine323()),
        );
        await tester.pumpAndSettle();

        // Start a rest manually via the timer (e.g. from earlier round).
        container.read(restTimerProvider).start(45);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);

        // Fail the mid-round log (A1 -> B1, which stops the rest).
        backend.failWorkoutSetLog = true;
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );

        // Rolled back to Bench press, set 1, error visible, rest restored!
        expect(find.text('Bench press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
        expect(find.text('Try again'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);
        expect(container.read(restTimerProvider).isActive, isTrue);
        expect(
          container.read(restTimerProvider).remainingSeconds,
          greaterThanOrEqualTo(40),
        );
        final firstClientId = backend.workoutSetLogCalls.last.body['client_id'];

        // Retry succeeds with same client_id, advances to Barbell row, stops rest.
        backend.failWorkoutSetLog = false;
        await tapAndSettle(tester, find.text('Try again'));
        final retryClientId = backend.workoutSetLogCalls.last.body['client_id'];
        expect(retryClientId, firstClientId);
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsNothing);
        expect(find.text('Try again'), findsNothing);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'failed log mid-round without running rest stays without rest and Try again works',
      (tester) async {
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(_supersetRoutine323()),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('rest-bar')), findsNothing);
        backend.failWorkoutSetLog = true;
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );

        expect(find.text('Bench press'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsNothing);
        expect(find.text('Try again'), findsOneWidget);
        final firstClientId = backend.workoutSetLogCalls.last.body['client_id'];

        backend.failWorkoutSetLog = false;
        await tapAndSettle(tester, find.text('Try again'));
        expect(
          backend.workoutSetLogCalls.last.body['client_id'],
          firstClientId,
        );
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsNothing);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'deleting a set mid-round updates main count and continues properly',
      (tester) async {
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(_supersetRoutine323()),
        );
        await tester.pumpAndSettle();

        // Log A1 -> now on Barbell row (B1).
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(find.text('Barbell row'), findsOneWidget);

        // Go back to A1 and delete set 1.
        await tester.tap(find.byKey(const Key('exercise-chip-1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('set-row-1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete set'));
        await tester.pumpAndSettle();
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Delete set'),
        );

        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );

        // Log A1 again -> moves to B1 with no rest.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsNothing);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'resumed workout with old server data (no drop_index/superset_group) and drops counts main sets only',
      (tester) async {
        final sessionWithDrops = WorkoutSession.fromJson({
          'id': 'ws-drops',
          'routine_id': 'r-ss',
          'start_time': DateTime.now().toUtc().toIso8601String(),
          'status': 'in_progress',
          'local_date': '2026-12-28',
          'sets': [
            // Bench: 1 main set + 2 drops (should count as 1 main set!)
            {
              'id': 's1',
              'client_id': 'c1',
              'exercise_id': 'ex-a',
              'set_number': 1,
              'reps': 8,
              'weight_kg': 100,
              'logged_at': '2026-12-28T10:00:00Z',
            },
            {
              'id': 'd1',
              'client_id': 'cd1',
              'exercise_id': 'ex-a',
              'set_number': 1,
              'drop_index': 1,
              'reps': 6,
              'weight_kg': 80,
              'logged_at': '2026-12-28T10:00:20Z',
            },
            {
              'id': 'd2',
              'client_id': 'cd2',
              'exercise_id': 'ex-a',
              'set_number': 1,
              'drop_index': 2,
              'reps': 6,
              'weight_kg': 60,
              'logged_at': '2026-12-28T10:00:40Z',
            },
          ],
        });
        await setupApp(
          activeSession: sessionWithDrops.toJson(),
          previousBuilder: (exId) => exId == 'ex-b'
              ? {
                  'local_date': '2026-12-20',
                  'sets': [
                    {
                      'set_number': 1,
                      'drop_index': 0,
                      'reps': 9,
                      'weight_kg': 75,
                    },
                    {
                      'set_number': 1,
                      'drop_index': 1,
                      'reps': 7,
                      'weight_kg': 50,
                    },
                  ],
                }
              : null,
        );
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .resume(_supersetRoutine323(), sessionWithDrops),
        );
        await tester.pumpAndSettle();

        // Lands on B1 (Barbell row); prefill comes from last MAIN previous set (75, 9), not drop (50, 7).
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.text('75'), findsOneWidget);
        expect(find.text('9'), findsOneWidget);

        // Tap A1 chip -> shows set 2 next (not set 4!), prefills from last MAIN set (100, 8), not drop (60, 6).
        await tester.tap(find.byKey(const Key('exercise-chip-1')));
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
        expect(find.text('100'), findsOneWidget);
        expect(find.text('8'), findsOneWidget);
        // Set table has 3 rows (target), not 3+ extra rows.
        expect(find.byKey(const Key('set-row-1')), findsOneWidget);
        expect(find.byKey(const Key('set-row-2')), findsOneWidget);
        expect(find.byKey(const Key('set-row-3')), findsOneWidget);
        expect(find.byKey(const Key('set-row-4')), findsNothing);

        // Overview counts main sets only: 1/3 sets (not 3/3!).
        await tester.tap(find.byTooltip('Overview'));
        await tester.pumpAndSettle();
        expect(find.text('1/3 sets'), findsOneWidget);
        expect(find.text('Superset · Chest'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        // Finish sheet counts main sets only: 1 set logged (not 3!).
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 set logged'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'routine holding the same exercise twice handles live logging and drops without crashing',
      (tester) async {
        const dupRoutine = Routine(
          id: 'r-dup',
          name: 'Repeat Bench',
          exercises: [
            RoutineExercise(
              id: 're-1',
              exerciseId: 'ex-a',
              name: 'Bench press',
              muscleGroup: MuscleGroup.chest,
              sortOrder: 1,
              targetSets: 2,
              targetRepsMin: 8,
              startWeightKg: 80,
              supersetGroup: 1,
            ),
            RoutineExercise(
              id: 're-2',
              exerciseId: 'ex-a',
              name: 'Bench press',
              muscleGroup: MuscleGroup.chest,
              sortOrder: 2,
              targetSets: 2,
              targetRepsMin: 10,
              startWeightKg: 60,
              supersetGroup: 1,
            ),
          ],
        );
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(dupRoutine),
        );
        await tester.pumpAndSettle();

        // Log set 1 on slot 0 (A1) -> moves to slot 1 (B1) with no rest.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(find.text('B1 superset · Chest'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('rest-bar')), findsNothing);

        // Log set 1 on slot 1 (B1) -> returns to slot 0 (A1) with rest.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(find.text('A1 superset · Chest'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);

        // Finish sheet reports exactly 2 main sets logged.
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        expect(find.textContaining('2 sets logged'), findsOneWidget);

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'screen reader labels on chips, header, and overview include superset labels',
      (tester) async {
        final semHandle = tester.ensureSemantics();
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(_supersetRoutine323()),
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel(
            'Exercise 1 of 4: Bench press, superset A1, 0 of 3 sets done',
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Superset A1, Chest'), findsOneWidget);

        await tester.tap(find.byTooltip('Overview'));
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(RegExp(r'superset A1', caseSensitive: false)),
          findsWidgets,
        );

        semHandle.dispose();
        await tester.pumpWidget(const SizedBox());
      },
    );

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('holds cleanly at 360x640 with text scale $scale', (
        tester,
      ) async {
        await setupApp();
        await pumpWorkout(tester, width: 360, height: 640, textScale: scale);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(_overviewRoutine()),
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.byKey(const Key('exercise-chip-1')));

        if (scale == 1.0) {
          // Chip circles stay 44x44 at 1.0 with a superset.
          final chipCircle = find.descendant(
            of: find.byKey(const Key('exercise-chip-1')),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          );
          expect(tester.getSize(chipCircle.first), const Size(44.0, 44.0));
        }

        if (scale <= 1.3) {
          // Mid-round (log A1 -> on B1, no rest bar): steppers and log button fit in 640 high view.
          await tapAndSettle(
            tester,
            find.widgetWithText(ElevatedButton, 'Log set 1'),
          );
          expect(find.text('Chest-supported dumbbell row'), findsOneWidget);
          expect(find.byKey(const Key('rest-bar')), findsNothing);
          expectNoOverflow(tester);

          final steppersMid = find.byType(NumberStepper);
          expect(steppersMid, findsNWidgets(2));
          for (var i = 0; i < 2; i++) {
            expect(
              tester.getRect(steppersMid.at(i)).bottom,
              lessThanOrEqualTo(640.0),
            );
          }
          expect(
            tester
                .getRect(find.widgetWithText(ElevatedButton, 'Log set 1'))
                .bottom,
            lessThanOrEqualTo(640.0),
          );

          // With rest row showing: steppers and log button still fit in 640 high view.
          container.read(restTimerProvider).start(45);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('rest-bar')), findsOneWidget);
          expectNoOverflow(tester);
          for (var i = 0; i < 2; i++) {
            expect(
              tester.getRect(steppersMid.at(i)).bottom,
              lessThanOrEqualTo(640.0),
            );
          }
          expect(
            tester
                .getRect(find.widgetWithText(ElevatedButton, 'Log set 1'))
                .bottom,
            lessThanOrEqualTo(640.0),
          );
          container.read(activeWorkoutControllerProvider.notifier).skipRest();
          await tester.pumpAndSettle();
        }

        // Open overview sheet with the long-name superset routine.
        await tester.tap(find.byTooltip('Overview'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final tiles = find.descendant(
          of: find.byType(WorkoutOverviewSheet),
          matching: find.byType(ListTile),
        );
        final listView = find.descendant(
          of: find.byType(WorkoutOverviewSheet),
          matching: find.byType(ListView),
        );

        void checkVisibleTilesDoNotOverlap() {
          final count = tiles.evaluate().length;
          expect(count, greaterThanOrEqualTo(2));
          final tileRects = [
            for (var i = 0; i < count; i++) tester.getRect(tiles.at(i)),
          ];
          for (var i = 0; i < tileRects.length - 1; i++) {
            expect(
              tileRects[i].bottom,
              lessThanOrEqualTo(tileRects[i + 1].top + 0.01),
              reason: 'row $i overlaps row ${i + 1} at scale $scale',
            );
          }
        }

        if (scale == 2.0) {
          checkVisibleTilesDoNotOverlap();
          await tester.scrollUntilVisible(
            find.descendant(
              of: find.byType(WorkoutOverviewSheet),
              matching: find.text('Plank'),
            ),
            200,
            scrollable: find.descendant(
              of: listView,
              matching: find.byType(Scrollable),
            ),
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          checkVisibleTilesDoNotOverlap();
        } else {
          expect(tiles, findsNWidgets(4));
          checkVisibleTilesDoNotOverlap();
        }

        if (scale == 1.0) {
          final badgeRects = <Rect>[];
          final titleLefts = <double>[];
          for (var i = 0; i < 4; i++) {
            final tile = tiles.at(i);
            final badge = find.descendant(
              of: tile,
              matching: find.byWidgetPredicate(
                (w) => w is Container && w.decoration is BoxDecoration,
              ),
            );
            final bRect = tester.getRect(badge.first);
            expect(
              bRect.width,
              closeTo(bRect.height, 0.01),
              reason: 'badge $i should be a circle at scale 1.0',
            );
            badgeRects.add(bRect);
            final titleFinder = find.descendant(
              of: tile,
              matching: find.text(_overviewRoutine().exercises[i].name),
            );
            titleLefts.add(tester.getRect(titleFinder).left);
          }
          // Linked and unlinked badges share the same vertical centre line and names start at same x.
          for (var i = 1; i < badgeRects.length; i++) {
            expect(
              badgeRects[i].center.dx,
              closeTo(badgeRects[0].center.dx, 0.01),
              reason: 'badge $i center x mismatch',
            );
            expect(
              titleLefts[i],
              closeTo(titleLefts[0], 0.01),
              reason: 'title $i left x mismatch',
            );
          }
        }

        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets(
      'auto-scrolls chip strip when current exercise changes and respects disableAnimations',
      (tester) async {
        final longRoutine = Routine(
          id: 'r-long',
          name: 'Long',
          exercises: [
            for (var i = 0; i < 9; i++)
              RoutineExercise(
                id: 're-$i',
                exerciseId: 'ex-$i',
                name: 'Exercise ${i + 1}',
                muscleGroup: MuscleGroup.chest,
                sortOrder: i + 1,
                targetSets: 1,
                targetRepsMin: 8,
                startWeightKg: 40,
              ),
          ],
        );
        final session = WorkoutSession.fromJson({
          'id': 'ws-long',
          'routine_id': 'r-long',
          'start_time': DateTime.now().toUtc().toIso8601String(),
          'status': 'in_progress',
          'local_date': '2026-12-28',
          'sets': [
            for (var i = 0; i < 7; i++)
              {
                'id': 's-$i',
                'client_id': 'c-$i',
                'exercise_id': 'ex-$i',
                'set_number': 1,
                'reps': 8,
                'weight_kg': 40,
              },
          ],
        });
        await setupApp(activeSession: session.toJson());
        await pumpWorkout(
          tester,
          width: 360,
          height: 640,
          disableAnimations: true,
        );
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .resume(longRoutine, session),
        );
        await tester.pumpAndSettle();

        // Resumed at exercise 8 of 9: its chip should be scrolled into view.
        final stripRect = tester.getRect(find.byType(ListView).first);
        final chip8Rect = tester.getRect(
          find.byKey(const Key('exercise-chip-8')),
        );
        expect(chip8Rect.left, greaterThanOrEqualTo(stripRect.left - 0.5));
        expect(chip8Rect.right, lessThanOrEqualTo(stripRect.right + 0.5));

        // Strip height is 50 dp and chip circle is 44x44 when there are no supersets.
        expect(stripRect.height, 50.0);
        final noSsChipCircle = find.descendant(
          of: find.byKey(const Key('exercise-chip-8')),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is BoxDecoration,
          ),
        );
        expect(tester.getSize(noSsChipCircle.first), const Size(44.0, 44.0));

        // Log set 1 of exercise 8 -> advances to exercise 9, chip 9 scrolled into view.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        final chip9Rect = tester.getRect(
          find.byKey(const Key('exercise-chip-9')),
        );
        expect(chip9Rect.left, greaterThanOrEqualTo(stripRect.left - 0.5));
        expect(chip9Rect.right, lessThanOrEqualTo(stripRect.right + 0.5));

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('chip strip grows by 6 dp only when routine has a superset', (
      tester,
    ) async {
      await setupApp();
      await pumpWorkout(tester, width: 360, height: 640);
      unawaited(
        container
            .read(activeWorkoutControllerProvider.notifier)
            .start(_supersetRoutine323()),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ListView).first).height, 56.0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'sends normalized superset_group (not raw) and omits lone leftover group',
      (tester) async {
        const rawGroupRoutine = Routine(
          id: 'r-raw',
          name: 'Raw Groups',
          exercises: [
            RoutineExercise(
              id: 're-1',
              exerciseId: 'ex-1',
              name: 'Squat',
              muscleGroup: MuscleGroup.quads,
              sortOrder: 1,
              targetSets: 1,
              targetRepsMin: 5,
              startWeightKg: 100,
              supersetGroup: null,
            ),
            RoutineExercise(
              id: 're-2',
              exerciseId: 'ex-2',
              name: 'Bench press',
              muscleGroup: MuscleGroup.chest,
              sortOrder: 2,
              targetSets: 1,
              targetRepsMin: 8,
              startWeightKg: 80,
              supersetGroup: 3,
            ),
            RoutineExercise(
              id: 're-3',
              exerciseId: 'ex-3',
              name: 'Barbell row',
              muscleGroup: MuscleGroup.back,
              sortOrder: 3,
              targetSets: 1,
              targetRepsMin: 8,
              startWeightKg: 70,
              supersetGroup: 3,
            ),
          ],
        );

        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(rawGroupRoutine),
        );
        await tester.pumpAndSettle();

        // Squat (null) omits superset_group.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(
          backend.workoutSetLogCalls.last.body.containsKey('superset_group'),
          isFalse,
        );

        // Bench (raw 3) sends normalized 1.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(backend.workoutSetLogCalls.last.body['superset_group'], 1);

        // Row (raw 3) sends normalized 1.
        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(backend.workoutSetLogCalls.last.body['superset_group'], 1);

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
        container.dispose();

        // Lone leftover group [5, null] sends no superset_group.
        const loneRoutine = Routine(
          id: 'r-lone',
          name: 'Lone Group',
          exercises: [
            RoutineExercise(
              id: 're-1',
              exerciseId: 'ex-1',
              name: 'Squat',
              muscleGroup: MuscleGroup.quads,
              sortOrder: 1,
              targetSets: 1,
              targetRepsMin: 5,
              startWeightKg: 100,
              supersetGroup: 5,
            ),
            RoutineExercise(
              id: 're-2',
              exerciseId: 'ex-2',
              name: 'Plank',
              muscleGroup: MuscleGroup.abs,
              sortOrder: 2,
              targetSets: 1,
              targetRepsMin: 1,
              startWeightKg: 0,
              supersetGroup: null,
            ),
          ],
        );
        await setupApp();
        await pumpWorkout(tester);
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .start(loneRoutine),
        );
        await tester.pumpAndSettle();

        await tapAndSettle(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );
        expect(
          backend.workoutSetLogCalls.last.body.containsKey('superset_group'),
          isFalse,
        );

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
