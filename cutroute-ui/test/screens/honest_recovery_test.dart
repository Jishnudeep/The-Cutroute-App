import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

const _noData =
    'No data yet. Finish a workout and rate it to see a rough estimate.';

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
      lastTrainedAt: DateTime.now().subtract(const Duration(hours: 10)),
      lastRpe: 7,
      baseRecoveryHours: 48,
      effectiveRecoveryHours: 48,
    ),
];

void main() {
  late _MockWorkoutRepository repo;

  setUp(() {
    repo = _MockWorkoutRepository();
  });

  Future<void> pumpRecovery(
    WidgetTester tester,
    List<MuscleRecovery> states, {
    double textScale = 1.0,
  }) async {
    when(() => repo.recovery()).thenAnswer((_) async => states);
    await pumpAtScale(
      tester,
      const MuscleRecoveryScreen(),
      height: 2400,
      textScale: textScale,
      overrides: [workoutRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.pumpAndSettle();
  }

  Future<void> selectMuscle(WidgetTester tester, String label) async {
    await tester.tap(find.byKey(const Key('recovery-tab-breakdown')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(label).first);
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  group('no finished workout yet', () {
    testWidgets('says "No data yet" instead of recommending training', (
      tester,
    ) async {
      await pumpRecovery(tester, _neverTrained());

      expect(find.text(_noData), findsWidgets);
      expect(find.textContaining('primed'), findsNothing);
      expect(find.textContaining('Target '), findsNothing);
      expect(find.textContaining('Ready to train'), findsNothing);
    });

    testWidgets('groups say "No data yet", not Fresh 100%', (tester) async {
      await pumpRecovery(tester, _neverTrained());

      // Only the summary card's own heading says "Fresh", no group does.
      expect(find.text('FRESH'), findsOneWidget);
      expect(find.textContaining('100%'), findsNothing);
      expect(find.text('NO DATA YET'), findsAtLeastNWidgets(16));
      // The two summary counts do not claim anything either.
      expect(find.text('--'), findsWidgets);
    });

    testWidgets('the selected muscle card shows no percentage or advice', (
      tester,
    ) async {
      await pumpRecovery(tester, _neverTrained());
      await selectMuscle(tester, 'Quads');

      expect(find.text('QUADS'), findsOneWidget);
      expect(find.text('No data yet'), findsOneWidget);
      expect(find.text('%'), findsNothing);
    });

    testWidgets(
      'one trained muscle is described, the rest stay "No data yet"',
      (tester) async {
        final states = _neverTrained();
        final i = states.indexWhere((m) => m.muscleGroup == MuscleGroup.chest);
        states[i] = MuscleRecovery(
          muscleGroup: MuscleGroup.chest,
          recoveryPct: 90,
          lastTrainedAt: DateTime.now().subtract(const Duration(hours: 60)),
          lastRpe: 8,
          baseRecoveryHours: 48,
          effectiveRecoveryHours: 48,
        );
        await pumpRecovery(tester, states);

        expect(find.text('NO DATA YET'), findsAtLeastNWidgets(15));
        // The summary heading plus the one trained group.
        expect(find.text('FRESH'), findsNWidgets(2));
        expect(find.textContaining('Target Chest'), findsOneWidget);
      },
    );
  });

  group(
    'advice follows the recovery percentage, the same for every muscle',
    () {
      Future<void> expectAdvice(
        WidgetTester tester, {
        required double pct,
        required String advice,
        required List<String> others,
      }) async {
        await pumpRecovery(tester, _trained(pct));
        await selectMuscle(tester, 'Quads');
        expect(find.text(advice), findsOneWidget, reason: 'quads at $pct');
        for (final other in others) {
          expect(find.text(other), findsNothing);
        }
        // Another muscle at the same percentage gets the same sentence.
        await selectMuscle(tester, 'Glutes');
        expect(find.text(advice), findsOneWidget, reason: 'glutes at $pct');
      }

      const still = 'Still recovering. Give it more rest.';
      const mostly = 'Mostly recovered.';
      const ready = 'Ready to train.';

      testWidgets('below 40: still recovering', (tester) async {
        await expectAdvice(
          tester,
          pct: 10,
          advice: still,
          others: [mostly, ready],
        );
      });

      testWidgets('39.9 is still recovering', (tester) async {
        await expectAdvice(
          tester,
          pct: 39.9,
          advice: still,
          others: [mostly, ready],
        );
      });

      testWidgets('40 is mostly recovered', (tester) async {
        await expectAdvice(
          tester,
          pct: 40,
          advice: mostly,
          others: [still, ready],
        );
      });

      testWidgets('40 to 80: mostly recovered', (tester) async {
        await expectAdvice(
          tester,
          pct: 60,
          advice: mostly,
          others: [still, ready],
        );
        await expectAdvice(
          tester,
          pct: 80,
          advice: mostly,
          others: [still, ready],
        );
      });

      testWidgets('above 80: ready to train', (tester) async {
        await expectAdvice(
          tester,
          pct: 81,
          advice: ready,
          others: [still, mostly],
        );
        await expectAdvice(
          tester,
          pct: 100,
          advice: ready,
          others: [still, mostly],
        );
      });

      testWidgets('a muscle at 10% never reads "fully primed"', (tester) async {
        await pumpRecovery(
          tester,
          _trained(95, overrides: {MuscleGroup.quads: 10}),
        );
        await selectMuscle(tester, 'Quads');

        expect(find.text(still), findsOneWidget);
        expect(find.textContaining('primed'), findsNothing);
        expect(find.textContaining('recommended'), findsNothing);
      });
    },
  );

  group('one name and plain words', () {
    testWidgets('the page is "Recovery estimate" and has no Latin subtitles', (
      tester,
    ) async {
      await pumpRecovery(tester, _trained(70));

      expect(find.text('Recovery estimate'), findsOneWidget);
      expect(find.text('Muscle Recovery State'), findsNothing);
      expect(find.textContaining('System-wide'), findsNothing);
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
    });

    testWidgets('the Workouts shortcut uses the same name', (tester) async {
      final routineRepo = _MockRoutineRepository();
      when(() => routineRepo.list()).thenAnswer((_) async => []);
      when(() => repo.calendar(any())).thenAnswer((_) async => []);
      when(() => repo.active()).thenAnswer((_) async => null);
      await pumpAtScale(
        tester,
        const WorkoutsRoutinesScreen(),
        overrides: [
          workoutRepositoryProvider.overrideWithValue(repo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('Recovery estimate'), findsOneWidget);
      expect(find.text('Muscle Recovery State'), findsNothing);
    });
  });

  group('holds at 360x640 and larger text', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('empty state at text scale $scale', (tester) async {
        when(() => repo.recovery()).thenAnswer((_) async => _neverTrained());
        await pumpAtScale(
          tester,
          const MuscleRecoveryScreen(),
          textScale: scale,
          overrides: [workoutRepositoryProvider.overrideWithValue(repo)],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        await tester.tap(find.byKey(const Key('recovery-tab-anatomy')));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('with data at text scale $scale', (tester) async {
        when(() => repo.recovery()).thenAnswer((_) async => _trained(55));
        await pumpAtScale(
          tester,
          const MuscleRecoveryScreen(),
          textScale: scale,
          overrides: [workoutRepositoryProvider.overrideWithValue(repo)],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });
    }
  });
}
