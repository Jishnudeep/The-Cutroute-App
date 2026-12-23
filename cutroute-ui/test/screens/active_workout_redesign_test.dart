import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/rest_timer.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/lift_detail_screen.dart';
import '../test_utils/layout_harness.dart';
import '../test_utils/wcag_contrast.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _FakeLiftRepo implements LiftRepository {
  final Map<String, List<LiftHistoryPoint>> byExercise;
  final Set<String> failingExercises;

  const _FakeLiftRepo({
    this.byExercise = const {},
    this.failingExercises = const {},
  });

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async {
    if (failingExercises.contains(exerciseId)) {
      throw Exception('history failed');
    }
    return byExercise[exerciseId] ?? const [];
  }

  @override
  Future<List<LiftListItem>> lifts() async => const [];
}

class _FakeLoggedSet extends Fake implements LoggedSet {}

LiftHistoryPoint _histPoint(
  String id,
  String date,
  List<LiftSet> sets, {
  double? volumeKg,
}) {
  final vol =
      volumeKg ?? sets.fold<double>(0, (sum, s) => sum + s.weightKg * s.reps);
  return LiftHistoryPoint(
    sessionId: id,
    localDateWire: date,
    localDate: DateTime.parse(date),
    topWeightKg: sets.map((s) => s.weightKg).reduce((a, b) => a > b ? a : b),
    topReps: sets.map((s) => s.reps).reduce((a, b) => a > b ? a : b),
    est1rmKg: sets
        .map((s) => s.reps <= 1 ? s.weightKg : s.weightKg * (1 + s.reps / 30))
        .reduce((a, b) => a > b ? a : b),
    volumeKg: vol,
    isPr: false,
    sets: sets,
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeLoggedSet());
  });

  final today = DateTime(2026, 12, 15, 18, 0);

  const benchEx = RoutineExercise(
    id: 're-bench',
    exerciseId: 'ex-bench',
    name: 'Bench press',
    muscleGroup: MuscleGroup.chest,
    sortOrder: 1,
    targetSets: 4,
    targetRepsMin: 8,
    startWeightKg: 82.5,
  );

  const bwEx = RoutineExercise(
    id: 're-pull',
    exerciseId: 'ex-pull',
    name: 'Pull ups',
    muscleGroup: MuscleGroup.back,
    sortOrder: 1,
    targetSets: 3,
    targetRepsMin: 8,
    startWeightKg: 0,
  );

  WorkoutSession makeSession({
    String id = 'sess-1',
    List<LoggedSet> sets = const [],
  }) => WorkoutSession(
    id: id,
    routineId: 'rt-1',
    startTime: today.subtract(const Duration(minutes: 36, seconds: 12)),
    status: 'in_progress',
    localDate: '2026-12-15',
    sets: sets,
  );

  final benchHistory = [
    for (var i = 1; i <= 8; i++)
      _histPoint(
        'h-$i',
        '2026-11-${(i * 3).toString().padLeft(2, '0')}',
        const [
          LiftSet(setNumber: 1, reps: 8, weightKg: 80),
          LiftSet(setNumber: 2, reps: 8, weightKg: 80),
          LiftSet(setNumber: 3, reps: 7, weightKg: 80),
          LiftSet(setNumber: 4, reps: 6, weightKg: 80),
        ],
        volumeKg: 2320,
      ),
  ];

  group('ActiveWorkoutScreen redesigned logging', () {
    late _MockWorkoutRepository workoutRepo;

    setUp(() {
      workoutRepo = _MockWorkoutRepository();
      when(() => workoutRepo.active()).thenAnswer((_) async => null);
      when(
        () => workoutRepo.start(
          clientId: any(named: 'clientId'),
          routineId: any(named: 'routineId'),
        ),
      ).thenAnswer((_) async => makeSession());
      when(() => workoutRepo.previous(any())).thenAnswer(
        (_) async => const PreviousSets(
          localDate: '2026-12-10',
          sets: [
            PreviousSetItem(setNumber: 1, reps: 8, weightKg: 80),
            PreviousSetItem(setNumber: 2, reps: 7, weightKg: 80),
          ],
        ),
      );
      when(
        () => workoutRepo.logSet(any(), any()),
      ).thenAnswer((inv) async => inv.positionalArguments[1] as LoggedSet);
    });

    testWidgets(
      'shows set table, Best marks, volume block, and rest controls matching sketch',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .resume(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
              makeSession(
                sets: const [
                  LoggedSet(
                    clientId: 's1',
                    exerciseId: 'ex-bench',
                    setNumber: 1,
                    reps: 8,
                    weightKg: 82.5,
                  ),
                  LoggedSet(
                    clientId: 's2',
                    exerciseId: 'ex-bench',
                    setNumber: 2,
                    reps: 8,
                    weightKg: 82.5,
                  ),
                ],
              ),
            );

        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 844,
          container: container,
        );
        await tester.pumpAndSettle();

        expect(find.text('Finish'), findsOneWidget);
        expect(find.text('FINISH'), findsNothing);
        expect(find.text('Chest'), findsOneWidget);
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.text('Graphs'), findsOneWidget);
        expect(find.text('Set'), findsOneWidget);
        expect(find.text('Last time'), findsOneWidget);
        expect(find.text('Today'), findsWidgets);
        expect(find.text('80 × 8'), findsOneWidget);
        expect(find.text('80 × 7'), findsOneWidget);
        expect(find.text('None'), findsNWidgets(2));
        expect(find.text('82.5 × 8'), findsNWidgets(2));
        // Only the first set strictly beats history; set 2 equals set 1.
        expect(find.text('Best'), findsOneWidget);
        expect(find.text('Now'), findsOneWidget);
        // Volume block visible at 844 tall @ 1.0x
        expect(find.textContaining('1,320 kg'), findsOneWidget);
        expect(find.textContaining('2,320 kg last time'), findsOneWidget);
        // No rest running initially
        expect(find.byKey(const Key('rest-bar')), findsNothing);

        // Log set 3 -> rest bar appears with M:SS, -15 s, +15 s, Skip
        await tester.tap(find.text('Log set 3'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rest-bar')), findsOneWidget);
        expect(find.text('rest'), findsOneWidget);
        expect(find.text('-15 s'), findsOneWidget);
        expect(find.text('+15 s'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);

        // Orange panel contrast checks
        expect(
          contrastRatio(OrangeColors.onAccent, OrangeColors.accent),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(OrangeColors.text, OrangeColors.onAccent),
          greaterThanOrEqualTo(4.5),
        );

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'hides volume block on first time, failed history, short screen, and large text; uses reps for bodyweight',
      (tester) async {
        // 1. Failed history: no Best marks, no volume block, logging still works.
        final cFail = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(failingExercises: {'ex-bench'}),
            ),
          ],
        );
        await cFail
            .read(activeWorkoutControllerProvider.notifier)
            .resume(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
              makeSession(
                sets: const [
                  LoggedSet(
                    clientId: 's1',
                    exerciseId: 'ex-bench',
                    setNumber: 1,
                    reps: 8,
                    weightKg: 100,
                  ),
                ],
              ),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 844,
          container: cFail,
        );
        await tester.pumpAndSettle();
        expect(find.text('Best'), findsNothing);
        expect(find.textContaining('so far today'), findsNothing);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
        cFail.dispose();

        // 2. Short screen (< 700): volume block absent
        final cShort = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        await cShort
            .read(activeWorkoutControllerProvider.notifier)
            .start(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 640,
          container: cShort,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('so far today'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        cShort.dispose();

        // 3. Large text (> 1.15): volume block absent
        final cLarge = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        await cLarge
            .read(activeWorkoutControllerProvider.notifier)
            .start(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 844,
          textScale: 1.3,
          container: cLarge,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('so far today'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        cLarge.dispose();

        // 4. Bodyweight: reps shown instead of kg
        final cBw = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(
                byExercise: {
                  'ex-pull': [
                    _histPoint('bw-1', '2026-12-10', const [
                      LiftSet(setNumber: 1, reps: 10, weightKg: 0),
                      LiftSet(setNumber: 2, reps: 8, weightKg: 0),
                    ], volumeKg: 0),
                  ],
                },
              ),
            ),
          ],
        );
        addTearDown(cBw.dispose);
        when(() => workoutRepo.previous('ex-pull')).thenAnswer(
          (_) async => const PreviousSets(
            localDate: '2026-12-10',
            sets: [PreviousSetItem(setNumber: 1, reps: 10, weightKg: 0)],
          ),
        );
        await cBw
            .read(activeWorkoutControllerProvider.notifier)
            .resume(
              const Routine(id: 'rt-1', name: 'Pull', exercises: [bwEx]),
              makeSession(
                sets: const [
                  LoggedSet(
                    clientId: 'b1',
                    exerciseId: 'ex-pull',
                    setNumber: 1,
                    reps: 12,
                    weightKg: 0,
                  ),
                ],
              ),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 844,
          container: cBw,
        );
        await tester.pumpAndSettle();
        expect(find.text('10 reps'), findsOneWidget);
        expect(find.text('12 reps'), findsOneWidget);
        expect(find.textContaining('12 reps so far today'), findsOneWidget);
        expect(find.textContaining('18 reps last time'), findsOneWidget);
        expect(find.textContaining('0 kg'), findsNothing);
      },
    );

    testWidgets(
      'Graphs opens lift detail and returning keeps exercise, set, weight, reps, and running rest timer',
      (tester) async {
        var clock = today;
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => clock),
            restTimerProvider.overrideWith((ref) {
              final timer = RestTimer(now: () => clock, onHaptic: () {});
              ref.onDispose(timer.dispose);
              return timer;
            }),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
            );

        final router = GoRouter(
          initialLocation: '/active-workout',
          routes: [
            GoRoute(
              path: '/active-workout',
              builder: (_, _) => const ActiveWorkoutScreen(),
            ),
            GoRoute(
              path: '/lifts/:exerciseId',
              builder: (_, state) => LiftDetailScreen(
                exerciseId: state.pathParameters['exerciseId']!,
                exerciseName: state.extra as String,
              ),
            ),
          ],
        );

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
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

        await tester.tap(find.byKey(const Key('stepper-weight-plus')));
        await tester.tap(find.byKey(const Key('stepper-reps-plus')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log set 1'));
        await tester.pumpAndSettle();
        final beforeRest = container
            .read(activeWorkoutControllerProvider)
            .value!
            .rest
            .remainingSeconds;
        expect(beforeRest, 60);

        await tester.tap(find.text('Graphs'));
        await tester.pumpAndSettle();
        expect(find.byType(LiftDetailScreen), findsOneWidget);

        clock = clock.add(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
        // Prefill came from previous() (80 x 7), raised once each to 82.5 and 8.
        expect(find.text('82.5'), findsOneWidget);
        expect(find.text('8'), findsOneWidget);
        expect(find.text('Log set 2'), findsOneWidget);
        final afterRest = container
            .read(activeWorkoutControllerProvider)
            .value!
            .rest
            .remainingSeconds;
        expect(afterRest, 58);
        expect(find.text('0:58'), findsOneWidget);

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('double tapping Log set sends only one request', (
      tester,
    ) async {
      final hold = Completer<void>();
      var calls = 0;
      when(() => workoutRepo.logSet(any(), any())).thenAnswer((inv) async {
        calls++;
        await hold.future;
        return inv.positionalArguments[1] as LoggedSet;
      });
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          liftsClockProvider.overrideWithValue(() => today),
          liftRepositoryProvider.overrideWithValue(const _FakeLiftRepo()),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]));
      await pumpAtScale(
        tester,
        const ActiveWorkoutScreen(),
        width: 390,
        height: 844,
        container: container,
      );
      await tester.pumpAndSettle();

      final btn = find.widgetWithText(ElevatedButton, 'Log set 1');
      await tester.tap(btn);
      await tester.tap(btn);
      await tester.pump();
      expect(calls, 1);

      hold.complete();
      await tester.pumpAndSettle();
      container.read(activeWorkoutControllerProvider.notifier).skipRest();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'first time hides volume block and Best marks; Finish pill supports discard confirmation',
      (tester) async {
        when(() => workoutRepo.discard('sess-1')).thenAnswer((_) async {});
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(const _FakeLiftRepo()),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .resume(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
              makeSession(
                sets: const [
                  LoggedSet(
                    clientId: 's1',
                    exerciseId: 'ex-bench',
                    setNumber: 1,
                    reps: 8,
                    weightKg: 100,
                  ),
                ],
              ),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 844,
          container: container,
        );
        await tester.pumpAndSettle();

        expect(find.text('Best'), findsNothing);
        expect(find.textContaining('so far today'), findsNothing);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Finish'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Discard workout'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Discard workout'),
        );
        await tester.pumpAndSettle();

        verify(() => workoutRepo.discard('sess-1')).called(1);
      },
    );

    testWidgets(
      'Graphs button uses Icons.query_stats and orange panel uses max(safeArea, minPadding)',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
            );

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        tester.view.padding = const FakeViewPadding(bottom: 34);
        tester.view.viewPadding = const FakeViewPadding(bottom: 34);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetPadding();
          tester.view.resetViewPadding();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: ActiveWorkoutScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.query_stats), findsOneWidget);

        final buttonBottom = tester
            .getRect(find.widgetWithText(ElevatedButton, 'Log set 1'))
            .bottom;
        // Bottom distance should equal max(34, 20) == 34, not 34 + 20 == 54.
        expect(844.0 - buttonBottom, closeTo(34.0, 0.5));
      },
    );

    testWidgets(
      'Log set button is disabled, shows progress indicator, and keeps its size while logging',
      (tester) async {
        final hold = Completer<void>();
        when(() => workoutRepo.logSet(any(), any())).thenAnswer((inv) async {
          await hold.future;
          return inv.positionalArguments[1] as LoggedSet;
        });
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(const _FakeLiftRepo()),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 390,
          height: 844,
          container: container,
        );
        await tester.pumpAndSettle();

        final btnFinder = find.widgetWithText(ElevatedButton, 'Log set 1');
        final sizeBefore = tester.getSize(btnFinder);

        await tester.tap(btnFinder);
        await tester.pump();

        final busyBtn = tester.widget<ElevatedButton>(
          find.byType(ElevatedButton),
        );
        expect(busyBtn.onPressed, isNull);
        expect(
          find.descendant(
            of: find.byType(ElevatedButton),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(tester.getSize(find.byType(ElevatedButton)), equals(sizeBefore));

        hold.complete();
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );
        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    for (final size in const [(360.0, 640.0), (390.0, 844.0)]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'set table columns do not collide or clip at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
          (tester) async {
            final container = ProviderContainer(
              overrides: [
                workoutRepositoryProvider.overrideWithValue(workoutRepo),
                liftsClockProvider.overrideWithValue(() => today),
                liftRepositoryProvider.overrideWithValue(
                  _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
                ),
              ],
            );
            addTearDown(container.dispose);

            await container
                .read(activeWorkoutControllerProvider.notifier)
                .resume(
                  const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
                  makeSession(
                    sets: const [
                      LoggedSet(
                        clientId: 's1',
                        exerciseId: 'ex-bench',
                        setNumber: 1,
                        reps: 8,
                        weightKg: 82.5,
                      ),
                      LoggedSet(
                        clientId: 's2',
                        exerciseId: 'ex-bench',
                        setNumber: 2,
                        reps: 8,
                        weightKg: 82.5,
                      ),
                    ],
                  ),
                );

            await pumpAtScale(
              tester,
              const ActiveWorkoutScreen(),
              width: size.$1,
              height: size.$2,
              textScale: scale,
              container: container,
            );
            await tester.pumpAndSettle();
            expectNoOverflow(tester);

            if (find.text('Last time').evaluate().isNotEmpty) {
              // Headings must stay on a single line and not be clipped.
              for (final heading in const ['Set', 'Last time']) {
                final finder = find.text(heading);
                expect(finder, findsOneWidget);
                final widget = tester.widget<Text>(finder);
                final tp = TextPainter(
                  text: TextSpan(text: heading, style: widget.style),
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.linear(scale),
                )..layout();
                final rendered = tester.getSize(finder);
                expect(
                  rendered.height,
                  greaterThanOrEqualTo(tp.height - 0.5),
                  reason:
                      'Heading "$heading" clipped at ${size.$1} @ ${scale}x',
                );
                final para = tester.renderObject(finder) as RenderParagraph;
                final boxes = para.getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: heading.length),
                );
                expect(
                  boxes.map((b) => b.top.round()).toSet().length,
                  1,
                  reason:
                      'Heading "$heading" wrapped onto multiple lines at ${size.$1} @ ${scale}x',
                );
              }
              final todayHeader = find.text('Today').first;
              final todayWidget = tester.widget<Text>(todayHeader);
              final todayTp = TextPainter(
                text: TextSpan(text: 'Today', style: todayWidget.style),
                textDirection: TextDirection.ltr,
                textScaler: TextScaler.linear(scale),
              )..layout();
              expect(
                tester.getSize(todayHeader).height,
                greaterThanOrEqualTo(todayTp.height - 0.5),
                reason: 'Heading "Today" clipped at ${size.$1} @ ${scale}x',
              );
              final todayPara =
                  tester.renderObject(todayHeader) as RenderParagraph;
              final todayBoxes = todayPara.getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 5),
              );
              expect(
                todayBoxes.map((b) => b.top.round()).toSet().length,
                1,
                reason:
                    'Heading "Today" wrapped onto multiple lines at ${size.$1} @ ${scale}x',
              );

              // Columns in every row must not overlap and must keep >= 4 dp gap.
              final row1Set = tester.getRect(find.text('1').last);
              final row1Last = tester.getRect(find.text('80 × 8'));
              final row1Today = tester.getRect(find.text('82.5 × 8').first);
              expect(row1Last.left - row1Set.right, greaterThanOrEqualTo(4.0));
              expect(
                row1Today.left - row1Last.right,
                greaterThanOrEqualTo(4.0),
              );

              final row2Set = tester.getRect(find.text('2').last);
              final row2Last = tester.getRect(find.text('80 × 7'));
              final row2Today = tester.getRect(find.text('82.5 × 8').last);
              expect(row2Last.left - row2Set.right, greaterThanOrEqualTo(4.0));
              expect(
                row2Today.left - row2Last.right,
                greaterThanOrEqualTo(4.0),
              );

              final row3Set = tester.getRect(find.text('3').last);
              final row3Last = tester.getRect(find.text('None').first);
              final row3Today = tester.getRect(find.text('Now'));
              expect(row3Last.left - row3Set.right, greaterThanOrEqualTo(4.0));
              expect(
                row3Today.left - row3Last.right,
                greaterThanOrEqualTo(4.0),
              );
            } else {
              // At >= 1.6x, heading row is dropped and rows use stacked lines.
              expect(find.text('Set'), findsNothing);
              expect(find.text('Last time'), findsNothing);
              expect(find.textContaining('Last 80 × 8'), findsOneWidget);
              expect(find.textContaining('Today 82.5 × 8'), findsNWidgets(2));
              expect(find.textContaining('Last 80 × 7'), findsOneWidget);
              expect(find.textContaining('Today Now'), findsOneWidget);

              final row1Set = tester.getRect(find.text('1').last);
              final row1Last = tester.getRect(
                find.textContaining('Last 80 × 8'),
              );
              final row1Today = tester.getRect(
                find.textContaining('Today 82.5 × 8').first,
              );
              expect(row1Last.left - row1Set.right, greaterThanOrEqualTo(4.0));
              expect(row1Today.left - row1Set.right, greaterThanOrEqualTo(4.0));
              expect(
                row1Today.top - row1Last.bottom,
                greaterThanOrEqualTo(0.0),
              );
            }
          },
        );
      }
    }

    for (final size in const [(360.0, 640.0), (390.0, 844.0)]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'holds long name, 8 sets, 10 exercises, rest running at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
          (tester) async {
            final exercises10 = List.generate(
              10,
              (i) => RoutineExercise(
                id: 're-$i',
                exerciseId: 'ex-$i',
                name: i == 0
                    ? 'Incline Barbell Bench Press With Controlled Pause'
                    : 'Exercise ${i + 1}',
                muscleGroup: MuscleGroup.chest,
                sortOrder: i + 1,
                targetSets: 8,
                targetRepsMin: 8,
                startWeightKg: 80,
              ),
            );
            final container = ProviderContainer(
              overrides: [
                workoutRepositoryProvider.overrideWithValue(workoutRepo),
                liftsClockProvider.overrideWithValue(() => today),
                liftRepositoryProvider.overrideWithValue(
                  _FakeLiftRepo(byExercise: {'ex-0': benchHistory}),
                ),
              ],
            );
            addTearDown(container.dispose);

            await container
                .read(activeWorkoutControllerProvider.notifier)
                .start(
                  Routine(id: 'rt-10', name: 'Big', exercises: exercises10),
                );
            await pumpAtScale(
              tester,
              const ActiveWorkoutScreen(),
              width: size.$1,
              height: size.$2,
              textScale: scale,
              container: container,
            );
            await tester.pumpAndSettle();
            expectNoOverflow(tester);
            expectMinTapTarget(
              tester,
              find.widgetWithText(OutlinedButton, 'Finish'),
            );
            expectMinTapTarget(
              tester,
              find.widgetWithText(OutlinedButton, 'Graphs'),
            );
            expectMinTapTarget(
              tester,
              find.byKey(const Key('stepper-weight-minus')),
            );
            expectMinTapTarget(
              tester,
              find.byKey(const Key('stepper-weight-plus')),
            );
            expectMinTapTarget(
              tester,
              find.widgetWithText(ElevatedButton, 'Log set 1'),
            );

            // Log set 1 to show rest bar too.
            await tester.tap(find.widgetWithText(ElevatedButton, 'Log set 1'));
            await tester.pumpAndSettle();
            expectNoOverflow(tester);
            expect(find.byKey(const Key('rest-bar')), findsOneWidget);
            expectMinTapTarget(
              tester,
              find.widgetWithText(TextButton, '-15 s'),
            );
            expectMinTapTarget(
              tester,
              find.widgetWithText(TextButton, '+15 s'),
            );
            expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Skip'));

            container.read(activeWorkoutControllerProvider.notifier).skipRest();
            await tester.pumpWidget(const SizedBox());
          },
        );
      }
    }

    testWidgets(
      'set table headings stay on one line even with wider ambient letter spacing',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .resume(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
              makeSession(),
            );

        await pumpAtScale(
          tester,
          const DefaultTextStyle(
            style: TextStyle(letterSpacing: 0.25),
            child: ActiveWorkoutScreen(),
          ),
          width: 390,
          height: 844,
          textScale: 1.0,
          container: container,
        );
        await tester.pumpAndSettle();

        for (final heading in const ['Set', 'Last time', 'Today']) {
          final finder = find.text(heading).first;
          final para = tester.renderObject(finder) as RenderParagraph;
          final boxes = para.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: heading.length),
          );
          expect(
            boxes.map((b) => b.top.round()).toSet().length,
            1,
            reason:
                'Heading "$heading" wrapped onto multiple lines with ambient letterSpacing: 0.25',
          );
        }
      },
    );

    for (final c in const [
      (w: 390.0, h: 844.0, scale: 1.0),
      (w: 390.0, h: 844.0, scale: 1.3),
      (w: 360.0, h: 640.0, scale: 1.0),
      (w: 360.0, h: 640.0, scale: 1.3),
      (w: 360.0, h: 640.0, scale: 2.0),
    ]) {
      testWidgets(
        'orange panel stepper units sit on the number baseline at ${c.w.toInt()}x${c.h.toInt()} @ ${c.scale}x',
        (tester) async {
          const ex = RoutineExercise(
            id: 're-bench-80',
            exerciseId: 'ex-bench',
            name: 'Bench press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 4,
            targetRepsMin: 8,
            startWeightKg: 80,
          );
          final container = ProviderContainer(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(workoutRepo),
              liftsClockProvider.overrideWithValue(() => today),
              liftRepositoryProvider.overrideWithValue(const _FakeLiftRepo()),
            ],
          );
          addTearDown(container.dispose);

          await container
              .read(activeWorkoutControllerProvider.notifier)
              .start(const Routine(id: 'rt-1', name: 'Push', exercises: [ex]));
          container
              .read(activeWorkoutControllerProvider.notifier)
              .setWeight(80);
          container.read(activeWorkoutControllerProvider.notifier).setReps(8);

          await pumpAtScale(
            tester,
            const ActiveWorkoutScreen(),
            width: c.w,
            height: c.h,
            textScale: c.scale,
            container: container,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          final weightStepper = find.byType(NumberStepper).at(0);
          final repsStepper = find.byType(NumberStepper).at(1);

          for (final pair in [
            (stepper: weightStepper, num: '80', unit: 'kg'),
            (stepper: repsStepper, num: '8', unit: 'reps'),
          ]) {
            final numFinder = find.descendant(
              of: pair.stepper,
              matching: find.text(pair.num),
            );
            final unitFinder = find.descendant(
              of: pair.stepper,
              matching: find.text(pair.unit),
            );
            final numPara = tester.renderObject(numFinder) as RenderParagraph;
            final unitPara = tester.renderObject(unitFinder) as RenderParagraph;
            final numBoxes = numPara.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: pair.num.length),
            );
            expect(numBoxes.map((b) => b.top.round()).toSet().length, 1);

            final numRect = tester.getRect(numFinder);
            final unitRect = tester.getRect(unitFinder);
            final sideBySide = unitRect.top < numRect.bottom - 1.0;

            if (sideBySide) {
              final numBaseY = numPara
                  .localToGlobal(
                    Offset(
                      0,
                      numPara.computeDistanceToActualBaseline(
                        TextBaseline.alphabetic,
                      ),
                    ),
                  )
                  .dy;
              final unitBaseY = unitPara
                  .localToGlobal(
                    Offset(
                      0,
                      unitPara.computeDistanceToActualBaseline(
                        TextBaseline.alphabetic,
                      ),
                    ),
                  )
                  .dy;
              expect(
                unitBaseY,
                closeTo(numBaseY, 0.5),
                reason:
                    '${pair.num} ${pair.unit} baseline mismatch at '
                    '${c.w.toInt()}x${c.h.toInt()} @ ${c.scale}x',
              );
            }
            if (c.scale <= 1.3) {
              expect(
                sideBySide,
                isTrue,
                reason:
                    '${pair.num} ${pair.unit} should be side by side at '
                    '${c.w.toInt()}x${c.h.toInt()} @ ${c.scale}x',
              );
            }
          }
        },
      );
    }

    for (final c in const [
      (w: 360.0, h: 640.0, scale: 1.0),
      (w: 360.0, h: 640.0, scale: 1.3),
      (w: 360.0, h: 640.0, scale: 2.0),
      (w: 390.0, h: 844.0, scale: 1.0),
      (w: 390.0, h: 844.0, scale: 1.3),
      (w: 390.0, h: 844.0, scale: 2.0),
    ]) {
      testWidgets(
        'long weight 102.5 never breaks or clips in orange panel at ${c.w.toInt()}x${c.h.toInt()} @ ${c.scale}x',
        (tester) async {
          const ex = RoutineExercise(
            id: 're-bench-102',
            exerciseId: 'ex-bench',
            name: 'Bench press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 4,
            targetRepsMin: 8,
            startWeightKg: 102.5,
          );
          final container = ProviderContainer(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(workoutRepo),
              liftsClockProvider.overrideWithValue(() => today),
              liftRepositoryProvider.overrideWithValue(const _FakeLiftRepo()),
            ],
          );
          addTearDown(container.dispose);

          await container
              .read(activeWorkoutControllerProvider.notifier)
              .start(const Routine(id: 'rt-1', name: 'Push', exercises: [ex]));
          container
              .read(activeWorkoutControllerProvider.notifier)
              .setWeight(102.5);

          await pumpAtScale(
            tester,
            const ActiveWorkoutScreen(),
            width: c.w,
            height: c.h,
            textScale: c.scale,
            container: container,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          final weightStepper = find.byType(NumberStepper).at(0);
          final numFinder = find.descendant(
            of: weightStepper,
            matching: find.text('102.5'),
          );
          final numPara = tester.renderObject(numFinder) as RenderParagraph;
          final boxes = numPara.getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 5),
          );
          expect(
            boxes.map((b) => b.top.round()).toSet().length,
            1,
            reason:
                '"102.5" must stay on one line at '
                '${c.w.toInt()}x${c.h.toInt()} @ ${c.scale}x',
          );
          final tp = TextPainter(
            text: numPara.text,
            textDirection: numPara.textDirection,
            textScaler: numPara.textScaler,
            maxLines: 1,
          )..layout();
          try {
            expect(
              tp.width,
              lessThanOrEqualTo(numPara.constraints.maxWidth + 0.01),
            );
            expect(tp.width, lessThanOrEqualTo(numPara.size.width + 0.01));
          } finally {
            tp.dispose();
          }
        },
      );
    }

    testWidgets(
      'Log set label is drawn at its full height at 360x640 and 2x text',
      (tester) async {
        await loadSdkFonts();
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftsClockProvider.overrideWithValue(() => today),
            liftRepositoryProvider.overrideWithValue(
              _FakeLiftRepo(byExercise: {'ex-bench': benchHistory}),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .resume(
              const Routine(id: 'rt-1', name: 'Push', exercises: [benchEx]),
              makeSession(
                sets: const [
                  LoggedSet(
                    clientId: 's1',
                    exerciseId: 'ex-bench',
                    setNumber: 1,
                    reps: 8,
                    weightKg: 82.5,
                  ),
                  LoggedSet(
                    clientId: 's2',
                    exerciseId: 'ex-bench',
                    setNumber: 2,
                    reps: 8,
                    weightKg: 82.5,
                  ),
                ],
              ),
            );

        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 360,
          height: 640,
          textScale: 2.0,
          container: container,
        );
        await tester.pumpAndSettle();

        final btn = find.widgetWithText(ElevatedButton, 'Log set 3');
        expect(btn, findsOneWidget);
        final label = find.descendant(
          of: btn,
          matching: find.text('Log set 3'),
        );
        final para = tester.renderObject<RenderParagraph>(label);
        final tp = TextPainter(
          text: para.text,
          textDirection: para.textDirection,
          textScaler: para.textScaler,
          maxLines: para.maxLines,
        )..layout(maxWidth: para.constraints.maxWidth);
        try {
          expect(
            para.size.height,
            greaterThanOrEqualTo(tp.height - 0.5),
            reason:
                '"Log set 3" label height ${para.size.height} was squeezed '
                'below natural height ${tp.height}',
          );
          final btnRect = tester.getRect(btn);
          final labelRect = tester.getRect(label);
          expect(
            labelRect.top,
            greaterThanOrEqualTo(btnRect.top - 0.1),
            reason: '"Log set 3" label top clipped by button',
          );
          expect(
            labelRect.bottom,
            lessThanOrEqualTo(btnRect.bottom + 0.1),
            reason: '"Log set 3" label bottom clipped by button',
          );
        } finally {
          tp.dispose();
        }
      },
    );
  });
}
