import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/recovery/recovery_logic.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

MuscleRecovery _mr(
  MuscleGroup group, {
  double pct = 100,
  DateTime? lastTrainedAt,
  int? lastRpe = 7,
  double effectiveHours = 48,
}) => MuscleRecovery(
  muscleGroup: group,
  recoveryPct: pct,
  lastTrainedAt: lastTrainedAt,
  lastRpe: lastRpe,
  baseRecoveryHours: 48,
  effectiveRecoveryHours: effectiveHours,
);

Routine _routine(String id, String name, List<MuscleGroup> muscles) => Routine(
  id: id,
  name: name,
  exercises: [
    for (var i = 0; i < muscles.length; i++)
      RoutineExercise(
        id: 're-$id-$i',
        exerciseId: 'ex-$id-$i',
        name: 'Ex $i',
        muscleGroup: muscles[i],
        sortOrder: i + 1,
        targetSets: 3,
      ),
  ],
);

void main() {
  final now = DateTime(2026, 12, 22, 10, 0); // Tuesday 10:00 local

  group('tier boundaries', () {
    test('treats null lastTrainedAt as noEstimate even at 100%', () {
      expect(
        recoveryTierFor(_mr(MuscleGroup.chest, pct: 100, lastTrainedAt: null)),
        RecoveryTier.noEstimate,
      );
    });

    test('exact cut-offs 39.9, 40, 80, 80.1', () {
      final t = now.subtract(const Duration(hours: 20));
      expect(
        recoveryTierFor(_mr(MuscleGroup.quads, pct: 39.9, lastTrainedAt: t)),
        RecoveryTier.resting,
      );
      expect(
        recoveryTierFor(_mr(MuscleGroup.quads, pct: 40.0, lastTrainedAt: t)),
        RecoveryTier.almost,
      );
      expect(
        recoveryTierFor(_mr(MuscleGroup.quads, pct: 80.0, lastTrainedAt: t)),
        RecoveryTier.almost,
      );
      expect(
        recoveryTierFor(_mr(MuscleGroup.quads, pct: 80.1, lastTrainedAt: t)),
        RecoveryTier.ready,
      );
    });
  });

  group('formatReadyDay', () {
    test('ready (> 80%) says Ready now', () {
      final m = _mr(
        MuscleGroup.chest,
        pct: 85,
        lastTrainedAt: now.subtract(const Duration(hours: 60)),
      );
      expect(formatReadyDay(m, now), 'Ready now');
    });

    test('moment already past but still <= 80% says Ready today', () {
      final m = _mr(
        MuscleGroup.chest,
        pct: 80,
        lastTrainedAt: now.subtract(const Duration(hours: 48)),
        effectiveHours: 48, // 0.8 * 48 = 38.4h ago (past!)
      );
      expect(formatReadyDay(m, now), 'Ready today');
    });

    test(
      'today before 17:00 says Ready today; 17:00 or later says Ready tonight',
      () {
        // 0.8 * 48 = 38.4h after lastTrainedAt
        final readyAt1659 = DateTime(2026, 12, 22, 16, 59);
        final mBefore = _mr(
          MuscleGroup.calves,
          pct: 70,
          lastTrainedAt: readyAt1659.subtract(
            const Duration(minutes: 38 * 60 + 24),
          ),
          effectiveHours: 48,
        );
        expect(formatReadyDay(mBefore, now), 'Ready today');

        final readyAt1700 = DateTime(2026, 12, 22, 17, 0);
        final mAt17 = _mr(
          MuscleGroup.calves,
          pct: 70,
          lastTrainedAt: readyAt1700.subtract(
            const Duration(minutes: 38 * 60 + 24),
          ),
          effectiveHours: 48,
        );
        expect(formatReadyDay(mAt17, now), 'Ready tonight');
      },
    );

    test('tomorrow, weekday within 6 days, and full date beyond 6 days', () {
      // Tomorrow (Wednesday 23 Dec)
      final readyTomorrow = DateTime(2026, 12, 23, 12, 0);
      expect(
        formatReadyDay(
          _mr(
            MuscleGroup.quads,
            pct: 50,
            lastTrainedAt: readyTomorrow.subtract(const Duration(hours: 40)),
            effectiveHours: 50,
          ),
          now,
        ),
        'Ready tomorrow',
      );

      // Friday 25 Dec (3 days away)
      final readyFriday = DateTime(2026, 12, 25, 10, 0);
      expect(
        formatReadyDay(
          _mr(
            MuscleGroup.quads,
            pct: 24,
            lastTrainedAt: readyFriday.subtract(const Duration(hours: 80)),
            effectiveHours: 100,
          ),
          now,
        ),
        'Ready Friday',
      );

      // Monday 28 Dec (6 days away) -> weekday only
      final readyDay6 = DateTime(2026, 12, 28, 10, 0);
      expect(
        formatReadyDay(
          _mr(
            MuscleGroup.quads,
            pct: 20,
            lastTrainedAt: readyDay6.subtract(const Duration(hours: 160)),
            effectiveHours: 200,
          ),
          now,
        ),
        'Ready Monday',
      );

      // Friday 1 Jan 2027 (10 days away) -> weekday + day + month
      final readyFar = DateTime(2027, 1, 1, 10, 0);
      expect(
        formatReadyDay(
          _mr(
            MuscleGroup.quads,
            pct: 10,
            lastTrainedAt: readyFar.subtract(const Duration(hours: 240)),
            effectiveHours: 300,
          ),
          now,
        ),
        'Ready Friday 1 January',
      );
    });
  });

  group('formatTrainedDay', () {
    test('uses local calendar days', () {
      expect(
        formatTrainedDay(DateTime(2026, 12, 22, 0, 5), now),
        'Trained today',
      );
      expect(
        formatTrainedDay(DateTime(2026, 12, 21, 23, 55), now),
        'Trained yesterday',
      );
      expect(
        formatTrainedDay(DateTime(2026, 12, 19, 18, 0), now),
        'Trained 3 days ago',
      );
    });
  });

  group('buildRecoveryLead', () {
    test('no muscle estimated', () {
      final lead = buildRecoveryLead(
        states: [
          for (final g in MuscleGroup.values)
            _mr(g, pct: 100, lastTrainedAt: null),
        ],
        nextRoutine: _routine('r1', 'Push', [MuscleGroup.chest]),
        hasActiveWorkout: false,
      );
      expect(lead.title, 'Finish and rate a workout to see your recovery');
      expect(lead.restLine, isNull);
      expect(lead.conflictLine, isNull);
    });

    test('no muscle ready but some estimated', () {
      final lead = buildRecoveryLead(
        states: [
          _mr(
            MuscleGroup.quads,
            pct: 20,
            lastTrainedAt: now.subtract(const Duration(hours: 12)),
          ),
          _mr(
            MuscleGroup.chest,
            pct: 60,
            lastTrainedAt: now.subtract(const Duration(hours: 24)),
          ),
        ],
        nextRoutine: _routine('r1', 'Push Day A', [MuscleGroup.chest]),
        hasActiveWorkout: false,
      );
      expect(lead.title, 'Rest or go light today');
      expect(lead.restLine, 'Let your quads rest.');
      expect(
        lead.conflictLine,
        'Push Day A trains chest, which is 60% recovered.',
      );
    });

    test(
      'picks up to two ready muscles from distinct areas, longest since trained first',
      () {
        final tOld = now.subtract(const Duration(days: 7));
        final tMid = now.subtract(const Duration(days: 5));
        final tRecent = now.subtract(const Duration(days: 3));

        // Back, lats, traps, rear delts share one area.
        final lead = buildRecoveryLead(
          states: [
            _mr(MuscleGroup.back, pct: 95, lastTrainedAt: tOld),
            _mr(MuscleGroup.lats, pct: 95, lastTrainedAt: tOld),
            _mr(MuscleGroup.traps, pct: 95, lastTrainedAt: tOld),
            _mr(MuscleGroup.rearDelts, pct: 95, lastTrainedAt: tOld),
            _mr(MuscleGroup.shoulders, pct: 90, lastTrainedAt: tMid),
            _mr(MuscleGroup.chest, pct: 99, lastTrainedAt: tRecent),
          ],
          nextRoutine: null,
          hasActiveWorkout: false,
        );
        expect(lead.title, 'Train back and shoulders');
      },
    );

    test(
      'breaks ties by MuscleGroup order and handles single ready muscle',
      () {
        final t = now.subtract(const Duration(days: 4));
        final leadSingle = buildRecoveryLead(
          states: [
            _mr(MuscleGroup.traps, pct: 90, lastTrainedAt: t),
            _mr(MuscleGroup.back, pct: 90, lastTrainedAt: t),
          ],
          nextRoutine: null,
          hasActiveWorkout: false,
        );
        // Back precedes Traps in MuscleGroup enum, and they share one area.
        expect(leadSingle.title, 'Train back');
      },
    );

    test(
      'rest line lists up to three least recovered, or three and N more muscles',
      () {
        final t = now.subtract(const Duration(hours: 10));
        final leadTwo = buildRecoveryLead(
          states: [
            _mr(
              MuscleGroup.chest,
              pct: 90,
              lastTrainedAt: now.subtract(const Duration(days: 5)),
            ),
            _mr(MuscleGroup.hamstrings, pct: 30, lastTrainedAt: t),
            _mr(MuscleGroup.quads, pct: 20, lastTrainedAt: t),
          ],
          nextRoutine: null,
          hasActiveWorkout: false,
        );
        expect(leadTwo.restLine, 'Let your quads and hamstrings rest.');

        final leadThree = buildRecoveryLead(
          states: [
            _mr(
              MuscleGroup.chest,
              pct: 90,
              lastTrainedAt: now.subtract(const Duration(days: 5)),
            ),
            _mr(MuscleGroup.glutes, pct: 36, lastTrainedAt: t),
            _mr(MuscleGroup.hamstrings, pct: 24, lastTrainedAt: t),
            _mr(MuscleGroup.quads, pct: 24, lastTrainedAt: t),
          ],
          nextRoutine: null,
          hasActiveWorkout: false,
        );
        expect(
          leadThree.restLine,
          'Let your quads, hamstrings and glutes rest.',
        );

        final leadFive = buildRecoveryLead(
          states: [
            _mr(
              MuscleGroup.chest,
              pct: 90,
              lastTrainedAt: now.subtract(const Duration(days: 5)),
            ),
            _mr(MuscleGroup.calves, pct: 38, lastTrainedAt: t),
            _mr(MuscleGroup.abs, pct: 37, lastTrainedAt: t),
            _mr(MuscleGroup.glutes, pct: 36, lastTrainedAt: t),
            _mr(MuscleGroup.hamstrings, pct: 24, lastTrainedAt: t),
            _mr(MuscleGroup.quads, pct: 20, lastTrainedAt: t),
          ],
          nextRoutine: null,
          hasActiveWorkout: false,
        );
        expect(
          leadFive.restLine,
          'Let your quads, hamstrings, glutes and 2 more muscles rest.',
        );
      },
    );

    test(
      'conflict line picks least recovered non-ready muscle trained by next routine, hidden when active workout',
      () {
        final t = now.subtract(const Duration(hours: 20));
        final states = [
          _mr(MuscleGroup.chest, pct: 47, lastTrainedAt: t),
          _mr(MuscleGroup.shoulders, pct: 62, lastTrainedAt: t),
          _mr(
            MuscleGroup.triceps,
            pct: 90,
            lastTrainedAt: now.subtract(const Duration(days: 5)),
          ),
        ];
        final routine = _routine('r1', 'Push Day A', [
          MuscleGroup.triceps,
          MuscleGroup.shoulders,
          MuscleGroup.chest,
        ]);

        final lead = buildRecoveryLead(
          states: states,
          nextRoutine: routine,
          hasActiveWorkout: false,
        );
        expect(
          lead.conflictLine,
          'Push Day A trains chest, which is 47% recovered.',
        );

        final leadActive = buildRecoveryLead(
          states: states,
          nextRoutine: routine,
          hasActiveWorkout: true,
        );
        expect(leadActive.conflictLine, isNull);
      },
    );
  });

  group('pickNextRoutine', () {
    final push = _routine('r-push', 'Push', [MuscleGroup.chest]);
    final pull = _routine('r-pull', 'Pull', [MuscleGroup.back]);
    final legs = _routine('r-legs', 'Legs', [MuscleGroup.quads]);
    const empty = Routine(id: 'r-empty', name: 'Empty', exercises: []);

    WorkoutSession done(String id, String? routineId, DateTime end) =>
        WorkoutSession(
          id: id,
          routineId: routineId,
          startTime: end.subtract(const Duration(hours: 1)),
          endTime: end,
          status: 'completed',
          localDate: '2026-12-20',
        );

    test('returns null when no routine has exercises', () {
      expect(pickNextRoutine([empty], []), isNull);
      expect(pickNextRoutine([], []), isNull);
    });

    test(
      'picks first non-empty routine when no history or routine deleted',
      () {
        expect(pickNextRoutine([empty, push, pull], [])?.id, 'r-push');
        expect(
          pickNextRoutine([push, pull], [done('w1', 'gone', now)])?.id,
          'r-push',
        );
      },
    );

    test('rotates after most recent completed workout and wraps round', () {
      final hist = [
        done('w1', 'r-push', DateTime(2026, 12, 18, 10)),
        done('w2', 'r-pull', DateTime(2026, 12, 20, 10)),
      ];
      expect(pickNextRoutine([push, pull, legs], hist)?.id, 'r-legs');

      final histWrap = [
        ...hist,
        done('w3', 'r-legs', DateTime(2026, 12, 21, 10)),
      ];
      expect(pickNextRoutine([push, pull, legs], histWrap)?.id, 'r-push');
    });

    test('ignores in_progress workouts when picking next routine', () {
      final hist = [
        done('w1', 'r-push', DateTime(2026, 12, 18, 10)),
        WorkoutSession(
          id: 'w2',
          routineId: 'r-pull',
          startTime: DateTime(2026, 12, 21, 10),
          status: 'in_progress',
          localDate: '2026-12-21',
        ),
      ];
      expect(pickNextRoutine([push, pull, legs], hist)?.id, 'r-pull');
    });
  });

  group('buildRecoverySections', () {
    test(
      'sorts still recovering least first, groups ready by day longest ago first, lists no estimate',
      () {
        final d7 = DateTime(2026, 12, 15, 18, 0);
        final d3 = DateTime(2026, 12, 19, 18, 0);
        final d1 = DateTime(2026, 12, 21, 18, 0);

        final sections = buildRecoverySections([
          _mr(MuscleGroup.triceps, pct: 95, lastTrainedAt: d7),
          _mr(MuscleGroup.chest, pct: 95, lastTrainedAt: d7),
          _mr(MuscleGroup.shoulders, pct: 95, lastTrainedAt: d7),
          _mr(MuscleGroup.back, pct: 90, lastTrainedAt: d3),
          _mr(MuscleGroup.biceps, pct: 90, lastTrainedAt: d3),
          _mr(MuscleGroup.calves, pct: 73, lastTrainedAt: d1),
          _mr(MuscleGroup.quads, pct: 24, lastTrainedAt: d1),
          _mr(MuscleGroup.hamstrings, pct: 24, lastTrainedAt: d1),
          _mr(MuscleGroup.abs, pct: 100, lastTrainedAt: null),
          _mr(MuscleGroup.obliques, pct: 100, lastTrainedAt: null),
        ], now);

        expect(sections.stillRecovering.map((m) => m.muscleGroup).toList(), [
          MuscleGroup.quads,
          MuscleGroup.hamstrings,
          MuscleGroup.calves,
        ]);
        expect(sections.initialSelection, MuscleGroup.quads);
        expect(sections.readyGroups, hasLength(2));
        expect(sections.readyGroups[0].label, 'Chest, shoulders, triceps');
        expect(sections.readyGroups[0].trainedLabel, 'Trained 7 days ago');
        expect(sections.readyGroups[1].label, 'Back, biceps');
        expect(sections.readyGroups[1].trainedLabel, 'Trained 3 days ago');
        expect(
          sections.noEstimate.map((m) => m.muscleGroup).toList(),
          containsAll([MuscleGroup.abs, MuscleGroup.obliques]),
        );
        expect(sections.noEstimate, hasLength(8));
      },
    );
  });
}
