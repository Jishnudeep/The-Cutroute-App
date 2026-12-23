import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../../test_utils/fake_profile_repository.dart';

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

class MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  group('Resume workout flow', () {
    late MockWorkoutRepository mockWorkoutRepo;
    late MockRoutineRepository mockRoutineRepo;

    final activeSession = WorkoutSession(
      id: 'sess-active-1',
      startTime: DateTime.now().subtract(const Duration(minutes: 15)),
      status: 'in_progress',
      localDate: '2026-10-23',
      sets: const [
        LoggedSet(
          clientId: 'c-set-1',
          exerciseId: 'ex-1',
          setNumber: 1,
          weightKg: 50.0,
          reps: 10,
        ),
        LoggedSet(
          clientId: 'c-set-2',
          exerciseId: 'ex-1',
          setNumber: 2,
          weightKg: 50.0,
          reps: 8,
        ),
      ],
    );

    setUp(() {
      mockWorkoutRepo = MockWorkoutRepository();
      mockRoutineRepo = MockRoutineRepository();
      when(() => mockRoutineRepo.list()).thenAnswer((_) async => []);
      when(() => mockWorkoutRepo.calendar(any())).thenAnswer((_) async => []);
    });

    testWidgets(
      'killing and reopening with an active session shows the resume card and discard works',
      (tester) async {
        when(
          () => mockWorkoutRepo.active(),
        ).thenAnswer((_) async => activeSession);
        when(
          () => mockWorkoutRepo.discard('sess-active-1'),
        ).thenAnswer((_) async {});

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: WorkoutsRoutinesScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Resume workout card is visible
        expect(find.text('Resume workout'), findsOneWidget);
        expect(find.textContaining('2 sets logged'), findsOneWidget);
        expect(find.text('Discard'), findsOneWidget);

        // Tap Discard
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        // Discarding asks first; nothing is deleted until the second tap.
        verifyNever(() => mockWorkoutRepo.discard(any()));
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Discard workout'),
        );
        await tester.pumpAndSettle();

        verify(() => mockWorkoutRepo.discard('sess-active-1')).called(1);
      },
    );
  });
}
