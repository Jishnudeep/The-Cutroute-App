import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/core/widgets/kinetic_bottom_nav.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_logic.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_orange_widgets.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/ai_reviews_hub_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:cutroute/screens/progress_weight_view.dart';
import 'package:cutroute/screens/review_detail_screen.dart';
import 'package:cutroute/screens/today_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _reviewJson({
  String id = 'rev-1',
  String type = 'daily_workout',
  String date = '2026-12-22',
  String text =
      'You completed 1 session.\n\nWhat went well\n• Steady lifts.\n\nTry next\n• Keep logging.',
  String updatedAt = '2026-12-22T10:00:00Z',
}) => {
  'id': id,
  'review_type': type,
  'date': date,
  'review_text': text,
  'created_at': updatedAt,
  'updated_at': updatedAt,
};

Map<String, dynamic> _sampleTrend() => {
  'points': [
    {'date': '2026-12-20', 'weight_kg': 82.8, 'trend_kg': 82.8},
    {'date': '2026-12-22', 'weight_kg': 82.4, 'trend_kg': 82.6},
  ],
  'trend_kg': 82.6,
  'latest_weight_kg': 82.4,
  'latest_date': '2026-12-22',
  'stale': false,
  'average_7d_kg': 82.6,
  'weekly_rate_kg': -0.4,
  'changes': [
    {'days': 7, 'change_kg': -0.4},
  ],
  'target_weight_kg': 78.0,
  'to_target_kg': 4.6,
  'target_reached': false,
  'pace': {'status': 'on_pace', 'planned_weekly_rate_kg': -0.5},
  'projection': {
    'date': '2027-02-20',
    'reason': null,
    'weigh_ins_needed': 0,
    'days_needed': 0,
  },
};

Map<String, dynamic> _emptyTrend() => {
  'points': const <Map<String, dynamic>>[],
  'trend_kg': null,
  'latest_weight_kg': null,
  'latest_date': null,
  'stale': false,
  'average_7d_kg': null,
  'weekly_rate_kg': null,
  'changes': const <Map<String, dynamic>>[],
  'target_weight_kg': null,
  'to_target_kg': null,
  'target_reached': false,
  'pace': null,
  'projection': {
    'date': null,
    'reason': 'no_weigh_ins',
    'weigh_ins_needed': 2,
    'days_needed': 7,
  },
};

Map<String, dynamic> _mealJson({
  required String id,
  required String name,
  double? fiberG,
  String date = '2026-12-22',
}) => {
  'id': id,
  'user_id': 'a@example.com',
  'name': name,
  'calories': 400,
  'protein_g': 30.0,
  'carbs_g': 40.0,
  'fat_g': 12.0,
  'fiber_g': fiberG,
  'meal_type': 'lunch',
  'date': date,
  'source': 'manual',
  'logged_at': '${date}T12:00:00Z',
  'created_at': '${date}T12:00:00Z',
  'updated_at': '${date}T12:00:00Z',
};

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late InMemoryConsentStore consentStore;
  late ProviderContainer container;
  late DateTime fakeNow;

  Future<void> pumpApp(
    WidgetTester tester, {
    List<FakeUser>? users,
    DateTime? now,
    bool startWithConsent = true,
    String initialRoute = '/workouts',
    double width = 390,
    double height = 844,
  }) async {
    fakeNow = now ?? DateTime(2026, 12, 22, 12, 30);
    backend = FakeBackend(
      users ??
          [
            FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
            FakeUser(email: 'b@example.com', accessToken: 'tok-b'),
          ],
    );
    backend.serverTodayOverride = fakeNow;
    tokenStore = InMemoryTokenStore(
      const Tokens(access: 'tok-a', refresh: 'ref-a'),
    );
    consentStore = InMemoryConsentStore(accepted: startWithConsent);
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        reviewsClockProvider.overrideWithValue(() => fakeNow),
        nutritionClockProvider.overrideWithValue(() => fakeNow),
        weightClockProvider.overrideWithValue(() => fakeNow),
        workoutsClockProvider.overrideWithValue(() => fakeNow),
        reviewConsentStoreProvider.overrideWithValue(consentStore),
        photoConsentStoreProvider.overrideWithValue(
          InMemoryPhotoConsentStore(accepted: true),
        ),
        mealPhotoDraftStoreProvider.overrideWithValue(
          InMemoryMealPhotoDraftStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = backend;

    tester.view.physicalSize = Size(width, height);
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

    if (initialRoute != '/workouts') {
      container.read(routerProvider).go(initialRoute);
      await tester.pumpAndSettle();
    }
  }

  group('Bottom tab bar and Progress tab', () {
    testWidgets(
      'all five tabs navigate and Progress is selected at index 4 with orange style',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              weightTrendOverride: _sampleTrend(),
            ),
          ],
          initialRoute: '/today',
        );

        final homeNav = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        expect(homeNav.currentIndex, 0);
        expect(homeNav.items.map((i) => i.label).toList(), [
          'Today',
          'Workouts',
          'Nutrition',
          'Cardio',
          'Progress',
        ]);
        expect(homeNav.selectedLabelStyle?.fontSize, 12);
        expect(homeNav.unselectedLabelStyle?.fontSize, 12);
        expect(find.text('AI Reviews'), findsNothing);

        // Tap Workouts
        await tester.tap(
          find.descendant(
            of: find.byType(BottomNavigationBar),
            matching: find.text('Workouts'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(
          tester
              .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
              .currentIndex,
          1,
        );

        // Tap Nutrition
        await tester.tap(
          find.descendant(
            of: find.byType(BottomNavigationBar),
            matching: find.text('Nutrition'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(
          tester
              .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
              .currentIndex,
          2,
        );

        // Tap Cardio
        await tester.tap(
          find.descendant(
            of: find.byType(BottomNavigationBar),
            matching: find.text('Cardio'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(
          tester
              .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
              .currentIndex,
          3,
        );

        // Tap Progress
        await tester.tap(
          find.descendant(
            of: find.byType(BottomNavigationBar),
            matching: find.text('Progress'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ProgressScreen), findsOneWidget);
        final progressKinetic = tester.widget<KineticBottomNav>(
          find.byType(KineticBottomNav),
        );
        expect(progressKinetic.currentIndex, 4);
        expect(progressKinetic.orangeStyle, isTrue);

        final progressBar = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        expect(progressBar.currentIndex, 4);
        expect(progressBar.selectedItemColor, OrangeColors.text);
        expect(progressBar.unselectedItemColor, OrangeColors.textSecondary);

        // Log weight FAB sits above the bottom bar.
        final fabRect = tester.getRect(find.byType(FloatingActionButton));
        final navRect = tester.getRect(find.byType(KineticBottomNav));
        expect(fabRect.bottom, lessThanOrEqualTo(navRect.top));

        // Back to Today
        await tester.tap(
          find.descendant(
            of: find.byType(BottomNavigationBar),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(
          tester
              .widget<KineticBottomNav>(find.byType(KineticBottomNav))
              .orangeStyle,
          isTrue,
        );
      },
    );
  });

  group('AI Reviews as a pushed screen', () {
    testWidgets(
      'app bar AI reviews action pushes from any Progress view and Back returns to it without creating a review',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              weightTrendOverride: _sampleTrend(),
              reviewQuotaRemaining: 7,
            ),
          ],
          initialRoute: '/progress',
        );

        // Switch to Food view
        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();

        final actionBtn = find.byTooltip('AI reviews');
        expect(actionBtn, findsOneWidget);
        await tester.tap(actionBtn);
        await tester.pumpAndSettle();

        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(find.byType(KineticBottomNav), findsNothing);
        expect(backend.reviewCreateBodies, isEmpty);
        expect(backend.reviewsDaysQueries, [30]);
        expect(find.text('Last 30 days'), findsOneWidget);
        expect(find.text('7 of 10 left today'), findsOneWidget);

        // Back button returns to Progress
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(ProgressScreen), findsOneWidget);
        expect(find.text('Food'), findsOneWidget);
      },
    );

    testWidgets(
      'Review my week button works in loaded and empty Weight views and Back returns',
      (tester) async {
        // Loaded Weight view
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              weightTrendOverride: _sampleTrend(),
            ),
          ],
          initialRoute: '/progress',
        );

        final reviewBtn = find.text('Review my week');
        final weightScroll = find.descendant(
          of: find.byType(ProgressWeightView),
          matching: find.byType(Scrollable),
        );
        final trendChangesHeading = find.text('Trend change over');
        await tester.scrollUntilVisible(
          trendChangesHeading,
          200,
          scrollable: weightScroll,
        );
        await tester.pumpAndSettle();
        final trendChangesCard = find.ancestor(
          of: trendChangesHeading,
          matching: find.byType(OrangeCard),
        );
        expect(trendChangesCard, findsOneWidget);
        expect(reviewBtn, findsOneWidget);
        expect(
          tester.getRect(reviewBtn).top,
          greaterThan(tester.getRect(trendChangesCard).bottom),
        );
        await tester.tap(reviewBtn);
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(backend.reviewCreateBodies, isEmpty);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(ProgressScreen), findsOneWidget);

        // Empty Weight view
        final user = backend.usersByEmail['a@example.com']!;
        user.weightTrendOverride = _emptyTrend();
        container.invalidate(weightTrendProvider);
        await tester.pumpAndSettle();
        expect(find.text('No weigh-ins yet'), findsOneWidget);
        expect(find.text('Review my week'), findsOneWidget);
        await tester.tap(find.text('Review my week'));
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(backend.reviewCreateBodies, isEmpty);
      },
    );

    testWidgets(
      'deep link /ai-reviews Back button and system back fall back to /progress; detail Back returns to AI Reviews',
      (tester) async {
        final rev = _reviewJson(date: '2026-12-22');
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              reviews: [rev],
            ),
          ],
          initialRoute: '/ai-reviews',
        );

        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(find.byType(KineticBottomNav), findsNothing);

        // Open review detail and go Back -> returns to AiReviewsHubScreen
        await tester.tap(find.text('Ready. Tap to read it.'));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewDetailScreen), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);

        // Deep-link Back button -> /progress
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(ProgressScreen), findsOneWidget);

        // Deep-link system back -> /progress
        container.read(routerProvider).go('/ai-reviews');
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ProgressScreen), findsOneWidget);
      },
    );

    testWidgets(
      'quota wording for 7, 1, 0 left, failure, ready row at 0, and refresh after failed request',
      (tester) async {
        final todayMealReview = _reviewJson(
          id: 'rev-meal',
          type: 'daily_meal',
          date: '2026-12-22',
        );
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              reviews: [todayMealReview],
              reviewQuotaRemaining: 1,
            ),
          ],
          initialRoute: '/ai-reviews',
        );

        expect(find.text('1 of 10 left today'), findsOneWidget);
        expect(backend.reviewQuotaCallCount, 1);

        // Failed create still refreshes quota (server dropped remaining to 0)
        backend.usersByEmail['a@example.com']!.reviewQuotaRemaining = 0;
        backend.reviewCreateStatus = 503;
        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();

        expect(backend.reviewQuotaCallCount, 2);
        expect(
          find.text('No reviews left today. You can ask for more tomorrow.'),
          findsOneWidget,
        );

        // Request rows that would make a new review are disabled at 0
        final workoutRow = tester.widget<InkWell>(
          find.widgetWithText(InkWell, "Review today's workout"),
        );
        expect(workoutRow.onTap, isNull);
        final weeklyRow = tester.widget<InkWell>(
          find.widgetWithText(InkWell, 'Review this week'),
        );
        expect(weeklyRow.onTap, isNull);

        // Row with today's review ready STILL opens
        await tester.tap(find.text("Review today's meals"));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewDetailScreen), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // If quota fails on resume/refresh, show nothing and leave rows enabled
        backend.failReviewQuota = true;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('left today'), findsNothing);
        expect(
          find.text('No reviews left today. You can ask for more tomorrow.'),
          findsNothing,
        );
        final workoutRowAfterFail = tester.widget<InkWell>(
          find.widgetWithText(InkWell, "Review today's workout"),
        );
        expect(workoutRowAfterFail.onTap, isNotNull);
      },
    );

    testWidgets(
      'at 0 left, ready daily workout and weekly rows both open their reviews',
      (tester) async {
        final workoutReview = _reviewJson(
          id: 'rev-workout',
          type: 'daily_workout',
          date: '2026-12-22',
          text: 'Workout review ready at zero.',
        );
        final weeklyReview = _reviewJson(
          id: 'rev-weekly',
          type: 'weekly',
          date: '2026-12-22',
          text: 'Weekly review ready at zero.',
        );
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              reviews: [workoutReview, weeklyReview],
              reviewQuotaRemaining: 0,
            ),
          ],
          initialRoute: '/ai-reviews',
        );

        expect(
          find.text('No reviews left today. You can ask for more tomorrow.'),
          findsOneWidget,
        );

        // Meals row has no review for today so stays disabled
        final mealRow = tester.widget<InkWell>(
          find.widgetWithText(InkWell, "Review today's meals"),
        );
        expect(mealRow.onTap, isNull);

        // Daily workout review opens
        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewDetailScreen), findsOneWidget);
        expect(find.text('Workout review ready at zero.'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Weekly review opens
        await tester.tap(find.text('Review this week'));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewDetailScreen), findsOneWidget);
        expect(find.text('Weekly review ready at zero.'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
      },
    );

    testWidgets(
      'creating a review updates remaining count after returning from detail',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              reviewQuotaRemaining: 7,
            ),
          ],
          initialRoute: '/ai-reviews',
        );

        expect(find.text('7 of 10 left today'), findsOneWidget);

        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewDetailScreen), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(find.text('6 of 10 left today'), findsOneWidget);
      },
    );

    testWidgets(
      'redoing a review updates remaining count after returning from detail',
      (tester) async {
        final existing = _reviewJson(
          id: 'rev-1',
          type: 'daily_workout',
          date: '2026-12-22',
          text: 'Initial review.',
        );
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              reviews: [existing],
              reviewQuotaRemaining: 7,
            ),
          ],
          initialRoute: '/ai-reviews',
        );

        expect(find.text('7 of 10 left today'), findsOneWidget);

        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewDetailScreen), findsOneWidget);

        await tester.ensureVisible(find.text('Redo'));
        await tester.tap(find.text('Redo'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(find.text('6 of 10 left today'), findsOneWidget);
      },
    );

    testWidgets('two-user sign-out resets review quota', (tester) async {
      await pumpApp(
        tester,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviewQuotaRemaining: 0,
          ),
          FakeUser(
            email: 'b@example.com',
            accessToken: 'tok-b',
            reviewQuotaRemaining: 9,
          ),
        ],
        initialRoute: '/ai-reviews',
      );

      expect(
        find.text('No reviews left today. You can ask for more tomorrow.'),
        findsOneWidget,
      );

      // Sign out and sign in as B through the real screens.
      container.read(routerProvider).go('/profile');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      // Hold User B's quota load so User A's quota would leak if not reset.
      final holdBQuota = Completer<void>();
      backend.holdReviewQuota = holdBQuota;

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text('No reviews left today. You can ask for more tomorrow.'),
        findsNothing,
      );

      holdBQuota.complete();
      backend.holdReviewQuota = null;
      await tester.pumpAndSettle();

      expect(
        find.text('No reviews left today. You can ask for more tomorrow.'),
        findsNothing,
      );
      expect(find.text('9 of 10 left today'), findsOneWidget);
    });
  });

  group('Fiber line in Nutrition', () {
    testWidgets(
      'shows plural, singular, and hides when fiber_meal_count is 0',
      (tester) async {
        // 3 of 4 meals -> "Fiber 18 g, from 3 of 4 meals"
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(id: 'm1', name: 'Oats', fiberG: 6.0),
                _mealJson(id: 'm2', name: 'Apple', fiberG: 5.0),
                _mealJson(id: 'm3', name: 'Beans', fiberG: 7.0),
                _mealJson(id: 'm4', name: 'Chicken', fiberG: null),
              ],
            ),
          ],
          initialRoute: '/nutrition',
        );
        expect(find.text('Fiber 18 g, from 3 of 4 meals'), findsOneWidget);

        // 1 of 1 meal -> singular "Fiber 6.5 g, from 1 of 1 meal"
        final user = backend.usersByEmail['a@example.com']!;
        user.meals
          ..clear()
          ..add(_mealJson(id: 'm1', name: 'Oats', fiberG: 6.5));
        unawaited(
          container.read(nutritionDayControllerProvider.notifier).refresh(),
        );
        await tester.pumpAndSettle();
        expect(find.text('Fiber 6.5 g, from 1 of 1 meal'), findsOneWidget);

        // 0 of 1 meal -> hidden
        user.meals
          ..clear()
          ..add(_mealJson(id: 'm1', name: 'Chicken', fiberG: null));
        unawaited(
          container.read(nutritionDayControllerProvider.notifier).refresh(),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Fiber'), findsNothing);

        // Missing meal_count / fiber_meal_count fields -> hidden
        final missingCounts = MealConsumed.fromJson({
          'calories': 400,
          'protein_g': 30.0,
          'carbs_g': 40.0,
          'fat_g': 12.0,
          'fiber_g': 18.0,
        });
        expect(formatFiberSummaryLine(missingCounts), isNull);
      },
    );
  });

  group('Step goal on Profile and Progress steps chart', () {
    testWidgets(
      'row shows with no targets, validates, keeps dialog open on error, saves only step_goal, removes goal, and updates steps chart',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {'onboarding_completed': true, 'step_goal': null},
              steps: [
                {
                  'id': 's1',
                  'user_id': 'a@example.com',
                  'step_count': 8000,
                  'date': '2026-12-21',
                  'created_at': '2026-12-21T20:00:00Z',
                  'updated_at': '2026-12-21T20:00:00Z',
                },
              ],
            ),
          ],
          initialRoute: '/profile',
        );

        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('Step goal'), findsOneWidget);
        expect(find.text('No step goal'), findsOneWidget);

        // Open dialog
        await tester.tap(find.byTooltip('Edit step goal'));
        await tester.pumpAndSettle();

        // Invalid: 0
        await tester.enterText(find.byType(TextField), '0');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a step goal from 1 to 100,000.'),
          findsOneWidget,
        );
        expect(backend.profileUpdateBodies, isEmpty);

        // Server failure keeps dialog open with typed value
        backend.failProfileUpdate = true;
        await tester.enterText(find.byType(TextField), '12,000');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('12,000'), findsOneWidget);

        // Save succeeds -> sends only step_goal, never calls calculate-plan
        backend.failProfileUpdate = false;
        backend.profileUpdateBodies.clear();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(backend.profileUpdateBodies, [
          {'step_goal': 12000},
        ]);
        expect(backend.calculatePlanCallCount, 0);
        expect(find.text('12,000 steps'), findsOneWidget);

        // Progress steps chart shows the new goal
        container.read(routerProvider).go('/progress');
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedButton<ProgressTab>),
            matching: find.text('Workouts'),
          ),
        );
        await tester.pumpAndSettle();
        final stepsLegend = find.text('goal 12,000');
        await tester.scrollUntilVisible(
          stepsLegend,
          200,
          scrollable: find
              .descendant(
                of:
                    find
                        .byKey(const Key('workouts-steps-cardio-card'))
                        .evaluate()
                        .isEmpty
                    ? find.byType(ProgressScreen)
                    : find.byType(ProgressScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(stepsLegend, findsOneWidget);

        // Remove goal sends null
        container.read(routerProvider).go('/profile');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit step goal'));
        await tester.pumpAndSettle();
        backend.profileUpdateBodies.clear();
        await tester.tap(find.text('Remove goal'));
        await tester.pumpAndSettle();
        expect(backend.profileUpdateBodies, [
          {'step_goal': null},
        ]);
        expect(find.text('No step goal'), findsOneWidget);
      },
    );

    testWidgets(
      'editing step goal prefills plain digits so appending 0 saves 100000',
      (tester) async {
        await pumpApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {'onboarding_completed': true, 'step_goal': 10000},
            ),
          ],
          initialRoute: '/profile',
        );

        expect(find.text('10,000 steps'), findsOneWidget);

        await tester.tap(find.byTooltip('Edit step goal'));
        await tester.pumpAndSettle();

        final fieldFinder = find.byType(TextField);
        final field = tester.widget<TextField>(fieldFinder);
        expect(field.controller?.text, '10000');

        await tester.enterText(fieldFinder, '${field.controller!.text}0');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(backend.profileUpdateBodies, [
          {'step_goal': 100000},
        ]);
        expect(find.text('100,000 steps'), findsOneWidget);
      },
    );
  });
}
