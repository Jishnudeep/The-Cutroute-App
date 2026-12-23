import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/confirm_email_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _MockRoutineRepo extends Mock implements RoutineRepository {}

const _scales = [1.0, 1.3, 2.0];

void main() {
  group('ProfileScreen at 360x640', () {
    for (final scale in _scales) {
      testWidgets('holds at ${scale}x with a long email', (tester) async {
        final repo = FakeProfileRepository(
          const Profile(email: 'a.very.long.email.address@example-domain.com'),
        );
        await pumpAtScale(
          tester,
          const ProfileScreen(),
          textScale: scale,
          overrides: [profileRepositoryProvider.overrideWithValue(repo)],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expect(
          find.text('a.very.long.email.address@example-domain.com'),
          findsOneWidget,
        );
        expectMinTapTarget(tester, find.byType(KineticButton));
      });
    }

    testWidgets('shows only Sign out when the profile cannot be loaded', (
      tester,
    ) async {
      final repo = FakeProfileRepository()
        ..getError = const ApiException.offline();
      await pumpAtScale(
        tester,
        const ProfileScreen(),
        overrides: [profileRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Signed in as'), findsNothing);
      expect(find.byType(ErrorWidget), findsNothing);
      expectNoOverflow(tester);
    });
  });

  group('ConfirmEmailScreen at 360x640', () {
    for (final scale in _scales) {
      testWidgets('holds at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const ConfirmEmailScreen(
            email: 'a.very.long.email.address@example-domain.com',
          ),
          textScale: scale,
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.byType(KineticButton));
        expect(find.text('Back to sign in'), findsOneWidget);
      });
    }
  });

  group('SignUpScreen with every message showing', () {
    for (final scale in _scales) {
      testWidgets('holds at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const SignUpScreen(),
          textScale: scale,
          overrides: [
            authRepositoryProvider.overrideWithValue(_NoopAuthRepo()),
          ],
        );
        await tester.enterText(find.byType(TextField).at(0), 'x');
        await tester.enterText(find.byType(TextField).at(1), 'abc');
        await tester.enterText(find.byType(TextField).at(2), 'abd');
        await tester.ensureVisible(find.text('Sign up').first);
        await tester.tap(find.widgetWithText(Semantics, 'Sign up').first);
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expect(find.text('Enter a valid email address'), findsOneWidget);
        expect(find.text('Use at least 8 characters'), findsOneWidget);
        expect(find.text("Passwords don't match"), findsOneWidget);
        expectMinTapTarget(tester, find.byTooltip('Show password'));
      });
    }
  });

  group('Resume card with Discard at 360x640', () {
    for (final scale in _scales) {
      testWidgets('holds at ${scale}x, Discard is 48 dp', (tester) async {
        final workoutRepo = _MockWorkoutRepo();
        final routineRepo = _MockRoutineRepo();
        when(() => routineRepo.list()).thenAnswer((_) async => []);
        when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
        when(() => workoutRepo.active()).thenAnswer(
          (_) async => WorkoutSession(
            id: 's1',
            startTime: DateTime.now(),
            status: 'in_progress',
            localDate: '2026-12-12',
          ),
        );
        await pumpAtScale(
          tester,
          const WorkoutsRoutinesScreen(),
          textScale: scale,
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            routineRepositoryProvider.overrideWithValue(routineRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        await tester.ensureVisible(find.text('Discard'));
        expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Discard'));
        expectMinTapTarget(tester, find.byTooltip('Profile and settings'));
      });
    }
  });
}

class _NoopAuthRepo extends Mock implements AuthRepository {}
