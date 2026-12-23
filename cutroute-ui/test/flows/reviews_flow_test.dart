import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/reviews/review_widgets.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/ai_reviews_hub_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/review_detail_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _reviewJson({
  String id = 'rev-1',
  String type = 'daily_workout',
  String date = '2026-12-14',
  String text =
      'You completed 1 session.\n\nWhat went well\n• Steady squats.\n\nTry next\n• Keep logging.',
  String updatedAt = '2026-12-14T10:00:00Z',
}) => {
  'id': id,
  'review_type': type,
  'date': date,
  'review_text': text,
  'created_at': updatedAt,
  'updated_at': updatedAt,
};

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late InMemoryConsentStore consentStore;
  late ProviderContainer container;
  late DateTime fakeNow;

  Future<void> pumpReviewsApp(
    WidgetTester tester, {
    List<FakeUser>? users,
    DateTime? now,
    bool startWithConsent = false,
    String initialRoute = '/ai-reviews',
  }) async {
    fakeNow = now ?? DateTime(2026, 12, 14, 12, 30);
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

    if (initialRoute != '/workouts') {
      container.read(routerProvider).go(initialRoute);
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'opening AI Reviews from Progress pushes AiReviewsHubScreen with no bottom bar and no mock text',
    (tester) async {
      await pumpReviewsApp(tester, initialRoute: '/today');

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();

      expect(find.byType(AiReviewsHubScreen), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);

      for (final banned in const [
        'Coming soon',
        'Alex',
        'Intelligence',
        'Sleep Quality',
        'Metabolic Rate',
        'elite',
        'Obsidian',
        'insights',
        'coach',
      ]) {
        expect(find.textContaining(banned), findsNothing);
      }
    },
  );

  testWidgets(
    'new person empty state shows only after load succeeds and navigates to Workouts / Nutrition',
    (tester) async {
      await pumpReviewsApp(tester);

      expect(backend.reviewsDaysQueries, [30]);
      expect(
        find.text(
          'No reviews yet. Log a workout or a meal first, then ask for a review here.',
        ),
        findsOneWidget,
      );
      expect(find.text('Go to Workouts'), findsOneWidget);
      expect(find.text('Go to Nutrition'), findsOneWidget);
      expect(
        find.text(
          "Reviews are written by AI (Google's Gemini) from what you logged. They can be wrong.",
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Go to Workouts'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

      container.read(routerProvider).go('/ai-reviews');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Go to Nutrition'));
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
    },
  );

  testWidgets(
    'first use shows Google notice, Not now sends nothing, Continue persists, sign-out & expiry reset it',
    (tester) async {
      await pumpReviewsApp(tester, startWithConsent: false);

      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();

      expect(find.text('Your log is sent to Google'), findsOneWidget);
      expect(
        find.text(
          'To write a review, CutRoute sends what you logged for that day or week '
          '(workouts, meals, cardio, steps, weight, your goal and daily targets) '
          "to Google's Gemini service. Google may keep it, use it to improve its "
          'products, and have people review it. Your private workout notes are never sent.',
        ),
        findsOneWidget,
      );

      // Not now sends nothing.
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies, isEmpty);
      expect(await consentStore.hasAccepted(), isFalse);

      // Tap again -> Continue sends request and opens detail screen.
      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(backend.reviewCreateBodies, [
        {'review_type': 'daily_workout', 'date': '2026-12-14', 'redo': false},
      ]);
      expect(await consentStore.hasAccepted(), isTrue);
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      // Back to tab -> second request (meals) does NOT show the notice.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text("Review today's meals"));
      await tester.pumpAndSettle();
      expect(find.text('Your log is sent to Google'), findsNothing);
      expect(backend.reviewCreateBodies, hasLength(2));
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      // Sign out via Profile clears consent so next sign-in sees notice again.
      await tester.pageBack();
      await tester.pumpAndSettle();
      container.read(routerProvider).go('/profile');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(await consentStore.hasAccepted(), isFalse);

      // Sign back in as user A -> notice appears again.
      container.read(routerProvider).go('/signin');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'pass1234');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      container.read(routerProvider).go('/ai-reviews');
      await tester.pumpAndSettle();

      // Test with weekly row when workout & meal are already in list.
      await tester.tap(find.text('Review this week'));
      await tester.pumpAndSettle();
      expect(find.text('Your log is sent to Google'), findsOneWidget);

      // Session expiry also clears consent.
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(await consentStore.hasAccepted(), isTrue);
      container
          .read(authControllerProvider.notifier)
          .handleSignedOut(sessionExpired: true);
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(await consentStore.hasAccepted(), isFalse);
    },
  );

  testWidgets(
    'each row sends right type and phone day; existing today review opens without request; double tap sends one request',
    (tester) async {
      final holdCreate = Completer<void>();
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        now: DateTime(2026, 12, 14, 23, 15),
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-existing-workout',
                type: 'daily_workout',
                date: '2026-12-14',
                text: 'Existing workout review.',
              ),
            ],
          ),
        ],
      );

      // Workout row already exists for today -> shows "Ready. Tap to read it."
      expect(find.text('Ready. Tap to read it.'), findsOneWidget);
      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies, isEmpty);
      expect(find.byType(ReviewDetailScreen), findsOneWidget);
      expect(find.text('Existing workout review.'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Double tap "Review today's meals" while held -> spinner, "Writing your review...", rows off, only 1 request.
      backend.holdReviewCreate = holdCreate;
      await tester.tap(find.text("Review today's meals"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.tap(find.text("Review today's meals"));
      await tester.tap(find.text('Review this week'));
      await tester.pump();

      expect(backend.reviewCreateBodies, [
        {'review_type': 'daily_meal', 'date': '2026-12-14', 'redo': false},
      ]);
      expect(
        find.text('Writing your review. This can take up to 20 seconds.'),
        findsOneWidget,
      );

      holdCreate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Weekly row sends 'weekly' and '2026-12-14'.
      backend.holdReviewCreate = null;
      await tester.tap(find.text('Review this week'));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies.last, {
        'review_type': 'weekly',
        'date': '2026-12-14',
        'redo': false,
      });
    },
  );

  testWidgets(
    'all failure modes: 422 notice, 429, 503 with retry, offline, timeout reloads list, failed list load, failed refresh keeps list',
    (tester) async {
      await pumpReviewsApp(tester, startWithConsent: true);

      // 422: plain notice (not ErrorBanner), no Try again, cleared on next tap and on tab entry.
      backend.reviewCreateStatus = 422;
      backend.reviewCreateErrorDetail =
          'No workouts logged today. Log one, then come back for a review.';
      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No workouts logged today. Log one, then come back for a review.',
        ),
        findsOneWidget,
      );
      expect(find.byType(ReviewActionFailureBox), findsOneWidget);
      expect(find.byType(ReviewNoticeBox), findsOneWidget);
      expect(find.byType(ErrorBanner), findsNothing);
      expect(find.text('Try again'), findsNothing);

      // 429: server message without Try again; clears previous 422 notice first.
      backend.reviewCreateStatus = 429;
      backend.reviewCreateErrorDetail =
          "You've used today's 10 reviews. You can ask for more tomorrow.";
      await tester.tap(find.text("Review today's meals"));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No workouts logged today. Log one, then come back for a review.',
        ),
        findsNothing,
      );
      expect(
        find.text(
          "You've used today's 10 reviews. You can ask for more tomorrow.",
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);

      // Leaving and re-entering clears the 429/422 notice too.
      container.read(routerProvider).go('/progress');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "You've used today's 10 reviews. You can ask for more tomorrow.",
        ),
        findsNothing,
      );

      // 503: friendly message with Try again, retrying succeeds.
      backend.reviewCreateStatus = 503;
      backend.reviewCreateErrorDetail = 'internal stack';
      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Reviews aren't available right now. Please try again later.",
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);

      backend.reviewCreateStatus = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Offline on create: offline message with Try again.
      backend.failReviewCreateOffline = true;
      await tester.tap(find.text("Review today's meals"));
      await tester.pumpAndSettle();
      expect(
        find.text('No connection. Check your internet and try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      backend.failReviewCreateOffline = false;

      // Timeout on create: shows timeout message with Try again AND reloads list (showing finished review).
      backend.failReviewCreateTimeout = true;
      // Simulate that server actually finished saving the meal review before client timed out.
      backend.usersByEmail['a@example.com']!.reviews.add(
        _reviewJson(
          id: 'rev-server-finished',
          type: 'daily_meal',
          date: '2026-12-14',
          text: 'Server finished saving meal review.',
        ),
      );
      final listCallsBeforeTimeout = backend.reviewsDaysQueries.length;
      await tester.tap(find.text("Review today's meals"));
      await tester.pumpAndSettle();
      expect(
        find.text('That took too long. Check your connection and try again.'),
        findsOneWidget,
      );
      expect(
        backend.reviewsDaysQueries.length,
        greaterThan(listCallsBeforeTimeout),
      );
      expect(find.text('Meal review'), findsOneWidget);
      backend.failReviewCreateTimeout = false;

      // Failed refresh keeps the old list and shows ErrorBanner with Try again.
      backend.failReviewsGet = true;
      container.read(routerProvider).go('/progress');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();
      expect(find.text('Meal review'), findsOneWidget);
      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      backend.failReviewsGet = false;
    },
  );

  testWidgets(
    'failed initial list load shows ErrorBanner with Try again while three rows keep working',
    (tester) async {
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        initialRoute: '/workouts',
      );
      backend.failReviewsGet = true;

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();

      // Empty state must NOT show on failed load.
      expect(
        find.text(
          'No reviews yet. Log a workout or a meal first, then ask for a review here.',
        ),
        findsNothing,
      );
      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      // The three rows keep working even when list load failed.
      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);
    },
  );

  testWidgets(
    'direct /ai-reviews/review without extra redirects to /ai-reviews',
    (tester) async {
      await pumpReviewsApp(tester, initialRoute: '/ai-reviews/review');
      expect(find.byType(AiReviewsHubScreen), findsOneWidget);
    },
  );

  testWidgets(
    'detail screen shows Written by AI, local Written day without exact time, headings, disclaimer, and Redo flows',
    (tester) async {
      final holdRedo = Completer<void>();
      final yesterdayUtc = DateTime(
        2026,
        12,
        13,
        12,
        0,
      ).toUtc().toIso8601String();
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        now: DateTime(2026, 12, 14, 15, 0),
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-w',
                type: 'weekly',
                date: '2026-12-11',
                text:
                    'Original weekly summary.\n\nWhat went well\n• Trained 3 days.\n\nTry next\n• Keep steps steady.',
                updatedAt: yesterdayUtc,
              ),
            ],
          ),
        ],
      );

      expect(find.text('Weekly review'), findsOneWidget);
      expect(find.text('7 days to Friday 11 December'), findsOneWidget);

      await tester.tap(find.text('Weekly review'));
      await tester.pumpAndSettle();

      expect(find.byType(ReviewDetailScreen), findsOneWidget);
      expect(find.text('Written by AI'), findsOneWidget);
      expect(find.text('Written yesterday'), findsOneWidget);
      expect(find.textContaining('18:30'), findsNothing);
      expect(find.text('Original weekly summary.'), findsOneWidget);
      expect(find.text('What went well'), findsOneWidget);
      expect(find.text('Try next'), findsOneWidget);
      expect(
        find.text('This review can be wrong. It is not medical advice.'),
        findsOneWidget,
      );

      // Tap Redo -> confirm dialog -> Cancel sends nothing.
      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      expect(find.text('Write this review again?'), findsOneWidget);
      expect(find.text('The new review replaces this one.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies, isEmpty);

      // Redo fails with 503 -> keeps old text and shows 503 message with Try again.
      backend.reviewCreateStatus = 503;
      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
      await tester.pumpAndSettle();
      expect(find.text('Original weekly summary.'), findsOneWidget);
      expect(
        find.text(
          "Reviews aren't available right now. Please try again later.",
        ),
        findsOneWidget,
      );

      // Retry Redo -> succeeds and replaces text here and in the list.
      backend.reviewCreateStatus = null;
      backend.reviewTextBuilder = (_, _, redo) =>
          'Fresh weekly summary.\n\nWhat went well\n• Hit every session.';
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Fresh weekly summary.'), findsOneWidget);
      expect(find.text('Original weekly summary.'), findsNothing);
      expect(find.text('Written today'), findsOneWidget);

      // Leave while another Redo is running -> Back works immediately, late answer updates list and touches nothing else.
      backend.holdReviewCreate = holdRedo;
      backend.reviewTextBuilder = (_, _, _) => 'Late background redo.';
      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
      await tester.pump();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(AiReviewsHubScreen), findsOneWidget);

      holdRedo.complete();
      await tester.pumpAndSettle();
      // Still on AiReviewsHubScreen (not pulled back to detail), and list updated!
      expect(find.byType(AiReviewsHubScreen), findsOneWidget);
      expect(find.text('Late background redo.'), findsOneWidget);
    },
  );

  testWidgets(
    'leaving the tab while writing does not pull the user back and finished review is in list on return',
    (tester) async {
      final holdCreate = Completer<void>();
      await pumpReviewsApp(tester, startWithConsent: true);
      backend.holdReviewCreate = holdCreate;

      await tester.tap(find.text("Review today's workout"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(
        find.text('Writing your review. This can take up to 20 seconds.'),
        findsOneWidget,
      );

      // Switch to Workouts tab while request is in flight.
      container.read(routerProvider).go('/workouts');
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

      // Request finishes while on Workouts tab -> must NOT pull user to ReviewDetailScreen.
      holdCreate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      expect(find.byType(ReviewDetailScreen), findsNothing);

      // Return to AI Reviews -> review is in the list and row says Ready.
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();
      expect(find.byType(AiReviewsHubScreen), findsOneWidget);
      expect(find.text('Workout review'), findsOneWidget);
      expect(find.text('Ready. Tap to read it.'), findsOneWidget);
    },
  );

  testWidgets(
    'midnight rollover updates day labels and reloads list on resume',
    (tester) async {
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        now: DateTime(2026, 12, 14, 23, 55),
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-1',
                type: 'daily_workout',
                date: '2026-12-14',
                text: 'Monday workout.',
              ),
            ],
          ),
        ],
      );

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Ready. Tap to read it.'), findsOneWidget);

      // Cross midnight and resume.
      fakeNow = DateTime(2026, 12, 15, 0, 5);
      backend.serverTodayOverride = fakeNow;
      final queriesBefore = backend.reviewsDaysQueries.length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(backend.reviewsDaysQueries.length, greaterThan(queriesBefore));
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Ready. Tap to read it.'), findsNothing);
    },
  );

  testWidgets(
    'two-user isolation: signing out while a review request is held drops late answer for next user',
    (tester) async {
      final holdCreate = Completer<void>();
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        users: [
          FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
          FakeUser(
            email: 'b@example.com',
            accessToken: 'tok-b',
            reviews: [
              _reviewJson(
                id: 'rev-b',
                type: 'daily_meal',
                date: '2026-12-14',
                text: 'User B own meal review.',
              ),
            ],
          ),
        ],
      );

      // User A starts a workout review (held open).
      backend.holdReviewCreate = holdCreate;
      backend.reviewTextBuilder = (_, _, _) => 'USER_A_SECRET_REVIEW';
      await tester.tap(find.text("Review today's workout"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(backend.reviewCreateBodies, hasLength(1));

      // User A signs out while request is held.
      container.read(routerProvider).go('/workouts');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      // User B signs in.
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();

      // Resolve User A's held request now!
      holdCreate.complete();
      await tester.pumpAndSettle();

      expect(find.text('User B own meal review.'), findsOneWidget);
      expect(find.text('USER_A_SECRET_REVIEW'), findsNothing);
      expect(find.byType(ReviewDetailScreen), findsNothing);
    },
  );

  testWidgets(
    'two-user isolation: signing out clears A reviews from list while B load is held and after B load fails',
    (tester) async {
      final holdBList = Completer<void>();
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-a-1',
                type: 'daily_workout',
                date: '2026-12-14',
                text: 'USER_A_LIST_REVIEW',
              ),
            ],
          ),
          FakeUser(
            email: 'b@example.com',
            accessToken: 'tok-b',
            reviews: [
              _reviewJson(
                id: 'rev-b-1',
                type: 'daily_meal',
                date: '2026-12-14',
                text: 'User B own meal review.',
              ),
            ],
          ),
        ],
      );

      expect(find.text('USER_A_LIST_REVIEW'), findsOneWidget);

      // User A signs out.
      container.read(routerProvider).go('/workouts');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      // Hold and fail User B's initial reviews load.
      backend.holdReviewsGet = holdBList;
      backend.failReviewsGet = true;

      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // While User B's list is still loading, none of User A's reviews appear.
      expect(find.text('USER_A_LIST_REVIEW'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // After User B's list load fails, none of User A's reviews appear.
      holdBList.complete();
      await tester.pumpAndSettle();

      expect(find.text('USER_A_LIST_REVIEW'), findsNothing);
      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      // Retrying succeeds and shows User B's review.
      backend.holdReviewsGet = null;
      backend.failReviewsGet = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('User B own meal review.'), findsOneWidget);
      expect(find.text('USER_A_LIST_REVIEW'), findsNothing);
    },
  );

  testWidgets(
    'Redo checks Google consent before confirm dialog; Not now sends nothing; Continue then Redo sends once; Try again checks missing consent',
    (tester) async {
      await pumpReviewsApp(
        tester,
        startWithConsent: false,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-past',
                type: 'daily_workout',
                date: '2026-12-13',
                text: 'Past workout summary.',
              ),
            ],
          ),
        ],
      );

      // Open past review through the real router without consent.
      await tester.tap(find.text('Workout review'));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      // Tap Redo -> Google notice first, NOT confirm dialog; Not now -> no request, text unchanged.
      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      expect(find.text('Your log is sent to Google'), findsOneWidget);
      expect(find.text('Write this review again?'), findsNothing);

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies, isEmpty);
      expect(find.text('Past workout summary.'), findsOneWidget);
      expect(await consentStore.hasAccepted(), isFalse);

      // Tap Redo -> Continue -> Write this review again? -> Redo -> one request.
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      expect(find.text('Your log is sent to Google'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Write this review again?'), findsOneWidget);
      backend.reviewTextBuilder = (_, _, _) => 'Updated past workout summary.';
      await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
      await tester.pumpAndSettle();

      expect(backend.reviewCreateBodies, [
        {'review_type': 'daily_workout', 'date': '2026-12-13', 'redo': true},
      ]);
      expect(find.text('Updated past workout summary.'), findsOneWidget);
      expect(await consentStore.hasAccepted(), isTrue);

      // Failed redo -> Try again checks consent if consent became missing.
      backend.reviewCreateStatus = 503;
      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      expect(backend.reviewCreateBodies, hasLength(2));

      await consentStore.clear();
      backend.reviewCreateStatus = null;
      backend.reviewTextBuilder = (_, _, _) => 'Retried after consent.';
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Your log is sent to Google'), findsOneWidget);
      expect(backend.reviewCreateBodies, hasLength(2));

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies, hasLength(2));

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(backend.reviewCreateBodies, hasLength(3));
      expect(find.text('Retried after consent.'), findsOneWidget);
    },
  );

  testWidgets(
    'create during a held list load drops stale answer, reloads, and clears loading flags',
    (tester) async {
      final holdInitialLoad = Completer<void>();
      final holdReload = Completer<void>();

      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        initialRoute: '/workouts',
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-old',
                type: 'daily_meal',
                date: '2026-12-13',
                text: 'Older meal review.',
              ),
            ],
          ),
        ],
      );

      // Start initial load held with stale snapshot [rev-old].
      backend.holdReviewsGet = holdInitialLoad;
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(container.read(reviewsControllerProvider).isLoading, isTrue);

      // Next list load (triggered after create) will wait on holdReload.
      backend.holdReviewsGet = holdReload;
      backend.reviewTextBuilder = (_, _, _) => 'Brand new workout review.';

      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);
      expect(find.text('Brand new workout review.'), findsOneWidget);

      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Brand new workout review.'), findsOneWidget);

      // Resolve slow initial load FIRST -> must be dropped, must NOT wipe the new review!
      holdInitialLoad.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Brand new workout review.'), findsOneWidget);

      // Resolve reload -> both reviews shown and all loading flags off.
      holdReload.complete();
      await tester.pumpAndSettle();
      expect(find.text('Brand new workout review.'), findsOneWidget);
      expect(find.text('Older meal review.'), findsOneWidget);
      final finalState = container.read(reviewsControllerProvider);
      expect(finalState.isLoading, isFalse);
      expect(finalState.isRefreshing, isFalse);
    },
  );

  testWidgets(
    'redo during a held refresh drops stale answer, reloads, and clears loading flags',
    (tester) async {
      final holdRefresh = Completer<void>();
      final holdReload = Completer<void>();

      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-w',
                type: 'weekly',
                date: '2026-12-11',
                text: 'Original weekly text.',
              ),
            ],
          ),
        ],
      );

      // Switch to Progress and back with a held refresh so refresh has stale snapshot.
      container.read(routerProvider).go('/progress');
      await tester.pumpAndSettle();
      backend.holdReviewsGet = holdRefresh;
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(container.read(reviewsControllerProvider).isRefreshing, isTrue);

      // Open the review while refresh is still held.
      await tester.tap(find.text('Weekly review'));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      // Next load triggered after redo waits on holdReload.
      backend.holdReviewsGet = holdReload;
      backend.reviewTextBuilder = (_, _, _) => 'Freshly redone weekly text.';
      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
      await tester.pumpAndSettle();
      expect(find.text('Freshly redone weekly text.'), findsOneWidget);

      // Stale refresh finishes first -> must be dropped, must NOT revert text!
      holdRefresh.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Freshly redone weekly text.'), findsOneWidget);
      expect(find.text('Original weekly text.'), findsNothing);

      // Reload finishes -> updated text remains and loading flags are off.
      holdReload.complete();
      await tester.pumpAndSettle();
      expect(find.text('Freshly redone weekly text.'), findsOneWidget);
      final finalState = container.read(reviewsControllerProvider);
      expect(finalState.isLoading, isFalse);
      expect(finalState.isRefreshing, isFalse);
    },
  );

  testWidgets(
    'create after a failed load shows only the new review without error, loads older ones, and keeps loading flags off',
    (tester) async {
      final holdReload = Completer<void>();

      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        initialRoute: '/workouts',
      );
      backend.failReviewsGet = true;
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('AI reviews'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(container.read(reviewsControllerProvider).reviews, isNull);

      // Server actually has an older review and will succeed on reload.
      backend.failReviewsGet = false;
      backend.holdReviewsGet = holdReload;
      backend.usersByEmail['a@example.com']!.reviews.add(
        _reviewJson(
          id: 'rev-older',
          type: 'daily_meal',
          date: '2026-12-12',
          text: 'Earlier meal review.',
        ),
      );
      backend.reviewTextBuilder = (_, _, _) => 'New workout review after fail.';

      await tester.tap(find.text("Review today's workout"));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewDetailScreen), findsOneWidget);

      // Go back while reload is still held -> sees only the new review and NO error banner!
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('New workout review after fail.'), findsOneWidget);
      expect(find.byType(ErrorBanner), findsNothing);
      final midState = container.read(reviewsControllerProvider);
      expect(midState.reviews, hasLength(1));
      expect(midState.loadError, isNull);
      expect(midState.refreshError, isNull);
      expect(midState.isLoading, isFalse);

      // Reload completes -> both reviews visible and all loading flags off.
      holdReload.complete();
      await tester.pumpAndSettle();
      expect(find.text('New workout review after fail.'), findsOneWidget);
      expect(find.text('Earlier meal review.'), findsOneWidget);
      final finalState = container.read(reviewsControllerProvider);
      expect(finalState.isLoading, isFalse);
      expect(finalState.isRefreshing, isFalse);
      expect(finalState.loadError, isNull);
      expect(finalState.refreshError, isNull);
    },
  );

  testWidgets(
    'Redo uses secondary button variant, primary confirm button, and shared 422 notice box',
    (tester) async {
      await pumpReviewsApp(
        tester,
        startWithConsent: true,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            reviews: [
              _reviewJson(
                id: 'rev-1',
                type: 'daily_workout',
                date: '2026-12-14',
                text: 'Today workout summary.',
              ),
            ],
          ),
        ],
      );

      await tester.tap(find.text('Workout review'));
      await tester.pumpAndSettle();

      final redoButton = tester.widget<KineticButton>(
        find.widgetWithText(KineticButton, 'Redo'),
      );
      expect(redoButton.variant, KineticButtonVariant.secondary);

      await tester.ensureVisible(find.text('Redo'));
      await tester.tap(find.text('Redo'));
      await tester.pumpAndSettle();

      final dialogRedo = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Redo'),
      );
      final style = dialogRedo.style!;
      expect(style.backgroundColor!.resolve({}), OrangeColors.accent);
      expect(style.foregroundColor!.resolve({}), OrangeColors.onAccent);

      backend.reviewCreateStatus = 422;
      backend.reviewCreateErrorDetail =
          'No workouts logged today. Log one, then come back for a review.';
      await tester.tap(find.widgetWithText(ElevatedButton, 'Redo'));
      await tester.pumpAndSettle();

      // Shared notice box matches hub screen (info icon + message, no ErrorBanner, no Try again).
      expect(
        find.text(
          'No workouts logged today. Log one, then come back for a review.',
        ),
        findsOneWidget,
      );
      expect(find.byType(ReviewActionFailureBox), findsOneWidget);
      expect(find.byType(ReviewNoticeBox), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
      expect(find.byType(ErrorBanner), findsNothing);
      expect(find.text('Try again'), findsNothing);
    },
  );
}
