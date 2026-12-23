import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/utils/date_formatting.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/core/widgets/kinetic_bottom_nav.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/screens/daily_targets_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/today_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _meal({
  required String id,
  required String date,
  required int calories,
  double protein = 118,
  double carbs = 151,
  double fat = 43,
  String name = 'Meal',
}) => {
  'id': id,
  'user_id': 'a@test.com',
  'name': name,
  'calories': calories,
  'protein_g': protein,
  'carbs_g': carbs,
  'fat_g': fat,
  'fiber_g': null,
  'meal_type': 'lunch',
  'date': date,
  'source': 'manual',
  'logged_at': '${date}T12:00:00Z',
  'created_at': '${date}T12:00:00Z',
  'updated_at': '${date}T12:00:00Z',
};

Map<String, dynamic> _cardio({
  required String id,
  required String date,
  required int? caloriesBurned,
}) => {
  'id': id,
  'user_id': 'a@test.com',
  'activity_type': 'running',
  'intensity': 'moderate',
  'duration_minutes': 25,
  'calories_burned': caloriesBurned,
  'date': date,
  'created_at': '${date}T08:00:00Z',
  'updated_at': '${date}T08:00:00Z',
};

Map<String, dynamic> _profile({
  String? name = 'Jishnu',
  int? cal = 2100,
  int? protein = 180,
  int? carbs = 210,
  int? fat = 60,
  bool cardioAddsToBudget = false,
}) => {
  'name': name,
  'daily_calorie_target': cal,
  'daily_protein_target_g': protein,
  'daily_carbs_target_g': carbs,
  'daily_fat_target_g': fat,
  'cardio_adds_to_budget': cardioAddsToBudget,
  'onboarding_completed': true,
};

Future<ProviderContainer> _pumpTodayApp(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime Function() clock,
  String initialRoute = '/today',
}) async {
  backend.serverTodayOverride = clock();
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      todayClockProvider.overrideWithValue(clock),
      nutritionClockProvider.overrideWithValue(clock),
    ],
  );
  addTearDown(container.dispose);
  container.read(apiClientProvider).dio.httpClientAdapter = backend;

  final router = container.read(routerProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  router.go(initialRoute);
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('Today status card figures', () {
    testWidgets(
      'normal day shows kcal, protein, carbs, fat and profile initial',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );

        expect(find.byType(TodayScreen), findsOneWidget);
        final nav = tester.widget<KineticBottomNav>(
          find.byType(KineticBottomNav),
        );
        expect(nav.currentIndex, 0);
        expect(nav.orangeStyle, isTrue);

        expect(find.text('Today'), findsWidgets);
        expect(find.text('J'), findsOneWidget);
        expect(find.text('640'), findsOneWidget);
        expect(find.text('kcal left of 2,100'), findsOneWidget);
        expect(find.text('62 g'), findsOneWidget);
        expect(find.text('protein left of 180\u00A0g'), findsOneWidget);
        expect(find.text('Carbs 151 of 210\u00A0g'), findsOneWidget);
        expect(find.text('Fat 43 of 60\u00A0g'), findsOneWidget);
        expect(find.textContaining('from cardio'), findsNothing);
      },
    );

    testWidgets('over budget and over protein show excess with no red', (
      tester,
    ) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        meals: [
          _meal(id: 'm1', date: '2026-12-15', calories: 2220, protein: 192),
        ],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 14, 0),
      );

      expect(find.text('120'), findsOneWidget);
      expect(find.text('kcal over your 2,100'), findsOneWidget);
      expect(find.text('12 g'), findsOneWidget);
      expect(find.text('protein over your 180\u00A0g'), findsOneWidget);
    });

    testWidgets(
      'no calorie target shows Set your daily targets and reloads on return',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: {
            'name': null,
            'gender': 'male',
            'age': 30,
            'height_cm': 180.0,
            'weight_kg': 82.0,
            'activity_level': 'moderately_active',
            'goal': 'lose_fat',
            'onboarding_completed': true,
          },
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );

        // Falls back to email initial when name is null.
        expect(find.text('A'), findsOneWidget);
        expect(find.text('Set your daily targets'), findsOneWidget);

        await tester.tap(find.text('Set your daily targets'));
        await tester.pumpAndSettle();
        expect(find.byType(DailyTargetsScreen), findsOneWidget);

        // Simulate server now having targets before going back.
        user.profile['daily_calorie_target'] = 2100;
        user.profile['daily_protein_target_g'] = 180;
        user.profile['daily_carbs_target_g'] = 210;
        user.profile['daily_fat_target_g'] = 60;

        // DailyTargetsScreen has no AppBar back button; simulate system Back.
        final popped = await tester.binding.handlePopRoute();
        expect(popped, isTrue);
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('2,100'), findsOneWidget);
        expect(find.text('kcal left of 2,100'), findsOneWidget);
      },
    );

    Map<String, dynamic> noTargetsProfile() => {
      'name': 'Jishnu',
      'gender': 'male',
      'age': 30,
      'height_cm': 180.0,
      'weight_kg': 80.0,
      'activity_level': 'moderately_active',
      'goal': 'lose_fat',
      'onboarding_completed': true,
    };

    testWidgets(
      'Daily targets opened from Today returns to Today via app bar back button',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: noTargetsProfile(),
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );
        await tester.tap(find.text('Set your daily targets'));
        await tester.pumpAndSettle();
        expect(find.byType(DailyTargetsScreen), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);

        user.profile['daily_calorie_target'] = 2100;
        user.profile['daily_protein_target_g'] = 180;
        user.profile['daily_carbs_target_g'] = 210;
        user.profile['daily_fat_target_g'] = 60;

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('kcal left of 2,100'), findsOneWidget);
      },
    );

    testWidgets(
      'Daily targets opened from Today returns to Today via Not now on no-targets state',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: noTargetsProfile(),
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );
        await tester.tap(find.text('Set your daily targets'));
        await tester.pumpAndSettle();
        expect(find.byType(DailyTargetsScreen), findsOneWidget);

        user.profile['daily_calorie_target'] = 2200;
        user.profile['daily_protein_target_g'] = 175;
        user.profile['daily_carbs_target_g'] = 220;
        user.profile['daily_fat_target_g'] = 65;

        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('kcal left of 2,200'), findsOneWidget);
      },
    );

    testWidgets(
      'Daily targets opened from Today returns to Today via Not now on error state',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: noTargetsProfile(),
        );
        final backend = FakeBackend([user])..failProfileGet = true;
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );
        await tester.tap(find.text('Set your daily targets'));
        await tester.pumpAndSettle();
        expect(find.byType(DailyTargetsScreen), findsOneWidget);
        expect(find.byType(ErrorBanner), findsOneWidget);

        backend.failProfileGet = false;
        user.profile['daily_calorie_target'] = 2300;
        user.profile['daily_protein_target_g'] = 170;
        user.profile['daily_carbs_target_g'] = 230;
        user.profile['daily_fat_target_g'] = 70;

        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('kcal left of 2,300'), findsOneWidget);
      },
    );

    testWidgets(
      'Daily targets opened from Today returns to Today via Start tracking',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: noTargetsProfile(),
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );
        await tester.tap(find.text('Set your daily targets'));
        await tester.pumpAndSettle();
        expect(find.byType(DailyTargetsScreen), findsOneWidget);

        await tester.tap(find.text('Work out my targets'));
        await tester.pumpAndSettle();
        expect(find.text('Start tracking'), findsOneWidget);
        final expectedTarget = user.profile['daily_calorie_target'] as int;

        await tester.tap(find.text('Start tracking'));
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(
          find.text('kcal left of ${formatCommaInt(expectedTarget)}'),
          findsOneWidget,
        );
      },
    );

    testWidgets('one macro target missing shows eaten grams with no bar', (
      tester,
    ) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(carbs: null),
        meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 14, 0),
      );

      expect(find.text('Carbs 151\u00A0g'), findsOneWidget);
      expect(find.text('Fat 43 of 60\u00A0g'), findsOneWidget);
      // 3 bars instead of 4 (calories, protein, fat).
      expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
    });

    testWidgets(
      'cardio setting on and off with and without cardio on Today and Nutrition',
      (tester) async {
        // Setting ON with 140 kcal cardio
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(cardioAddsToBudget: true),
          meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
          cardioSessions: [
            _cardio(id: 'c1', date: '2026-12-15', caloriesBurned: 140),
          ],
        );
        final backend = FakeBackend([user]);
        final handle = tester.ensureSemantics();
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
        );

        expect(find.text('780'), findsOneWidget);
        expect(find.text('kcal left of 2,240'), findsOneWidget);
        expect(find.text('includes 140\u00A0kcal from cardio'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            '780 kcal left of 2,240, includes 140 kcal from cardio',
          ),
          findsOneWidget,
        );

        // Same numbers on Nutrition
        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Nutrition'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('780 kcal left'), findsOneWidget);
        expect(find.text('1,460 of 2,240 kcal eaten'), findsOneWidget);
        expect(find.text('includes 140 kcal from cardio'), findsOneWidget);

        // Turn setting OFF -> both screens drop cardio addition
        user.profile['cardio_adds_to_budget'] = false;
        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('640'), findsOneWidget);
        expect(find.text('kcal left of 2,100'), findsOneWidget);
        expect(find.textContaining('from cardio'), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Nutrition'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('640 kcal left'), findsOneWidget);
        expect(find.text('1,460 of 2,100 kcal eaten'), findsOneWidget);
        expect(find.textContaining('from cardio'), findsNothing);

        // Setting ON with NO cardio -> no cardio line
        user.profile['cardio_adds_to_budget'] = true;
        user.cardioSessions.clear();
        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('640'), findsOneWidget);
        expect(find.text('kcal left of 2,100'), findsOneWidget);
        expect(find.textContaining('from cardio'), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Nutrition'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('640 kcal left'), findsOneWidget);
        expect(find.textContaining('from cardio'), findsNothing);

        handle.dispose();
      },
    );
  });

  group('Clock, midnight rollover, resume and past days', () {
    testWidgets('midnight rollover advances today and keeps a past day put', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 15, 23, 59, 59);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        meals: [
          _meal(id: 'm1', date: '2026-12-14', calories: 1200),
          _meal(id: 'm2', date: '2026-12-15', calories: 1460),
          _meal(id: 'm3', date: '2026-12-16', calories: 500),
        ],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(tester, backend, clock: () => now);

      expect(find.text('640'), findsOneWidget);
      expect(find.text('Today'), findsWidgets);

      // Advance across midnight and let the midnight timer fire.
      now = DateTime(2026, 12, 16, 0, 1);
      backend.serverTodayOverride = now;
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('1,600'), findsOneWidget); // 2100 - 500 for Dec 16

      // Navigate to a past day (Dec 14), then roll over to Dec 17.
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Mon 14 Dec'), findsOneWidget);
      expect(find.text('900'), findsOneWidget); // 2100 - 1200

      now = DateTime(2026, 12, 17, 0, 1);
      backend.serverTodayOverride = now;
      final callsBefore = backend.dailyMealsDaysQueries.length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      // Still on Mon 14 Dec, week strip refreshed for the new day.
      expect(find.text('Mon 14 Dec'), findsOneWidget);
      expect(find.text('900'), findsOneWidget);
      expect(backend.dailyMealsDaysQueries.length, greaterThan(callsBefore));
    });

    testWidgets('resume on a new day moves screen to new today', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 15, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        meals: [
          _meal(id: 'm1', date: '2026-12-15', calories: 1460),
          _meal(id: 'm2', date: '2026-12-16', calories: 300),
        ],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(tester, backend, clock: () => now);
      expect(find.text('640'), findsOneWidget);

      now = DateTime(2026, 12, 16, 8, 0);
      backend.serverTodayOverride = now;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('1,800'), findsOneWidget); // 2100 - 300
    });

    testWidgets(
      'returning to Today tab after midnight on Nutrition starts on the new day',
      (tester) async {
        var now = DateTime(2026, 12, 15, 23, 55);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          meals: [
            _meal(id: 'm1', date: '2026-12-15', calories: 1460),
            _meal(id: 'm2', date: '2026-12-16', calories: 500),
          ],
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(tester, backend, clock: () => now);
        expect(find.text('640'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Nutrition'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);

        // Pass midnight while on Nutrition.
        now = DateTime(2026, 12, 16, 0, 5);
        backend.serverTodayOverride = now;
        final summaryCountBefore = backend.mealSummaryDates.length;

        await tester.tap(
          find.descendant(
            of: find.byType(KineticBottomNav),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('Today'), findsWidgets);
        expect(find.text('1,600'), findsOneWidget); // 2100 - 500 for Dec 16
        final newDates = backend.mealSummaryDates.sublist(summaryCountBefore);
        expect(newDates, contains('2026-12-16'));
        expect(newDates, isNot(contains('2026-12-15')));
      },
    );

    testWidgets(
      'opening Profile from a past day and popping back keeps that past day',
      (tester) async {
        final now = DateTime(2026, 12, 15, 12, 0);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          meals: [
            _meal(id: 'm1', date: '2026-12-14', calories: 1200),
            _meal(id: 'm2', date: '2026-12-15', calories: 1460),
          ],
        );
        final backend = FakeBackend([user]);
        await _pumpTodayApp(tester, backend, clock: () => now);
        expect(find.text('640'), findsOneWidget);

        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('900'), findsOneWidget);

        await tester.tap(find.byTooltip('Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('900'), findsOneWidget);
      },
    );

    testWidgets('arrows enforce 30-day limit and request past date', (
      tester,
    ) async {
      final now = DateTime(2026, 12, 15, 12, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        meals: [_meal(id: 'm1', date: '2026-12-14', calories: 1000)],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(tester, backend, clock: () => now);

      // Next is disabled on today.
      final nextBtn = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_right),
      );
      expect(nextBtn.onPressed, isNull);

      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('1,100'), findsOneWidget);

      // Step back 28 more times (total 29 days back: Nov 16).
      for (var i = 0; i < 28; i++) {
        await tester.tap(find.byTooltip('Previous day'));
      }
      await tester.pumpAndSettle();
      expect(find.text('Mon 16 Nov'), findsOneWidget);
      final prevBtn = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_left),
      );
      expect(prevBtn.onPressed, isNull);
    });

    testWidgets('tapping a week strip day loads that day', (tester) async {
      final now = DateTime(2026, 12, 15, 12, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        meals: [
          _meal(id: 'm1', date: '2026-12-12', calories: 1500),
          _meal(id: 'm2', date: '2026-12-15', calories: 1460),
        ],
      );
      final backend = FakeBackend([user]);
      final handle = tester.ensureSemantics();
      await _pumpTodayApp(tester, backend, clock: () => now);

      await tester.tap(
        find.bySemanticsLabel('Saturday 12 December, food logged'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sat 12 Dec'), findsOneWidget);
      expect(find.text('600'), findsOneWidget); // 2100 - 1500
      handle.dispose();
    });
  });

  group('States, errors, reload and Nutrition sync', () {
    testWidgets(
      'meal summary failure leaves strip working and Try again recovers',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
        );
        final backend = FakeBackend([user])..failMealsGet = true;
        final handle = tester.ensureSemantics();
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 12, 0),
        );

        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(
          find.bySemanticsLabel('Tuesday 15 December, food logged'),
          findsOneWidget,
        );

        backend.failMealsGet = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorBanner), findsNothing);
        expect(find.text('640'), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets(
      'week strip failure leaves status card working and Try again recovers',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
        );
        final backend = FakeBackend([user])..failDailyMeals = true;
        final handle = tester.ensureSemantics();
        await _pumpTodayApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 12, 0),
        );

        expect(find.byType(ErrorBanner), findsOneWidget);
        expect(find.text('640'), findsOneWidget);

        backend.failDailyMeals = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorBanner), findsNothing);
        expect(
          find.bySemanticsLabel('Tuesday 15 December, food logged'),
          findsOneWidget,
        );
        handle.dispose();
      },
    );

    testWidgets('loading shows skeletons, not a spinner', (tester) async {
      final hold = Completer<void>();
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
      );
      final backend = FakeBackend([user])
        ..holdDailyMeals = hold
        ..holdMealsByDate['2026-12-15'] = hold;
      backend.serverTodayOverride = DateTime(2026, 12, 15, 12, 0);

      final store = InMemoryTokenStore(
        const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
      );
      final container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(store),
          timezoneProvider.overrideWithValue(() async => 'UTC'),
          todayClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 15, 12, 0),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(apiClientProvider).dio.httpClientAdapter = backend;
      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      router.go('/today');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byKey(const Key('today-strip-skeleton')), findsOneWidget);
      expect(find.byKey(const Key('today-status-skeleton')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TodayScreen),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );

      hold.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('returning from Profile reloads Today', (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(cal: 2100),
        meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 12, 0),
      );
      expect(find.text('640'), findsOneWidget);

      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      user.profile['daily_calorie_target'] = 2500;
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('1,040'), findsOneWidget); // 2500 - 1460
    });

    testWidgets('deleting a meal on Nutrition clears the day mark on Today', (
      tester,
    ) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        meals: [
          _meal(id: 'm1', date: '2026-12-15', calories: 500, name: 'Skyr bowl'),
        ],
      );
      final backend = FakeBackend([user]);
      final handle = tester.ensureSemantics();
      await _pumpTodayApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 12, 0),
      );

      expect(
        find.bySemanticsLabel('Tuesday 15 December, food logged'),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(KineticBottomNav),
          matching: find.text('Nutrition'),
        ),
      );
      await tester.pumpAndSettle();

      final menuBtn = find.byTooltip('Meal actions for Skyr bowl');
      await tester.ensureVisible(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(KineticBottomNav),
          matching: find.text('Today'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Tuesday 15 December, no food logged'),
        findsOneWidget,
      );
      expect(find.text('2,100'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('pull to refresh reloads both week strip and status card', (
      tester,
    ) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(cal: 2100),
        meals: [_meal(id: 'm1', date: '2026-12-15', calories: 1460)],
      );
      final backend = FakeBackend([user]);
      await _pumpTodayApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 12, 0),
      );
      expect(find.text('640'), findsOneWidget);
      final dailyCallsBefore = backend.dailyMealsDaysQueries.length;

      user.profile['daily_calorie_target'] = 2400;
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      expect(
        backend.dailyMealsDaysQueries.length,
        greaterThan(dailyCallsBefore),
      );
      expect(find.text('940'), findsOneWidget);
    });
  });

  group('Batch 5: past-day status card wording', () {
    testWidgets(
      'past day below target says under your, exact says on target, today keeps left',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final user = FakeUser(
            email: 'a@test.com',
            accessToken: 'tok-a',
            profile: _profile(cal: 2100, protein: 180),
            meals: [
              // Today (Dec 15): below -> "left"
              _meal(
                id: 'm-today',
                date: '2026-12-15',
                calories: 1460,
                protein: 118,
              ),
              // Yesterday (Dec 14): below -> "under your"
              _meal(
                id: 'm-under',
                date: '2026-12-14',
                calories: 1240,
                protein: 78,
              ),
              // Sun 13 Dec: exact -> "on target"
              _meal(
                id: 'm-exact',
                date: '2026-12-13',
                calories: 2100,
                protein: 180,
              ),
              // Sat 12 Dec: over -> "over your"
              _meal(
                id: 'm-over',
                date: '2026-12-12',
                calories: 2220,
                protein: 192,
              ),
            ],
          );
          await _pumpTodayApp(
            tester,
            FakeBackend([user]),
            clock: () => DateTime(2026, 12, 15, 14, 0),
          );

          // Today keeps "left".
          expect(find.text('kcal left of 2,100'), findsOneWidget);
          expect(find.text('protein left of 180\u00A0g'), findsOneWidget);
          expect(
            find.bySemanticsLabel('640 kcal left of 2,100'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('62 g protein left of 180 g'),
            findsOneWidget,
          );

          // Yesterday: below target.
          await tester.tap(find.byTooltip('Previous day'));
          await tester.pumpAndSettle();
          expect(find.text('860'), findsOneWidget);
          expect(find.text('kcal under your 2,100'), findsOneWidget);
          expect(find.text('102 g'), findsOneWidget);
          expect(find.text('protein under your 180\u00A0g'), findsOneWidget);
          expect(find.textContaining('left'), findsNothing);
          expect(
            find.bySemanticsLabel('860 kcal under your 2,100'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('102 g protein under your 180 g'),
            findsOneWidget,
          );

          // Sun 13 Dec: exact target.
          await tester.tap(find.byTooltip('Previous day'));
          await tester.pumpAndSettle();
          expect(find.text('0'), findsOneWidget);
          expect(find.text('0 g'), findsOneWidget);
          expect(find.text('on target'), findsNWidgets(2));
          expect(find.bySemanticsLabel('0 on target'), findsOneWidget);
          expect(find.bySemanticsLabel('0 g on target'), findsOneWidget);

          // Sat 12 Dec: over target (unchanged).
          await tester.tap(find.byTooltip('Previous day'));
          await tester.pumpAndSettle();
          expect(find.text('kcal over your 2,100'), findsOneWidget);
          expect(find.text('protein over your 180\u00A0g'), findsOneWidget);
          expect(
            find.bySemanticsLabel('120 kcal over your 2,100'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('12 g protein over your 180 g'),
            findsOneWidget,
          );
        } finally {
          handle.dispose();
        }
      },
    );
  });
}
