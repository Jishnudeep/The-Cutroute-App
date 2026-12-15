import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/features/profile/onboarding_widgets.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/app_purpose_screen.dart';
import 'package:cutroute/screens/dashboard_screen.dart';
import 'package:cutroute/screens/goal_details_screen.dart';
import 'package:cutroute/screens/onboarding_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  const scales = [1.0, 1.3, 2.0];
  late FakeProfileRepository profileRepo;
  late _MockWorkoutRepository workoutRepo;

  setUp(() {
    profileRepo = FakeProfileRepository();
    workoutRepo = _MockWorkoutRepository();
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
  });

  List<Override> overrides() => [
    profileRepositoryProvider.overrideWithValue(profileRepo),
    workoutRepositoryProvider.overrideWithValue(workoutRepo),
  ];

  /// The tappable area of a button-like widget that shows [label].
  Finder tapAreaOf(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;

  group('Onboarding step 1 (360x640)', () {
    for (final scale in scales) {
      testWidgets('holds at ${scale}x with 48 dp targets', (tester) async {
        await pumpAtScale(
          tester,
          const OnboardingScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        expectMinTapTarget(tester, find.byType(ChoiceTile));
        expectMinTapTarget(tester, tapAreaOf('Next'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Skip for now'),
        );
        expectMinTapTarget(tester, find.byType(TextField), 48);
      });
    }

    testWidgets('holds at 2.0x with validation messages and a save error', (
      tester,
    ) async {
      profileRepo.updateError = const ApiException.offline();
      await pumpAtScale(
        tester,
        const OnboardingScreen(),
        textScale: 2.0,
        overrides: overrides(),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '5');
      await tester.enterText(find.byType(TextField).at(1), '10');
      await tester.enterText(find.byType(TextField).at(2), '1');
      await tester.tap(tapAreaOf('Next'));
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      expect(find.text('Enter an age between 18 and 100'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), '30');
      await tester.enterText(find.byType(TextField).at(1), '175');
      await tester.enterText(find.byType(TextField).at(2), '70');
      await tester.tap(tapAreaOf('Next'));
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      expect(find.text('Try again'), findsOneWidget);
      expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Try again'));
    });
  });

  group('Onboarding step 2 (360x640)', () {
    for (final scale in scales) {
      testWidgets('holds at ${scale}x with 48 dp targets', (tester) async {
        await pumpAtScale(
          tester,
          const AppPurposeScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        expectMinTapTarget(tester, tapAreaOf('Tracking only'));
        expectMinTapTarget(tester, tapAreaOf('Working towards a goal'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Skip for now'),
        );
      });
    }
  });

  group('Onboarding step 3 (360x640)', () {
    for (final scale in scales) {
      testWidgets('holds at ${scale}x with 48 dp targets', (tester) async {
        await pumpAtScale(
          tester,
          const GoalDetailsScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        expectMinTapTarget(tester, find.byType(ChoiceTile));
        expectMinTapTarget(tester, tapAreaOf('Finish'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Skip for now'),
        );
        expect(find.byType(ChoiceTile), findsNWidgets(9));
      });
    }

    testWidgets('holds at 2.0x with a save error showing', (tester) async {
      profileRepo.updateError = const ApiException.server();
      await pumpAtScale(
        tester,
        const GoalDetailsScreen(),
        textScale: 2.0,
        overrides: overrides(),
      );
      await tester.pumpAndSettle();
      await tester.tap(tapAreaOf('Finish'));
      await tester.pumpAndSettle();

      expectNoOverflow(tester);
      expect(
        find.text(
          'Something went wrong on our side. Please try again in a moment.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Dashboard (360x640)', () {
    for (final scale in scales) {
      testWidgets('with numbers and workouts holds at ${scale}x', (
        tester,
      ) async {
        profileRepo.profile = const Profile(
          weightKg: 82.0,
          targetWeightKg: 75.0,
        );
        final now = DateTime.now();
        when(
          () => workoutRepo.calendar(any()),
        ).thenAnswer((_) async => [DateTime(now.year, now.month, 1)]);
        await pumpAtScale(
          tester,
          const DashboardScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expect(find.text('82.0 kg'), findsOneWidget);
        expectMinTapTarget(tester, tapAreaOf('Go to Workouts'), 56);
      });

      testWidgets('empty profile, no workouts holds at ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const DashboardScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, tapAreaOf('Add details'));
        expectMinTapTarget(tester, tapAreaOf('Go to Workouts'), 56);
      });
    }

    testWidgets('both load errors at 2.0x hold, with 48 dp Try again', (
      tester,
    ) async {
      profileRepo.getError = const ApiException.offline();
      when(
        () => workoutRepo.calendar(any()),
      ).thenAnswer((_) async => throw const ApiException.offline());
      await pumpAtScale(
        tester,
        const DashboardScreen(),
        textScale: 2.0,
        overrides: overrides(),
      );
      await tester.pumpAndSettle();

      expectNoOverflow(tester);
      expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Try again'));
    });
  });
}
