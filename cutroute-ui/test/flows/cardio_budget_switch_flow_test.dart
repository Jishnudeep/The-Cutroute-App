import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/today_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

const _serverUnavailableDetail =
    "Counting cardio calories isn't available yet. The database needs an update.";

Future<ProviderContainer> _pumpApp(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime today,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  backend.serverTodayOverride = today;
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      todayClockProvider.overrideWithValue(() => today),
      nutritionClockProvider.overrideWithValue(() => today),
      cardioClockProvider.overrideWithValue(() => today),
      weightClockProvider.overrideWithValue(() => today),
      workoutsClockProvider.overrideWithValue(() => today),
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
  await tester.pumpAndSettle();
  return container;
}

FakeUser _user({bool cardioAddsToBudget = false}) => FakeUser(
  email: 'a@test.com',
  accessToken: 'tok-a',
  profile: {
    'name': 'Jishnu',
    'step_goal': 10000,
    'daily_calorie_target': 2100,
    'daily_protein_target_g': 180,
    'daily_carbs_target_g': 210,
    'daily_fat_target_g': 60,
    'cardio_adds_to_budget': cardioAddsToBudget,
    'onboarding_completed': true,
  },
  cardioSessions: [
    {
      'id': 'c1',
      'user_id': 'a@test.com',
      'activity_type': 'running',
      'intensity': 'moderate',
      'duration_minutes': 20,
      'calories_burned': 140,
      'date': '2026-12-23',
      'created_at': '2026-12-23T09:00:00',
      'updated_at': '2026-12-23T09:00:00',
    },
  ],
);

void main() {
  final today = DateTime(2026, 12, 23, 14, 0);

  testWidgets(
    'switch is in Daily targets under step goal, 48 dp, one screen-reader switch, off by default',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final backend = FakeBackend([_user(cardioAddsToBudget: false)]);
      await _pumpApp(tester, backend, today: today);

      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      final switchFinder = find.byKey(const Key('cardio-budget-switch'));
      expect(switchFinder, findsOneWidget);
      expect(find.text('Add cardio calories to budget'), findsOneWidget);
      expect(
        find.text("Calories you log in cardio raise that day's calorie budget"),
        findsOneWidget,
      );

      final stepGoalY = tester.getTopLeft(find.text('Step goal')).dy;
      final switchY = tester.getTopLeft(switchFinder).dy;
      expect(switchY, greaterThan(stepGoalY));

      expectMinTapTarget(tester, switchFinder);
      final tile = tester.widget<SwitchListTile>(switchFinder);
      expect(tile.value, isFalse);

      final node = tester.getSemantics(switchFinder);
      final data = node.getSemanticsData();
      // Ignore warning if deprecated; check toggled state via SemanticsFlags
      expect(
        data.flagsCollection.isToggled,
        Tristate.isFalse,
        reason: 'Actual node: $node | data: $data',
      );
      expect(
        data.label,
        contains('Add cardio calories to budget'),
        reason: 'Actual label: ${data.label}',
      );
      expect(
        data.label,
        contains("Calories you log in cardio raise that day's calorie budget"),
      );
      semantics.dispose();
    },
  );

  testWidgets(
    'switch is disabled while saving, reverts on 503 and shows server message',
    (tester) async {
      final hold = Completer<void>();
      final backend = FakeBackend([_user(cardioAddsToBudget: false)])
        ..holdProfileUpdate = hold
        ..failProfileUpdate = true
        ..failProfileUpdateStatus = 503
        ..failProfileUpdateDetail = _serverUnavailableDetail;

      await _pumpApp(tester, backend, today: today);
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();

      final switchFinder = find.byKey(const Key('cardio-budget-switch'));
      await tester.tap(switchFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Disabled while saving
      final savingTile = tester.widget<SwitchListTile>(switchFinder);
      expect(savingTile.onChanged, isNull);
      expect(backend.profileUpdateBodies.single, {
        'cardio_adds_to_budget': true,
      });

      hold.complete();
      await tester.pumpAndSettle();

      // Reverted to false and server message shown
      final failedTile = tester.widget<SwitchListTile>(switchFinder);
      expect(failedTile.value, isFalse);
      expect(failedTile.onChanged, isNotNull);
      expect(find.text(_serverUnavailableDetail), findsOneWidget);
    },
  );

  testWidgets(
    'toggling switch ON and OFF updates Today and Nutrition budgets without restart',
    (tester) async {
      final backend = FakeBackend([_user(cardioAddsToBudget: false)]);
      await _pumpApp(tester, backend, today: today);

      // Initially OFF on both Today and Nutrition: budget is 2,100
      expect(find.text('kcal left of 2,100'), findsOneWidget);
      expect(find.text('includes 140\u00A0kcal from cardio'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Nutrition'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(find.textContaining('2,100'), findsWidgets);
      expect(find.textContaining('140 kcal from cardio'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Today'),
        ),
      );
      await tester.pumpAndSettle();

      // Turn ON in Profile (Today stays mounted offstage beneath Profile).
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen, skipOffstage: false), findsOneWidget);
      await tester.tap(find.byKey(const Key('cardio-budget-switch')));
      await tester.pumpAndSettle();
      expect(backend.profileUpdateBodies.last, {'cardio_adds_to_budget': true});
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('cardio-budget-switch')),
            )
            .value,
        isTrue,
      );

      // Back to Today: budget is now 2,240
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('kcal left of 2,240'), findsOneWidget);
      expect(find.text('includes 140\u00A0kcal from cardio'), findsOneWidget);

      // Nutrition shows the same budget 2,240
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Nutrition'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(find.textContaining('2,240'), findsWidgets);
      expect(find.textContaining('140 kcal from cardio'), findsOneWidget);

      // Back to Today, open Profile, turn OFF
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Today'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cardio-budget-switch')));
      await tester.pumpAndSettle();
      expect(backend.profileUpdateBodies.last, {
        'cardio_adds_to_budget': false,
      });

      // Back to Today: budget is back to 2,100
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('kcal left of 2,100'), findsOneWidget);
      expect(find.text('includes 140\u00A0kcal from cardio'), findsNothing);

      // Nutrition is back to 2,100
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Nutrition'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2,100'), findsWidgets);
      expect(find.textContaining('140 kcal from cardio'), findsNothing);
    },
  );
}
