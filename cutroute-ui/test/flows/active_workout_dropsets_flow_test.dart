import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/rest_timer.dart';
import 'package:cutroute/features/workouts/set_edit_sheet.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/layout_harness.dart';

class _MapLiftRepository implements LiftRepository {
  final Map<String, List<LiftHistoryPoint>> byExercise;
  const _MapLiftRepository(this.byExercise);

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async => byExercise[exerciseId] ?? const [];

  @override
  Future<List<LiftListItem>> lifts() async => const [];
}

LiftHistoryPoint _historyPoint(List<LiftSet> sets, {double volume = 680}) =>
    LiftHistoryPoint(
      sessionId: 'old-1',
      localDateWire: '2026-12-20',
      localDate: DateTime(2026, 12, 20),
      topWeightKg: 85,
      topReps: 8,
      est1rmKg: 107.67,
      volumeKg: volume,
      isPr: false,
      sets: sets,
    );

RoutineExercise _exercise(
  String key,
  String name, {
  int sortOrder = 1,
  int targetSets = 3,
  int targetReps = 8,
  double startWeight = 100,
  int? supersetGroup,
  MuscleGroup muscle = MuscleGroup.chest,
}) => RoutineExercise(
  id: 're-$key',
  exerciseId: 'ex-$key',
  name: name,
  muscleGroup: muscle,
  sortOrder: sortOrder,
  targetSets: targetSets,
  targetRepsMin: targetReps,
  startWeightKg: startWeight,
  supersetGroup: supersetGroup,
);

Routine _singleRoutine({String name = 'Bench press', int targetSets = 3}) =>
    Routine(
      id: 'r-single',
      name: 'Push',
      exercises: [_exercise('a', name, targetSets: targetSets)],
    );

Routine _twoExerciseRoutine() => Routine(
  id: 'r-two',
  name: 'Upper',
  exercises: [
    _exercise('a', 'Bench press', targetSets: 1),
    _exercise(
      'b',
      'Barbell row',
      sortOrder: 2,
      targetSets: 2,
      targetReps: 10,
      startWeight: 70,
      muscle: MuscleGroup.back,
    ),
  ],
);

/// Three exercises with targets 3, 2, 3.
Routine _superset323Routine() => Routine(
  id: 'r-323',
  name: 'Superset 3-2-3',
  exercises: [
    _exercise('a', 'Bench press', supersetGroup: 1),
    _exercise(
      'b',
      'Barbell row',
      sortOrder: 2,
      targetSets: 2,
      targetReps: 10,
      startWeight: 70,
      supersetGroup: 1,
      muscle: MuscleGroup.back,
    ),
    _exercise(
      'c',
      'Lateral raise',
      sortOrder: 3,
      targetReps: 12,
      startWeight: 10,
      supersetGroup: 1,
      muscle: MuscleGroup.shoulders,
    ),
  ],
);

Map<String, dynamic> _row(
  String id,
  int setNumber,
  int dropIndex,
  double weight,
  int reps, {
  String exerciseId = 'ex-a',
  String? loggedAt,
}) => {
  'id': id,
  'client_id': 'c-$id',
  'exercise_id': exerciseId,
  'set_number': setNumber,
  'drop_index': dropIndex,
  'weight_kg': weight,
  'reps': reps,
  'logged_at': ?loggedAt,
};

Map<String, dynamic> _session(
  List<Map<String, dynamic>> sets, {
  String routineId = 'r-single',
}) => {
  'id': 'ws-seed',
  'routine_id': routineId,
  'start_time': '2026-12-28T10:00:00Z',
  'status': 'in_progress',
  'local_date': '2026-12-28',
  'sets': sets,
};

/// One main set and [drops] drops on it, all with times.
List<Map<String, dynamic>> _setWithDrops(int drops) => [
  _row('m1', 1, 0, 100, 8, loggedAt: '2026-12-28T10:01:00Z'),
  for (var d = 1; d <= drops; d++)
    _row(
      'd$d',
      1,
      d,
      100.0 - 2.5 * d,
      6,
      loggedAt: '2026-12-28T10:02:${d.toString().padLeft(2, '0')}Z',
    ),
];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadSdkFonts();
  });

  late FakeBackend backend;
  late FakeUser user;
  late ProviderContainer container;
  late RestTimer timer;
  late DateTime clock;

  void setupApp({
    Map<String, dynamic>? activeSession,
    Map<String, dynamic>? Function(String)? previousBuilder,
    LiftRepository? liftRepo,
  }) {
    clock = DateTime(2026, 12, 28, 10);
    timer = RestTimer(now: () => clock, onHaptic: () {});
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
        restTimerProvider.overrideWithValue(timer),
        liftRepositoryProvider.overrideWithValue(
          liftRepo ?? const EmptyLiftRepository(),
        ),
        liftsClockProvider.overrideWithValue(() => DateTime(2026, 12, 28)),
      ],
    );
    container.read(apiClientProvider).dio.httpClientAdapter = backend;
  }

  tearDown(() {
    container.dispose();
  });

  ActiveWorkoutState workout() =>
      container.read(activeWorkoutControllerProvider).value!;

  List<LoggedSet> loggedSets([int exercise = 0]) =>
      workout().exercises[exercise].logged;

  Future<void> pumpScreen(
    WidgetTester tester, {
    double width = 390,
    double height = 844,
    double textScale = 1.0,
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
              disableAnimations: true,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const ActiveWorkoutScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> start(
    WidgetTester tester,
    Routine routine, {
    double width = 390,
    double height = 844,
    double textScale = 1.0,
  }) async {
    await pumpScreen(
      tester,
      width: width,
      height: height,
      textScale: textScale,
    );
    unawaited(
      container.read(activeWorkoutControllerProvider.notifier).start(routine),
    );
    await tester.pumpAndSettle();
  }

  /// Puts [sets] on the server as the running workout and resumes it.
  Future<void> resume(
    WidgetTester tester,
    Routine routine,
    List<Map<String, dynamic>> sets, {
    double width = 390,
    double height = 844,
    double textScale = 1.0,
  }) async {
    final data = _session(sets, routineId: routine.id);
    user.activeSession = data;
    await pumpScreen(
      tester,
      width: width,
      height: height,
      textScale: textScale,
    );
    unawaited(
      container
          .read(activeWorkoutControllerProvider.notifier)
          .resume(routine, WorkoutSession.fromJson(data)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(ElevatedButton, label);
  Finder addDrop() => find.widgetWithText(OutlinedButton, '+ Drop');
  Finder cancelDrop() => find.widgetWithText(OutlinedButton, 'Cancel');
  Finder minusReps() => find.byKey(const Key('stepper-reps-minus'));
  Finder setRow(int n) => find.byKey(Key('set-row-$n'));
  Finder part(int i) => find.byKey(Key('set-part-$i'));

  VoidCallback? addDropHandler(WidgetTester tester) =>
      tester.widget<OutlinedButton>(addDrop()).onPressed;

  Map<String, dynamic> lastSent() => backend.workoutSetLogCalls.last.body;

  Future<void> logDrop(WidgetTester tester) async {
    await tap(tester, addDrop());
    await tap(tester, button('Log drop'));
  }

  Future<void> done(WidgetTester tester) async {
    timer.stop();
    await tester.pumpWidget(const SizedBox());
  }

  group('logging drops', () {
    testWidgets(
      '+ Drop prefills from the last row, logs drops, and leaves the main set flow alone',
      (tester) async {
        setupApp();
        await start(tester, _singleRoutine());

        expect(addDrop(), findsNothing);
        await tap(tester, button('Log set 1'));

        expect(find.text('Bench press, set 1'), findsOneWidget);
        expect(addDrop(), findsOneWidget);
        expect(
          find.bySemanticsLabel('Add a drop to Bench press, set 1'),
          findsOneWidget,
        );

        await tap(tester, addDrop());
        expect(timer.isActive, isFalse);
        expect(find.byKey(const Key('rest-bar')), findsNothing);
        expect(find.text('Drop 1 for Bench press, set 1'), findsOneWidget);
        expect(button('Log drop'), findsOneWidget);
        expect(cancelDrop(), findsOneWidget);
        expect(addDrop(), findsNothing);
        expect(workout().weightKg, 80.0);
        expect(workout().reps, 8);
        expect(find.text('→ now'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Set 1, last time none, today 100 kilograms times 8, done, adding a drop',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Set 2, last time none'),
          findsOneWidget,
          reason: 'no other row is marked as current',
        );

        await tap(tester, minusReps());
        await tap(tester, minusReps());
        await tap(tester, button('Log drop'));

        expect(lastSent()['exercise_id'], 'ex-a');
        expect(lastSent()['set_number'], 1);
        expect(lastSent()['drop_index'], 1);
        expect(lastSent()['weight_kg'], 80.0);
        expect(lastSent()['reps'], 6);
        expect(lastSent()['rest_seconds'], 60);
        expect(lastSent().containsKey('superset_group'), isFalse);
        expect(timer.isActive, isTrue);

        // Back to set 2 with the main set's numbers, offer stays.
        expect(workout().dropDraft, isNull);
        expect(workout().currentSet, 2);
        expect(workout().weightKg, 100.0);
        expect(workout().reps, 8);
        expect(find.text('Bench press, set 1'), findsOneWidget);
        expect(button('Log set 2'), findsOneWidget);

        // Second drop starts from the first drop: 80 -> 65, same reps.
        await tap(tester, addDrop());
        expect(find.text('Drop 2 for Bench press, set 1'), findsOneWidget);
        expect(workout().weightKg, 65.0);
        expect(workout().reps, 6);
        await tap(tester, button('Log drop'));
        expect(lastSent()['drop_index'], 2);

        // The table shows one row for the whole set.
        expect(find.text('100 × 8'), findsOneWidget);
        expect(find.text('→ 80 × 6'), findsOneWidget);
        expect(find.text('→ 65 × 6'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Set 1, last time none, today 100 kilograms times 8, '
            'drop to 80 kilograms times 6, drop to 65 kilograms times 6, done',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Exercise 1 of 1: Bench press, 1 of 3 sets done',
          ),
          findsOneWidget,
        );

        // The next main set is prefilled from the main set, not from a drop.
        expect(workout().weightKg, 100.0);
        expect(workout().reps, 8);
        container.read(activeWorkoutControllerProvider.notifier).jumpTo(0);
        await tester.pumpAndSettle();
        expect(workout().weightKg, 100.0);
        expect(workout().currentSet, 2);

        // Finish counts main sets only.
        await tap(tester, find.widgetWithText(OutlinedButton, 'Finish'));
        expect(find.text('You currently have 1 set logged.'), findsOneWidget);
        await done(tester);
      },
    );

    testWidgets(
      'offer for the previous exercise goes there and comes back with its numbers',
      (tester) async {
        setupApp();
        await start(tester, _twoExerciseRoutine());

        await tap(tester, button('Log set 1'));
        expect(find.text('Barbell row'), findsOneWidget);
        expect(find.text('Bench press, set 1'), findsOneWidget);

        await tap(tester, find.byKey(const Key('stepper-weight-plus')));
        await tap(tester, find.byKey(const Key('stepper-reps-plus')));

        await tap(tester, addDrop());
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.text('Barbell row'), findsNothing);
        expect(workout().currentIndex, 0);
        expect(find.text('Drop 1 for Bench press, set 1'), findsOneWidget);
        expect(find.text('→ now'), findsOneWidget);

        await tap(tester, button('Log drop'));
        expect(lastSent()['exercise_id'], 'ex-a');
        expect(find.text('Barbell row'), findsOneWidget);
        expect(workout().currentIndex, 1);
        expect(workout().currentSet, 1);
        expect(workout().weightKg, 72.5);
        expect(workout().reps, 11);
        expect(find.text('Bench press, set 1'), findsOneWidget);
        await done(tester);
      },
    );

    testWidgets('double tap on Log drop sends one request', (tester) async {
      setupApp();
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));
      final callsBefore = backend.workoutSetLogCalls.length;

      backend.holdWorkoutSetLog = Completer<void>();
      await tap(tester, addDrop());
      await tester.tap(button('Log drop'));
      await tester.tap(button('Log drop'), warnIfMissed: false);
      // The request is held, so the spinner keeps the screen from settling.
      await tester.pump(const Duration(milliseconds: 100));

      expect(backend.workoutSetLogCalls.length, callsBefore + 1);
      // The drop is shown at once, and the offer waits for the request.
      expect(find.text('→ 80 × 8'), findsOneWidget);
      expect(addDrop(), findsOneWidget);
      expect(addDropHandler(tester), isNull);

      backend.holdWorkoutSetLog!.complete();
      await tester.pumpAndSettle();
      expect(backend.workoutSetLogCalls.length, callsBefore + 1);
      expect(addDropHandler(tester), isNotNull);
      await done(tester);
    });

    testWidgets('+ Drop is disabled while a set is logged or saved', (
      tester,
    ) async {
      setupApp();
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));

      backend.holdWorkoutSetLog = Completer<void>();
      await tester.tap(button('Log set 2'));
      await tester.pump();
      expect(addDropHandler(tester), isNull);
      expect(find.text('Bench press, set 2'), findsOneWidget);
      backend.holdWorkoutSetLog!.complete();
      await tester.pumpAndSettle();
      backend.holdWorkoutSetLog = null;

      backend.holdWorkoutSetUpdate = Completer<void>();
      final id = loggedSets().first.clientId;
      unawaited(
        container
            .read(activeWorkoutControllerProvider.notifier)
            .updateSet(id, 90, 8),
      );
      await tester.pump();
      expect(addDropHandler(tester), isNull);
      backend.holdWorkoutSetUpdate!.complete();
      await tester.pumpAndSettle();
      expect(addDropHandler(tester), isNotNull);
      await done(tester);
    });
  });

  group('rest and supersets', () {
    testWidgets('Cancel and system back put everything back', (tester) async {
      setupApp();
      await start(tester, _twoExerciseRoutine());

      await tap(tester, button('Log set 1'));
      await tap(tester, find.byKey(const Key('stepper-weight-plus')));
      clock = clock.add(const Duration(seconds: 20));
      expect(timer.remainingSeconds, 40);

      await tap(tester, addDrop());
      expect(timer.isActive, isFalse);
      clock = clock.add(const Duration(seconds: 90));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Leave this workout?'), findsNothing);
      expect(find.text('Barbell row'), findsOneWidget);
      expect(workout().dropDraft, isNull);
      expect(workout().currentIndex, 1);
      expect(workout().currentSet, 1);
      expect(workout().weightKg, 72.5);
      expect(workout().reps, 10);
      expect(timer.isActive, isTrue);
      expect(timer.remainingSeconds, 40, reason: 'the rest was paused');
      expect(find.text('0:40'), findsOneWidget);

      await tap(tester, addDrop());
      await tap(tester, minusReps());
      await tap(tester, cancelDrop());
      expect(find.text('Barbell row'), findsOneWidget);
      expect(workout().weightKg, 72.5);
      expect(workout().reps, 10);
      expect(timer.remainingSeconds, 40);
      expect(backend.workoutSetLogCalls, hasLength(1));

      // With no rest running, Cancel starts none.
      await tap(tester, find.widgetWithText(TextButton, 'Skip'));
      await tap(tester, addDrop());
      await tap(tester, cancelDrop());
      expect(timer.isActive, isFalse);

      // Without a drop being set up, back asks before leaving.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Leave this workout?'), findsOneWidget);
      await tap(tester, find.widgetWithText(TextButton, 'Stay'));
      await done(tester);
    });

    testWidgets('chip, overview and set taps cancel the drop first', (
      tester,
    ) async {
      setupApp();
      await start(tester, _twoExerciseRoutine());
      await tap(tester, button('Log set 1'));

      // Chip.
      await tap(tester, addDrop());
      await tap(tester, find.byKey(const Key('exercise-chip-2')));
      expect(workout().dropDraft, isNull);
      expect(find.text('Barbell row'), findsOneWidget);
      expect(button('Log set 1'), findsOneWidget);
      expect(timer.isActive, isTrue);

      // Chip of the exercise the drop is on: it goes there, without the drop.
      await tap(tester, addDrop());
      await tap(tester, find.byKey(const Key('exercise-chip-1')));
      expect(workout().dropDraft, isNull);
      expect(workout().currentIndex, 0);
      expect(workout().weightKg, 100.0);
      expect(button('Log set 2'), findsOneWidget);
      await tap(tester, find.byKey(const Key('exercise-chip-2')));

      // Overview row.
      await tap(tester, addDrop());
      await tap(tester, find.byTooltip('Overview'));
      await tap(tester, find.text('Barbell row').last);
      expect(workout().dropDraft, isNull);
      expect(workout().currentIndex, 1);
      expect(timer.isActive, isTrue);

      // A set in the table.
      await tap(tester, addDrop());
      await tap(tester, setRow(1));
      expect(find.text('Edit set 1'), findsOneWidget);
      expect(workout().dropDraft, isNull);
      expect(timer.isActive, isTrue);
      await tap(tester, find.byTooltip('Close'));
      expect(find.text('Barbell row'), findsOneWidget);
      await done(tester);
    });

    testWidgets('the finish sheet leaves the drop setup alone', (tester) async {
      setupApp();
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));
      await tap(tester, addDrop());
      await tap(tester, minusReps());

      await tap(tester, find.widgetWithText(OutlinedButton, 'Finish'));
      expect(find.text('You currently have 1 set logged.'), findsOneWidget);
      await tap(tester, find.widgetWithText(OutlinedButton, 'Keep going'));
      expect(find.text('Drop 1 for Bench press, set 1'), findsOneWidget);
      expect(workout().reps, 7);
      expect(timer.isActive, isFalse);
      await done(tester);
    });

    testWidgets(
      'superset with targets 3, 2, 3: drops rest only when the round is finished',
      (tester) async {
        setupApp();
        await start(tester, _superset323Routine());

        // A, then a drop on A while B and C have not done the round.
        await tap(tester, button('Log set 1'));
        expect(find.text('Barbell row'), findsOneWidget);
        await logDrop(tester);
        expect(lastSent()['exercise_id'], 'ex-a');
        expect(lastSent()['rest_seconds'], 0);
        expect(lastSent()['superset_group'], 1);
        expect(timer.isActive, isFalse);
        expect(find.text('Barbell row'), findsOneWidget);

        // B, C, then a drop on the last member: the round is over.
        await tap(tester, button('Log set 1'));
        await tap(tester, button('Log set 1'));
        expect(timer.isActive, isTrue);
        clock = clock.add(const Duration(seconds: 25));
        await logDrop(tester);
        expect(lastSent()['exercise_id'], 'ex-c');
        expect(lastSent()['rest_seconds'], 60);
        expect(timer.remainingSeconds, 60, reason: 'a fresh rest');
        expect(find.text('Bench press'), findsOneWidget);

        // Round 2.
        await tap(tester, button('Log set 2'));
        await tap(tester, button('Log set 2'));
        await tap(tester, button('Log set 2'));

        // Round 3: A, drop on A while C is still to do.
        await tap(tester, button('Log set 3'));
        expect(find.text('Lateral raise'), findsOneWidget);
        await logDrop(tester);
        expect(lastSent()['exercise_id'], 'ex-a');
        expect(lastSent()['set_number'], 3);
        expect(lastSent()['rest_seconds'], 0);
        expect(timer.isActive, isFalse);
        expect(find.text('Lateral raise'), findsOneWidget);

        // Drop after the last set of the superset.
        await tap(tester, button('Log set 3'));
        await logDrop(tester);
        expect(lastSent()['exercise_id'], 'ex-c');
        expect(lastSent()['rest_seconds'], 60);
        expect(timer.isActive, isTrue);
        await done(tester);
      },
    );
  });

  group('failures', () {
    testWidgets(
      'a failed drop goes back to the setup, keeps the paused rest, and retries with the same id',
      (tester) async {
        setupApp();
        await start(tester, _singleRoutine());
        await tap(tester, button('Log set 1'));
        clock = clock.add(const Duration(seconds: 15));

        backend.failWorkoutSetLog = true;
        await tap(tester, addDrop());
        await tap(tester, minusReps());
        await tap(tester, button('Log drop'));

        final failedId = lastSent()['client_id'];
        expect(find.text('Drop 1 for Bench press, set 1'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(button('Log drop'), findsOneWidget);
        expect(timer.isActive, isFalse, reason: 'the rest we started stops');
        expect(workout().weightKg, 80.0);
        expect(workout().reps, 7);
        expect(find.text('→ 80 × 7'), findsNothing);
        expect(loggedSets(), hasLength(1));
        expect(workout().dropDraft?.pausedRestSeconds, 45);

        backend.failWorkoutSetLog = false;
        await tap(tester, find.text('Try again'));
        expect(lastSent()['client_id'], failedId);
        expect(lastSent()['drop_index'], 1);
        expect(lastSent()['reps'], 7);
        expect(find.text('Try again'), findsNothing);
        expect(find.text('→ 80 × 7'), findsOneWidget);
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);
        expect(timer.remainingSeconds, 60);
        expect(workout().currentSet, 2);
        expect(workout().weightKg, 100.0);
        await done(tester);
      },
    );

    testWidgets(
      'a failed drop then Cancel resumes the rest, and the next main set reuses the id',
      (tester) async {
        setupApp();
        await start(tester, _singleRoutine());
        await tap(tester, button('Log set 1'));
        clock = clock.add(const Duration(seconds: 15));

        backend.failWorkoutSetLog = true;
        await logDrop(tester);
        final failedId = lastSent()['client_id'];
        clock = clock.add(const Duration(seconds: 30));

        await tap(tester, cancelDrop());
        expect(find.text('Try again'), findsNothing);
        expect(timer.remainingSeconds, 45);
        expect(workout().weightKg, 100.0);

        backend.failWorkoutSetLog = false;
        await tap(tester, button('Log set 2'));
        expect(lastSent()['client_id'], failedId);
        expect(lastSent()['drop_index'], 0);
        expect(lastSent()['set_number'], 2);
        await done(tester);
      },
    );

    testWidgets(
      'moving to another exercise during a failing drop makes it the place to go back to',
      (tester) async {
        setupApp();
        await start(tester, _twoExerciseRoutine());
        await tap(tester, button('Log set 1'));
        await tap(tester, find.byKey(const Key('exercise-chip-1')));
        expect(button('Log set 2'), findsOneWidget);

        backend.holdWorkoutSetLog = Completer<void>();
        backend.failWorkoutSetLog = true;
        await tap(tester, addDrop());
        await tester.tap(button('Log drop'));
        await tester.pump();
        await tester.tap(find.byKey(const Key('exercise-chip-2')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('stepper-reps-plus')));
        await tester.pump();
        backend.holdWorkoutSetLog!.complete();
        await tester.pumpAndSettle();

        expect(find.text('Drop 1 for Bench press, set 1'), findsOneWidget);
        expect(find.text('Bench press'), findsOneWidget);
        expect(workout().weightKg, 80.0);
        expect(workout().reps, 8);

        await tap(tester, cancelDrop());
        expect(find.text('Barbell row'), findsOneWidget);
        expect(workout().currentIndex, 1);
        expect(workout().weightKg, 70.0);
        expect(workout().reps, 11);
        await done(tester);
      },
    );

    testWidgets('skipping the new rest during a failing drop leaves no rest', (
      tester,
    ) async {
      setupApp();
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));

      backend.holdWorkoutSetLog = Completer<void>();
      backend.failWorkoutSetLog = true;
      await tap(tester, addDrop());
      await tester.tap(button('Log drop'));
      await tester.pump();
      await tester.tap(find.widgetWithText(TextButton, 'Skip'));
      await tester.pump();
      backend.holdWorkoutSetLog!.complete();
      await tester.pumpAndSettle();

      expect(timer.isActive, isFalse);
      await tap(tester, cancelDrop());
      expect(timer.isActive, isFalse);
      await done(tester);
    });

    testWidgets('discarding during a drop request stays quiet', (tester) async {
      setupApp();
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));

      backend.holdWorkoutSetLog = Completer<void>();
      backend.failWorkoutSetLog = true;
      await tap(tester, addDrop());
      await tester.tap(button('Log drop'));
      await tester.pump();
      unawaited(
        container.read(activeWorkoutControllerProvider.notifier).discard(),
      );
      await tester.pumpAndSettle();
      backend.holdWorkoutSetLog!.complete();
      await tester.pumpAndSettle();

      expect(container.read(activeWorkoutControllerProvider).value, isNull);
      expect(timer.isActive, isFalse);
      expect(tester.takeException(), isNull);
      await done(tester);
    });

    testWidgets('a failed main set gives the offer back to the set before', (
      tester,
    ) async {
      setupApp();
      await start(tester, _singleRoutine());

      backend.failWorkoutSetLog = true;
      await tap(tester, button('Log set 1'));
      expect(addDrop(), findsNothing);

      backend.failWorkoutSetLog = false;
      await tap(tester, find.text('Try again'));
      expect(find.text('Bench press, set 1'), findsOneWidget);

      backend.failWorkoutSetLog = true;
      await tap(tester, button('Log set 2'));
      expect(find.text('Bench press, set 1'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      // Setting up a drop takes the main set's error off the screen.
      await tap(tester, addDrop());
      expect(find.text('Try again'), findsNothing);
      await done(tester);
    });
  });

  group('the offer', () {
    testWidgets('on resume it names the main set with the latest time', (
      tester,
    ) async {
      setupApp();
      await resume(tester, _twoExerciseRoutine(), [
        _row('m-a', 1, 0, 100, 8, loggedAt: '2026-12-28T10:05:00Z'),
        _row(
          'm-b',
          1,
          0,
          70,
          10,
          exerciseId: 'ex-b',
          loggedAt: '2026-12-28T10:03:00Z',
        ),
        _row(
          'd-b',
          1,
          1,
          55,
          8,
          exerciseId: 'ex-b',
          loggedAt: '2026-12-28T10:06:00Z',
        ),
      ]);
      expect(find.text('Barbell row'), findsOneWidget);
      expect(find.text('Bench press, set 1'), findsOneWidget);
      expect(addDrop(), findsOneWidget);

      // Without times there is nothing to offer. Old rows also have no
      // drop_index.
      final noTimes = _row('m-a', 1, 0, 100, 8)..remove('drop_index');
      await resume(tester, _twoExerciseRoutine(), [noTimes]);
      expect(find.text('Barbell row'), findsOneWidget);
      expect(addDrop(), findsNothing);
      await done(tester);
    });

    testWidgets('it stops after 20 drops on one set', (tester) async {
      setupApp();
      await resume(tester, _singleRoutine(), _setWithDrops(19));
      await tap(tester, addDrop());
      expect(find.text('Drop 20 for Bench press, set 1'), findsOneWidget);
      await tap(tester, button('Log drop'));
      expect(lastSent()['drop_index'], 20);
      expect(addDrop(), findsNothing);
      expect(find.text('Bench press, set 1'), findsNothing);
      await done(tester);
    });

    testWidgets('the next drop follows the highest number, not the count', (
      tester,
    ) async {
      setupApp();
      await resume(tester, _singleRoutine(), [
        _row('m1', 1, 0, 100, 8, loggedAt: '2026-12-28T10:01:00Z'),
        _row('d1', 1, 1, 80, 6, loggedAt: '2026-12-28T10:01:10Z'),
        _row('d3', 1, 3, 65, 5, loggedAt: '2026-12-28T10:01:30Z'),
      ]);

      await tap(tester, addDrop());
      expect(find.text('Drop 4 for Bench press, set 1'), findsOneWidget);
      await tap(tester, button('Log drop'));

      expect(lastSent()['drop_index'], 4);
      await done(tester);
    });

    testWidgets('it goes when its set is deleted, not back to the set before', (
      tester,
    ) async {
      setupApp();
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));
      await tap(tester, button('Log set 2'));
      expect(find.text('Bench press, set 2'), findsOneWidget);

      await tap(tester, setRow(2));
      await tap(tester, find.widgetWithText(TextButton, 'Delete set'));
      await tap(tester, button('Delete set'));

      expect(addDrop(), findsNothing);
      expect(button('Log set 2'), findsOneWidget);
      await done(tester);
    });
  });

  group('edit and delete', () {
    /// Set 1: 100x8, 80x6, 65x5. Set 2: 100x8, 80x6.
    Future<void> twoSetsWithDrops(WidgetTester tester) async {
      await resume(tester, _singleRoutine(), [
        _row('m1', 1, 0, 100, 8, loggedAt: '2026-12-28T10:01:00Z'),
        _row('d1', 1, 1, 80, 6, loggedAt: '2026-12-28T10:01:10Z'),
        _row('d2', 1, 2, 65, 5, loggedAt: '2026-12-28T10:01:20Z'),
        _row('m2', 2, 0, 100, 8, loggedAt: '2026-12-28T10:03:00Z'),
        _row('d3', 2, 1, 80, 6, loggedAt: '2026-12-28T10:03:10Z'),
      ]);
    }

    List<(int, int, double)> rows() => [
      for (final s in loggedSets()) (s.setNumber, s.dropIndex, s.weightKg),
    ];

    testWidgets('a row with drops asks which part, then edits that row', (
      tester,
    ) async {
      setupApp();
      await twoSetsWithDrops(tester);

      await tap(tester, setRow(1));
      expect(find.text('Set 1'), findsOneWidget);
      expect(find.text('Choose which part to change'), findsOneWidget);
      for (final (i, label, value) in [
        (0, 'Main set', '100 × 8'),
        (1, 'Drop 1', '80 × 6'),
        (2, 'Drop 2', '65 × 5'),
      ]) {
        expect(
          find.descendant(of: part(i), matching: find.text(label)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: part(i), matching: find.text(value)),
          findsOneWidget,
        );
      }
      expect(part(3), findsNothing);
      expect(
        find.bySemanticsLabel('Drop 1, 80 kilograms times 6'),
        findsOneWidget,
      );

      await tap(tester, part(2));
      expect(find.text('Choose which part to change'), findsNothing);
      expect(find.text('Edit set 1, drop 2'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Delete drop'), findsOneWidget);
      await tap(tester, find.byKey(const Key('edit-set-weight-minus')));
      await tap(tester, button('Save'));

      expect(backend.workoutSetUpdateCalls.single.setId, 'd2');
      expect(find.text('→ 62.5 × 5'), findsOneWidget);
      expect(workout().weightKg, 100.0);
      expect(workout().reps, 8);

      // The main set of the last row still moves the steppers.
      await tap(tester, setRow(2));
      await tap(tester, part(0));
      expect(find.text('Edit set 2'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Delete set'), findsOneWidget);
      await tap(tester, find.byKey(const Key('edit-set-weight-plus')));
      await tap(tester, button('Save'));
      expect(workout().weightKg, 102.5);
      await done(tester);
    });

    testWidgets('a double tap on a part opens one edit sheet', (tester) async {
      setupApp();
      await twoSetsWithDrops(tester);
      await tap(tester, setRow(1));
      await tester.tap(part(1));
      await tester.tap(part(1), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(SetEditSheet), findsOneWidget);
      await tap(tester, find.byTooltip('Close'));
      expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      expect(button('Log set 3'), findsOneWidget);
      await done(tester);
    });

    testWidgets('two fingers in the part sheet never pop the workout', (
      tester,
    ) async {
      setupApp();
      await twoSetsWithDrops(tester);

      /// Both are down before either lifts, so both taps arrive.
      Future<void> tapTogether(Finder first, Finder second) async {
        final a = await tester.startGesture(tester.getCenter(first));
        final b = await tester.startGesture(tester.getCenter(second));
        await a.up();
        await b.up();
        await tester.pumpAndSettle();
      }

      await tap(tester, setRow(1));
      await tapTogether(part(0), part(1));
      expect(find.byType(SetEditSheet), findsOneWidget);
      await tap(tester, find.byTooltip('Close'));
      expect(find.byType(ActiveWorkoutScreen), findsOneWidget);

      await tap(tester, setRow(1));
      await tapTogether(part(1), find.byTooltip('Close'));
      expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      expect(button('Log set 3'), findsOneWidget);
      await done(tester);
    });

    testWidgets(
      'editing a drop never moves the steppers, even when they match',
      (tester) async {
        setupApp();
        await resume(tester, _singleRoutine(), [
          _row('m1', 1, 0, 100, 8, loggedAt: '2026-12-28T10:01:00Z'),
          _row('d1', 1, 1, 100, 8, loggedAt: '2026-12-28T10:01:10Z'),
        ]);
        expect(workout().weightKg, 100.0);
        expect(workout().reps, 8);

        await tap(tester, setRow(1));
        await tap(tester, part(1));
        await tap(tester, find.byKey(const Key('edit-set-weight-minus')));
        await tap(tester, button('Save'));

        expect(find.text('→ 97.5 × 8'), findsOneWidget);
        expect(workout().weightKg, 100.0);
        await done(tester);
      },
    );

    testWidgets(
      'deleting a middle drop renumbers, deleting a main set removes its drops',
      (tester) async {
        setupApp();
        await twoSetsWithDrops(tester);

        await tap(tester, setRow(1));
        await tap(tester, part(1));
        expect(find.text('Edit set 1, drop 1'), findsOneWidget);
        await tap(tester, find.widgetWithText(TextButton, 'Delete drop'));
        expect(find.text('Delete drop 1 of set 1?'), findsOneWidget);
        expect(
          find.text(
            "This removes 80 kg × 6 from Bench press. This can't be undone.",
          ),
          findsOneWidget,
        );
        await tap(tester, button('Delete drop'));

        expect(rows(), [
          (1, 0, 100.0),
          (1, 1, 65.0),
          (2, 0, 100.0),
          (2, 1, 80.0),
        ]);
        expect(find.text('Bench press, set 2'), findsOneWidget);
        expect(button('Log set 3'), findsOneWidget);

        await tap(tester, setRow(1));
        await tap(tester, part(0));
        await tap(tester, find.widgetWithText(TextButton, 'Delete set'));
        expect(find.text('Delete set 1 and its drop?'), findsOneWidget);
        expect(
          find.text(
            "This removes 100 kg × 8 and its drop from Bench press. This can't be undone.",
          ),
          findsOneWidget,
        );
        await tap(tester, button('Delete set'));

        // Set 2 is now set 1 and keeps its drop.
        expect(rows(), [(1, 0, 100.0), (1, 1, 80.0)]);
        expect(workout().currentSet, 2);
        expect(button('Log set 2'), findsOneWidget);
        expect(find.text('Bench press, set 1'), findsOneWidget);
        await done(tester);
      },
    );

    testWidgets('when the set is already gone the workout is reloaded', (
      tester,
    ) async {
      setupApp();
      await twoSetsWithDrops(tester);
      await tap(tester, setRow(1));
      await tap(tester, part(1));

      // Another device deleted set 1 and its drops.
      user.activeSession!['sets'] = [
        _row('m2', 1, 0, 100, 8, loggedAt: '2026-12-28T10:03:00Z'),
        _row('d3', 1, 1, 80, 6, loggedAt: '2026-12-28T10:03:10Z'),
      ];
      await tap(tester, find.widgetWithText(TextButton, 'Delete drop'));
      await tap(tester, button('Delete drop'));

      expect(find.byType(SetEditSheet), findsNothing);
      expect(rows(), [(1, 0, 100.0), (1, 1, 80.0)]);
      expect(workout().currentSet, 2);
      expect(button('Log set 2'), findsOneWidget);
      expect(find.text('Bench press, set 1'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a failed drop delete keeps the sheet and names the drop', (
      tester,
    ) async {
      setupApp();
      await twoSetsWithDrops(tester);
      await tap(tester, setRow(1));
      await tap(tester, part(1));
      backend.failWorkoutSetDelete = true;
      await tap(tester, find.widgetWithText(TextButton, 'Delete drop'));
      await tap(tester, button('Delete drop'));

      expect(find.byType(SetEditSheet), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      backend.failWorkoutSetDelete = false;
      await tap(tester, find.text('Try again'));
      expect(find.byType(SetEditSheet), findsNothing);
      expect(loggedSets(), hasLength(4));
      await done(tester);
    });

    testWidgets('a main set with two drops says how many go with it', (
      tester,
    ) async {
      setupApp();
      await twoSetsWithDrops(tester);
      await tap(tester, setRow(1));
      await tap(tester, part(0));
      await tap(tester, find.widgetWithText(TextButton, 'Delete set'));
      expect(find.text('Delete set 1 and its 2 drops?'), findsOneWidget);
      expect(
        find.text(
          "This removes 100 kg × 8 and its 2 drops from Bench press. This can't be undone.",
        ),
        findsOneWidget,
      );
      await tap(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(backend.workoutSetDeleteCalls, isEmpty);
      await done(tester);
    });

    testWidgets('deleting a set leaves the other exercise alone', (
      tester,
    ) async {
      setupApp();
      await resume(tester, _twoExerciseRoutine(), [
        _row('m1', 1, 0, 100, 8, loggedAt: '2026-12-28T10:01:00Z'),
        _row('d1', 1, 1, 80, 6, loggedAt: '2026-12-28T10:01:10Z'),
        _row(
          'b1',
          1,
          0,
          70,
          10,
          exerciseId: 'ex-b',
          loggedAt: '2026-12-28T10:03:00Z',
        ),
        _row(
          'bd',
          1,
          1,
          55,
          8,
          exerciseId: 'ex-b',
          loggedAt: '2026-12-28T10:03:10Z',
        ),
      ]);

      await tap(tester, find.byKey(const Key('exercise-chip-1')));
      await tap(tester, setRow(1));
      await tap(tester, part(0));
      await tap(tester, find.widgetWithText(TextButton, 'Delete set'));
      await tap(tester, button('Delete set'));

      expect(loggedSets(), isEmpty);
      expect([for (final s in loggedSets(1)) s.id], ['b1', 'bd']);
      await tap(tester, find.byKey(const Key('exercise-chip-2')));
      expect(find.text('70 × 10'), findsOneWidget);
      expect(find.text('→ 55 × 8'), findsOneWidget);
      await done(tester);
    });
  });

  group('what counts', () {
    testWidgets(
      'Last time shows its drops, and a heavy drop never gets or blocks Best',
      (tester) async {
        setupApp(
          liftRepo: _MapLiftRepository({
            'ex-a': [
              _historyPoint(const [
                LiftSet(setNumber: 1, reps: 8, weightKg: 85),
                LiftSet(setNumber: 1, dropIndex: 1, reps: 20, weightKg: 85),
              ]),
            ],
          }),
          previousBuilder: (_) => {
            'local_date': '2026-12-20',
            'sets': [
              {'set_number': 1, 'drop_index': 0, 'weight_kg': 85, 'reps': 8},
              {'set_number': 1, 'drop_index': 1, 'weight_kg': 65, 'reps': 6},
              {'set_number': 2, 'weight_kg': 80, 'reps': 8},
            ],
          },
        );
        await resume(tester, _singleRoutine(), [
          _row('m1', 1, 0, 80, 8, loggedAt: '2026-12-28T10:01:00Z'),
          _row('d1', 1, 1, 120, 10, loggedAt: '2026-12-28T10:01:10Z'),
        ]);
        expect(find.text('Best'), findsNothing);
        expect(find.text('85 × 8'), findsOneWidget);
        expect(find.text('→ 65 × 6'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Set 2, last time 80 kilograms times 8, current set',
          ),
          findsOneWidget,
        );

        // 90 x 8 beats the best main set from before (85 x 8), though not the
        // old drop of 85 x 20.
        container.read(activeWorkoutControllerProvider.notifier).setWeight(90);
        await tester.pumpAndSettle();
        await tap(tester, button('Log set 2'));
        expect(find.text('Best'), findsOneWidget);
        await done(tester);
      },
    );

    testWidgets('drops count in the volume block', (tester) async {
      setupApp(
        liftRepo: _MapLiftRepository({
          'ex-a': [
            _historyPoint(const [LiftSet(setNumber: 1, reps: 8, weightKg: 85)]),
          ],
        }),
      );
      await start(tester, _singleRoutine());
      await tap(tester, button('Log set 1'));
      expect(
        find.bySemanticsLabel(RegExp('800 kg so far today')),
        findsWidgets,
      );
      await logDrop(tester);
      expect(
        find.bySemanticsLabel(RegExp('1,440 kg so far today')),
        findsWidgets,
      );
      await done(tester);
    });
  });

  group('layout at 360x640', () {
    const view = Size(360, 640);
    const longName = 'Chest-supported dumbbell row';
    final offerRow = find.byKey(const Key('drop-offer-row'));
    final restBar = find.byKey(const Key('rest-bar'));
    final banner = find.byType(ErrorBanner);

    /// Each widget is inside the screen and below the one before it.
    void expectStacked(WidgetTester tester, List<Finder> topToBottom) {
      var previousBottom = 0.0;
      for (final finder in topToBottom) {
        expect(finder, findsOneWidget);
        final rect = tester.getRect(finder);
        expect(
          rect.top,
          greaterThanOrEqualTo(previousBottom - 0.01),
          reason: '$finder overlaps what is above it',
        );
        expect(rect.left, greaterThanOrEqualTo(-0.01), reason: '$finder');
        expect(
          rect.right,
          lessThanOrEqualTo(view.width + 0.01),
          reason: '$finder',
        );
        previousBottom = rect.bottom;
      }
      expect(previousBottom, lessThanOrEqualTo(view.height + 0.01));
    }

    void expectRowPartsApart(WidgetTester tester, Finder name, Finder action) {
      final nameRect = tester.getRect(name);
      final actionRect = tester.getRect(action);
      expect(nameRect.right, lessThanOrEqualTo(actionRect.left + 0.01));
      expect(
        tester.getRect(offerRow).contains(actionRect.center),
        isTrue,
        reason: 'button inside its row',
      );
    }

    /// The pill's outline keeps clear of the divider under its row.
    void expectClearOfDivider(WidgetTester tester, Finder pill) {
      final pillRect = tester.getRect(pill);
      final dividers = find.byType(Divider);
      final tops = [
        for (var i = 0; i < dividers.evaluate().length; i++)
          tester.getRect(dividers.at(i)).top,
      ].where((top) => top > pillRect.center.dy).toList()..sort();
      expect(tops, isNotEmpty);
      expect(tops.first - pillRect.bottom, greaterThanOrEqualTo(3.99));
    }

    /// Title, exercise name and hint of the part sheet, one below the other.
    void expectPartSheetHeader(WidgetTester tester, String name, int set) {
      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      final title = tester.getRect(inSheet('Set $set'));
      final exercise = tester.getRect(inSheet(name));
      final hint = tester.getRect(inSheet('Choose which part to change'));
      final close = tester.getRect(find.byTooltip('Close'));
      expect(exercise.top, greaterThanOrEqualTo(title.bottom - 0.01));
      expect(hint.top, greaterThanOrEqualTo(exercise.bottom - 0.01));
      expect(exercise.left, greaterThanOrEqualTo(0));
      expect(exercise.right, lessThanOrEqualTo(close.left + 0.01));
      final paragraph = tester.renderObject<RenderParagraph>(inSheet(name));
      expect(paragraph.didExceedMaxLines, isFalse);
    }

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('offer, running rest and error banner at $scale', (
        tester,
      ) async {
        setupApp();
        await start(
          tester,
          _singleRoutine(name: longName),
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        await tap(tester, button('Log set 1'));
        expectNoOverflow(tester);
        expectMinTapTarget(tester, addDrop());
        final label = find.text('$longName, set 1');
        expectRowPartsApart(tester, label, addDrop());
        if (scale == 1.0) {
          expect(tester.getSize(offerRow).height, 48.0);
        }

        final steppers = find.byType(NumberStepper);
        final controls = [
          offerRow,
          restBar,
          if (scale <= 1.3) ...[steppers.at(0), steppers.at(1)],
          button('Log set 2'),
        ];
        expectStacked(tester, controls);
        expectClearOfDivider(tester, addDrop());

        backend.failWorkoutSetLog = true;
        await tap(tester, button('Log set 2'));
        expectNoOverflow(tester);
        expect(restBar, findsOneWidget);
        expectStacked(tester, [
          offerRow,
          restBar,
          if (scale <= 1.3) ...[steppers.at(0), steppers.at(1)],
          banner,
          button('Log set 2'),
        ]);
        await done(tester);
      });

      testWidgets('drop setup with its error banner at $scale', (tester) async {
        setupApp();
        await start(
          tester,
          _singleRoutine(name: longName),
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        await tap(tester, button('Log set 1'));
        backend.failWorkoutSetLog = true;
        await logDrop(tester);
        expectNoOverflow(tester);
        expectMinTapTarget(tester, cancelDrop());
        expectRowPartsApart(
          tester,
          find.text('Drop 1 for $longName, set 1'),
          cancelDrop(),
        );
        final steppers = find.byType(NumberStepper);
        expectStacked(tester, [
          offerRow,
          if (scale <= 1.3) ...[steppers.at(0), steppers.at(1)],
          banner,
          button('Log drop'),
        ]);
        if (scale <= 1.3) expectClearOfDivider(tester, cancelDrop());
        await done(tester);
      });

      testWidgets('table row with three drops and its sheets at $scale', (
        tester,
      ) async {
        setupApp();
        await resume(
          tester,
          _singleRoutine(name: longName),
          _setWithDrops(3),
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        expectNoOverflow(tester);

        final parts = [
          find.textContaining('100 × 8'),
          find.text('→ 97.5 × 6'),
          find.text('→ 95 × 6'),
          find.text('→ 92.5 × 6'),
        ];
        final rowRect = tester.getRect(setRow(1));
        final partRects = <Rect>[];
        for (final finder in parts) {
          expect(finder, findsOneWidget);
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(rowRect.left));
          expect(rect.right, lessThanOrEqualTo(rowRect.right));
          expect(rect.bottom, lessThanOrEqualTo(rowRect.bottom));
          for (final other in partRects) {
            expect(rect.overlaps(other.deflate(0.01)), isFalse);
          }
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          expect(paragraph.didExceedMaxLines, isFalse);
          partRects.add(rect);
        }

        await tester.ensureVisible(setRow(1));
        await tester.pumpAndSettle();
        await tap(tester, setRow(1));
        expectNoOverflow(tester);
        expectPartSheetHeader(tester, longName, 1);
        for (var i = 0; i < 4; i++) {
          await tester.ensureVisible(part(i));
          await tester.pumpAndSettle();
          expectMinTapTarget(tester, part(i));
          final rect = tester.getRect(part(i));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(view.width));
          expect(rect.bottom, lessThanOrEqualTo(view.height));
        }
        expectMinTapTarget(tester, find.byTooltip('Close'));

        await tester.ensureVisible(part(3));
        await tester.pumpAndSettle();
        await tap(tester, part(3));
        expectNoOverflow(tester);
        expect(find.text('Edit set 1, drop 3'), findsOneWidget);
        final delete = find.widgetWithText(TextButton, 'Delete drop');
        await tester.ensureVisible(delete);
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, delete);
        await tap(tester, delete);
        expectNoOverflow(tester);
        expect(find.text('Delete drop 3 of set 1?'), findsOneWidget);
        expect(
          tester.getRect(button('Delete drop')).bottom,
          lessThanOrEqualTo(view.height),
        );
        await tap(tester, find.widgetWithText(TextButton, 'Cancel'));
        await done(tester);
      });
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets('long dropset numbers wrap at the arrows only at $scale', (
        tester,
      ) async {
        setupApp(
          previousBuilder: (_) => {
            'local_date': '2026-12-20',
            'sets': [
              {'set_number': 1, 'weight_kg': 202.5, 'reps': 100},
              {
                'set_number': 1,
                'drop_index': 1,
                'weight_kg': 162.5,
                'reps': 100,
              },
            ],
          },
        );
        await resume(
          tester,
          _singleRoutine(name: longName),
          [
            _row('m1', 1, 0, 202.5, 100, loggedAt: '2026-12-28T10:01:00Z'),
            _row('d1', 1, 1, 162.5, 100, loggedAt: '2026-12-28T10:01:10Z'),
            _row('d2', 1, 2, 132.5, 100, loggedAt: '2026-12-28T10:01:20Z'),
          ],
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        expectNoOverflow(tester);

        // Once under "Last time" and once under Today for the first two.
        final rowRect = tester.getRect(setRow(1));
        for (final (finder, count) in [
          (find.textContaining('202.5 × 100'), 2),
          (find.textContaining('→ 162.5 × 100'), 2),
          (find.textContaining('→ 132.5 × 100'), 1),
        ]) {
          expect(finder, findsNWidgets(count));
          for (var i = 0; i < count; i++) {
            final paragraph = tester.renderObject<RenderParagraph>(
              finder.at(i),
            );
            expect(
              paragraph.size.width,
              greaterThanOrEqualTo(
                paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
              ),
              reason: 'a part broke onto two lines',
            );
            final rect = tester.getRect(finder.at(i));
            expect(rect.left, greaterThanOrEqualTo(rowRect.left));
            expect(rect.right, lessThanOrEqualTo(rowRect.right));
          }
        }
        await done(tester);
      });
    }

    testWidgets('the name takes two lines at most and the button never shrinks', (
      tester,
    ) async {
      setupApp();
      await start(
        tester,
        _singleRoutine(name: 'Press'),
        width: view.width,
        height: view.height,
      );
      await tap(tester, button('Log set 1'));
      final shortButton = tester.getSize(addDrop());
      await done(tester);

      container.dispose();
      setupApp();
      const name =
          'Single arm chest-supported incline dumbbell row with a long pause at the top';
      await start(
        tester,
        _singleRoutine(name: name),
        width: view.width,
        height: view.height,
      );
      await tap(tester, button('Log set 1'));
      expectNoOverflow(tester);
      expect(tester.getSize(addDrop()), shortButton);
      final label = tester.widget<Text>(find.text('$name, set 1'));
      expect(label.maxLines, 2);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('$name, set 1'))
            .didExceedMaxLines,
        isTrue,
      );
      await done(tester);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('the part sheet names its own exercise at $scale', (
        tester,
      ) async {
        setupApp();
        await start(
          tester,
          _twoExerciseRoutine(),
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        await tap(tester, button('Log set 1'));
        await logDrop(tester);

        // Tapping a set during a drop setup cancels it first, so the screen
        // behind the sheet is already on the next exercise.
        await tap(tester, addDrop());
        await tester.ensureVisible(setRow(1));
        await tester.pumpAndSettle();
        await tap(tester, setRow(1));
        expect(workout().currentIndex, 1);
        expectNoOverflow(tester);
        expectPartSheetHeader(tester, 'Bench press', 1);
        await tap(tester, find.byTooltip('Close'));
        await done(tester);
      });
    }

    testWidgets('a part sheet with 20 drops scrolls to the last one', (
      tester,
    ) async {
      setupApp();
      await resume(
        tester,
        _singleRoutine(name: longName),
        _setWithDrops(20),
        width: view.width,
        height: view.height,
        textScale: 2.0,
      );
      expectNoOverflow(tester);
      await tester.ensureVisible(setRow(1));
      await tester.pumpAndSettle();
      // The row is taller than the screen, so tap near its top.
      final rect = tester.getRect(setRow(1));
      await tester.tapAt(Offset(rect.left + 4, rect.top + 4));
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      await tester.ensureVisible(part(20));
      await tester.pumpAndSettle();
      await tap(tester, part(20));
      expect(find.text('Edit set 1, drop 20'), findsOneWidget);
      await tap(tester, find.byTooltip('Close'));
      await done(tester);
    });
  });
}
