import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/cardio_session_form_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _sessionJson({
  required String id,
  String? activityType = 'running',
  String? intensity = 'moderate',
  int durationMinutes = 30,
  int? caloriesBurned,
  double? distanceKm,
  String date = '2026-12-14',
  String createdAt = '2026-12-14T08:00:00Z',
}) => {
  'id': id,
  'user_id': 'a@example.com',
  'activity_type': activityType,
  'intensity': intensity,
  'duration_minutes': durationMinutes,
  'calories_burned': caloriesBurned,
  'distance_km': distanceKm,
  'date': date,
  'created_at': createdAt,
  'updated_at': createdAt,
};

Map<String, dynamic> _stepJson({
  required String id,
  required String date,
  required int stepCount,
}) => {
  'id': id,
  'user_id': 'a@example.com',
  'step_count': stepCount,
  'date': date,
  'created_at': '${date}T12:00:00Z',
  'updated_at': '${date}T12:00:00Z',
};

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late ProviderContainer container;
  late DateTime fakeNow;

  Future<void> pumpCardioApp(
    WidgetTester tester, {
    List<FakeUser>? users,
    DateTime? now,
    String initialRoute = '/cardio',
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
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        cardioClockProvider.overrideWithValue(() => fakeNow),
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
      backend.cardioStepsDaysQueries.clear();
      backend.cardioSessionsDaysQueries.clear();
      container.read(routerProvider).go(initialRoute);
      await tester.pumpAndSettle();
    }
  }

  group('Cardio tab: steps, 7-day view, calories, recent sessions', () {
    testWidgets(
      'empty state shows honest messages, asks for 8 & 31 days, and omits calories line',
      (tester) async {
        await pumpCardioApp(tester);

        expect(backend.cardioStepsDaysQueries, [8]);
        expect(backend.cardioSessionsDaysQueries, [31]);
        expect(find.text('Cardio'), findsWidgets);
        expect(find.text('No steps typed in for today.'), findsOneWidget);
        expect(find.text('Add steps'), findsOneWidget);
        expect(find.text('No sessions in these 7 days.'), findsOneWidget);
        expect(find.text('No steps typed in.'), findsOneWidget);
        expect(find.text('None'), findsNWidgets(7));
        expect(find.text('0 min'), findsNothing);
        expect(find.text('Not typed in'), findsNWidgets(7));
        expect(find.textContaining('Calories burned:'), findsNothing);
        expect(
          find.text('No sessions in the last 30 days. Log your first one.'),
          findsOneWidget,
        );
        expect(find.text('Log a session'), findsOneWidget);
      },
    );

    testWidgets(
      'steps today and tapping a 7-day cell opens sheet, validates, handles errors, blocks dismiss while saving, and updates',
      (tester) async {
        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              steps: [_stepJson(id: 'st-1', date: '2026-12-10', stepCount: 0)],
            ),
          ],
        );

        // 0 steps is distinct from Not typed in
        expect(find.text('0 steps'), findsOneWidget);
        expect(find.text('Not typed in'), findsNWidgets(6));
        expect(find.text('0 steps over 1 day'), findsOneWidget);

        // Add steps for today
        await tester.tap(find.text('Add steps'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            "Type the number from your phone or watch. CutRoute doesn't read it for you.",
          ),
          findsOneWidget,
        );

        // Invalid submission shows message and focuses field
        await tester.enterText(find.byType(TextField).last, '100001');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Enter steps from 0 to 100,000.'), findsOneWidget);
        expect(FocusManager.instance.primaryFocus?.context?.widget, isNotNull);

        // Failure keeps sheet open with typed number (comma-formatted thousands accepted)
        await tester.enterText(find.byType(TextField).last, '8,42');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Enter steps from 0 to 100,000.'), findsOneWidget);
        expect(backend.stepsSaveBodies, isEmpty);

        backend.failStepsSave = true;
        await tester.enterText(find.byType(TextField).last, '8,420');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('8,420'), findsOneWidget);
        expect(
          find.text(
            'Something went wrong on our side. Please try again in a moment.',
          ),
          findsOneWidget,
        );

        // While saving, sheet cannot be dismissed by tapping scrim or dragging down
        backend.failStepsSave = false;
        final holdSave = Completer<void>();
        backend.holdStepsSave = holdSave;
        await tester.tap(find.text('Save'));
        await tester.pump();

        // Tap outside sheet (scrim) while saving -> sheet stays open
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        expect(
          find.text(
            "Type the number from your phone or watch. CutRoute doesn't read it for you.",
          ),
          findsOneWidget,
        );

        // Drag sheet down while saving -> sheet stays open
        await tester.drag(find.text('Steps for today'), const Offset(0, 400));
        await tester.pump();
        expect(find.text('Steps for today'), findsOneWidget);

        holdSave.complete();
        await tester.pumpAndSettle();
        expect(find.text('8,420 steps'), findsAtLeastNWidgets(1));
        expect(find.text('Change'), findsOneWidget);
        expect(find.text('8,420 steps over 2 days'), findsOneWidget);

        // Tap yesterday in Last 7 days (2026-12-13) -> opens sheet for yesterday
        await tester.tap(find.byKey(const Key('week-day-2026-12-13')));
        await tester.pumpAndSettle();
        expect(find.text('Steps for yesterday'), findsOneWidget);
        Navigator.of(tester.element(find.text('Steps for yesterday'))).pop();
        await tester.pumpAndSettle();

        // Tap a past day in Last 7 days (2026-12-08) -> opens sheet for Tuesday 8 December
        await tester.tap(find.byKey(const Key('week-day-2026-12-08')));
        await tester.pumpAndSettle();
        expect(find.text('Steps for Tuesday 8 December'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, '5000');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('13,420 steps over 3 days'), findsOneWidget);

        // Change today's steps replaces today's value
        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, '9000');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('14,000 steps over 3 days'), findsOneWidget);
      },
    );

    testWidgets(
      '7-day totals, calories line, timezone window cut, legacy null rows, and delete with 404/error',
      (tester) async {
        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              cardioSessions: [
                // Future relative to phone clock (e.g. server ahead) -> cut out
                _sessionJson(
                  id: 's-future',
                  activityType: 'running',
                  intensity: 'high',
                  durationMinutes: 99,
                  caloriesBurned: 999,
                  date: '2026-12-15',
                ),
                // 3 days in 7-day window totaling 90 min in 3 sessions, 420 kcal from 2 sessions
                _sessionJson(
                  id: 's-1',
                  activityType: 'running',
                  intensity: 'high',
                  durationMinutes: 30,
                  caloriesBurned: 280,
                  distanceKm: 5.25,
                  date: '2026-12-14',
                  createdAt: '2026-12-14T10:00:00Z',
                ),
                _sessionJson(
                  id: 's-2',
                  activityType: 'walking',
                  intensity: 'low',
                  durationMinutes: 40,
                  caloriesBurned: null,
                  distanceKm: null,
                  date: '2026-12-12',
                  createdAt: '2026-12-12T10:00:00Z',
                ),
                _sessionJson(
                  id: 's-3',
                  activityType: null,
                  intensity: null,
                  durationMinutes: 20,
                  caloriesBurned: 140,
                  distanceKm: null,
                  date: '2026-12-08',
                  createdAt: '2026-12-08T10:00:00Z',
                ),
                // 10 days ago: in 30-day recent list, NOT in 7-day summary
                _sessionJson(
                  id: 's-old-10',
                  activityType: 'cycling',
                  intensity: 'moderate',
                  durationMinutes: 50,
                  caloriesBurned: 400,
                  date: '2026-12-04',
                  createdAt: '2026-12-04T10:00:00Z',
                ),
                // 35 days ago: excluded from 30-day list too
                _sessionJson(
                  id: 's-too-old',
                  activityType: 'swimming',
                  intensity: 'low',
                  durationMinutes: 25,
                  date: '2026-11-09',
                ),
              ],
              steps: [
                _stepJson(id: 'st-8', date: '2026-12-08', stepCount: 8420),
                _stepJson(id: 'st-9', date: '2026-12-09', stepCount: 5890),
                _stepJson(id: 'st-11', date: '2026-12-11', stepCount: 4000),
                _stepJson(id: 'st-14', date: '2026-12-14', stepCount: 6000),
              ],
            ),
          ],
        );

        expect(find.text('90 minutes in 3 sessions'), findsOneWidget);
        expect(find.text('24,310 steps over 4 days'), findsOneWidget);
        expect(
          find.text(
            "Calories burned: 420 kcal (from the 2 sessions where you entered them). This doesn't change your food allowance.",
          ),
          findsOneWidget,
        );

        // Recent sessions: newest first, legacy null renders as "Other, 20 min" with no intensity
        expect(find.text('Running, 30 min'), findsOneWidget);
        expect(find.text('Today · High · 5.25 km · 280 kcal'), findsOneWidget);
        expect(find.text('Other, 20 min'), findsOneWidget);
        expect(find.text('Tuesday 8 December · 140 kcal'), findsOneWidget);
        expect(find.text('Cycling, 50 min'), findsOneWidget);
        expect(find.text('Swimming, 25 min'), findsNothing);
        expect(find.text('99 min'), findsNothing);

        // Delete failure keeps row and shows error
        backend.failCardioDelete = true;
        await tester.ensureVisible(find.byTooltip('Delete Cycling session'));
        await tester.tap(find.byTooltip('Delete Cycling session'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Cycling session?'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Cycling, 50 min'), findsOneWidget);
        expect(
          find.text(
            'Something went wrong on our side. Please try again in a moment.',
          ),
          findsOneWidget,
        );

        // Delete 404 (already deleted on server) refreshes quietly
        backend.failCardioDelete = false;
        backend.usersByEmail['a@example.com']!.cardioSessions.removeWhere(
          (s) => s['id'] == 's-old-10',
        );
        await tester.tap(find.byTooltip('Delete Cycling session'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Cycling, 50 min'), findsNothing);
      },
    );

    testWidgets(
      'steps and sessions fail separately with Try again, and failed refresh keeping old data shows Try again',
      (tester) async {
        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              cardioSessions: [
                _sessionJson(id: 's1', durationMinutes: 25, date: '2026-12-14'),
              ],
              steps: [
                _stepJson(id: 'st1', date: '2026-12-14', stepCount: 4200),
              ],
            ),
          ],
        );

        // Fail steps refresh while keeping old steps and sessions working
        backend.failStepsGet = true;
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cardio'));
        await tester.pumpAndSettle();

        expect(find.text('4,200 steps'), findsAtLeastNWidgets(1));
        expect(find.text('Running, 25 min'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);

        // Recover steps via Try again, then fail sessions refresh
        backend.failStepsGet = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsNothing);

        backend.failCardioSessionsGet = true;
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cardio'));
        await tester.pumpAndSettle();
        expect(find.text('Running, 25 min'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);

        backend.failCardioSessionsGet = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsNothing);
      },
    );

    testWidgets(
      'midnight rollover and resume update Today and drop stale answers for old day',
      (tester) async {
        await pumpCardioApp(
          tester,
          now: DateTime(2026, 12, 14, 23, 59, 59, 900),
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              steps: [
                _stepJson(id: 'st-14', date: '2026-12-14', stepCount: 5500),
              ],
            ),
          ],
        );
        expect(find.text('5,500 steps'), findsAtLeastNWidgets(1));

        // Pull to refresh reloads both steps and sessions
        final stepsCallsBefore = backend.cardioStepsDaysQueries.length;
        final sessCallsBefore = backend.cardioSessionsDaysQueries.length;
        await tester.fling(
          find.text('Steps today'),
          const Offset(0, 300),
          1000,
        );
        await tester.pumpAndSettle();
        expect(
          backend.cardioStepsDaysQueries.length,
          greaterThan(stepsCallsBefore),
        );
        expect(
          backend.cardioSessionsDaysQueries.length,
          greaterThan(sessCallsBefore),
        );

        // Advance clock past midnight and trigger lifecycle resume
        fakeNow = DateTime(2026, 12, 15, 0, 1);
        backend.serverTodayOverride = fakeNow;
        final holdOldSteps = Completer<void>();
        backend.holdStepsGet = holdOldSteps;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        // Switch day again while old request is pending -> old answer dropped
        fakeNow = DateTime(2026, 12, 16, 8, 0);
        backend.serverTodayOverride = fakeNow;
        backend.holdStepsGet = null;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        holdOldSteps.complete();
        await tester.pumpAndSettle();
        expect(find.text('No steps typed in for today.'), findsOneWidget);
      },
    );
  });

  group('Session form & lost-answer reconciliation & sign-out', () {
    testWidgets(
      'validates choices & fields, focuses first invalid field, sends null for blank optionals, prevents double submit',
      (tester) async {
        await pumpCardioApp(tester);

        await tester.tap(find.text('Log a session'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioSessionFormScreen), findsOneWidget);

        // Nothing preselected -> saving shows both choice messages
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(find.text('Choose an activity.'), findsOneWidget);
        expect(find.text('Choose an intensity.'), findsOneWidget);
        expect(find.text('Enter minutes from 1 to 600.'), findsOneWidget);

        // Pick activity & intensity, leave minutes invalid -> focuses Minutes field
        await tester.ensureVisible(find.text('Cycling'));
        await tester.tap(find.text('Cycling'));
        await tester.ensureVisible(find.text('Moderate'));
        await tester.tap(find.text('Moderate'));
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.context
                  ?.findAncestorWidgetOfExactType<TextField>() !=
              null,
          isTrue,
        );

        // Enter comma distance with 3 decimals -> rejected; 2 decimals accepted
        await tester.enterText(find.byType(TextField).at(0), '45');
        await tester.enterText(find.byType(TextField).at(1), '12,345');
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(find.text('Enter at most 2 decimal places.'), findsOneWidget);

        // Clear optional fields -> sent as null, never 0; double-tap sends one request
        await tester.enterText(find.byType(TextField).at(1), '');
        await tester.enterText(find.byType(TextField).at(2), '');
        final hold = Completer<void>();
        backend.holdCardioCreate = hold;
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.tap(find.text('Save session'), warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(backend.cardioCreateBodies, hasLength(1));

        hold.complete();
        await tester.pumpAndSettle();

        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(backend.cardioCreateBodies.single['activity_type'], 'cycling');
        expect(backend.cardioCreateBodies.single['intensity'], 'moderate');
        expect(backend.cardioCreateBodies.single['duration_minutes'], 45);
        expect(backend.cardioCreateBodies.single['distance_km'], isNull);
        expect(backend.cardioCreateBodies.single['calories_burned'], isNull);
        expect(backend.cardioCreateBodies.single['date'], '2026-12-14');
        expect(find.text('Cycling, 45 min'), findsOneWidget);

        // Change day opens date picker, disables future days, and saves chosen past day
        await tester.tap(find.text('Log a session'));
        await tester.pumpAndSettle();
        expect(find.text('Day: Today'), findsOneWidget);
        await tester.tap(find.text('Change day'));
        await tester.pumpAndSettle();
        // Day 15 is future -> tapping it does not select it; day 13 is selectable
        await tester.tap(find.text('15'));
        await tester.pump();
        await tester.tap(find.text('13'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.text('Day: Yesterday'), findsOneWidget);
        await tester.tap(find.text('Other'));
        await tester.tap(find.text('Low'));
        await tester.enterText(find.byType(TextField).at(0), '20');
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(backend.cardioCreateBodies.last['date'], '2026-12-13');
      },
    );

    testWidgets(
      'failed create keeps values, refreshes list when leaving, and reconciles lost response',
      (tester) async {
        await pumpCardioApp(tester);
        await tester.tap(find.text('Log a session'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Running'));
        await tester.tap(find.text('High'));
        await tester.enterText(find.byType(TextField).at(0), '30');
        await tester.enterText(find.byType(TextField).at(1), '5,12');
        await tester.enterText(find.byType(TextField).at(2), '310');

        // 1. Lost response -> retry reconciles cleanly via idempotency (same payload -> 200)
        backend.dropNextCardioCreateResponse = true;
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioSessionFormScreen), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('30'), findsOneWidget);

        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(backend.cardioCreateBodies, hasLength(2));
        expect(
          backend.cardioCreateBodies[0]['id'],
          backend.cardioCreateBodies[1]['id'],
        );
        expect(
          backend.usersByEmail['a@example.com']!.cardioSessions,
          hasLength(1),
        );

        // 2. Lost response + user edits form before retry -> server row differs -> delete & recreate; also test delete failing
        await tester.tap(find.text('Log a session'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Walking'));
        await tester.tap(find.text('Low'));
        await tester.enterText(find.byType(TextField).at(0), '20');
        backend.dropNextCardioCreateResponse = true;
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();

        // Edit duration before retrying while delete fails first
        await tester.enterText(find.byType(TextField).at(0), '25');
        backend.failCardioDelete = true;
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioSessionFormScreen), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('25'), findsOneWidget);

        // Now delete succeeds -> deletes old row and creates with new id
        backend.failCardioDelete = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(find.text('Walking, 25 min'), findsOneWidget);
        expect(find.text('Walking, 20 min'), findsNothing);
      },
    );

    testWidgets('dirty discard question and failed create refresh on back', (
      tester,
    ) async {
      await pumpCardioApp(tester);
      await tester.tap(find.text('Log a session'));
      await tester.pumpAndSettle();

      // Clean form pops without dialog
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(CardioTrackingScreen), findsOneWidget);

      // Dirty form asks Discard changes?, and after failed create leaving refreshes the list
      await tester.tap(find.text('Log a session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swimming'));
      await tester.tap(find.text('Low'));
      await tester.enterText(find.byType(TextField).at(0), '15');

      backend.dropNextCardioCreateResponse = true;
      await tester.ensureVisible(find.text('Save session'));
      await tester.tap(find.text('Save session'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(CardioTrackingScreen), findsOneWidget);
      // Because server actually saved the lost-response session, refreshing on back shows it
      expect(find.text('Swimming, 15 min'), findsOneWidget);
    });

    testWidgets(
      'two-user sign-out clears cardio state and drops slow in-flight loads',
      (tester) async {
        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              cardioSessions: [
                _sessionJson(
                  id: 'sa',
                  activityType: 'running',
                  durationMinutes: 35,
                  date: '2026-12-14',
                ),
              ],
              steps: [
                _stepJson(id: 'sta', date: '2026-12-14', stepCount: 7777),
              ],
            ),
            FakeUser(
              email: 'b@example.com',
              accessToken: 'tok-b',
              cardioSessions: [
                _sessionJson(
                  id: 'sb',
                  activityType: 'cycling',
                  durationMinutes: 60,
                  date: '2026-12-14',
                ),
              ],
              steps: [
                _stepJson(id: 'stb', date: '2026-12-14', stepCount: 2222),
              ],
            ),
          ],
        );

        expect(find.text('7,777 steps'), findsAtLeastNWidgets(1));
        expect(find.text('Running, 35 min'), findsOneWidget);

        // Start slow refresh for A, then sign out before it resolves
        final slowA = Completer<void>();
        backend.holdCardioSessionsGet = slowA;
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .descendant(
                of: find.byType(BottomNavigationBar),
                matching: find.text('Cardio'),
              )
              .last,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        backend.holdCardioSessionsGet = null;

        await tester.tap(
          find
              .descendant(
                of: find.byType(BottomNavigationBar),
                matching: find.text('Workouts'),
              )
              .last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile and settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);

        // Sign in as B
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign In'));
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cardio'));
        await tester.pumpAndSettle();
        slowA.complete();
        await tester.pumpAndSettle();

        expect(find.text('2,222 steps'), findsAtLeastNWidgets(1));
        expect(find.text('Cycling, 60 min'), findsOneWidget);
        expect(find.text('7,777 steps'), findsNothing);
        expect(find.text('Running, 35 min'), findsNothing);
      },
    );

    testWidgets(
      'when steps fail to load and sessions succeed, day labels omit steps and rows are not tappable; when sessions fail, labels omit cardio',
      (tester) async {
        final handle = tester.ensureSemantics();

        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              cardioSessions: [
                _sessionJson(id: 's1', durationMinutes: 30, date: '2026-12-14'),
              ],
              steps: [
                _stepJson(id: 'st1', date: '2026-12-14', stepCount: 4200),
              ],
            ),
          ],
        );

        // Reload with steps failing and sessions succeeding -> steps omitted from label, row not tappable
        backend.failStepsGet = true;
        container.invalidate(cardioControllerProvider);
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Monday 14 December: 30 minutes'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Monday 14 December: 30 minutes, steps not typed in',
          ),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('week-day-2026-12-08')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Steps for'), findsNothing);

        // Reload with sessions failing and steps succeeding -> cardio omitted from label, row opens steps sheet
        backend.failStepsGet = false;
        backend.failCardioSessionsGet = true;
        container.invalidate(cardioControllerProvider);
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Monday 14 December: 4,200 steps'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Monday 14 December: no cardio, 4,200 steps'),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('week-day-2026-12-08')));
        await tester.pumpAndSettle();
        expect(find.text('Steps for Tuesday 8 December'), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets(
      'signing out clears cardio state before user B loads: nothing of A is shown while B is held or after B fails',
      (tester) async {
        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              cardioSessions: [
                _sessionJson(
                  id: 'sa',
                  activityType: 'running',
                  durationMinutes: 35,
                  date: '2026-12-14',
                ),
              ],
              steps: [
                _stepJson(id: 'sta', date: '2026-12-14', stepCount: 7777),
              ],
            ),
            FakeUser(email: 'b@example.com', accessToken: 'tok-b'),
          ],
        );
        expect(find.text('7,777 steps'), findsAtLeastNWidgets(1));
        expect(find.text('Running, 35 min'), findsOneWidget);

        // Sign out A
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile and settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        // Sign in B, hold Cardio endpoints before entering Cardio tab
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign In'));
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();

        final holdSteps = Completer<void>();
        final holdSessions = Completer<void>();
        backend.holdStepsGet = holdSteps;
        backend.holdCardioSessionsGet = holdSessions;

        await tester.tap(find.text('Cardio'));
        await tester.pump();
        await tester.pump();

        // While B is held, none of A's steps or sessions are visible
        expect(find.text('7,777 steps'), findsNothing);
        expect(find.text('Running, 35 min'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsWidgets);

        // After B fails, still none of A's data is shown
        backend.failStepsGet = true;
        backend.failCardioSessionsGet = true;
        holdSteps.complete();
        holdSessions.complete();
        await tester.pumpAndSettle();

        expect(find.text('7,777 steps'), findsNothing);
        expect(find.text('Running, 35 min'), findsNothing);
        expect(find.text('Try again'), findsWidgets);
      },
    );

    testWidgets(
      'Change day is disabled while saving session, and firstDate is today minus 29',
      (tester) async {
        await pumpCardioApp(tester);
        await tester.tap(find.text('Log a session'));
        await tester.pumpAndSettle();

        // Verify date picker stops at today - 29 (2026-11-15 when today is 2026-12-14)
        await tester.tap(find.text('Change day'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        // 14 Nov 2026 is outside the 30-day window -> tapping it does not select it; 15 Nov is first allowed day
        await tester.tap(find.text('14'));
        await tester.pump();
        await tester.tap(find.text('15'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.text('Day: Sunday 15 November'), findsOneWidget);

        // Hold save and verify Change day cannot open a picker over the saving form
        await tester.tap(find.text('Walking'));
        await tester.tap(find.text('Low'));
        await tester.enterText(find.byType(TextField).at(0), '25');
        final holdSave = Completer<void>();
        backend.holdCardioCreate = holdSave;
        await tester.ensureVisible(find.text('Save session'));
        await tester.tap(find.text('Save session'));
        await tester.pump();

        final changeDayBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Change day'),
        );
        expect(changeDayBtn.onPressed, isNull);
        await tester.ensureVisible(find.text('Change day'));
        await tester.tap(find.text('Change day'), warnIfMissed: false);
        await tester.pump();
        expect(find.byType(DatePickerDialog), findsNothing);

        holdSave.complete();
        await tester.pumpAndSettle();
        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(find.text('Walking, 25 min'), findsOneWidget);
      },
    );

    testWidgets(
      'week summary calories copy follows cardioAddsToBudget across loading, error, off, on, and live change',
      (tester) async {
        final holdProfile = Completer<void>();
        await pumpCardioApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              profile: {'cardio_adds_to_budget': false},
              cardioSessions: [
                _sessionJson(
                  id: 'c1',
                  caloriesBurned: 300,
                  durationMinutes: 30,
                ),
              ],
            ),
          ],
        );
        // Re-navigate with profile held to test loading state.
        backend.holdProfileGet = holdProfile;
        container.invalidate(profileProvider);
        await tester.pump();

        const baseCopy =
            'Calories burned: 300 kcal (from the 1 session where you entered them).';
        const offCopy = "$baseCopy This doesn't change your food allowance.";
        const onCopy = "$baseCopy They raise that day's calorie budget.";

        // Loading: omit second sentence.
        expect(find.text(baseCopy), findsOneWidget);
        expect(find.text(offCopy), findsNothing);
        expect(find.text(onCopy), findsNothing);

        // Failed: omit second sentence.
        backend.failProfileGet = true;
        holdProfile.complete();
        await tester.pumpAndSettle();
        expect(find.text(baseCopy), findsOneWidget);
        expect(find.text(offCopy), findsNothing);
        expect(find.text(onCopy), findsNothing);

        // Loaded OFF: show current sentence.
        backend.holdProfileGet = null;
        backend.failProfileGet = false;
        container.invalidate(profileProvider);
        await tester.pumpAndSettle();
        expect(find.text(offCopy), findsOneWidget);
        expect(find.text(onCopy), findsNothing);

        // Change setting to ON without app restart (via Profile screen).
        container.read(routerProvider).push('/profile');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('cardio-budget-switch')));
        await tester.pumpAndSettle();
        expect(backend.profileUpdateBodies.last, {
          'cardio_adds_to_budget': true,
        });
        container.read(routerProvider).pop();
        await tester.pumpAndSettle();

        expect(find.text(onCopy), findsOneWidget);
        expect(find.text(offCopy), findsNothing);
      },
    );

    testWidgets('7-day step counts use neutral text color, not accent', (
      tester,
    ) async {
      await pumpCardioApp(
        tester,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            steps: [_stepJson(id: 'st-1', date: '2026-12-13', stepCount: 6500)],
          ),
        ],
      );

      final typedIn = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('week-day-2026-12-13')),
          matching: find.text('6,500 steps'),
        ),
      );
      expect(typedIn.style?.color, OrangeColors.text);

      final notTypedIn = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('week-day-2026-12-12')),
          matching: find.text('Not typed in'),
        ),
      );
      expect(notTypedIn.style?.color, OrangeColors.textSecondary);
    });
  });
}
