import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_orange_widgets.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/lift_detail_screen.dart';
import 'package:cutroute/screens/past_workout_screen.dart';
import '../test_utils/layout_harness.dart';

class _FakeLiftRepo implements LiftRepository {
  final List<LiftHistoryPoint> points;
  _FakeLiftRepo(this.points);

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async => points;

  @override
  Future<List<LiftListItem>> lifts() async => const [];
}

class _FakeWorkoutRepo implements WorkoutRepository {
  final WorkoutDetail detailData;
  _FakeWorkoutRepo(this.detailData);

  @override
  Future<WorkoutDetail> detail(String id) async => detailData;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _expectSingleLineFitsWidth(RenderParagraph paragraph, String label) {
  expect(
    paragraph.constraints.hasBoundedWidth,
    isTrue,
    reason: '$label must have a bounded width constraint',
  );
  final painter = TextPainter(
    text: paragraph.text,
    textDirection: paragraph.textDirection,
    textScaler: paragraph.textScaler,
    textAlign: paragraph.textAlign,
    locale: paragraph.locale,
    strutStyle: paragraph.strutStyle,
    textHeightBehavior: paragraph.textHeightBehavior,
    textWidthBasis: paragraph.textWidthBasis,
    maxLines: 1,
  )..layout();
  try {
    expect(
      painter.width,
      lessThanOrEqualTo(paragraph.constraints.maxWidth + 0.01),
      reason: '$label unwrapped width must fit its given width',
    );
    expect(
      painter.width,
      lessThanOrEqualTo(paragraph.size.width + 0.01),
      reason: '$label must not be cut off',
    );
  } finally {
    painter.dispose();
  }
}

void main() {
  final today = DateTime(2026, 12, 15, 19, 0);

  final liftPoints = [
    LiftHistoryPoint(
      sessionId: 's1',
      localDateWire: '2026-10-06',
      localDate: DateTime(2026, 10, 6),
      topWeightKg: 70,
      topReps: 8,
      est1rmKg: 88,
      volumeKg: 2000,
      isPr: false,
      sets: const [
        LiftSet(setNumber: 1, reps: 8, weightKg: 70),
        LiftSet(setNumber: 2, reps: 8, weightKg: 70),
      ],
    ),
    LiftHistoryPoint(
      sessionId: 's2',
      localDateWire: '2026-12-15',
      localDate: DateTime(2026, 12, 15),
      topWeightKg: 80,
      topReps: 8,
      est1rmKg: 101,
      volumeKg: 2320,
      isPr: true,
      sets: const [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
        LiftSet(setNumber: 3, reps: 7, weightKg: 80),
        LiftSet(setNumber: 4, reps: 6, weightKg: 80),
      ],
    ),
  ];

  final workoutDetail = WorkoutDetail(
    id: 'w-long',
    routineName: 'Upper Body Strength and Hypertrophy Session',
    startTime: DateTime(2026, 12, 15, 17, 40),
    endTime: DateTime(2026, 12, 15, 18, 42),
    status: 'completed',
    localDate: '2026-12-15',
    durationMinutes: 62,
    effort: 8,
    effortLabel: 'Very Hard',
    privateNote: 'Left shoulder felt tight on the first press sets.',
    recordExerciseIds: const ['ex-1'],
    sets: const [
      WorkoutDetailSet(
        id: '1',
        exerciseId: 'ex-1',
        exerciseName: 'Incline Barbell Bench Press With Pause',
        setNumber: 1,
        reps: 8,
        weightKg: 80,
      ),
      WorkoutDetailSet(
        id: '2',
        exerciseId: 'ex-1',
        exerciseName: 'Incline Barbell Bench Press With Pause',
        setNumber: 2,
        reps: 8,
        weightKg: 77.5,
      ),
    ],
  );

  for (final size in const [(360.0, 640.0), (390.0, 844.0)]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets(
        'LiftDetailScreen holds at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
        (tester) async {
          await pumpAtScale(
            tester,
            const LiftDetailScreen(
              exerciseId: 'ex-1',
              exerciseName: 'Incline Barbell Bench Press With Pause',
            ),
            width: size.$1,
            height: size.$2,
            textScale: scale,
            overrides: [
              liftsClockProvider.overrideWithValue(() => today),
              liftRepositoryProvider.overrideWithValue(
                _FakeLiftRepo(liftPoints),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expectMinTapTarget(tester, find.byTooltip('Back'));
          for (final label in const ['4 weeks', '12 weeks', '1 year']) {
            expectMinTapTarget(tester, find.widgetWithText(InkWell, label));
          }
        },
      );

      testWidgets(
        'PastWorkoutScreen holds at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
        (tester) async {
          await pumpAtScale(
            tester,
            const PastWorkoutScreen(workoutId: 'w-long'),
            width: size.$1,
            height: size.$2,
            textScale: scale,
            overrides: [
              workoutsClockProvider.overrideWithValue(() => today),
              workoutRepositoryProvider.overrideWithValue(
                _FakeWorkoutRepo(workoutDetail),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expectMinTapTarget(tester, find.byTooltip('Back'));
        },
      );
    }
  }

  testWidgets(
    'past workout hero stats give third column enough room for effort label',
    (tester) async {
      await pumpAtScale(
        tester,
        const PastWorkoutScreen(workoutId: 'w-long'),
        width: 390,
        height: 844,
        overrides: [
          workoutsClockProvider.overrideWithValue(() => today),
          workoutRepositoryProvider.overrideWithValue(
            _FakeWorkoutRepo(workoutDetail),
          ),
        ],
      );
      await tester.pumpAndSettle();

      final stats = find.byType(OrangeHeroStat);
      expect(stats, findsNWidgets(3));
      final colSets = tester.getSize(stats.at(0));
      final colTraining = tester.getSize(stats.at(1));
      final colEffort = tester.getSize(stats.at(2));
      // With equal 3 columns (100.6 dp each), effort wraps in Inter 13px.
      // Content-aware columns give the third column more room than the first.
      expect(colEffort.width, greaterThan(colSets.width));
      expect(colEffort.width, greaterThanOrEqualTo(112.0));
      expect(colTraining.width, greaterThanOrEqualTo(60.0));
    },
  );

  testWidgets(
    'lift detail hero stats keep enough room for most volume column',
    (tester) async {
      await pumpAtScale(
        tester,
        const LiftDetailScreen(exerciseId: 'ex-1', exerciseName: 'Bench press'),
        width: 390,
        height: 844,
        overrides: [
          liftsClockProvider.overrideWithValue(() => today),
          liftRepositoryProvider.overrideWithValue(_FakeLiftRepo(liftPoints)),
        ],
      );
      await tester.pumpAndSettle();

      final liftStats = find.byType(OrangeHeroStat);
      expect(liftStats, findsNWidgets(3));
      final mostVolSize = tester.getSize(liftStats.at(1));
      expect(mostVolSize.width, greaterThanOrEqualTo(96.0));
    },
  );

  testWidgets('LiftDetailScreen and PastWorkoutScreen expose key semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();

    await pumpAtScale(
      tester,
      const LiftDetailScreen(exerciseId: 'ex-1', exerciseName: 'Bench press'),
      width: 390,
      height: 844,
      overrides: [
        liftsClockProvider.overrideWithValue(() => today),
        liftRepositoryProvider.overrideWithValue(_FakeLiftRepo(liftPoints)),
      ],
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text('12 weeks')).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.text('4 weeks')).flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );
    expect(
      find.bySemanticsLabel(RegExp('Heaviest weight.*2 sessions')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('Volume.*2 sessions')), findsOneWidget);

    await tester.tap(find.text('4 weeks'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text('4 weeks')).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.text('12 weeks')).flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );
    handle.dispose();
  });

  testWidgets(
    'hero number stays on one line for long values at 360x640 @ 2.0x and keeps full size at 390x844 @ 1.0x',
    (tester) async {
      final heavyDetail = WorkoutDetail(
        id: 'w-heavy',
        routineName: 'Heavy day',
        startTime: DateTime(2026, 12, 15, 17, 40),
        endTime: DateTime(2026, 12, 15, 18, 42),
        status: 'completed',
        localDate: '2026-12-15',
        durationMinutes: 62,
        sets: const [
          WorkoutDetailSet(
            id: '1',
            exerciseId: 'ex-1',
            exerciseName: 'Leg press',
            setNumber: 1,
            reps: 10,
            weightKg: 1248,
          ),
        ],
      );

      // PastWorkoutScreen at 360x640 @ 2.0x
      await pumpAtScale(
        tester,
        const PastWorkoutScreen(workoutId: 'w-heavy'),
        width: 360,
        height: 640,
        textScale: 2.0,
        overrides: [
          workoutsClockProvider.overrideWithValue(() => today),
          workoutRepositoryProvider.overrideWithValue(
            _FakeWorkoutRepo(heavyDetail),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      final pastHeroFinder = find.descendant(
        of: find.byType(OrangeHeroNumber),
        matching: find.text('12,480 kg'),
      );
      final pastParagraph =
          tester.renderObject(pastHeroFinder) as RenderParagraph;
      final pastBoxes = pastParagraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 9),
      );
      final pastLineTops = pastBoxes.map((b) => b.top.round()).toSet();
      expect(
        pastLineTops.length,
        1,
        reason: '"12,480 kg" must stay on one line at 360x640 @ 2.0x',
      );
      _expectSingleLineFitsWidth(
        pastParagraph,
        'Past workout "12,480 kg" at 360x640 @ 2.0x',
      );

      // LiftDetailScreen at 360x640 @ 2.0x
      await tester.pumpWidget(const SizedBox());
      final heavyLiftPoints = [
        LiftHistoryPoint(
          sessionId: 's-heavy',
          localDateWire: '2026-12-15',
          localDate: DateTime(2026, 12, 15),
          topWeightKg: 10000,
          topReps: 8,
          est1rmKg: 12480,
          volumeKg: 12480,
          isPr: true,
          sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 1560)],
        ),
      ];
      await pumpAtScale(
        tester,
        const LiftDetailScreen(exerciseId: 'ex-1', exerciseName: 'Leg press'),
        width: 360,
        height: 640,
        textScale: 2.0,
        overrides: [
          liftsClockProvider.overrideWithValue(() => today),
          liftRepositoryProvider.overrideWithValue(
            _FakeLiftRepo(heavyLiftPoints),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      final liftHeroFinder = find.descendant(
        of: find.byType(OrangeHeroNumber),
        matching: find.text('12,480 kg'),
      );
      final liftParagraph =
          tester.renderObject(liftHeroFinder) as RenderParagraph;
      final liftBoxes = liftParagraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 9),
      );
      final liftLineTops = liftBoxes.map((b) => b.top.round()).toSet();
      expect(
        liftLineTops.length,
        1,
        reason:
            'Lift detail "12,480 kg" must stay on one line at 360x640 @ 2.0x',
      );
      _expectSingleLineFitsWidth(
        liftParagraph,
        'Lift detail "12,480 kg" at 360x640 @ 2.0x',
      );

      // At 390x844 @ 1.0x, a value that fits keeps the full 44 sp font size.
      final lightDetail = WorkoutDetail(
        id: 'w-light',
        routineName: 'Light day',
        startTime: DateTime(2026, 12, 15, 17, 40),
        endTime: DateTime(2026, 12, 15, 18, 42),
        status: 'completed',
        localDate: '2026-12-15',
        durationMinutes: 62,
        sets: const [
          WorkoutDetailSet(
            id: '1',
            exerciseId: 'ex-1',
            exerciseName: 'Bench',
            setNumber: 1,
            reps: 1,
            weightKg: 90,
          ),
        ],
      );
      await tester.pumpWidget(const SizedBox());
      await pumpAtScale(
        tester,
        const PastWorkoutScreen(workoutId: 'w-light'),
        width: 390,
        height: 844,
        textScale: 1.0,
        overrides: [
          workoutsClockProvider.overrideWithValue(() => today),
          workoutRepositoryProvider.overrideWithValue(
            _FakeWorkoutRepo(lightDetail),
          ),
        ],
      );
      await tester.pumpAndSettle();
      final fullHeroText = tester.widget<Text>(find.text('90 kg').first);
      expect(fullHeroText.style?.fontSize, 44);
    },
  );
}
