import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/onboarding_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_profile_repository.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  late FakeProfileRepository profileRepo;
  late _MockRoutineRepository routineRepo;
  late _MockWorkoutRepository workoutRepo;
  late GoRouter router;

  setUp(() {
    profileRepo = FakeProfileRepository();
    routineRepo = _MockRoutineRepository();
    workoutRepo = _MockWorkoutRepository();
    when(() => routineRepo.list()).thenAnswer((_) async => []);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.active()).thenAnswer((_) async => null);
  });

  Future<void> pumpDashboard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    router = GoRouter(initialLocation: '/dashboard', routes: appRoutes);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileRepositoryProvider.overrideWithValue(profileRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Every string drawn by a Text widget on screen.
  List<String> allTexts(WidgetTester tester) {
    return tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .toList();
  }

  group('Dashboard shows only the user\'s own data', () {
    testWidgets(
      'with an empty profile it shows no numbers and offers Add details',
      (tester) async {
        await pumpDashboard(tester);

        expect(find.text('Home'), findsWidgets);
        expect(find.text('Add your details to see them here.'), findsOneWidget);
        expect(find.text('Add details'), findsOneWidget);
        expect(find.text('Current weight'), findsNothing);
        expect(find.text('Target weight'), findsNothing);

        final digits = RegExp(r'\d');
        for (final text in allTexts(tester)) {
          expect(
            digits.hasMatch(text),
            isFalse,
            reason: 'Unexpected number on an empty dashboard: "$text"',
          );
        }
        for (final invented in [
          '78.5',
          '1.2 kg',
          'on track',
          'daily score',
          '88%',
          'consistency',
        ]) {
          expect(
            find.textContaining(invented, findRichText: true),
            findsNothing,
          );
        }
      },
    );

    testWidgets('Add details opens the onboarding form', (tester) async {
      await pumpDashboard(tester);

      await tester.tap(find.text('Add details'));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsOneWidget);
    });

    testWidgets('shows the saved current and target weight with one decimal', (
      tester,
    ) async {
      profileRepo.profile = const Profile(weightKg: 82.0, targetWeightKg: 75.0);
      await pumpDashboard(tester);

      expect(find.text('Current weight'), findsOneWidget);
      expect(find.text('82.0 kg'), findsOneWidget);
      expect(find.text('Target weight'), findsOneWidget);
      expect(find.text('75.0 kg'), findsOneWidget);
      expect(find.text('Add details'), findsNothing);
      expect(find.text('Add your details to see them here.'), findsNothing);
    });

    testWidgets('shows only the numbers that are set', (tester) async {
      profileRepo.profile = const Profile(targetWeightKg: 70.55);
      await pumpDashboard(tester);

      expect(find.text('Target weight'), findsOneWidget);
      expect(
        find.text('70.5 kg').evaluate().length +
            find.text('70.6 kg').evaluate().length,
        1,
      );
      expect(find.text('Current weight'), findsNothing);
      expect(find.text('Add details'), findsNothing);
    });

    testWidgets('with no workouts it says so and the button opens Workouts', (
      tester,
    ) async {
      await pumpDashboard(tester);

      expect(
        find.text('No workouts yet. Start your first one.'),
        findsOneWidget,
      );
      final button = find.text('Go to Workouts');
      expect(button, findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    });

    testWidgets('with workouts this month it shows how many days', (
      tester,
    ) async {
      final now = DateTime.now();
      when(() => workoutRepo.calendar(any())).thenAnswer(
        (_) async => [
          DateTime(now.year, now.month, 1),
          DateTime(now.year, now.month, 3),
          DateTime(now.year, now.month, 3, 18),
          DateTime(now.year, now.month - 1, 20),
        ],
      );
      await pumpDashboard(tester);

      expect(find.text('You trained 2 days this month.'), findsOneWidget);
      expect(find.textContaining('No workouts yet'), findsNothing);
      expect(find.text('Go to Workouts'), findsOneWidget);
    });

    testWidgets('one workout day reads "1 day", not "1 days"', (tester) async {
      final now = DateTime.now();
      when(
        () => workoutRepo.calendar(any()),
      ).thenAnswer((_) async => [DateTime(now.year, now.month, 2)]);
      await pumpDashboard(tester);

      expect(find.text('You trained 1 day this month.'), findsOneWidget);
    });

    testWidgets('the Go to Workouts button is at least 56 dp tall', (
      tester,
    ) async {
      await pumpDashboard(tester);

      final button = find.ancestor(
        of: find.text('Go to Workouts'),
        matching: find.byType(InkWell),
      );
      final box = tester.renderObject<RenderBox>(button.first);
      expect(box.size.height, greaterThanOrEqualTo(56));
    });

    testWidgets('while loading it shows a spinner, not numbers', (
      tester,
    ) async {
      final gate = Completer<void>();
      final slow = _SlowProfileRepository(gate);
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileRepositoryProvider.overrideWithValue(slow),
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: '/dashboard',
              routes: appRoutes,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsWidgets);
      expect(find.text('Current weight'), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Add your details to see them here.'), findsOneWidget);
    });

    testWidgets('a failed load shows the banner and Try again loads it', (
      tester,
    ) async {
      profileRepo.getError = const ApiException.offline();
      profileRepo.profile = const Profile(weightKg: 82.0);
      await pumpDashboard(tester);

      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(
        find.text('No connection. Check your internet and try again.'),
        findsOneWidget,
      );
      expect(find.text('Current weight'), findsNothing);
      expect(find.text('Add your details to see them here.'), findsNothing);

      profileRepo.getError = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorBanner), findsNothing);
      expect(find.text('82.0 kg'), findsOneWidget);
    });

    testWidgets('the bottom bar highlights Today', (tester) async {
      await pumpDashboard(tester);

      final bar = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      expect(bar.currentIndex, 0);
      expect(find.text('Today'), findsWidgets);
      expect(find.text('Dashboard'), findsNothing);
    });
  });
}

class _SlowProfileRepository extends FakeProfileRepository {
  final Completer<void> gate;

  _SlowProfileRepository(this.gate);

  @override
  Future<Profile> get() async {
    await gate.future;
    return profile;
  }
}
