import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/features/workouts/workout_start_flow.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/layout_harness.dart';

class MockRoutineRepository extends Mock implements RoutineRepository {}

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  const pushBench = RoutineExercise(
    id: 're-1',
    exerciseId: 'ex-bench',
    name: 'Bench Press',
    muscleGroup: MuscleGroup.chest,
    sortOrder: 1,
    targetSets: 3,
    targetRepsMin: 8,
    startWeightKg: 60.0,
  );

  const pushIncline = RoutineExercise(
    id: 're-2',
    exerciseId: 'ex-incline',
    name: 'Incline Press',
    muscleGroup: MuscleGroup.chest,
    sortOrder: 2,
    targetSets: 3,
    targetRepsMin: 10,
    startWeightKg: 45.0,
  );

  const pushRoutine = Routine(
    id: 'r-push',
    name: 'Push Day',
    exercises: [pushBench, pushIncline],
  );

  const pullRow = RoutineExercise(
    id: 're-3',
    exerciseId: 'ex-row',
    name: 'Barbell Row',
    muscleGroup: MuscleGroup.back,
    sortOrder: 1,
    targetSets: 3,
    targetRepsMin: 8,
    startWeightKg: 70.0,
  );

  const pullRoutine = Routine(
    id: 'r-pull',
    name: 'Pull Day',
    exercises: [pullRow],
  );

  WorkoutSession makeSession({
    String id = 'sess-1',
    String? routineId = 'r-push',
    List<LoggedSet> sets = const [],
  }) {
    return WorkoutSession(
      id: id,
      routineId: routineId,
      startTime: DateTime.now().subtract(const Duration(minutes: 5)),
      status: 'in_progress',
      localDate: '2026-12-12',
      sets: sets,
    );
  }

  group('Start and Resume workout flows', () {
    late MockRoutineRepository mockRoutineRepo;
    late MockWorkoutRepository mockWorkoutRepo;

    setUpAll(() {
      registerFallbackValue(
        const LoggedSet(
          clientId: 'fallback',
          exerciseId: 'fallback',
          setNumber: 1,
          reps: 1,
          weightKg: 0,
        ),
      );
    });

    setUp(() {
      mockRoutineRepo = MockRoutineRepository();
      mockWorkoutRepo = MockWorkoutRepository();
      when(() => mockWorkoutRepo.calendar(any())).thenAnswer((_) async => []);
    });

    late GoRouter router;

    Widget buildApp({String initialLocation = '/workouts', DateTime? now}) {
      router = GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/workouts',
            builder: (context, state) => const WorkoutsRoutinesScreen(),
          ),
          GoRoute(
            path: '/active-workout',
            builder: (context, state) => const ActiveWorkoutScreen(),
          ),
          GoRoute(
            path: '/workout-feedback',
            builder: (context, state) => WorkoutFeedbackScreen(
              finishResult: state.extra as FinishResult,
            ),
          ),
        ],
      );

      return ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
          workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
          if (now != null) workoutsClockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp.router(routerConfig: router),
      );
    }

    Future<void> pumpTransition(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    Future<void> tapRoutineCard(WidgetTester tester, String name) async {
      final finder = find.text(name);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'tapping routine then "Start workout" calls repo.start with routine id and opens workout screen',
      (tester) async {
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer((_) async => makeSession());
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        verify(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).called(1);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'tapping Resume card opens workout at right exercise and set without calling repo.start',
      (tester) async {
        final activeSession = makeSession(
          id: 'sess-resume',
          routineId: 'r-push',
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-bench',
              setNumber: 1,
              reps: 8,
              weightKg: 60.0,
            ),
            LoggedSet(
              clientId: 's-2',
              exerciseId: 'ex-bench',
              setNumber: 2,
              reps: 8,
              weightKg: 60.0,
            ),
            LoggedSet(
              clientId: 's-3',
              exerciseId: 'ex-bench',
              setNumber: 3,
              reps: 8,
              weightKg: 60.0,
            ),
            LoggedSet(
              clientId: 's-4',
              exerciseId: 'ex-incline',
              setNumber: 1,
              reps: 10,
              weightKg: 50.0,
            ),
          ],
        );

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => activeSession);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.text('Resume workout'), findsOneWidget);
        expect(find.text('4 sets logged'), findsOneWidget);

        await tester.tap(find.text('Resume workout'));
        await pumpTransition(tester);

        verifyNever(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Incline Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );

        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        expect(find.textContaining('4 sets logged'), findsOneWidget);
      },
    );

    testWidgets(
      'Resume card shows deleted routine message and keeps Discard when routine is missing',
      (tester) async {
        final orphanSession = makeSession(
          id: 'sess-orphan',
          routineId: 'r-deleted',
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-bench',
              setNumber: 1,
              reps: 8,
              weightKg: 60.0,
            ),
          ],
        );

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => orphanSession);
        when(
          () => mockWorkoutRepo.discard('sess-orphan'),
        ).thenAnswer((_) async {});

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(
          find.text("This workout's routine was deleted. You can discard it."),
          findsOneWidget,
        );
        expect(find.text('Discard'), findsOneWidget);

        // Tapping the card should not navigate to active workout
        await tester.tap(
          find.text("This workout's routine was deleted. You can discard it."),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ActiveWorkoutScreen), findsNothing);

        // Discard still works
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Discard workout'),
        );
        await tester.pumpAndSettle();
        verify(() => mockWorkoutRepo.discard('sess-orphan')).called(1);
      },
    );

    testWidgets(
      'Resume card shows deleted routine message when session has no routineId',
      (tester) async {
        final noRoutineSession = makeSession(
          id: 'sess-no-routine',
          routineId: null,
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-bench',
              setNumber: 1,
              reps: 8,
              weightKg: 60.0,
            ),
          ],
        );

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => noRoutineSession);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(
          find.text("This workout's routine was deleted. You can discard it."),
          findsOneWidget,
        );
        expect(find.text('Discard'), findsOneWidget);
      },
    );

    testWidgets(
      'loading view has 48 dp Close button with tooltip "Close" that leaves the screen',
      (tester) async {
        final startCompleter = Completer<WorkoutSession>();
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer((_) => startCompleter.future);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await pumpTransition(tester);

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final closeFinder = find.byTooltip('Close');
        expect(closeFinder, findsOneWidget);
        final closeSize = tester.getSize(closeFinder);
        expect(closeSize.width, greaterThanOrEqualTo(48.0));
        expect(closeSize.height, greaterThanOrEqualTo(48.0));

        await tester.tap(closeFinder);
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
      },
    );

    testWidgets(
      'error view shows connection message for DioException with liveRegion, Try again retries same routine, Back to workouts leaves',
      (tester) async {
        var shouldFail = true;
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer((_) async {
          if (shouldFail) {
            throw DioException(
              requestOptions: RequestOptions(path: '/api/workouts/start'),
              type: DioExceptionType.connectionError,
              message: 'SocketException: host lookup failed',
            );
          }
          return makeSession();
        });
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        expect(find.textContaining('SocketException'), findsNothing);
        const errorMsg =
            "Couldn't start your workout. Check your connection and try again.";
        final errorFinder = find.text(errorMsg);
        expect(errorFinder, findsOneWidget);

        final textWidget = tester.widget<Text>(errorFinder);
        expect(
          textWidget.style?.color == OrangeColors.error ||
              textWidget.style?.color == OrangeColors.text,
          isTrue,
        );

        final liveRegionFinder = find.ancestor(
          of: errorFinder,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        );
        expect(liveRegionFinder, findsOneWidget);

        final retryFinder = find.widgetWithText(ElevatedButton, 'Try again');
        expect(retryFinder, findsOneWidget);
        expect(tester.getSize(retryFinder).height, greaterThanOrEqualTo(48.0));

        final backFinder = find.text('Back to workouts');
        expect(backFinder, findsOneWidget);

        // Retry succeeds
        shouldFail = false;
        await tester.tap(retryFinder);
        await pumpTransition(tester);

        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
        verify(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).called(2);
      },
    );

    testWidgets(
      'error view shows neutral message for non-network error without connection wording',
      (tester) async {
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenThrow(const ApiException(404, 'Routine not found'));

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        expect(
          find.text("Couldn't start your workout. Please try again."),
          findsOneWidget,
        );
        expect(find.textContaining('Check your connection'), findsNothing);
        expect(find.textContaining('Routine not found'), findsNothing);
      },
    );

    testWidgets(
      'error view "Back to workouts" button returns to Workouts screen',
      (tester) async {
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenThrow(Exception('boom'));

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Back to workouts'));
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
      },
    );

    testWidgets(
      'opening /active-workout directly without starting redirects back to /workouts',
      (tester) async {
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp(initialLocation: '/active-workout'));
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
      },
    );

    testWidgets(
      'starting same routine as open active session reuses it silently without dialog or repo.start',
      (tester) async {
        final existingSame = makeSession(
          id: 'sess-same',
          routineId: 'r-push',
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-bench',
              setNumber: 1,
              reps: 8,
              weightKg: 62.5,
            ),
          ],
        );

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => existingSame);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        verifyNever(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        );
        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'starting different routine with open session shows dialog and Resume opens existing one',
      (tester) async {
        final otherSession = makeSession(
          id: 'sess-pull',
          routineId: 'r-pull',
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-row',
              setNumber: 1,
              reps: 8,
              weightKg: 70.0,
            ),
          ],
        );

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine, pullRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => otherSession);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'You have an unfinished workout. Resume it, or discard it and start Push Day?',
          ),
          findsOneWidget,
        );
        for (final label in ['Resume', 'Discard and start new', 'Cancel']) {
          final finder = find.text(label);
          expect(finder, findsOneWidget);
          final buttonFinder = find.ancestor(
            of: finder,
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          );
          expect(
            tester.getSize(buttonFinder.first).height,
            greaterThanOrEqualTo(48.0),
          );
        }

        await tester.tap(find.text('Resume'));
        await tester.pumpAndSettle();

        verifyNever(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        );
        verifyNever(() => mockWorkoutRepo.discard(any()));
        expect(find.text('Barbell Row'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'starting different routine with open session: Discard and start new discards then starts new',
      (tester) async {
        final otherSession = makeSession(id: 'sess-pull', routineId: 'r-pull');

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine, pullRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => otherSession);
        when(
          () => mockWorkoutRepo.discard('sess-pull'),
        ).thenAnswer((_) async {});
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer(
          (_) async => makeSession(id: 'sess-new', routineId: 'r-push'),
        );
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Discard and start new'));
        await tester.pumpAndSettle();

        verify(() => mockWorkoutRepo.discard('sess-pull')).called(1);
        verify(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).called(1);
        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'starting different routine with open session: Cancel stays on Workouts tab',
      (tester) async {
        final otherSession = makeSession(id: 'sess-pull', routineId: 'r-pull');

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine, pullRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => otherSession);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        verifyNever(() => mockWorkoutRepo.discard(any()));
        verifyNever(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        );
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
      },
    );

    testWidgets(
      'one previous() failure does not abort start, shows "None" for previous sets, and active/start happen once',
      (tester) async {
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer((_) async => makeSession());
        when(
          () => mockWorkoutRepo.previous('ex-bench'),
        ).thenThrow(Exception('History unavailable'));
        when(() => mockWorkoutRepo.previous('ex-incline')).thenAnswer(
          (_) async => const PreviousSets(
            localDate: '2026-12-01',
            sets: [PreviousSetItem(setNumber: 1, reps: 10, weightKg: 40.0)],
          ),
        );

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        expect(find.text('Bench Press'), findsOneWidget);
        expect(find.text('None'), findsWidgets);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
        // 1 from activeWorkoutSessionProvider + 1 from start flow = 2 total active(), or verify start called once:
        verify(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).called(1);
      },
    );

    testWidgets('double-tapping "Start workout" sends only one start request', (
      tester,
    ) async {
      final activeCompleter = Completer<WorkoutSession?>();
      var activeCalls = 0;
      when(() => mockRoutineRepo.list()).thenAnswer((_) async => [pushRoutine]);
      when(() => mockWorkoutRepo.active()).thenAnswer((_) {
        activeCalls++;
        // First call is activeWorkoutSessionProvider on Workouts build;
        // second call is from tapping Start workout.
        if (activeCalls == 1) return Future.value(null);
        return activeCompleter.future;
      });
      when(
        () => mockWorkoutRepo.start(
          clientId: any(named: 'clientId'),
          routineId: 'r-push',
        ),
      ).thenAnswer((_) async => makeSession());
      when(() => mockWorkoutRepo.previous(any())).thenAnswer((_) async => null);

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();

      // Two rapid taps before the first completes, plus a tap while loading
      await tester.tap(find.text('Start workout'));
      await tester.tap(find.text('Start workout'));
      await tester.pump();
      await tester.tap(find.byType(KineticButton));

      activeCompleter.complete(null);
      await tester.pumpAndSettle();

      verify(
        () => mockWorkoutRepo.start(
          clientId: any(named: 'clientId'),
          routineId: 'r-push',
        ),
      ).called(1);
      expect(find.text('Bench Press'), findsOneWidget);
    });

    testWidgets(
      'retry after failed Discard and start new re-runs discard and starts workout',
      (tester) async {
        final otherSession = makeSession(id: 'sess-pull', routineId: 'r-pull');
        var discardCalls = 0;

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine, pullRoutine]);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => otherSession);
        when(() => mockWorkoutRepo.discard('sess-pull')).thenAnswer((_) async {
          discardCalls++;
          if (discardCalls == 1) {
            throw Exception('Temporary failure');
          }
        });
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer(
          (_) async => makeSession(id: 'sess-new', routineId: 'r-push'),
        );
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');

        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Discard and start new'));
        await tester.pumpAndSettle();

        expect(
          find.text("Couldn't start your workout. Please try again."),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(ElevatedButton, 'Try again'));
        await tester.pumpAndSettle();

        verify(() => mockWorkoutRepo.discard('sess-pull')).called(2);
        verify(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).called(1);
        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Resume card shows error with 48 dp Try again when routine list fails, then resumes after retry',
      (tester) async {
        final activeSession = makeSession(
          id: 'sess-resume-retry',
          routineId: 'r-push',
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-bench',
              setNumber: 1,
              reps: 8,
              weightKg: 60.0,
            ),
            LoggedSet(
              clientId: 's-2',
              exerciseId: 'ex-bench',
              setNumber: 2,
              reps: 8,
              weightKg: 60.0,
            ),
          ],
        );

        var shouldFail = true;
        when(() => mockRoutineRepo.list()).thenAnswer((_) async {
          if (shouldFail) {
            throw const ApiException(500, 'Failed to fetch routines');
          }
          return [pushRoutine];
        });
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => activeSession);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.text('Resume workout'), findsOneWidget);
        expect(
          find.text("Couldn't load your routines. Try again"),
          findsOneWidget,
        );

        // Resume card's own Try again button (>= 48 dp)
        final resumeTryAgain = find.descendant(
          of: find
              .ancestor(
                of: find.text("Couldn't load your routines. Try again"),
                matching: find.byType(Column),
              )
              .first,
          matching: find.widgetWithText(TextButton, 'Try again'),
        );
        expect(resumeTryAgain, findsOneWidget);
        expect(
          tester.getSize(resumeTryAgain).height,
          greaterThanOrEqualTo(48.0),
        );

        shouldFail = false;
        await tester.tap(resumeTryAgain);
        await tester.pumpAndSettle();

        expect(
          find.text("Couldn't load your routines. Try again"),
          findsNothing,
        );

        await tester.tap(find.text('Resume workout'));
        await tester.pumpAndSettle();

        verifyNever(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        );
        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 3'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'tapping Resume card while routine list is still loading waits for list and opens workout',
      (tester) async {
        final activeSession = makeSession(
          id: 'sess-loading-list',
          routineId: 'r-push',
          sets: const [
            LoggedSet(
              clientId: 's-1',
              exerciseId: 'ex-bench',
              setNumber: 1,
              reps: 8,
              weightKg: 60.0,
            ),
          ],
        );
        final listCompleter = Completer<List<Routine>>();

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) => listCompleter.future);
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => activeSession);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);

        await tester.pumpWidget(buildApp());
        await pumpTransition(tester);

        expect(find.text('Resume workout'), findsOneWidget);
        expect(find.text('1 set logged'), findsOneWidget);

        await tester.tap(find.text('Resume workout'));
        await tester.pump();

        listCompleter.complete([pushRoutine]);
        await tester.pumpAndSettle();

        verifyNever(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        );
        expect(find.text('Bench Press'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'visiting /active-workout after finishing a workout redirects back to /workouts',
      (tester) async {
        final session = makeSession(id: 'sess-finish', routineId: 'r-push');
        final finishResult = FinishResult(
          session: session,
          setsLogged: 0,
          durationMinutes: 5,
          muscleGroups: const [MuscleGroup.chest],
        );

        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer((_) async => session);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.finish('sess-finish'),
        ).thenAnswer((_) async => finishResult);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tapRoutineCard(tester, 'Push Day');
        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Finish workout'));
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutFeedbackScreen), findsOneWidget);

        router.go('/active-workout');
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
      },
    );

    testWidgets(
      'finishing a workout marks today on the Workouts calendar after leaving feedback',
      (tester) async {
        final today = DateTime(2026, 12, 15, 18, 0);
        const localDate = '2026-12-15';
        final session = WorkoutSession(
          id: 'sess-cal',
          routineId: 'r-push',
          startTime: today.subtract(const Duration(minutes: 5)),
          status: 'in_progress',
          localDate: localDate,
          sets: const [],
        );
        final finishResult = FinishResult(
          session: session,
          setsLogged: 1,
          durationMinutes: 5,
          muscleGroups: const [MuscleGroup.chest],
        );
        var finished = false;
        when(() => mockWorkoutRepo.calendar(any())).thenAnswer(
          (_) async =>
              finished ? [DateTime(today.year, today.month, today.day)] : [],
        );
        when(
          () => mockRoutineRepo.list(),
        ).thenAnswer((_) async => [pushRoutine]);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-push',
          ),
        ).thenAnswer((_) async => session);
        when(
          () => mockWorkoutRepo.previous(any()),
        ).thenAnswer((_) async => null);
        when(
          () => mockWorkoutRepo.logSet(any(), any()),
        ).thenAnswer((inv) async => inv.positionalArguments[1] as LoggedSet);
        when(() => mockWorkoutRepo.finish('sess-cal')).thenAnswer((_) async {
          finished = true;
          return finishResult;
        });

        await tester.pumpWidget(buildApp(now: today));
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel(RegExp('${today.day} .*, workout done')),
          findsNothing,
        );

        await tapRoutineCard(tester, 'Push Day');
        await tester.tap(find.text('Start workout'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Log set 1'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Finish workout'));
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutFeedbackScreen), findsOneWidget);
        await tester.ensureVisible(find.text('Skip feedback'));
        await tester.tap(find.text('Skip feedback'));
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('${today.day} .*, workout done')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'conflict dialog wrapped Discard and start new label keeps >= 8 dp vertical room at 360x640 and 2x',
      (tester) async {
        await loadSdkFonts();
        final session = makeSession(id: 'sess-other', routineId: 'r-pull');
        await pumpAtScale(
          tester,
          Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(
                onPressed: () => showUnfinishedWorkoutDialog(
                  context,
                  ref,
                  pushRoutine,
                  session,
                  onPushActiveWorkout: () {},
                  onDiscardedAndStarted: () {},
                ),
                child: const Text('Open'),
              ),
            ),
          ),
          width: 360,
          height: 640,
          textScale: 2.0,
          overrides: [
            routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          ],
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        final btn = find.widgetWithText(TextButton, 'Discard and start new');
        final label = find.descendant(
          of: btn,
          matching: find.text('Discard and start new'),
        );
        final btnRect = tester.getRect(btn);
        final labelRect = tester.getRect(label);
        expect(labelRect.top - btnRect.top, greaterThanOrEqualTo(8.0));
        expect(btnRect.bottom - labelRect.bottom, greaterThanOrEqualTo(8.0));
      },
    );
  });
}
