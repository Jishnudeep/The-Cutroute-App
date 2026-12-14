import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/cardio/cardio_repository.dart';
import 'package:cutroute/screens/cardio_session_form_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockCardioRepository extends Mock implements CardioRepository {}

void main() {
  late _MockCardioRepository repo;
  final fixedNow = DateTime(2026, 12, 14, 12, 30);

  setUp(() {
    repo = _MockCardioRepository();
    when(() => repo.listSteps(days: any(named: 'days'))).thenAnswer(
      (_) async => [
        StepDay(
          id: 'st-1',
          userId: 'u1',
          stepCount: 8420,
          date: '2026-12-08',
          createdAt: DateTime.utc(2026, 12, 8),
          updatedAt: DateTime.utc(2026, 12, 8),
        ),
        StepDay(
          id: 'st-2',
          userId: 'u1',
          stepCount: 11250,
          date: '2026-12-14',
          createdAt: DateTime.utc(2026, 12, 14),
          updatedAt: DateTime.utc(2026, 12, 14),
        ),
      ],
    );
    when(() => repo.listSessions(days: any(named: 'days'))).thenAnswer(
      (_) async => [
        CardioSession(
          id: 's1',
          userId: 'u1',
          activityType: CardioType.running,
          intensity: CardioIntensity.high,
          durationMinutes: 45,
          caloriesBurned: 420,
          distanceKm: 7.5,
          date: '2026-12-14',
          createdAt: DateTime.utc(2026, 12, 14, 9),
          updatedAt: DateTime.utc(2026, 12, 14, 9),
        ),
        CardioSession(
          id: 's2',
          userId: 'u1',
          activityType: null,
          intensity: null,
          durationMinutes: 25,
          date: '2026-12-08',
          createdAt: DateTime.utc(2026, 12, 8, 9),
          updatedAt: DateTime.utc(2026, 12, 8, 9),
        ),
      ],
    );
  });

  group('CardioTrackingScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('with sessions, steps and calories at ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const CardioTrackingScreen(),
          textScale: scale,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(repo),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Change'),
            matching: find.byType(OutlinedButton),
          ),
        );
        expectMinTapTarget(tester, find.byTooltip('Delete Running session'));
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Log a session'),
            matching: find.byType(InkWell),
          ),
        );
        expectMinTapTarget(
          tester,
          find.byKey(const Key('week-day-2026-12-08')),
        );
        if (scale > 1.35) {
          expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
        }
      });

      testWidgets('steps sheet at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const CardioTrackingScreen(),
          textScale: scale,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(repo),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Change'));
        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.ancestor(of: find.text('Save'), matching: find.byType(InkWell)),
        );
      });
    }
  });

  group('CardioSessionFormScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('renders form cleanly at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const CardioSessionFormScreen(),
          textScale: scale,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(repo),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Save session'),
            matching: find.byType(InkWell),
          ),
        );
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Change day'),
            matching: find.byType(OutlinedButton),
          ),
        );
      });
    }
  });
}
