import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/today_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/fake_profile_repository.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  TokenStore get tokenStore => InMemoryTokenStore();

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const SignedUp(userId: 'u1', email: 'new@example.com');
}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  late FakeProfileRepository profileRepo;
  late _MockRoutineRepository routineRepo;
  late _MockWorkoutRepository workoutRepo;

  setUp(() {
    profileRepo = FakeProfileRepository();
    routineRepo = _MockRoutineRepository();
    workoutRepo = _MockWorkoutRepository();
    when(() => routineRepo.list()).thenAnswer((_) async => []);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.active()).thenAnswer((_) async => null);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          tokenStoreProvider.overrideWithValue(
            InMemoryTokenStore(
              const Tokens(access: 'tok-new', refresh: 'ref-new'),
            ),
          ),
          timezoneProvider.overrideWithValue(() async => 'UTC'),
        ],
        child: const CutRouteApp(),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CutRouteApp)),
    );
    container.read(apiClientProvider).dio.httpClientAdapter = FakeBackend([
      FakeUser(email: 'new@example.com', accessToken: 'tok-new'),
    ]);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    expect(finder, findsOneWidget, reason: 'Expected one "$text"');
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Welcome -> Sign up -> submit, ending on onboarding step 1.
  Future<void> signUpToStepOne(WidgetTester tester) async {
    await pumpApp(tester);
    await tapText(tester, 'Get Started');
    await tester.enterText(find.byType(TextField).at(0), 'new@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await tester.enterText(find.byType(TextField).at(2), 'password123');
    await tapText(tester, 'Sign Up');
    expect(find.text('Step 1 of 3'), findsOneWidget);
  }

  Future<void> fillStepOne(WidgetTester tester) async {
    await tapText(tester, 'Male');
    await tester.enterText(find.byType(TextField).at(0), '30');
    await tester.enterText(find.byType(TextField).at(1), '175');
    await tester.enterText(find.byType(TextField).at(2), '72.5');
  }

  group('Onboarding saves what the user enters', () {
    testWidgets(
      'after sign-up, step 1 Next sends exactly gender, age, height and weight',
      (tester) async {
        await signUpToStepOne(tester);
        await fillStepOne(tester);
        await tapText(tester, 'Next');

        expect(profileRepo.updates, [
          {'gender': 'male', 'age': 30, 'height_cm': 175.0, 'weight_kg': 72.5},
        ]);
        expect(find.text('Step 2 of 3'), findsOneWidget);
      },
    );

    testWidgets('step 1 Next sends only the fields that were filled in', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tester.enterText(find.byType(TextField).at(2), '80');
      await tapText(tester, 'Next');

      expect(profileRepo.updates, [
        {'weight_kg': 80.0},
      ]);
    });

    testWidgets('step 1 Next with nothing entered goes on without a request', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tapText(tester, 'Next');

      expect(profileRepo.updates, isEmpty);
      expect(find.text('Step 2 of 3'), findsOneWidget);
    });

    testWidgets(
      'goal path: Finish sends the goal, target weight, activity level and onboarding_completed, then opens daily targets',
      (tester) async {
        await signUpToStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');

        expect(find.text('Step 3 of 3'), findsOneWidget);
        await tapText(tester, 'Lose fat');
        await tester.enterText(find.byType(TextField).first, '75');
        await tapText(tester, 'Moderately active');
        await tapText(tester, 'Finish');

        expect(profileRepo.updates, [
          {
            'goal': 'lose_fat',
            'target_weight_kg': 75.0,
            'activity_level': 'moderately_active',
            'onboarding_completed': true,
          },
        ]);
        expect(find.text('Your daily targets'), findsOneWidget);
        await tapText(tester, 'Not now');
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Tracking only saves goal null and onboarding_completed and lands on Workouts',
      (tester) async {
        await signUpToStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Tracking only');

        expect(profileRepo.updates, [
          {'goal': null, 'onboarding_completed': true},
        ]);
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    for (final step in [1, 2, 3]) {
      testWidgets(
        'Skip for now on step $step sends only onboarding_completed and lands on Workouts',
        (tester) async {
          await signUpToStepOne(tester);
          if (step >= 2) {
            await tapText(tester, 'Next');
          }
          if (step == 3) {
            await tapText(tester, 'Working towards a goal');
          }
          expect(find.text('Step $step of 3'), findsOneWidget);

          await tapText(tester, 'Skip for now');

          expect(profileRepo.updates, [
            {'onboarding_completed': true},
          ]);
          expect(find.byType(TodayScreen), findsOneWidget);
        },
      );
    }

    testWidgets('step counters read 1 of 3, 2 of 3 and 3 of 3', (tester) async {
      await signUpToStepOne(tester);
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.textContaining('of 4'), findsNothing);

      await tapText(tester, 'Next');
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.textContaining('of 4'), findsNothing);

      await tapText(tester, 'Working towards a goal');
      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.textContaining('of 4'), findsNothing);
    });

    testWidgets('going back keeps what was typed on the earlier step', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tester.enterText(find.byType(TextField).at(0), '41');
      await tapText(tester, 'Next');

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('41'), findsOneWidget);
    });
  });

  group('Onboarding validation and failures', () {
    testWidgets('an age out of range shows a message and sends nothing', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tester.enterText(find.byType(TextField).at(0), '17');
      await tapText(tester, 'Next');

      expect(find.text('Enter an age between 18 and 100'), findsOneWidget);
      expect(profileRepo.updates, isEmpty);
      expect(find.text('Step 1 of 3'), findsOneWidget);
    });

    testWidgets('height and weight outside the limits are refused too', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tester.enterText(find.byType(TextField).at(1), '300');
      await tester.enterText(find.byType(TextField).at(2), '20');
      await tapText(tester, 'Next');

      expect(
        find.text('Enter a height between 120 and 230 cm'),
        findsOneWidget,
      );
      expect(find.text('Enter a weight between 35 and 300 kg'), findsOneWidget);
      expect(profileRepo.updates, isEmpty);
    });

    testWidgets(
      'NaN, Infinity, -Infinity and 1e999 in height, weight and target weight are refused with no request',
      (tester) async {
        await signUpToStepOne(tester);
        for (final bad in const ['NaN', 'Infinity', '-Infinity', '1e999']) {
          await tester.enterText(find.byType(TextField).at(1), bad);
          await tester.enterText(find.byType(TextField).at(2), bad);
          await tapText(tester, 'Next');

          expect(
            find.text('Enter a height between 120 and 230 cm'),
            findsOneWidget,
          );
          expect(
            find.text('Enter a weight between 35 and 300 kg'),
            findsOneWidget,
          );
          expect(profileRepo.updates, isEmpty);
        }

        // Clear step 1 and check target weight on step 3
        await tester.enterText(find.byType(TextField).at(1), '');
        await tester.enterText(find.byType(TextField).at(2), '');
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');

        for (final bad in const ['NaN', 'Infinity', '-Infinity', '1e999']) {
          await tester.enterText(find.byType(TextField).first, bad);
          await tapText(tester, 'Finish');

          expect(
            find.text('Enter a target weight between 35 and 300 kg'),
            findsOneWidget,
          );
          expect(profileRepo.updates, isEmpty);
        }
      },
    );

    testWidgets(
      'a failed save shows the banner, keeps the typed values, Try again resends, and Skip still works',
      (tester) async {
        await signUpToStepOne(tester);
        await fillStepOne(tester);
        profileRepo.updateError = const ApiException.offline();
        await tapText(tester, 'Next');

        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(
          find.text('No connection. Check your internet and try again.'),
          findsOneWidget,
        );
        expect(find.text('Step 1 of 3'), findsOneWidget);
        expect(find.text('30'), findsOneWidget);
        expect(find.text('175'), findsOneWidget);
        expect(find.text('72.5'), findsOneWidget);

        // Try again sends the same values and moves on once it works.
        profileRepo.updateError = null;
        await tapText(tester, 'Try again');
        expect(profileRepo.updates.length, 2);
        expect(profileRepo.updates.last, profileRepo.updates.first);
        expect(find.text('Step 2 of 3'), findsOneWidget);
        expect(find.byType(ErrorBanner), findsNothing);
      },
    );

    testWidgets('Skip for now still works after a failed save', (tester) async {
      await signUpToStepOne(tester);
      await fillStepOne(tester);
      profileRepo.updateError = const ApiException.offline();
      await tapText(tester, 'Next');
      expect(find.byType(ErrorBanner), findsOneWidget);

      await tapText(tester, 'Skip for now');

      expect(find.byType(TodayScreen), findsOneWidget);
    });

    testWidgets('a failed Tracking only save shows the banner and stays put', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tapText(tester, 'Next');
      profileRepo.updateError = const ApiException.server();
      await tapText(tester, 'Tracking only');

      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.byType(TodayScreen), findsNothing);
    });

    testWidgets('a failed Finish keeps the choices and the typed weight', (
      tester,
    ) async {
      await signUpToStepOne(tester);
      await tapText(tester, 'Next');
      await tapText(tester, 'Working towards a goal');
      await tapText(tester, 'Lose weight');
      await tester.enterText(find.byType(TextField).first, '68');
      profileRepo.updateError = const ApiException.timeout();
      await tapText(tester, 'Finish');

      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(find.text('68'), findsOneWidget);
      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.byType(TodayScreen), findsNothing);
    });

    testWidgets(
      'while saving the button shows a spinner and cannot double submit',
      (tester) async {
        await signUpToStepOne(tester);
        await tester.enterText(find.byType(TextField).at(0), '30');
        profileRepo.updateGate = Completer<void>();

        final next = find.text('Next');
        await tester.ensureVisible(next);
        await tester.pumpAndSettle();
        await tester.tap(next);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.tap(next, warnIfMissed: false);
        await tester.pump();
        expect(profileRepo.updates.length, 1);

        profileRepo.updateGate!.complete();
        await tester.pumpAndSettle();
        expect(profileRepo.updates.length, 1);
        expect(find.text('Step 2 of 3'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'signing in (a returning user) goes to Workouts and never shows onboarding',
    (tester) async {
      await pumpApp(tester);
      await tapText(tester, 'Sign In');
      await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      // The sign-in button and the footer link share the "Sign In" label.
      await tester.tap(find.text('Sign In').first);
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.textContaining('Step 1 of'), findsNothing);
      expect(profileRepo.updates, isEmpty);
    },
  );

  test('the fake profile repository serves its profile', () async {
    final repo = FakeProfileRepository(const Profile(weightKg: 70.0));
    expect((await repo.get()).weightKg, 70.0);
  });
}
