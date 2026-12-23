import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/goal_details_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/today_screen.dart';
import '../test_utils/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late ProviderContainer container;

  Future<void> pumpApp(
    WidgetTester tester, {
    List<FakeUser>? users,
    Tokens? initialTokens,
  }) async {
    backend = FakeBackend(
      users ??
          [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {'onboarding_completed': true},
            ),
            FakeUser(
              email: 'b@example.com',
              accessToken: 'tok-b',
              profile: {
                'gender': 'female',
                'age': 28,
                'height_cm': 165.0,
                'weight_kg': 60.0,
                'activity_level': 'lightly_active',
                'goal': 'maintenance',
                'maintenance_calories': 1950,
                'daily_calorie_target': 1950,
                'daily_protein_target_g': 120,
                'daily_carbs_target_g': 245,
                'daily_fat_target_g': 54,
                'onboarding_completed': true,
              },
            ),
          ],
    );
    tokenStore = InMemoryTokenStore(initialTokens);
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = backend;

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CutRouteApp(),
      ),
    );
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
    await tester.enterText(find.byType(TextField).at(1), '180');
    await tester.enterText(find.byType(TextField).at(2), '80');
  }

  Future<void> openProfile(WidgetTester tester) async {
    final todayAvatar = find.byTooltip('Profile');
    if (todayAvatar.evaluate().isNotEmpty) {
      await tester.tap(todayAvatar);
    } else {
      await tester.tap(find.byTooltip('Profile and settings'));
    }
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  }

  group('Onboarding daily targets', () {
    testWidgets(
      'complete details + goal calculates plan, shows Your daily targets (incl. floor), then Nutrition shows left',
      (tester) async {
        await signUpToStepOne(tester);
        backend.calculatePlanFloorApplied = true;
        await fillStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');

        await tapText(tester, 'Lose fat');
        await tester.enterText(find.byType(TextField).first, '72');
        await tapText(tester, 'Moderately active');
        await tapText(tester, 'Finish');

        expect(backend.calculatePlanCallCount, 1);
        expect(find.text('Your daily targets'), findsOneWidget);
        expect(find.textContaining('1,500'), findsWidgets);
        expect(
          find.text('Calories to stay at your weight: 2,310'),
          findsOneWidget,
        );
        expect(
          find.text('These are estimates, not medical advice.'),
          findsOneWidget,
        );
        expect(
          find.text('We kept this at 1,500 kcal, the lowest we suggest.'),
          findsOneWidget,
        );

        await tapText(tester, 'Start tracking');
        expect(find.byType(TodayScreen), findsOneWidget);

        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.textContaining('kcal left'), findsOneWidget);
      },
    );

    testWidgets(
      'goal chosen with missing details opens missing-details form with no calculate-plan call',
      (tester) async {
        await signUpToStepOne(tester);
        await tapText(tester, 'Next'); // skip step 1 fields
        await tapText(tester, 'Working towards a goal');

        await tapText(tester, 'Lose fat');
        await tapText(tester, 'Moderately active');
        await tapText(tester, 'Finish');

        expect(backend.calculatePlanCallCount, 0);
        expect(find.text('Your daily targets'), findsOneWidget);
        expect(
          find.text(
            'To work out your daily targets we also need your gender, age, height and weight.',
          ),
          findsOneWidget,
        );
        expect(find.text('Add details'), findsOneWidget);
        await tapText(tester, 'Not now');
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    testWidgets(
      'no goal chosen on step 3 goes straight to Workouts without calculate-plan',
      (tester) async {
        await signUpToStepOne(tester);
        await fillStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');
        await tapText(tester, 'Finish');

        expect(backend.calculatePlanCallCount, 0);
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    testWidgets(
      '422 on calculate-plan stays on step 3 with message; editing target weight and tapping Finish succeeds',
      (tester) async {
        await signUpToStepOne(tester);
        await fillStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');

        await tapText(tester, 'Lose fat');
        await tester.enterText(find.byType(TextField).first, '50');
        await tapText(tester, 'Moderately active');

        backend.failCalculatePlanStatus = 422;
        backend.failCalculatePlanDetail =
            'That target weight is below the healthy range for your height. Choose 60 kg or more.';
        await tapText(tester, 'Finish');

        expect(find.byType(GoalDetailsScreen), findsOneWidget);
        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(
          find.text(
            'That target weight is below the healthy range for your height. Choose 60 kg or more.',
          ),
          findsOneWidget,
        );

        backend.failCalculatePlanStatus = null;
        await tester.enterText(find.byType(TextField).first, '70');
        await tapText(tester, 'Finish');

        expect(find.text('Your daily targets'), findsOneWidget);
      },
    );

    testWidgets(
      '500 on calculate-plan stays on step 3 with Try again and Skip for now still works',
      (tester) async {
        await signUpToStepOne(tester);
        await fillStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');

        await tapText(tester, 'Lose fat');
        await tapText(tester, 'Moderately active');

        backend.failCalculatePlanStatus = 500;
        await tapText(tester, 'Finish');

        expect(find.byType(GoalDetailsScreen), findsOneWidget);
        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);

        await tapText(tester, 'Skip for now');
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    testWidgets(
      'step 2 Tracking only sends goal: null and Nutrition shows eaten',
      (tester) async {
        await signUpToStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Tracking only');

        expect(backend.profileUpdateBodies.last, {
          'goal': null,
          'onboarding_completed': true,
        });
        expect(find.byType(TodayScreen), findsOneWidget);

        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(find.textContaining('kcal eaten'), findsOneWidget);
      },
    );

    testWidgets(
      'deep link to /daily-targets loads profile with loading and error states',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'maintenance_calories': 2310,
                'daily_calorie_target': 1810,
                'daily_protein_target_g': 160,
                'daily_carbs_target_g': 180,
                'daily_fat_target_g': 50,
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        backend.failProfileGet = true;
        container.invalidate(profileProvider);
        container.read(routerProvider).go('/daily-targets');
        await tester.pumpAndSettle();

        expect(find.byType(ErrorBanner), findsOneWidget);
        backend.failProfileGet = false;
        await tapText(tester, 'Try again');

        expect(find.text('Your daily targets'), findsOneWidget);
        expect(find.textContaining('1,810'), findsWidgets);
        expect(
          find.text('Calories to stay at your weight: 2,310'),
          findsOneWidget,
        );
      },
    );
  });

  group('Profile Daily targets card and Your details screen', () {
    testWidgets(
      'Profile shows loading/error states while keeping Sign out usable, and shows no-goal message',
      (tester) async {
        await pumpApp(
          tester,
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );
        backend.failProfileGet = true;
        container.invalidate(profileProvider);
        await openProfile(tester);

        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Sign out'), findsOneWidget);

        backend.failProfileGet = false;
        await tapText(tester, 'Try again');

        expect(find.text('Daily targets'), findsOneWidget);
        expect(
          find.text(
            'No daily targets yet. Set a goal to see how much is left each day.',
          ),
          findsOneWidget,
        );
        expect(find.text('Change my details'), findsOneWidget);
        expect(find.text('Work out again'), findsNothing);
      },
    );

    testWidgets(
      'Your details sends only changed fields, clears nulled fields, calculates plan, updates Profile/Home/Nutrition, and supports Just tracking',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'target_weight_kg': 75.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'maintenance_calories': 2310,
                'daily_calorie_target': 1810,
                'daily_protein_target_g': 160,
                'daily_carbs_target_g': 180,
                'daily_fat_target_g': 50,
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        expect(find.textContaining('1,810'), findsWidgets);
        expect(find.text('Work out again'), findsOneWidget);

        await tapText(tester, 'Change my details');
        expect(find.text('Your details'), findsOneWidget);

        // Save with nothing changed goes back without requests
        await tapText(tester, 'Save');
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(backend.profileUpdateBodies, isEmpty);

        // Open again, edit weight and clear target weight -> sends only changed fields
        await tapText(tester, 'Change my details');
        await tester.enterText(find.byType(TextField).at(2), '85'); // weight
        await tester.enterText(
          find.byType(TextField).at(3),
          '',
        ); // target cleared
        await tapText(tester, 'Save');

        expect(backend.profileUpdateBodies.single, {
          'weight_kg': 85.0,
          'target_weight_kg': null,
        });
        expect(backend.calculatePlanCallCount, 1);
        expect(find.byType(ProfileScreen), findsOneWidget);

        // Work out again works in-place
        await tapText(tester, 'Work out again');
        expect(backend.calculatePlanCallCount, 2);

        // Home and Nutrition reflect new values without restart
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        container.read(routerProvider).go('/today');
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);

        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(find.textContaining('kcal left'), findsOneWidget);

        // Switch to "Just tracking, no goal" from Profile -> sends goal: null and Nutrition shows eaten
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await openProfile(tester);
        await tapText(tester, 'Change my details');
        await tapText(tester, 'Just tracking, no goal');
        await tapText(tester, 'Save');

        expect(backend.profileUpdateBodies.last, {'goal': null});
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(
          find.text(
            'No daily targets yet. Set a goal to see how much is left each day.',
          ),
          findsOneWidget,
        );

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(find.textContaining('kcal eaten'), findsOneWidget);
      },
    );

    testWidgets(
      'Your details handles incomplete goal, 422 plan refusal, 500 plan retry without re-PUT, Discard changes, and NaN/Infinity refusal',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        // Incomplete goal shows missing details line on Profile
        expect(
          find.text(
            'To work out your daily targets we also need your height and weight.',
          ),
          findsOneWidget,
        );

        await tapText(tester, 'Change my details');

        // NaN, Infinity, -Infinity, 1e999 refused with plain message and no request
        for (final bad in const ['NaN', 'Infinity', '-Infinity', '1e999']) {
          await tester.enterText(find.byType(TextField).at(1), bad);
          await tapText(tester, 'Save');
          expect(
            find.text('Enter a height between 120 and 230 cm'),
            findsOneWidget,
          );
          expect(backend.profileUpdateBodies, isEmpty);
        }

        // Fill valid height only (weight still missing) -> goes back, Profile shows weight missing
        await tester.enterText(find.byType(TextField).at(1), '180');
        await tapText(tester, 'Save');
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(backend.calculatePlanCallCount, 0);
        expect(
          find.text('To work out your daily targets we also need your weight.'),
          findsOneWidget,
        );

        // Open again, fill weight, test 422 refusal on calculatePlan
        await tapText(tester, 'Change my details');
        await tester.enterText(find.byType(TextField).at(2), '80');
        await tester.enterText(find.byType(TextField).at(3), '50');
        backend.failCalculatePlanStatus = 422;
        backend.failCalculatePlanDetail =
            'That target weight is below the healthy range for your height. Choose 60 kg or more.';
        await tapText(tester, 'Save');

        expect(find.text('Your details'), findsOneWidget);
        expect(
          find.text(
            'That target weight is below the healthy range for your height. Choose 60 kg or more.',
          ),
          findsOneWidget,
        );

        // Fix target weight, test 500 on calculatePlan -> Try again ONLY retries calculatePlan
        backend.failCalculatePlanStatus = 500;
        await tester.enterText(find.byType(TextField).at(3), '70');
        await tapText(tester, 'Save');
        final updatesBeforeRetry = backend.profileUpdateBodies.length;
        final planCallsBeforeRetry = backend.calculatePlanCallCount;

        expect(
          find.text(
            "Your details are saved, but we couldn't work out your daily targets. Try again.",
          ),
          findsOneWidget,
        );

        backend.failCalculatePlanStatus = null;
        await tapText(tester, 'Try again');

        expect(backend.profileUpdateBodies.length, updatesBeforeRetry);
        expect(backend.calculatePlanCallCount, planCallsBeforeRetry + 1);
        expect(find.byType(ProfileScreen), findsOneWidget);

        // Leaving with unsaved changes asks Discard changes?
        await tapText(tester, 'Change my details');
        await tester.enterText(find.byType(TextField).at(0), '31');
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
        await tapText(tester, 'Discard');
        expect(find.byType(ProfileScreen), findsOneWidget);
      },
    );

    testWidgets(
      'two users: signing out while calculatePlan is held never leaks onto user B',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
            FakeUser(
              email: 'b@example.com',
              accessToken: 'tok-b',
              profile: {
                'gender': 'female',
                'age': 28,
                'height_cm': 165.0,
                'weight_kg': 60.0,
                'activity_level': 'lightly_active',
                'goal': 'maintenance',
                'maintenance_calories': 1950,
                'daily_calorie_target': 1950,
                'daily_protein_target_g': 120,
                'daily_carbs_target_g': 245,
                'daily_fat_target_g': 54,
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        final hold = Completer<void>();
        backend.holdCalculatePlan = hold;

        await tester.tap(find.text('Work out again'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Sign out while calculatePlan is still in flight
        await tapText(tester, 'Sign out');

        // Sign in as User B
        await tapText(tester, 'Sign In');
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.tap(find.text('Sign In').first);
        await tester.pumpAndSettle();

        // Now release user A's held calculatePlan
        hold.complete();
        await tester.pumpAndSettle();

        await openProfile(tester);
        expect(find.text('b@example.com'), findsOneWidget);
        expect(find.textContaining('1,950'), findsWidgets);
        expect(find.textContaining('1,810'), findsNothing);
      },
    );

    testWidgets(
      'Your details locks fields and buttons while saving (no double submit) and focuses first invalid field',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        await tapText(tester, 'Change my details');

        // Enter invalid height and invalid target weight -> focus moves to height (first invalid)
        await tester.enterText(find.byType(TextField).at(1), '10');
        await tester.enterText(find.byType(TextField).at(3), '10');
        await tapText(tester, 'Save');

        expect(
          find.text('Enter a height between 120 and 230 cm'),
          findsOneWidget,
        );
        final heightEditable = tester.widget<EditableText>(
          find.descendant(
            of: find.byType(TextField).at(1),
            matching: find.byType(EditableText),
          ),
        );
        expect(heightEditable.focusNode.hasFocus, isTrue);

        // Fix both and hold update to check locking & no double submit
        await tester.enterText(find.byType(TextField).at(1), '182');
        await tester.enterText(find.byType(TextField).at(3), '');
        final hold = Completer<void>();
        backend.holdProfileUpdate = hold;

        final saveFinder = find.text('Save');
        await tester.ensureVisible(saveFinder);
        await tester.pumpAndSettle();
        await tester.tap(saveFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        // Text fields are locked while saving
        for (final field in tester.widgetList<TextField>(
          find.byType(TextField),
        )) {
          expect(field.enabled, isFalse);
        }
        // Second tap does not send another request
        await tester.tap(saveFinder, warnIfMissed: false);
        await tester.pump();
        expect(backend.profileUpdateBodies.length, 1);

        hold.complete();
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);
      },
    );

    testWidgets(
      '1a. Your details: after 500 on calculate-plan, editing weight and tapping Try again sends PUT with new weight then calculate-plan',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'target_weight_kg': 75.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        await tapText(tester, 'Change my details');

        backend.failCalculatePlanStatus = 500;
        await tester.enterText(find.byType(TextField).at(3), '72');
        await tapText(tester, 'Save');

        expect(
          find.text(
            "Your details are saved, but we couldn't work out your daily targets. Try again.",
          ),
          findsOneWidget,
        );

        backend.failCalculatePlanStatus = null;
        await tester.enterText(find.byType(TextField).at(2), '78');
        final updatesBefore = backend.profileUpdateBodies.length;
        final plansBefore = backend.calculatePlanCallCount;
        await tapText(tester, 'Try again');

        expect(backend.profileUpdateBodies.length, updatesBefore + 1);
        expect(backend.profileUpdateBodies.last, {'weight_kg': 78.0});
        expect(backend.calculatePlanCallCount, plansBefore + 1);
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(
          backend.usersByEmail['a@example.com']!.profile['weight_kg'],
          78.0,
        );
      },
    );

    testWidgets(
      '1b. Your details: after 500 on calculate-plan, switching goal to another and back then tapping Save sends no PUT and one calculate-plan',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        await tapText(tester, 'Change my details');

        backend.failCalculatePlanStatus = 500;
        await tester.enterText(find.byType(TextField).at(2), '79');
        await tapText(tester, 'Save');

        expect(find.byType(ErrorBanner), findsOneWidget);

        backend.failCalculatePlanStatus = null;
        await tapText(tester, 'Stay where I am');
        await tapText(tester, 'Lose fat');

        final updatesBefore = backend.profileUpdateBodies.length;
        final plansBefore = backend.calculatePlanCallCount;
        await tapText(tester, 'Save');

        expect(backend.profileUpdateBodies.length, updatesBefore);
        expect(backend.calculatePlanCallCount, plansBefore + 1);
        expect(find.byType(ProfileScreen), findsOneWidget);
      },
    );

    testWidgets(
      '2. Step 3: after 422 refusal on target weight, clearing the field and tapping Finish sends target_weight_kg: null and reaches targets',
      (tester) async {
        await signUpToStepOne(tester);
        await fillStepOne(tester);
        await tapText(tester, 'Next');
        await tapText(tester, 'Working towards a goal');

        await tapText(tester, 'Lose fat');
        await tester.enterText(find.byType(TextField).first, '40');
        await tapText(tester, 'Moderately active');

        backend.failCalculatePlanStatus = 422;
        backend.failCalculatePlanDetail = 'Target weight is too low.';
        await tapText(tester, 'Finish');

        expect(find.byType(GoalDetailsScreen), findsOneWidget);
        expect(find.text('Target weight is too low.'), findsOneWidget);

        backend.failCalculatePlanStatus = null;
        await tester.enterText(find.byType(TextField).first, '');
        await tapText(tester, 'Finish');

        expect(
          backend.profileUpdateBodies.last.containsKey('target_weight_kg'),
          isTrue,
        );
        expect(backend.profileUpdateBodies.last['target_weight_kg'], isNull);
        expect(backend.calculatePlanCallCount, 2);
        expect(find.text('Your daily targets'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Profile shows loaded profile numbers when lastCalculatedProfile has equal calories but different protein and maintenance',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        backend.calculatePlanFloorApplied = true;
        await tapText(tester, 'Work out again');

        expect(find.textContaining('1,500'), findsWidgets);
        expect(find.text('160 g'), findsOneWidget);
        expect(
          find.text('Calories to stay at your weight: 2,310'),
          findsOneWidget,
        );
        expect(
          find.text('We kept this at 1,500 kcal, the lowest we suggest.'),
          findsOneWidget,
        );

        // Leave Profile so profileProvider disposes, then server profile changes
        // to equal calories (1500) with different protein (140) and maintenance (2100).
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        final userProfile = backend.usersByEmail['a@example.com']!.profile;
        userProfile['maintenance_calories'] = 2100;
        userProfile['daily_calorie_target'] = 1500;
        userProfile['daily_protein_target_g'] = 140;
        userProfile['daily_carbs_target_g'] = 135;
        userProfile['daily_fat_target_g'] = 42;

        container.invalidate(profileProvider);
        await openProfile(tester);
        expect(find.textContaining('1,500'), findsWidgets);
        expect(find.text('140 g'), findsOneWidget);
        expect(
          find.text('Calories to stay at your weight: 2,100'),
          findsOneWidget,
        );
        expect(find.text('160 g'), findsNothing);
        expect(
          find.text('Calories to stay at your weight: 2,310'),
          findsNothing,
        );
        expect(
          find.text('We kept this at 1,500 kcal, the lowest we suggest.'),
          findsNothing,
        );
      },
    );

    testWidgets(
      '4. Profile clears old 422 refusal after fix in Your details and shows floor note after Your details',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'target_weight_kg': 50.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        backend.failCalculatePlanStatus = 422;
        backend.failCalculatePlanDetail = 'Target weight is too low.';
        await tapText(tester, 'Work out again');
        expect(find.text('Target weight is too low.'), findsOneWidget);

        await tapText(tester, 'Change my details');
        backend.failCalculatePlanStatus = null;
        backend.calculatePlanFloorApplied = true;
        await tester.enterText(find.byType(TextField).at(3), '70');
        await tapText(tester, 'Save');

        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('Target weight is too low.'), findsNothing);
        expect(
          find.text('We kept this at 1,500 kcal, the lowest we suggest.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '5. Your daily targets reloads profile when Add details returns null after saving details, then offers Work out my targets',
      (tester) async {
        await signUpToStepOne(tester);
        await tapText(tester, 'Next'); // skip step 1 details
        await tapText(tester, 'Working towards a goal');
        await tapText(tester, 'Lose fat');
        await tapText(tester, 'Moderately active');
        await tapText(tester, 'Finish');

        expect(find.text('Your daily targets'), findsOneWidget);
        expect(find.text('Add details'), findsOneWidget);

        await tapText(tester, 'Add details');
        await tapText(tester, 'Male');
        await tester.enterText(find.byType(TextField).at(0), '30');
        await tester.enterText(find.byType(TextField).at(1), '180');
        await tester.enterText(find.byType(TextField).at(2), '80');

        backend.failCalculatePlanStatus = 500;
        await tapText(tester, 'Save');
        expect(
          find.text(
            "Your details are saved, but we couldn't work out your daily targets. Try again.",
          ),
          findsOneWidget,
        );

        // User goes back without retrying calculate-plan (push returns null).
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        expect(find.text('Your daily targets'), findsOneWidget);
        expect(find.text('Add details'), findsNothing);
        expect(find.text('Work out my targets'), findsOneWidget);

        // Tapping Work out my targets handles 500 + Try again, then succeeds.
        await tapText(tester, 'Work out my targets');
        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);

        backend.failCalculatePlanStatus = null;
        await tapText(tester, 'Try again');
        expect(find.textContaining('1,810'), findsWidgets);
        expect(find.text('Start tracking'), findsOneWidget);
      },
    );

    testWidgets(
      '6. two users: signing out clears floor note and 422 refusal message even when user B has the same five numbers',
      (tester) async {
        const sharedFive = {
          'gender': 'male',
          'age': 30,
          'height_cm': 180.0,
          'weight_kg': 80.0,
          'activity_level': 'moderately_active',
          'goal': 'lose_fat',
          'maintenance_calories': 2310,
          'daily_calorie_target': 1500,
          'daily_protein_target_g': 160,
          'daily_carbs_target_g': 121,
          'daily_fat_target_g': 41,
          'onboarding_completed': true,
        };
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: Map<String, dynamic>.from(sharedFive),
            ),
            FakeUser(
              email: 'b@example.com',
              accessToken: 'tok-b',
              profile: Map<String, dynamic>.from(sharedFive),
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        // Part A: User A gets floor note, signs out -> User B does not see floor note.
        await openProfile(tester);
        backend.calculatePlanFloorApplied = true;
        await tapText(tester, 'Work out again');
        expect(
          find.text('We kept this at 1,500 kcal, the lowest we suggest.'),
          findsOneWidget,
        );

        await tapText(tester, 'Sign out');
        await tapText(tester, 'Sign In');
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.tap(find.text('Sign In').first);
        await tester.pumpAndSettle();

        await openProfile(tester);
        expect(find.text('b@example.com'), findsOneWidget);
        expect(find.textContaining('1,500'), findsWidgets);
        expect(
          find.text('We kept this at 1,500 kcal, the lowest we suggest.'),
          findsNothing,
        );

        // Part B: Sign in as A again, get 422 refusal, sign out -> B does not see refusal.
        await tapText(tester, 'Sign out');
        await tapText(tester, 'Sign In');
        await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.tap(find.text('Sign In').first);
        await tester.pumpAndSettle();

        await openProfile(tester);
        backend.failCalculatePlanStatus = 422;
        backend.failCalculatePlanDetail = 'Refused for user A.';
        await tapText(tester, 'Work out again');
        expect(find.text('Refused for user A.'), findsOneWidget);

        await tapText(tester, 'Sign out');
        await tapText(tester, 'Sign In');
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.tap(find.text('Sign In').first);
        await tester.pumpAndSettle();

        await openProfile(tester);
        expect(find.text('b@example.com'), findsOneWidget);
        expect(find.text('Refused for user A.'), findsNothing);
      },
    );

    testWidgets(
      '4b. Profile clears old 422 refusal after switching to Just tracking in Your details',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {
                'gender': 'male',
                'age': 30,
                'height_cm': 180.0,
                'weight_kg': 80.0,
                'target_weight_kg': 50.0,
                'activity_level': 'moderately_active',
                'goal': 'lose_fat',
                'onboarding_completed': true,
              },
            ),
          ],
          initialTokens: const Tokens(access: 'tok-a', refresh: 'ref-a'),
        );

        await openProfile(tester);
        backend.failCalculatePlanStatus = 422;
        backend.failCalculatePlanDetail = 'Target weight is too low.';
        await tapText(tester, 'Work out again');
        expect(find.text('Target weight is too low.'), findsOneWidget);

        await tapText(tester, 'Change my details');
        await tapText(tester, 'Just tracking, no goal');
        await tapText(tester, 'Save');

        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('Target weight is too low.'), findsNothing);
      },
    );
  });
}
