import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/recovery/recovery_body_map.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

final _now = DateTime(2026, 12, 22, 10, 0);

/// What the backend answers for a person who never trained: every group at
/// 100% and no last-trained time.
List<MuscleRecovery> _neverTrained() => [
  for (final g in MuscleGroup.values)
    MuscleRecovery(
      muscleGroup: g,
      recoveryPct: 100.0,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48,
    ),
];

/// All groups trained 10 hours ago, [pct] recovered, except [overrides].
List<MuscleRecovery> _trained(
  double pct, {
  Map<MuscleGroup, double> overrides = const {},
}) => [
  for (final g in MuscleGroup.values)
    MuscleRecovery(
      muscleGroup: g,
      recoveryPct: overrides[g] ?? pct,
      lastTrainedAt: _now.subtract(const Duration(hours: 10)),
      lastRpe: 7,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48,
    ),
];

void main() {
  late _MockWorkoutRepository repo;
  late _MockRoutineRepository routineRepo;

  setUp(() {
    repo = _MockWorkoutRepository();
    routineRepo = _MockRoutineRepository();
    when(() => routineRepo.list()).thenAnswer((_) async => []);
    when(() => repo.active()).thenAnswer((_) async => null);
    when(
      () => repo.history(days: any(named: 'days')),
    ).thenAnswer((_) async => []);
  });

  Future<void> pumpRecovery(
    WidgetTester tester,
    List<MuscleRecovery> states, {
    double width = 390,
    double height = 2400,
    double textScale = 1.0,
  }) async {
    when(() => repo.recovery()).thenAnswer((_) async => states);
    await pumpAtScale(
      tester,
      const MuscleRecoveryScreen(),
      width: width,
      height: height,
      textScale: textScale,
      overrides: [
        workoutRepositoryProvider.overrideWithValue(repo),
        routineRepositoryProvider.overrideWithValue(routineRepo),
        workoutsClockProvider.overrideWithValue(() => _now),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapMuscle(
    WidgetTester tester,
    MuscleGroup group, {
    bool? front,
  }) async {
    final mapFinder = find.byKey(const Key('recovery-body-map'));
    final rect = tester.getRect(mapFinder);
    final local = bodyMapCenterFor(group, width: rect.width, front: front);
    await tester.tapAt(rect.topLeft + local);
    await tester.pumpAndSettle();
  }

  group('no finished workout yet', () {
    testWidgets(
      'asks to finish and rate a workout instead of recommending training',
      (tester) async {
        await pumpRecovery(tester, _neverTrained());

        expect(
          find.text('Finish and rate a workout to see your recovery'),
          findsOneWidget,
        );
        expect(find.textContaining('primed'), findsNothing);
        expect(find.textContaining('Train '), findsNothing);
        expect(find.textContaining('Let your '), findsNothing);
      },
    );

    testWidgets('all 16 groups sit under no estimate, never 100% or Ready', (
      tester,
    ) async {
      await pumpRecovery(tester, _neverTrained());

      expect(find.text('16 muscles without an estimate'), findsOneWidget);
      expect(find.textContaining('100%'), findsNothing);
      expect(find.text('Still recovering'), findsNothing);
      // Legend has "Ready", but there is no Ready section card.
      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets(
      'nothing selected by default and tapping shows no estimate yet',
      (tester) async {
        await pumpRecovery(tester, _neverTrained());

        expect(find.text('Tap any muscle to see it here.'), findsOneWidget);
        expect(find.textContaining('% recovered'), findsNothing);

        await tapMuscle(tester, MuscleGroup.quads, front: true);
        expect(find.text('Quads, no estimate yet'), findsOneWidget);
        expect(find.textContaining('% recovered'), findsNothing);
      },
    );

    testWidgets(
      'one trained muscle is described, the other 15 stay without an estimate',
      (tester) async {
        final states = _neverTrained();
        final i = states.indexWhere((m) => m.muscleGroup == MuscleGroup.chest);
        states[i] = MuscleRecovery(
          muscleGroup: MuscleGroup.chest,
          recoveryPct: 90,
          lastTrainedAt: _now.subtract(const Duration(hours: 60)),
          lastRpe: 8,
          baseRecoveryHours: 48,
          effectiveRecoveryHours: 48,
        );
        await pumpRecovery(tester, states);

        expect(find.text('15 muscles without an estimate'), findsOneWidget);
        expect(find.text('Train chest'), findsOneWidget);
        expect(find.text('Chest, 90% recovered'), findsOneWidget);
        expect(find.textContaining('Ready now.'), findsOneWidget);
      },
    );
  });

  group('tier cut-offs stay honest across muscles', () {
    testWidgets('39.9 is resting, 40 and 80 are almost, 80.1 is ready', (
      tester,
    ) async {
      final states = _trained(
        85,
        overrides: {
          MuscleGroup.quads: 39.9,
          MuscleGroup.hamstrings: 40.0,
          MuscleGroup.glutes: 80.0,
          MuscleGroup.chest: 80.1,
        },
      );
      await pumpRecovery(tester, states);

      // Only quads (< 40) appears in the rest line.
      expect(find.text('Let your quads rest.'), findsOneWidget);
      // Still recovering holds quads, hamstrings, glutes — not chest.
      expect(find.text('Still recovering'), findsOneWidget);
      // 39.9 rounds to 40% and 40.0 is 40% -> both show "40%".
      expect(find.text('40%'), findsNWidgets(2));
      expect(find.text('80%'), findsOneWidget);
      // Chest (80.1) is ready, not under Still recovering.
      await tapMuscle(tester, MuscleGroup.chest, front: true);
      expect(find.text('Chest, 80% recovered'), findsOneWidget);
      expect(find.textContaining('Ready now.'), findsOneWidget);
    });

    testWidgets('a muscle at 10% never reads ready or primed', (tester) async {
      await pumpRecovery(
        tester,
        _trained(95, overrides: {MuscleGroup.quads: 10}),
      );
      expect(find.text('Quads, 10% recovered'), findsOneWidget);
      expect(find.text('Let your quads rest.'), findsOneWidget);
      expect(find.textContaining('primed'), findsNothing);
      expect(find.textContaining('recommended'), findsNothing);
      expect(find.textContaining('Ready now.'), findsNothing);
    });
  });

  group('plain words and old chrome removed', () {
    testWidgets(
      'title is Recovery with no info button, Latin subtitles, or switch',
      (tester) async {
        await pumpRecovery(tester, _trained(70));

        expect(find.text('Recovery'), findsOneWidget);
        expect(find.text('Muscle Recovery State'), findsNothing);
        expect(find.byIcon(Icons.info_outline), findsNothing);
        expect(find.text('Anatomy'), findsNothing);
        expect(find.text('Breakdown'), findsNothing);
        expect(find.text('Last Trained'), findsNothing);
        expect(find.textContaining('System-wide'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('How this is estimated'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('How this is estimated'), findsOneWidget);
        expect(
          find.textContaining("The number of sets isn't counted"),
          findsOneWidget,
        );
        for (final latin in [
          'Pectorals',
          'Triceps Brachii',
          'Latissimus Dorsi',
          'Gluteus Maximus',
          'Erector Spinae',
          'Gastrocnemius',
        ]) {
          expect(find.text(latin), findsNothing);
        }
      },
    );

    testWidgets('Workouts shortcut opens Recovery route', (tester) async {
      when(() => repo.calendar(any())).thenAnswer((_) async => []);
      await pumpAtScale(
        tester,
        const WorkoutsRoutinesScreen(),
        overrides: [
          workoutRepositoryProvider.overrideWithValue(repo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('Recovery'), findsOneWidget);
    });
  });

  group('holds at 360x640 and 390x844 across text scales', () {
    for (final size in const [(360.0, 640.0), (390.0, 844.0)]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'empty state at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
          (tester) async {
            await pumpRecovery(
              tester,
              _neverTrained(),
              width: size.$1,
              height: size.$2,
              textScale: scale,
            );
            expectNoOverflow(tester);
            expectMinTapTarget(tester, find.byTooltip('Back'));
          },
        );

        testWidgets(
          'with data at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
          (tester) async {
            await pumpRecovery(
              tester,
              _trained(
                55,
                overrides: {
                  MuscleGroup.quads: 24,
                  MuscleGroup.chest: 92,
                  MuscleGroup.shoulders: 88,
                },
              ),
              width: size.$1,
              height: size.$2,
              textScale: scale,
            );
            expectNoOverflow(tester);
            expectMinTapTarget(tester, find.byTooltip('Back'));
          },
        );
      }
    }
  });
}
