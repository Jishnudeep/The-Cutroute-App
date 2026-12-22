import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/recovery/recovery_body_map.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/wcag_contrast.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

final _now = DateTime(2026, 12, 22, 10, 0);

Routine _routine(String id, String name, List<MuscleGroup> muscles) => Routine(
  id: id,
  name: name,
  exercises: [
    for (var i = 0; i < muscles.length; i++)
      RoutineExercise(
        id: 're-$id-$i',
        exerciseId: 'ex-$id-$i',
        name: 'Lift $i',
        muscleGroup: muscles[i],
        sortOrder: i + 1,
        targetSets: 3,
      ),
  ],
);

List<MuscleRecovery> _sketchStates() {
  final yest = DateTime(2026, 12, 21, 18, 0);
  final d3 = DateTime(2026, 12, 19, 18, 0);
  final d7 = DateTime(2026, 12, 15, 18, 0);

  return [
    for (final g in MuscleGroup.values)
      switch (g) {
        MuscleGroup.chest ||
        MuscleGroup.shoulders ||
        MuscleGroup.triceps => MuscleRecovery(
          muscleGroup: g,
          recoveryPct: 95,
          lastTrainedAt: d7,
          lastRpe: 7,
          baseRecoveryHours: 48,
          effectiveRecoveryHours: 48,
        ),
        MuscleGroup.back ||
        MuscleGroup.lats ||
        MuscleGroup.rearDelts ||
        MuscleGroup.biceps => MuscleRecovery(
          muscleGroup: g,
          recoveryPct: 90,
          lastTrainedAt: d3,
          lastRpe: 7,
          baseRecoveryHours: 48,
          effectiveRecoveryHours: 48,
        ),
        MuscleGroup.quads || MuscleGroup.hamstrings => MuscleRecovery(
          muscleGroup: g,
          recoveryPct: 24,
          lastTrainedAt: yest,
          lastRpe: 8,
          baseRecoveryHours: 72,
          effectiveRecoveryHours: 100,
        ),
        MuscleGroup.glutes => MuscleRecovery(
          muscleGroup: g,
          recoveryPct: 36,
          lastTrainedAt: yest,
          lastRpe: 8,
          baseRecoveryHours: 60,
          effectiveRecoveryHours: 80,
        ),
        MuscleGroup.calves => MuscleRecovery(
          muscleGroup: g,
          recoveryPct: 73,
          lastTrainedAt: yest,
          lastRpe: null, // verifies effort part omitted when null
          baseRecoveryHours: 24,
          effectiveRecoveryHours: 30,
        ),
        _ => MuscleRecovery(
          muscleGroup: g,
          recoveryPct: 100,
          baseRecoveryHours: 48,
          effectiveRecoveryHours: 48,
        ),
      },
  ];
}

void main() {
  late _MockWorkoutRepository workoutRepo;
  late _MockRoutineRepository routineRepo;

  setUp(() {
    workoutRepo = _MockWorkoutRepository();
    routineRepo = _MockRoutineRepository();
    when(() => workoutRepo.recovery()).thenAnswer((_) async => _sketchStates());
    when(() => workoutRepo.active()).thenAnswer((_) async => null);
    when(
      () => workoutRepo.history(days: any(named: 'days')),
    ).thenAnswer((_) async => []);
    when(() => workoutRepo.previous(any())).thenAnswer((_) async => null);
    when(() => routineRepo.list()).thenAnswer(
      (_) async => [
        _routine('r-push', 'Push Day A', [
          MuscleGroup.chest,
          MuscleGroup.shoulders,
        ]),
        _routine('r-pull', 'Pull Day A', [
          MuscleGroup.back,
          MuscleGroup.biceps,
        ]),
      ],
    );
  });

  Future<GoRouter> pumpWithRouter(
    WidgetTester tester, {
    double width = 390,
    double height = 1750,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final router = GoRouter(
      initialLocation: '/muscle-recovery',
      routes: [
        GoRoute(
          path: '/muscle-recovery',
          builder: (_, _) => const MuscleRecoveryScreen(),
        ),
        GoRoute(
          path: '/active-workout',
          builder: (_, _) => const ActiveWorkoutScreen(),
        ),
        GoRoute(
          path: '/routine/new',
          builder: (_, _) => const RoutineEditorScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
          workoutsClockProvider.overrideWithValue(() => _now),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets(
    'renders sketch sections, taps Back and front Traps, expands no-estimate row',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithRouter(tester);

      expect(find.text('Recovery'), findsOneWidget);
      expect(find.text('Train chest and shoulders'), findsOneWidget);
      expect(
        find.text('Let your quads, hamstrings and glutes rest.'),
        findsOneWidget,
      );
      expect(find.text('Start Push Day A'), findsOneWidget);
      expect(find.text('Quads, 24% recovered'), findsOneWidget);
      expect(find.text('Still recovering'), findsOneWidget);
      // Calves has lastRpe == null, so no effort text for it.
      expect(find.text('Trained yesterday'), findsOneWidget);
      expect(find.text('Trained yesterday, effort 8 of 10'), findsNWidgets(3));
      expect(find.text('Chest, shoulders, triceps'), findsOneWidget);
      expect(find.text('Trained 7 days ago'), findsOneWidget);
      expect(find.text('Back, lats, rear delts, biceps'), findsOneWidget);
      expect(find.text('Trained 3 days ago'), findsOneWidget);

      // Tap Back on the body map
      final mapRect = tester.getRect(
        find.byKey(const Key('recovery-body-map')),
      );
      await tester.tapAt(
        mapRect.topLeft +
            bodyMapCenterFor(
              MuscleGroup.back,
              width: mapRect.width,
              front: false,
            ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Back, 90% recovered'), findsOneWidget);
      expect(
        find.text('Ready now. Tap any muscle to see it here.'),
        findsOneWidget,
      );

      // Tap front Traps on the body map
      await tester.tapAt(
        mapRect.topLeft +
            bodyMapCenterFor(
              MuscleGroup.traps,
              width: mapRect.width,
              front: true,
            ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Traps, no estimate yet'), findsOneWidget);

      // Expand no-estimate row and check semantics
      final noEstFinder = find.text('5 muscles without an estimate');
      final semBefore = tester.getSemantics(noEstFinder).getSemanticsData();
      expect(semBefore.flagsCollection.isExpanded, Tristate.isFalse);

      await tester.tap(noEstFinder);
      await tester.pumpAndSettle();
      final semAfter = tester.getSemantics(noEstFinder).getSemanticsData();
      expect(semAfter.flagsCollection.isExpanded, Tristate.isTrue);
      expect(
        find.text('Traps, Lower back, Forearms, Abs, Obliques'),
        findsOneWidget,
      );

      // Verify orange contrast tokens used on screen
      expect(
        contrastRatio(OrangeColors.onAccent, OrangeColors.accent),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(OrangeColors.text, OrangeColors.onAccent),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(OrangeColors.textSecondary, OrangeColors.card),
        greaterThanOrEqualTo(4.5),
      );
      handle.dispose();
    },
  );

  testWidgets('Start button starts next routine once on double tap', (
    tester,
  ) async {
    final hold = Completer<void>();
    var startCalls = 0;
    when(
      () => workoutRepo.start(
        clientId: any(named: 'clientId'),
        routineId: any(named: 'routineId'),
      ),
    ).thenAnswer((_) async {
      startCalls++;
      await hold.future;
      return WorkoutSession(
        id: 'sess-1',
        routineId: 'r-push',
        startTime: _now,
        status: 'in_progress',
        localDate: '2026-12-22',
      );
    });

    await pumpWithRouter(tester);
    final btn = find.widgetWithText(ElevatedButton, 'Start Push Day A');
    await tester.tap(btn);
    await tester.tap(btn);
    await tester.pump();
    expect(startCalls, 1);

    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
  });

  testWidgets('Resume button resumes active workout', (tester) async {
    when(() => workoutRepo.active()).thenAnswer(
      (_) async => WorkoutSession(
        id: 'sess-open',
        routineId: 'r-push',
        startTime: _now.subtract(const Duration(minutes: 10)),
        status: 'in_progress',
        localDate: '2026-12-22',
      ),
    );
    await pumpWithRouter(tester);
    expect(find.text('Resume workout'), findsOneWidget);

    await tester.tap(find.text('Resume workout'));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
  });

  testWidgets(
    'Build a routine opens RoutineEditorScreen when no routines exist',
    (tester) async {
      when(() => routineRepo.list()).thenAnswer((_) async => []);
      await pumpWithRouter(tester);
      expect(find.text('Build a routine'), findsOneWidget);

      await tester.tap(find.text('Build a routine'));
      await tester.pumpAndSettle();
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
    },
  );

  testWidgets('Start conflict shows unfinished-workout dialog', (tester) async {
    when(
      () => workoutRepo.start(
        clientId: any(named: 'clientId'),
        routineId: any(named: 'routineId'),
      ),
    ).thenThrow(const ApiException(409, 'Workout already in progress'));

    // Return active workout only on conflict check (second call).
    var activeCalls = 0;
    when(() => workoutRepo.active()).thenAnswer((_) async {
      activeCalls++;
      if (activeCalls == 1) return null;
      return WorkoutSession(
        id: 'sess-other',
        routineId: 'r-pull',
        startTime: _now.subtract(const Duration(minutes: 20)),
        status: 'in_progress',
        localDate: '2026-12-22',
      );
    });

    await pumpWithRouter(tester);
    await tester.tap(find.text('Start Push Day A'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('You have an unfinished workout.'),
      findsOneWidget,
    );
    expect(find.text('Discard and start new'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
  });

  testWidgets(
    'history/routine failure still shows advice and offers Try again',
    (tester) async {
      var failHistory = true;
      when(() => workoutRepo.history(days: any(named: 'days'))).thenAnswer((
        _,
      ) async {
        if (failHistory) throw const ApiException.offline();
        return [];
      });

      await pumpWithRouter(tester);
      expect(find.text('Train chest and shoulders'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      failHistory = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Start Push Day A'), findsOneWidget);
    },
  );

  testWidgets('recovery error keeps back arrow and retries', (tester) async {
    var fail = true;
    when(() => workoutRepo.recovery()).thenAnswer((_) async {
      if (fail) throw const ApiException.offline();
      return _sketchStates();
    });

    await pumpWithRouter(tester);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Train chest and shoulders'), findsOneWidget);
  });

  testWidgets('section titles are screen reader headings', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpWithRouter(tester);

    for (final heading in const [
      'Recovery',
      'Still recovering',
      'Ready',
      'How this is estimated',
    ]) {
      final match = find.semantics.byPredicate((node) {
        final data = node.getSemanticsData();
        return data.flagsCollection.isHeader && data.label == heading;
      });
      expect(match, findsOneWidget, reason: '"$heading" should be a heading');
    }
    handle.dispose();
  });

  testWidgets('start failure pushes ActiveWorkoutScreen with error and retry', (
    tester,
  ) async {
    when(
      () => workoutRepo.start(
        clientId: any(named: 'clientId'),
        routineId: any(named: 'routineId'),
      ),
    ).thenThrow(const ApiException.server('boom'));

    await pumpWithRouter(tester);
    await tester.tap(find.text('Start Push Day A'));
    await tester.pumpAndSettle();

    expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
    expect(
      find.text("Couldn't start your workout. Please try again."),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('action source spinner shows while history is loading', (
    tester,
  ) async {
    final hold = Completer<List<WorkoutSession>>();
    when(
      () => workoutRepo.history(days: any(named: 'days')),
    ).thenAnswer((_) => hold.future);

    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final router = GoRouter(
      initialLocation: '/muscle-recovery',
      routes: [
        GoRoute(
          path: '/muscle-recovery',
          builder: (_, _) => const MuscleRecoveryScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
          workoutsClockProvider.overrideWithValue(() => _now),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    // Let recovery resolve while history stays pending (no pumpAndSettle on spinner).
    await tester.pump();
    await tester.pump();
    expect(find.text('Train chest and shoulders'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    hold.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Start Push Day A'), findsOneWidget);
  });

  testWidgets('tap action exists on Back and no-estimate row', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpWithRouter(tester);
    expect(
      tester
          .getSemantics(find.byTooltip('Back'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    expect(
      tester
          .getSemantics(find.text('5 muscles without an estimate'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    handle.dispose();
  });
}
