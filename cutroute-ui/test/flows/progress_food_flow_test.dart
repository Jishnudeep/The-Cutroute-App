import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/screens/progress_food_view.dart';
import 'package:cutroute/screens/progress_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _meal({
  required String id,
  required String date,
  required int calories,
  double protein = 160,
  double carbs = 200,
  double fat = 60,
  double? fiber,
  String name = 'Meal',
}) => {
  'id': id,
  'user_id': 'a@test.com',
  'name': name,
  'calories': calories,
  'protein_g': protein,
  'carbs_g': carbs,
  'fat_g': fat,
  'fiber_g': fiber,
  'meal_type': 'lunch',
  'date': date,
  'source': 'manual',
  'logged_at': '${date}T12:00:00Z',
  'created_at': '${date}T12:00:00Z',
  'updated_at': '${date}T12:00:00Z',
};

Map<String, dynamic> _defaultTargets({
  int? cal = 2100,
  int? protein = 180,
  int? carbs = 210,
  int? fat = 60,
}) => {
  'daily_calorie_target': cal,
  'daily_protein_target_g': protein,
  'daily_carbs_target_g': carbs,
  'daily_fat_target_g': fat,
};

Map<String, dynamic> _trendWithRate(double? rate) => {
  'points': [
    {'date': '2026-12-01', 'weight_kg': 83.4, 'trend_kg': 83.4},
    {'date': '2026-12-21', 'weight_kg': 82.4, 'trend_kg': 82.7},
  ],
  'trend_kg': 82.7,
  'latest_weight_kg': 82.4,
  'latest_date': '2026-12-21',
  'stale': false,
  'average_7d_kg': 82.8,
  'weekly_rate_kg': rate,
  'changes': const <Map<String, dynamic>>[],
  'target_weight_kg': 78.0,
  'to_target_kg': 4.7,
  'target_reached': false,
  'pace': null,
  'projection': const {
    'date': null,
    'reason': 'need_weigh_ins',
    'weigh_ins_needed': 1,
    'days_needed': 0,
  },
};

ProviderContainer _makeContainer(
  FakeBackend backend, {
  required DateTime Function() clock,
}) {
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      nutritionClockProvider.overrideWithValue(clock),
      weightClockProvider.overrideWithValue(clock),
    ],
  );
  container.read(apiClientProvider).dio.httpClientAdapter = backend;
  return container;
}

Widget _buildApp(
  ProviderContainer container, {
  VoidCallback? onOpenTargets,
  VoidCallback? onOpenNutrition,
}) {
  final router = GoRouter(
    initialLocation: '/progress',
    routes: [
      GoRoute(path: '/progress', builder: (_, _) => const ProgressScreen()),
      GoRoute(
        path: '/daily-targets',
        builder: (context, _) {
          onOpenTargets?.call();
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.pop(),
                child: const Text('Done targets'),
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/nutrition',
        builder: (context, _) {
          onOpenNutrition?.call();
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.pop(),
                child: const Text('Done nutrition'),
              ),
            ),
          );
        },
      ),
    ],
  );
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(theme: OrangeTheme.data, routerConfig: router),
  );
}

Future<void> _setPhoneSize(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openFoodTab(WidgetTester tester) async {
  await tester.tap(find.text('Food'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'loaded Food view excludes today, ignores gaps, shows over target, fiber, and trend',
    (tester) async {
      await _setPhoneSize(tester);
      final today = DateTime(2026, 12, 22, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(cal: 2100, protein: 180, carbs: 210, fat: 60),
        weightTrendOverride: _trendWithRate(-0.5),
        meals: [
          // Day 1 of last 7: 2026-12-16 (2 meals, 1 with fiber)
          _meal(
            id: 'm1',
            date: '2026-12-16',
            calories: 1000,
            protein: 80,
            carbs: 100,
            fat: 30,
            fiber: 20,
          ),
          _meal(
            id: 'm2',
            date: '2026-12-16',
            calories: 1000,
            protein: 80,
            carbs: 100,
            fat: 30,
            fiber: null,
          ),
          // Day 2 of last 7: 2026-12-21 (1 meal with fiber)
          _meal(
            id: 'm3',
            date: '2026-12-21',
            calories: 2220,
            protein: 190,
            carbs: 208,
            fat: 66,
            fiber: 28,
          ),
          // Today (2026-12-22): MUST be excluded from everything
          _meal(
            id: 'm-today',
            date: '2026-12-22',
            calories: 500,
            protein: 20,
            carbs: 40,
            fat: 10,
            fiber: 5,
          ),
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildApp(container));
      await tester.pumpAndSettle();
      await _openFoodTab(tester);

      // 2 logged days in last 7: avg kcal = (2000 + 2220) / 2 = 2110 -> 10 over target
      expect(find.text('2,110 kcal'), findsOneWidget);
      expect(
        find.text('a day over the last 7 days, 10 over target'),
        findsOneWidget,
      );
      expect(find.text('175 g'), findsOneWidget); // hero
      expect(find.text('2 of 7'), findsOneWidget);
      expect(find.text('\u22120.5 kg'), findsOneWidget);
      expect(find.text('weight trend a week'), findsOneWidget);

      expect(
        find.text(
          'A gap means nothing was logged. Gaps are left out of averages.',
        ),
        findsOneWidget,
      );

      // Scroll to daily average table (below the fold at 844 px)
      await tester.scrollUntilVisible(
        find.text('Daily average, last 7 days'),
        300,
        scrollable: find.descendant(
          of: find.byType(ProgressFoodView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Daily average, last 7 days'), findsOneWidget);
      expect(find.text('target 180 g'), findsWidgets);
      expect(find.text('target 210 g'), findsOneWidget);
      expect(find.text('target 60 g'), findsOneWidget);
      expect(find.text('175 g'), findsWidgets);
      expect(find.text('204 g'), findsOneWidget);
      expect(find.text('63 g'), findsOneWidget);
      expect(find.text('24 g'), findsOneWidget);
      expect(
        find.text('from the 2 of 3 meals with fiber filled in'),
        findsOneWidget,
      );

      // One request covering all ranges (51 * 7 + Tuesday(2) = 359)
      expect(backend.dailyMealsDaysQueries, [359]);
    },
  );

  testWidgets('under target, on target, and no targets with reload on return', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    final today = DateTime(2026, 12, 22, 10, 0);
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _defaultTargets(
        cal: null,
        protein: null,
        carbs: null,
        fat: null,
      ),
      weightTrendOverride: _trendWithRate(null),
      meals: [
        _meal(
          id: 'm1',
          date: '2026-12-21',
          calories: 2100,
          protein: 170,
          fiber: null,
        ),
      ],
    );
    final backend = FakeBackend([user])..serverTodayOverride = today;
    final container = _makeContainer(backend, clock: () => today);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildApp(
        container,
        onOpenTargets: () {
          // Simulate setting targets before popping back.
          user.profile.addAll(
            _defaultTargets(cal: 2100, protein: 180, carbs: 210, fat: 60),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await _openFoodTab(tester);

    // No targets: no comparison, no trend, no dashed lines, Set your daily targets button
    expect(find.text('a day over the last 7 days'), findsOneWidget);
    expect(find.text('weight trend a week'), findsNothing);
    expect(find.text('target 2,100'), findsNothing);
    expect(find.text('Set your daily targets'), findsOneWidget);

    final calBar = tester.widget<BarChart>(
      find.descendant(
        of: find.byKey(const Key('food-calories-chart')),
        matching: find.byType(BarChart),
      ),
    );
    expect(
      calBar.data.extraLinesData.horizontalLines.where(
        (l) => l.dashArray != null,
      ),
      isEmpty,
    );

    // Scroll to verify no-fiber wording in daily average table
    final foodScroll = find.descendant(
      of: find.byType(ProgressFoodView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('No meals had fiber filled in'),
      300,
      scrollable: foodScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('No meals had fiber filled in'), findsOneWidget);

    // Scroll back up to tap Set your daily targets
    await tester.scrollUntilVisible(
      find.text('Set your daily targets'),
      -300,
      scrollable: foodScroll,
    );
    await tester.pumpAndSettle();

    // Tap Set your daily targets and return -> profile reloads to "on target"
    await tester.tap(find.text('Set your daily targets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done targets'));
    await tester.pumpAndSettle();

    expect(find.text('Set your daily targets'), findsNothing);
    final calCard = find.byKey(const Key('food-calories-chart'));
    final proCard = find.byKey(const Key('food-protein-chart'));
    // Target labels are in the legend row (outside MetricBarChart), after
    // "last 7 days" and "earlier".
    expect(
      find.descendant(of: calCard, matching: find.text('target 2,100')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: proCard, matching: find.text('target 180 g')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.descendant(of: calCard, matching: find.byType(MetricBarChart)),
        matching: find.text('target 2,100'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.descendant(of: proCard, matching: find.byType(MetricBarChart)),
        matching: find.text('target 180 g'),
      ),
      findsNothing,
    );
    final legendWrap = tester.widget<Wrap>(
      find.descendant(of: calCard, matching: find.byType(Wrap)),
    );
    expect(legendWrap.children, hasLength(3));
    expect(
      find.descendant(
        of: calCard,
        matching: find.byType(MetricChartDashedLegend),
      ),
      findsOneWidget,
    );
    final earlierRect = tester.getRect(
      find.descendant(of: calCard, matching: find.text('earlier')),
    );
    final calTargetRect = tester.getRect(
      find.descendant(of: calCard, matching: find.text('target 2,100')),
    );
    // On real fonts it sits after "earlier" on the same row; on wide Ahem test
    // boxes it wraps cleanly onto the next row below "earlier".
    expect(
      calTargetRect.left > earlierRect.right ||
          calTargetRect.top >= earlierRect.bottom - 0.5,
      isTrue,
    );

    await tester.scrollUntilVisible(
      find.text('a day over the last 7 days, on target'),
      -300,
      scrollable: foodScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('a day over the last 7 days, on target'), findsOneWidget);

    // Check under target wording via pull-to-refresh from the top
    user.profile['daily_calorie_target'] = 2300;
    tester.state<ScrollableState>(foodScroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.fling(
      find.descendant(
        of: find.byType(ProgressFoodView),
        matching: find.byType(ListView),
      ),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('a day over the last 7 days, 200 under target'),
      findsOneWidget,
    );
  });

  testWidgets(
    'switching range chips never refetches and updates weekly chart & legend',
    (tester) async {
      await _setPhoneSize(tester);
      final today = DateTime(2027, 1, 6, 10, 0); // Wednesday
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(cal: 2600, protein: 220),
        meals: [
          // Only in last full week (crosses year boundary 2026-12-28..2027-01-03)
          _meal(id: 'm1', date: '2026-12-29', calories: 2000, protein: 160),
          _meal(id: 'm2', date: '2027-01-02', calories: 2200, protein: 180),
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildApp(container));
      await tester.pumpAndSettle();
      await _openFoodTab(tester);

      expect(backend.dailyMealsDaysQueries.length, 1);
      final calCard = find.byKey(const Key('food-calories-chart'));
      final proCard = find.byKey(const Key('food-protein-chart'));
      expect(
        find.descendant(of: calCard, matching: find.text('last 7 days')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calCard, matching: find.text('earlier')),
        findsOneWidget,
      );

      // Verify target above every bar (2600 > 2200) is strictly inside chart
      final calChart4w = tester.widget<BarChart>(
        find.descendant(
          of: find.byKey(const Key('food-calories-chart')),
          matching: find.byType(BarChart),
        ),
      );
      expect(calChart4w.data.barGroups.length, 28);
      expect(calChart4w.data.maxY, greaterThan(2600));
      final targetLine = calChart4w.data.extraLinesData.horizontalLines
          .singleWhere((l) => l.dashArray != null);
      expect(targetLine.y, 2600);

      // Over-target bar uses same colour as non-highlighted earlier/orange bars (no red)
      for (final g in calChart4w.data.barGroups) {
        final rod = g.barRods.single;
        if (rod.toY > 0) {
          expect(
            rod.color == OrangeColors.accent ||
                rod.color == OrangeColors.outline,
            isTrue,
          );
        }
      }

      // Check gap positions (index 0 has no data -> toY == 0 and transparent)
      expect(calChart4w.data.barGroups[0].barRods.single.toY, 0);
      expect(
        calChart4w.data.barGroups[0].barRods.single.color,
        Colors.transparent,
      );

      // 2026-12-29 is index 20 (9 days before 2027-01-06? 28 days before Jan 6 is Dec 9 -> index 20 is Dec 29)
      expect(calChart4w.data.barGroups[20].barRods.single.toY, 2000);
      expect(
        calChart4w.data.barGroups[20].barRods.single.color,
        OrangeColors.outline,
      );
      // 2027-01-02 is index 24 -> inside last 7 days (indices 21..27) -> orange
      expect(calChart4w.data.barGroups[24].barRods.single.toY, 2200);
      expect(
        calChart4w.data.barGroups[24].barRods.single.color,
        OrangeColors.accent,
      );

      // Switch to 12 weeks -> still 1 request, weekly bars, last full week orange
      await tester.tap(find.byKey(const Key('food-range-12w')));
      await tester.pumpAndSettle();
      expect(backend.dailyMealsDaysQueries.length, 1);
      expect(
        find.descendant(of: calCard, matching: find.text('last full week')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calCard, matching: find.text('other weeks')),
        findsOneWidget,
      );

      final calChart12w = tester.widget<BarChart>(
        find.descendant(
          of: find.byKey(const Key('food-calories-chart')),
          matching: find.byType(BarChart),
        ),
      );
      expect(calChart12w.data.barGroups.length, 12);
      // Penultimate bar (index 10) is last full week (avg 2100, orange)
      expect(calChart12w.data.barGroups[10].barRods.single.toY, 2100);
      expect(
        calChart12w.data.barGroups[10].barRods.single.color,
        OrangeColors.accent,
      );

      final foodScroll = find.descendant(
        of: find.byType(ProgressFoodView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(proCard, 250, scrollable: foodScroll);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: proCard, matching: find.text('last full week')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: proCard, matching: find.text('other weeks')),
        findsOneWidget,
      );

      // Scroll back up to tap 1 year chip -> still 1 request, 52 bars
      await tester.scrollUntilVisible(
        find.byKey(const Key('food-range-1y')),
        -250,
        scrollable: foodScroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('food-range-1y')));
      await tester.pumpAndSettle();
      expect(backend.dailyMealsDaysQueries.length, 1);
      final calChart1y = tester.widget<BarChart>(
        find.descendant(
          of: find.byKey(const Key('food-calories-chart')),
          matching: find.byType(BarChart),
        ),
      );
      expect(calChart1y.data.barGroups.length, 52);
      expect(calChart1y.data.barGroups[50].barRods.single.toY, 2100);
      expect(
        calChart1y.data.barGroups[50].barRods.single.color,
        OrangeColors.accent,
      );
      // 1 year span is 357 days -> axis labels include the year.
      expect(
        find.descendant(
          of: find.byKey(const Key('food-calories-chart')),
          matching: find.text('Jan 2026'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('food-calories-chart')),
          matching: find.text('Jan 2027'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('empty state shows action to Nutrition and reloads on return', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    final today = DateTime(2026, 12, 22, 10, 0);
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _defaultTargets(),
      meals: [],
    );
    final backend = FakeBackend([user])..serverTodayOverride = today;
    final container = _makeContainer(backend, clock: () => today);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildApp(
        container,
        onOpenNutrition: () {
          user.meals.add(
            _meal(id: 'm-yest', date: '2026-12-21', calories: 2050, fiber: 18),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await _openFoodTab(tester);

    expect(find.text('Log a meal to see your averages'), findsOneWidget);
    expect(
      find.text("Today isn't finished, so it isn't counted yet."),
      findsNothing,
    );
    expect(find.byKey(const Key('food-range-4w')), findsNothing);
    expect(find.byType(MetricBarChart), findsNothing);

    await tester.tap(find.text('Go to Nutrition'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done nutrition'));
    await tester.pumpAndSettle();

    expect(find.text('2,050 kcal'), findsOneWidget);
  });

  testWidgets(
    'first day with meals only today says averages start tomorrow and keeps Go to Nutrition button',
    (tester) async {
      await _setPhoneSize(tester);
      final today = DateTime(2026, 12, 22, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(),
        meals: [_meal(id: 'm-today', date: '2026-12-22', calories: 600)],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        _buildApp(
          container,
          onOpenNutrition: () {
            user.meals.add(
              _meal(id: 'm-yest', date: '2026-12-21', calories: 2050),
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await _openFoodTab(tester);

      expect(find.text('Your averages start tomorrow'), findsOneWidget);
      expect(
        find.text("Today isn't finished, so it isn't counted yet."),
        findsOneWidget,
      );
      expect(find.text('Log a meal to see your averages'), findsNothing);
      expect(find.byKey(const Key('food-range-4w')), findsNothing);
      expect(find.byType(MetricBarChart), findsNothing);

      await tester.tap(find.text('Go to Nutrition'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done nutrition'));
      await tester.pumpAndSettle();

      expect(find.text('2,050 kcal'), findsOneWidget);
    },
  );

  testWidgets(
    'deleting a meal through NutritionDayController refetches Food and drops the meal',
    (tester) async {
      await _setPhoneSize(tester);
      final today = DateTime(2026, 12, 22, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(),
        meals: [
          _meal(id: 'm1', date: '2026-12-21', calories: 2000),
          _meal(id: 'm2', date: '2026-12-21', calories: 400, name: 'Snack'),
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildApp(container));
      await tester.pumpAndSettle();
      await _openFoodTab(tester);
      expect(find.text('2,400 kcal'), findsOneWidget);

      final fetchesBefore = backend.dailyMealsDaysQueries.length;
      final mealToDelete = Meal(
        id: 'm2',
        userId: 'a@test.com',
        name: 'Snack',
        calories: 400,
        mealType: MealType.lunch,
        date: '2026-12-21',
        source: MealSource.manual,
        createdAt: DateTime.utc(2026, 12, 21, 12),
        updatedAt: DateTime.utc(2026, 12, 21, 12),
      );
      final controller = container.read(
        nutritionDayControllerProvider.notifier,
      );
      await tester.pumpAndSettle();
      final deleteFuture = controller.deleteMeal(mealToDelete);
      await tester.pumpAndSettle();
      await deleteFuture;
      await tester.pumpAndSettle();

      expect(backend.dailyMealsDaysQueries.length, fetchesBefore + 1);
      expect(find.text('2,000 kcal'), findsOneWidget);
      expect(find.text('2,400 kcal'), findsNothing);
    },
  );

  testWidgets(
    'meal logged elsewhere invalidates dailyMealsProvider and updates Food view',
    (tester) async {
      await _setPhoneSize(tester);
      final today = DateTime(2026, 12, 22, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(),
        meals: [_meal(id: 'm1', date: '2026-12-21', calories: 2000)],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildApp(container));
      await tester.pumpAndSettle();
      await _openFoodTab(tester);
      expect(find.text('2,000 kcal'), findsOneWidget);

      // Add a meal for yesterday via repo + refreshForDate (same call MealFormScreen makes)
      final createFuture = container
          .read(mealRepositoryProvider)
          .create(
            const MealDraft(
              id: '00000000-0000-4000-8000-000000000001',
              name: 'Dinner',
              calories: 400,
              proteinG: 30,
              carbsG: 40,
              fatG: 10,
              mealType: MealType.dinner,
              date: '2026-12-21',
              source: MealSource.manual,
            ),
          );
      await tester.pumpAndSettle();
      await createFuture;
      final refreshFuture = container
          .read(nutritionDayControllerProvider.notifier)
          .refreshForDate(DateTime(2026, 12, 21));
      await tester.pumpAndSettle();
      await refreshFuture;
      await tester.pumpAndSettle();

      expect(find.text('2,400 kcal'), findsOneWidget);
    },
  );

  testWidgets('loading skeleton, Food error & retry while Weight still works', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    final today = DateTime(2026, 12, 22, 10, 0);
    final hold = Completer<void>();
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _defaultTargets(),
      weightTrendOverride: _trendWithRate(-0.5),
      meals: [_meal(id: 'm1', date: '2026-12-21', calories: 2000)],
    );
    final backend = FakeBackend([user])
      ..serverTodayOverride = today
      ..holdDailyMeals = hold
      ..failDailyMeals = true;
    final container = _makeContainer(backend, clock: () => today);
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildApp(container));
    await tester.pumpAndSettle();

    // Weight view works
    expect(find.text('82.7 kg'), findsOneWidget);

    // Switch to Food -> loading skeleton
    await tester.tap(find.text('Food'));
    await tester.pump();
    expect(find.byKey(const Key('food-skeleton-loading')), findsOneWidget);

    // Complete with error -> ErrorBanner with Try again
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ErrorBanner), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    // Weight still works
    await tester.tap(find.text('Weight'));
    await tester.pumpAndSettle();
    expect(find.text('82.7 kg'), findsOneWidget);

    // Retry Food succeeds
    backend
      ..holdDailyMeals = null
      ..failDailyMeals = false;
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('2,000 kcal'), findsOneWidget);
  });

  testWidgets(
    'profile failure shows retry line while food charts still render; trend failure omits trend',
    (tester) async {
      await _setPhoneSize(tester);
      final today = DateTime(2026, 12, 22, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(cal: 2100, protein: 180),
        meals: [_meal(id: 'm1', date: '2026-12-21', calories: 2050)],
      );
      final backend = FakeBackend([user])
        ..serverTodayOverride = today
        ..failProfileGet = true
        ..failWeightTrend = true;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildApp(container));
      await tester.pumpAndSettle();
      await _openFoodTab(tester);

      // Food numbers and charts still render
      expect(find.text('2,050 kcal'), findsOneWidget);
      expect(find.byKey(const Key('food-calories-chart')), findsOneWidget);
      // Trend omitted
      expect(find.text('weight trend a week'), findsNothing);
      // Profile failure line shown, NOT "Set your daily targets"
      expect(find.text("Couldn't load your targets"), findsOneWidget);
      expect(find.text('Set your daily targets'), findsNothing);

      // Retry targets loads them
      backend.failProfileGet = false;
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('food-targets-error')),
          matching: find.text('Try again'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load your targets"), findsNothing);
      expect(
        find.text('a day over the last 7 days, 50 under target'),
        findsOneWidget,
      );
    },
  );

  testWidgets('older meals only: hero says nothing logged in last 7 days', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    final today = DateTime(2026, 12, 22, 10, 0);
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _defaultTargets(cal: 2100, protein: 180),
      meals: [_meal(id: 'm-old', date: '2026-11-01', calories: 2000)],
    );
    final backend = FakeBackend([user])..serverTodayOverride = today;
    final container = _makeContainer(backend, clock: () => today);
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildApp(container));
    await tester.pumpAndSettle();
    await _openFoodTab(tester);

    expect(find.text('Nothing logged in the last 7 days'), findsOneWidget);
    expect(find.text('Daily average, last 7 days'), findsNothing);
    expect(find.text('No meals logged in the last 4 weeks.'), findsNWidgets(2));
  });

  testWidgets(
    'chart semantics labels describe metric, range, count, avg, latest, target',
    (tester) async {
      await _setPhoneSize(tester);
      final handle = tester.ensureSemantics();

      final today = DateTime(2026, 12, 22, 10, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _defaultTargets(cal: 2100, protein: 180),
        meals: [
          _meal(id: 'm1', date: '2026-12-20', calories: 2000, protein: 160),
          _meal(id: 'm2', date: '2026-12-21', calories: 2200, protein: 180),
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;
      final container = _makeContainer(backend, clock: () => today);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildApp(container));
      await tester.pumpAndSettle();
      await _openFoodTab(tester);

      final calSem = tester.getSemantics(
        find.descendant(
          of: find.byKey(const Key('food-calories-chart')),
          matching: find.byType(MetricBarChart),
        ),
      );
      expect(
        calSem.label,
        'Calories, 4 weeks, 2 days logged, average 2,100 kcal, latest 2,200 kcal, target 2,100 kcal.',
      );

      final foodScroll = find.descendant(
        of: find.byType(ProgressFoodView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('food-protein-chart')),
        250,
        scrollable: foodScroll,
      );
      await tester.pumpAndSettle();

      final proSem = tester.getSemantics(
        find.descendant(
          of: find.byKey(const Key('food-protein-chart')),
          matching: find.byType(MetricBarChart),
        ),
      );
      expect(
        proSem.label,
        'Protein, 4 weeks, 2 days logged, average 170 g, latest 180 g, target 180 g.',
      );
      handle.dispose();
    },
  );

  testWidgets('opening at 23:59 vs 00:01 changes which day is excluded', (
    tester,
  ) async {
    await _setPhoneSize(tester);
    var now = DateTime(2026, 12, 21, 23, 59);
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _defaultTargets(cal: 2100, protein: 180),
      meals: [
        _meal(id: 'm1', date: '2026-12-20', calories: 2000),
        _meal(id: 'm2', date: '2026-12-21', calories: 2400),
      ],
    );
    final backend = FakeBackend([user])..serverTodayOverride = now;
    final container = _makeContainer(backend, clock: () => now);
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildApp(container));
    await tester.pumpAndSettle();
    await _openFoodTab(tester);
    // At 23:59 on Dec 21, Dec 21 is today -> excluded -> only 2000 shows
    expect(find.text('2,000 kcal'), findsOneWidget);

    // Move past midnight to 00:01 on Dec 22 -> reopen/refresh -> avg(2000, 2400) = 2200
    now = DateTime(2026, 12, 22, 0, 1);
    backend.serverTodayOverride = now;
    container.invalidate(nutritionClockProvider);
    container.invalidate(dailyMealsProvider);
    await tester.pumpAndSettle();
    expect(find.text('2,200 kcal'), findsOneWidget);
  });
}
