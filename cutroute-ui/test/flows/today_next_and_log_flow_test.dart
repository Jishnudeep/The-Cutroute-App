import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/ai_reviews_hub_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/log_weight_sheet.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/past_workout_screen.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/steps_sheet.dart';
import 'package:cutroute/screens/today_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _profile({
  String? name = 'Jishnu',
  int? cal = 2100,
  int? protein = 180,
  int? carbs = 210,
  int? fat = 60,
  int? stepGoal = 10000,
  double? weightKg = 82.4,
  bool cardioAddsToBudget = false,
}) => {
  'name': name,
  'weight_kg': weightKg,
  'step_goal': stepGoal,
  'daily_calorie_target': cal,
  'daily_protein_target_g': protein,
  'daily_carbs_target_g': carbs,
  'daily_fat_target_g': fat,
  'cardio_adds_to_budget': cardioAddsToBudget,
  'onboarding_completed': true,
};

Map<String, dynamic> _routine({
  String id = 'r1',
  String name = 'Push Day A',
  List<Map<String, dynamic>>? exercises,
}) => {
  'id': id,
  'name': name,
  'notes': null,
  'exercises':
      exercises ??
      [
        {
          'id': 're-1',
          'exercise_id': 'ex-bench',
          'name': 'Bench Press',
          'muscle_group': 'chest',
          'sort_order': 0,
          'target_sets': 3,
          'target_reps_min': 8,
          'target_reps_max': 12,
        },
        {
          'id': 're-2',
          'exercise_id': 'ex-squat',
          'name': 'Squat',
          'muscle_group': 'quads',
          'sort_order': 1,
          'target_sets': 3,
          'target_reps_min': 8,
          'target_reps_max': 12,
        },
      ],
};

Map<String, dynamic> _meal({
  required String id,
  required String date,
  required String name,
  required int calories,
  double protein = 40,
  String? mealType = 'breakfast',
  String source = 'manual',
  String? loggedAt,
  String? createdAt,
}) => {
  'id': id,
  'user_id': 'a@test.com',
  'name': name,
  'calories': calories,
  'protein_g': protein,
  'carbs_g': 40.0,
  'fat_g': 12.0,
  'fiber_g': null,
  'meal_type': mealType,
  'date': date,
  'source': source,
  'logged_at': loggedAt,
  'created_at': createdAt ?? '${date}T08:05:00',
  'updated_at': createdAt ?? '${date}T08:05:00',
};

Future<ProviderContainer> _pumpApp(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime Function() clock,
  String accessToken = 'tok-a',
  Size size = const Size(390, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  backend.serverTodayOverride = clock();
  final store = InMemoryTokenStore(
    Tokens(access: accessToken, refresh: 'refresh-$accessToken'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      reviewConsentStoreProvider.overrideWithValue(
        InMemoryConsentStore(accepted: true),
      ),
      photoConsentStoreProvider.overrideWithValue(
        InMemoryPhotoConsentStore(accepted: true),
      ),
      mealPhotoDraftStoreProvider.overrideWithValue(
        InMemoryMealPhotoDraftStore(),
      ),
      todayClockProvider.overrideWithValue(clock),
      nutritionClockProvider.overrideWithValue(clock),
      cardioClockProvider.overrideWithValue(clock),
      weightClockProvider.overrideWithValue(clock),
      workoutsClockProvider.overrideWithValue(clock),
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

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    250,
    scrollable: find
        .descendant(
          of: find.byType(TodayScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Next order, evening cutoff and workout slot', () {
    testWidgets('17:59 gives Start filled orange and Review quiet', (
      tester,
    ) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
      );
      await _pumpApp(
        tester,
        FakeBackend([user]),
        clock: () => DateTime(2026, 12, 15, 17, 59),
        size: const Size(390, 1200),
      );

      expect(find.text('Next'), findsOneWidget);
      final startBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Start'),
      );
      expect(startBtn.style?.backgroundColor?.resolve({}), OrangeColors.accent);
      expect(find.widgetWithText(FilledButton, 'Review'), findsNothing);
      expect(find.text('Review my day'), findsOneWidget);
      expect(
        find.text("AI reviews of today's workout and meals"),
        findsOneWidget,
      );
    });

    testWidgets(
      '18:00 makes Review filled orange and Start outlined without requesting',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 18, 0),
          size: const Size(390, 1200),
        );

        expect(find.widgetWithText(OutlinedButton, 'Start'), findsOneWidget);
        final reviewBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Review'),
        );
        expect(
          reviewBtn.style?.backgroundColor?.resolve({}),
          OrangeColors.accent,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Review'));
        await tester.pumpAndSettle();
        expect(find.byType(AiReviewsHubScreen), findsOneWidget);
        expect(backend.reviewCreateBodies, isEmpty);
      },
    );

    testWidgets('workout in progress shows Resume first and hides Start', (
      tester,
    ) async {
      final userActive = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        activeSession: {
          'id': 'ws-open',
          'routine_id': 'r1',
          'start_time': '2026-12-15T10:00:00Z',
          'status': 'in_progress',
          'local_date': '2026-12-15',
          'sets': [
            {
              'client_id': 'c1',
              'exercise_id': 'ex-bench',
              'set_number': 1,
              'reps': 8,
              'weight_kg': 80.0,
            },
          ],
        },
      );
      await _pumpApp(
        tester,
        FakeBackend([userActive]),
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1200),
      );
      expect(find.text('Resume'), findsOneWidget);
      expect(find.text('Start'), findsNothing);
      final resumeY = tester.getTopLeft(find.text('Resume')).dy;
      final weighY = tester.getTopLeft(find.text('Weigh in')).dy;
      expect(resumeY, lessThan(weighY));
    });

    testWidgets('completed workout today hides workout slot and logs row', (
      tester,
    ) async {
      final userDone = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        workoutSessions: [
          {
            'id': 'ws-done',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-15T09:00:00',
            'end_time': '2026-12-15T09:52:00',
            'status': 'completed',
            'local_date': '2026-12-15',
            'duration_minutes': 52,
            'effort': 7,
            'sets': [
              {
                'id': 's1',
                'exercise_id': 'ex-bench',
                'exercise_name': 'Bench Press',
                'set_number': 1,
                'reps': 8,
                'weight_kg': 80.0,
                'completed': true,
              },
            ],
          },
        ],
      );
      await _pumpApp(
        tester,
        FakeBackend([userDone])..filterEmptyWorkoutsInHistory = true,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1200),
      );
      expect(find.text('Start'), findsNothing);
      expect(find.text('Resume'), findsNothing);
      expect(find.text('1 set, 52 min, effort 7'), findsOneWidget);
    });

    testWidgets(
      'empty completed workout neither hides Start nor appears in Logged today',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          workoutSessions: [
            {
              'id': 'ws-empty',
              'routine_id': 'r1',
              'routine_name': 'Empty Push',
              'start_time': '2026-12-15T09:00:00',
              'end_time': '2026-12-15T09:05:00',
              'status': 'completed',
              'local_date': '2026-12-15',
              'duration_minutes': 5,
              'sets': <Map<String, dynamic>>[],
            },
          ],
        );
        final backend = FakeBackend([user])
          ..filterEmptyWorkoutsInHistory = true;
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );
        expect(find.text('Start'), findsOneWidget);
        expect(find.text('Empty Push'), findsNothing);
        expect(find.text('Logged today'), findsNothing);
      },
    );

    testWidgets('no routines shows Build a routine and opens routine editor', (
      tester,
    ) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: const [],
      );
      await _pumpApp(
        tester,
        FakeBackend([user]),
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1200),
      );
      expect(find.text('Build a routine'), findsOneWidget);
      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
    });

    testWidgets('double tapping Start sends only one start request', (
      tester,
    ) async {
      final gate = Completer<void>();
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
      );
      final backend = FakeBackend([user])..holdWorkoutStart = gate;
      await _pumpApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1200),
      );
      final startFinder = find.widgetWithText(FilledButton, 'Start');
      await tester.tap(startFinder);
      await tester.tap(startFinder, warnIfMissed: false);
      gate.complete();
      await tester.pumpAndSettle();
      expect(backend.workoutStartCallCount, 1);
      expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
    });

    testWidgets(
      'last completed workout 40 days ago shows the routine after it',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [
            _routine(id: 'r1', name: 'Push Day A'),
            _routine(id: 'r2', name: 'Pull Day B'),
          ],
          workoutSessions: [
            {
              'id': 'ws-old',
              'routine_id': 'r1',
              'routine_name': 'Push Day A',
              'start_time': '2026-11-05T09:00:00',
              'end_time': '2026-11-05T09:50:00',
              'status': 'completed',
              'local_date': '2026-11-05',
              'duration_minutes': 50,
              'sets': [
                {
                  'id': 's1',
                  'exercise_id': 'ex-bench',
                  'exercise_name': 'Bench Press',
                  'set_number': 1,
                  'reps': 8,
                  'weight_kg': 80.0,
                  'completed': true,
                },
              ],
            },
          ],
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        expect(find.text('Pull Day B'), findsOneWidget);
        expect(find.text('Push Day A'), findsNothing);
        expect(backend.workoutHistoryDaysQueries, contains(365));
      },
    );

    testWidgets(
      'calling Resume onPressed twice in one frame pushes only one workout screen',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          activeSession: {
            'id': 'ws-open',
            'routine_id': 'r1',
            'start_time': '2026-12-15T10:00:00Z',
            'status': 'in_progress',
            'local_date': '2026-12-15',
            'sets': [
              {
                'client_id': 'c1',
                'exercise_id': 'ex-bench',
                'set_number': 1,
                'reps': 8,
                'weight_kg': 80.0,
              },
            ],
          },
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        final resumeBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Resume'),
        );
        resumeBtn.onPressed!();
        resumeBtn.onPressed!();
        await tester.pumpAndSettle();
        expect(find.byType(ActiveWorkoutScreen), findsOneWidget);

        Navigator.of(tester.element(find.byType(ActiveWorkoutScreen))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    testWidgets(
      'first loading weigh-in, workout, and steps shows skeleton rows in Next',
      (tester) async {
        final weightGate = Completer<void>();
        final workoutGate = Completer<void>();
        final stepsGate = Completer<void>();
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
        );
        final backend = FakeBackend([user])
          ..holdWeightHistory = weightGate
          ..holdWorkoutHistory = workoutGate
          ..holdStepsGet = stepsGate;

        tester.view.physicalSize = const Size(390, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        DateTime clock() => DateTime(2026, 12, 15, 14, 0);
        backend.serverTodayOverride = clock();
        final store = InMemoryTokenStore(
          const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
        );
        final container = ProviderContainer(
          overrides: [
            tokenStoreProvider.overrideWithValue(store),
            timezoneProvider.overrideWithValue(() async => 'UTC'),
            reviewConsentStoreProvider.overrideWithValue(
              InMemoryConsentStore(accepted: true),
            ),
            photoConsentStoreProvider.overrideWithValue(
              InMemoryPhotoConsentStore(accepted: true),
            ),
            mealPhotoDraftStoreProvider.overrideWithValue(
              InMemoryMealPhotoDraftStore(),
            ),
            todayClockProvider.overrideWithValue(clock),
            nutritionClockProvider.overrideWithValue(clock),
            cardioClockProvider.overrideWithValue(clock),
            weightClockProvider.overrideWithValue(clock),
            workoutsClockProvider.overrideWithValue(clock),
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
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('today-next-weigh-skeleton')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('today-next-workout-skeleton')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('today-next-steps-skeleton')),
          findsOneWidget,
        );

        weightGate.complete();
        workoutGate.complete();
        stepsGate.complete();
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('today-next-weigh-skeleton')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('today-next-workout-skeleton')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('today-next-steps-skeleton')),
          findsNothing,
        );
        expect(find.byKey(const Key('today-next-weigh')), findsOneWidget);
        expect(find.byKey(const Key('today-next-workout')), findsOneWidget);
        expect(find.byKey(const Key('today-next-steps')), findsOneWidget);
      },
    );
  });

  group('Meal slot, presets and recent chips', () {
    for (final entry in <(int, String)>[
      (8, 'Breakfast'),
      (13, 'Lunch'),
      (16, 'Snack'),
      (19, 'Dinner'),
    ]) {
      testWidgets('meal type preset at ${entry.$1}:00 is ${entry.$2}', (
        tester,
      ) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, entry.$1, 0),
          size: const Size(390, 1200),
        );
        expect(find.text(entry.$2), findsOneWidget);
        final mealRow = find.byKey(const Key('today-next-meal'));
        await tester.tap(
          find.descendant(of: mealRow, matching: find.text('Add')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MealFormScreen), findsOneWidget);
        final form = tester.widget<MealFormScreen>(find.byType(MealFormScreen));
        expect(form.args.presetMealType?.formLabel, entry.$2);
      });
    }

    testWidgets('recent meal chip opens filled form without saving', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        meals: [
          _meal(
            id: 'm1',
            date: '2026-12-14',
            name: 'Chicken rice bowl',
            calories: 620,
            mealType: 'lunch',
          ),
          _meal(
            id: 'm2',
            date: '2026-12-13',
            name: 'Salmon, rice',
            calories: 580,
            mealType: 'dinner',
          ),
        ],
      );
      final backend = FakeBackend([user]);
      await _pumpApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 19, 0),
        size: const Size(390, 1200),
      );
      expect(find.text('Chicken rice bowl'), findsOneWidget);
      expect(find.text('Salmon, rice'), findsOneWidget);

      await tester.tap(find.text('Chicken rice bowl'));
      await tester.pumpAndSettle();
      expect(find.byType(MealFormScreen), findsOneWidget);
      expect(backend.mealCreateBodies, isEmpty);
      expect(find.text('Chicken rice bowl'), findsWidgets);

      final dinnerChip = tester.getSemantics(
        find.byKey(const Key('meal-type-dinner')),
      );
      final lunchChip = tester.getSemantics(
        find.byKey(const Key('meal-type-lunch')),
      );
      expect(
        dinnerChip.getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(
        lunchChip.getSemanticsData().flagsCollection.isSelected,
        Tristate.isFalse,
      );
      semantics.dispose();
    });

    testWidgets(
      'dinner logged at 19:00 switches Next meal to Snack for Add and recent chip',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          meals: [
            _meal(
              id: 'm-din',
              date: '2026-12-15',
              name: 'Pasta',
              calories: 700,
              mealType: 'dinner',
              loggedAt: '2026-12-15T19:00:00',
            ),
            _meal(
              id: 'm-old',
              date: '2026-12-14',
              name: 'Chicken rice bowl',
              calories: 620,
              mealType: 'lunch',
            ),
          ],
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 19, 45),
          size: const Size(390, 1200),
        );

        final mealRow = find.byKey(const Key('today-next-meal'));
        expect(
          find.descendant(of: mealRow, matching: find.text('Snack')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: mealRow, matching: find.text('Dinner')),
          findsNothing,
        );

        // Add presets Snack.
        await tester.tap(
          find.descendant(of: mealRow, matching: find.text('Add')),
        );
        await tester.pumpAndSettle();
        final addForm = tester.widget<MealFormScreen>(
          find.byType(MealFormScreen),
        );
        expect(addForm.args.presetMealType?.formLabel, 'Snack');
        Navigator.of(tester.element(find.byType(MealFormScreen))).pop();
        await tester.pumpAndSettle();

        // Recent chip also presets Snack.
        await tester.tap(
          find.descendant(
            of: mealRow,
            matching: find.text('Chicken rice bowl'),
          ),
        );
        await tester.pumpAndSettle();
        final repeatForm = tester.widget<MealFormScreen>(
          find.byType(MealFormScreen),
        );
        expect(repeatForm.args.presetMealType?.formLabel, 'Snack');
      },
    );

    testWidgets(
      'only another meal type logged at 19:00 keeps Next meal as Dinner',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          meals: [
            _meal(
              id: 'm-lun',
              date: '2026-12-15',
              name: 'Salad',
              calories: 400,
              mealType: 'lunch',
            ),
          ],
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 19, 0),
          size: const Size(390, 1200),
        );
        final mealRow = find.byKey(const Key('today-next-meal'));
        expect(
          find.descendant(of: mealRow, matching: find.text('Dinner')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'yesterday dinner does not switch today 19:00 Next meal to Snack',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          meals: [
            _meal(
              id: 'm-yest-din',
              date: '2026-12-14',
              name: 'Steak',
              calories: 700,
              mealType: 'dinner',
            ),
          ],
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 19, 0),
          size: const Size(390, 1200),
        );
        final mealRow = find.byKey(const Key('today-next-meal'));
        expect(
          find.descendant(of: mealRow, matching: find.text('Dinner')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'past midnight uses the new day so yesterday dinner does not affect it',
      (tester) async {
        var now = DateTime(2026, 12, 15, 23, 55);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          meals: [
            _meal(
              id: 'm-din',
              date: '2026-12-15',
              name: 'Pasta',
              calories: 700,
              mealType: 'dinner',
            ),
          ],
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => now,
          size: const Size(390, 1200),
        );
        final mealRow = find.byKey(const Key('today-next-meal'));
        expect(
          find.descendant(of: mealRow, matching: find.text('Snack')),
          findsOneWidget,
        );

        now = DateTime(2026, 12, 16, 0, 5);
        backend.serverTodayOverride = now;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: mealRow, matching: find.text('Breakfast')),
          findsOneWidget,
        );
      },
    );
  });

  group('Cross-tab updates and log-weight sheet', () {
    testWidgets(
      'saving meal from Today shows in Nutrition; steps in Cardio; weight in Progress',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 12, 0),
          size: const Size(390, 1200),
        );

        // Save meal from Today
        final mealRow = find.byKey(const Key('today-next-meal'));
        await tester.tap(
          find.descendant(of: mealRow, matching: find.text('Add')),
        );
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Eggs on toast');
        await tester.enterText(fields.at(1), '420');
        await tester.enterText(fields.at(2), '24');
        await tester.enterText(fields.at(3), '35');
        await tester.enterText(fields.at(4), '18');
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.textContaining('Eggs on toast'), findsWidgets);

        // Save steps from Today
        final stepsRow = find.byKey(const Key('today-next-steps'));
        await tester.tap(
          find.descendant(of: stepsRow, matching: find.text('Add')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, '6240');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('6,240 steps'), findsOneWidget);
        expect(find.text('3,760 to your goal of 10,000'), findsOneWidget);

        // Save weight from Today
        final weighRow = find.byKey(const Key('today-next-weigh'));
        await tester.tap(
          find.descendant(of: weighRow, matching: find.text('Log')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();
        expect(find.text('82.4 kg'), findsOneWidget);

        // Nutrition shows meal
        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('Eggs on toast'), findsOneWidget);

        // Cardio shows steps
        await tester.tap(find.text('Cardio'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(find.text('6,240 steps'), findsWidgets);

        // Progress shows weight
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(find.byType(ProgressScreen), findsOneWidget);
        expect(find.text('82.4 kg'), findsWidgets);
      },
    );

    testWidgets(
      'editing older day weigh-in does not overwrite profile weight when newer exists',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 82.4),
          weightLogs: [
            {
              'id': 'w-today',
              'user_id': 'a@test.com',
              'weight_kg': 82.4,
              'date': '2026-12-15',
              'created_at': '2026-12-15T07:00:00',
              'updated_at': '2026-12-15T07:00:00',
            },
            {
              'id': 'w-yest',
              'user_id': 'a@test.com',
              'weight_kg': 82.9,
              'date': '2026-12-14',
              'created_at': '2026-12-14T07:10:00',
              'updated_at': '2026-12-14T07:10:00',
            },
          ],
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('Next'), findsNothing);
        expect(find.text('82.9 kg'), findsOneWidget);

        await tester.tap(find.text('82.9 kg'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Yesterday'), findsWidgets);
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();
        expect(backend.weightLogBodies.last['date'], '2026-12-14');
        expect(backend.profileUpdateBodies, isEmpty);
      },
    );

    testWidgets(
      'editing older day weigh-in updates profile weight when no newer exists',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 83.0),
          weightLogs: [
            {
              'id': 'w-yest',
              'user_id': 'a@test.com',
              'weight_kg': 82.9,
              'date': '2026-12-14',
              'created_at': '2026-12-14T07:10:00',
              'updated_at': '2026-12-14T07:10:00',
            },
          ],
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('82.9 kg'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();
        expect(backend.weightLogBodies.last['date'], '2026-12-14');
        expect(backend.profileUpdateBodies.last['weight_kg'], 82.9);
      },
    );

    testWidgets(
      'past day weigh-in with latest request failing does not update profile weight',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 82.4),
          weightLogs: [
            {
              'id': 'w-yest',
              'user_id': 'a@test.com',
              'weight_kg': 82.9,
              'date': '2026-12-14',
              'created_at': '2026-12-14T07:10:00',
              'updated_at': '2026-12-14T07:10:00',
            },
          ],
        );
        final backend = FakeBackend([user])
          ..failWeightLatest = true
          ..failWeightTrend = true;
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('82.9 kg'));
        await tester.pumpAndSettle();
        final latestCallsBefore = backend.weightLatestCallCount;
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();

        expect(backend.weightLogBodies.last['date'], '2026-12-14');
        expect(backend.weightLatestCallCount, greaterThan(latestCallsBefore));
        expect(backend.profileUpdateBodies, isEmpty);
      },
    );

    testWidgets(
      'today weigh-in with latest request failing still updates profile weight',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 83.0),
          weightLogs: [
            {
              'id': 'w-today',
              'user_id': 'a@test.com',
              'weight_kg': 82.4,
              'date': '2026-12-15',
              'created_at': '2026-12-15T07:10:00',
              'updated_at': '2026-12-15T07:10:00',
            },
          ],
        );
        final backend = FakeBackend([user])
          ..failWeightLatest = true
          ..failWeightTrend = true;
        await _pumpApp(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        await tester.tap(find.text('82.4 kg'));
        await tester.pumpAndSettle();
        final latestCallsBefore = backend.weightLatestCallCount;
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();

        expect(backend.weightLogBodies.last['date'], '2026-12-15');
        expect(backend.weightLatestCallCount, greaterThan(latestCallsBefore));
        expect(backend.profileUpdateBodies.last['weight_kg'], 82.4);
      },
    );

    testWidgets(
      'weigh-in opened for today via Next Log or logged row saves to new day after midnight',
      (tester) async {
        var now = DateTime(2026, 12, 15, 23, 59);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 82.4),
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => now,
          size: const Size(390, 1200),
        );

        // Open via Next "Log" button before midnight, save after midnight.
        final weighRow = find.byKey(const Key('today-next-weigh'));
        await tester.tap(
          find.descendant(of: weighRow, matching: find.text('Log')),
        );
        await tester.pumpAndSettle();
        now = DateTime(2026, 12, 16, 0, 1);
        backend.serverTodayOverride = now;
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();
        expect(backend.weightLogBodies.last['date'], '2026-12-16');

        // Open via today's logged row before midnight, save after midnight.
        now = DateTime(2026, 12, 16, 23, 59);
        backend.serverTodayOverride = now;
        await tester.pumpAndSettle();
        final todayRow = find.text('82.4 kg');
        // Refresh SelectedTodayDateNotifier to 2026-12-16 so logged row is today's row.
        final container = ProviderScope.containerOf(
          tester.element(find.byType(TodayScreen)),
        );
        container.read(selectedTodayDateProvider.notifier).syncWithClock();
        await tester.pumpAndSettle();
        await tester.tap(todayRow);
        await tester.pumpAndSettle();
        now = DateTime(2026, 12, 17, 0, 1);
        backend.serverTodayOverride = now;
        await tester.tap(find.byKey(const Key('log-weight-save-button')));
        await tester.pumpAndSettle();
        expect(backend.weightLogBodies.last['date'], '2026-12-17');
      },
    );

    testWidgets(
      'steps opened from Next before midnight saves to the day the sheet names',
      (tester) async {
        var now = DateTime(2026, 12, 15, 23, 59);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 82.4),
        );
        final backend = FakeBackend([user]);
        await _pumpApp(
          tester,
          backend,
          clock: () => now,
          size: const Size(390, 1200),
        );

        final stepsRow = find.byKey(const Key('today-next-steps'));
        await tester.tap(
          find.descendant(of: stepsRow, matching: find.text('Add')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Steps for today'), findsOneWidget);

        now = DateTime(2026, 12, 16, 0, 1);
        backend.serverTodayOverride = now;
        await tester.enterText(find.byType(TextField).last, '4200');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(backend.stepsSaveBodies.last['date'], '2026-12-15');
      },
    );

    testWidgets(
      'calling weigh-in Log and steps Add onPressed twice in one frame opens only one sheet each',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(weightKg: 82.4),
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );

        final weighBtn = tester.widget<OutlinedButton>(
          find.descendant(
            of: find.byKey(const Key('today-next-weigh')),
            matching: find.byType(OutlinedButton),
          ),
        );
        weighBtn.onPressed!();
        weighBtn.onPressed!();
        await tester.pumpAndSettle();
        expect(find.byType(LogWeightSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(LogWeightSheet))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(LogWeightSheet), findsNothing);

        final stepsBtn = tester.widget<OutlinedButton>(
          find.descendant(
            of: find.byKey(const Key('today-next-steps')),
            matching: find.byType(OutlinedButton),
          ),
        );
        stepsBtn.onPressed!();
        stepsBtn.onPressed!();
        await tester.pumpAndSettle();
        expect(find.byType(StepsSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(StepsSheet))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(StepsSheet), findsNothing);
      },
    );
  });

  group('Logged today rows, past days and failures', () {
    testWidgets(
      'shows cardio without time when logged on another day and opens past workout',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          meals: [
            _meal(
              id: 'm1',
              date: '2026-12-15',
              name: 'Oats',
              calories: 520,
              source: 'photo',
            ),
          ],
          cardioSessions: [
            {
              'id': 'c1',
              'user_id': 'a@test.com',
              'activity_type': 'running',
              'intensity': 'moderate',
              'duration_minutes': 30,
              'distance_km': 5.0,
              'calories_burned': 320,
              'date': '2026-12-15',
              'created_at': '2026-12-16T09:00:00',
              'updated_at': '2026-12-16T09:00:00',
            },
          ],
          workoutSessions: [
            {
              'id': 'ws1',
              'routine_id': 'r1',
              'routine_name': 'Push Day A',
              'start_time': '2026-12-15T10:00:00',
              'end_time': '2026-12-15T10:52:00',
              'status': 'completed',
              'local_date': '2026-12-15',
              'duration_minutes': 52,
              'effort': 7,
              'sets': [
                {
                  'id': 's1',
                  'exercise_id': 'ex-bench',
                  'exercise_name': 'Bench Press',
                  'set_number': 1,
                  'reps': 8,
                  'weight_kg': 80.0,
                  'completed': true,
                },
              ],
            },
          ],
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1400),
        );

        expect(find.text('Logged today'), findsOneWidget);
        expect(find.text('Estimate'), findsOneWidget);
        expect(find.text('Running, 30 min'), findsOneWidget);
        expect(find.text('Moderate, 5 km, 320 kcal'), findsOneWidget);
        final workoutY = tester.getTopLeft(find.text('Push Day A')).dy;
        final cardioY = tester.getTopLeft(find.text('Running, 30 min')).dy;
        expect(workoutY, lessThan(cardioY));

        await _scrollTo(tester, find.text('Push Day A'));
        await tester.tap(find.text('Push Day A'));
        await tester.pumpAndSettle();
        expect(find.byType(PastWorkoutScreen), findsOneWidget);
      },
    );

    testWidgets(
      'past day with nothing logged shows Nothing logged on this day.',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
        );
        await _pumpApp(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1200),
        );
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Logged'), findsOneWidget);
        expect(find.text('Nothing logged on this day.'), findsOneWidget);
      },
    );

    FakeUser failingSourcesUser() => FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _profile(),
      routines: [_routine()],
      meals: [_meal(id: 'm1', date: '2026-12-15', name: 'Oats', calories: 400)],
      weightLogs: [
        {
          'id': 'w1',
          'user_id': 'a@test.com',
          'weight_kg': 82.4,
          'date': '2026-12-15',
          'created_at': '2026-12-15T07:10:00',
          'updated_at': '2026-12-15T07:10:00',
        },
      ],
      steps: [
        {
          'id': 'st1',
          'user_id': 'a@test.com',
          'step_count': 4200,
          'date': '2026-12-15',
        },
      ],
      cardioSessions: [
        {
          'id': 'c1',
          'user_id': 'a@test.com',
          'activity_type': 'running',
          'duration_minutes': 20,
          'date': '2026-12-15',
          'created_at': '2026-12-15T11:00:00',
          'updated_at': '2026-12-15T11:00:00',
        },
      ],
    );

    testWidgets(
      'meals failing alone still shows workout, weight, steps, cardio',
      (tester) async {
        final bMeals = FakeBackend([failingSourcesUser()])..failMealsGet = true;
        await _pumpApp(
          tester,
          bMeals,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1400),
        );
        expect(find.byType(ErrorBanner), findsWidgets);
        expect(find.text('Push Day A'), findsOneWidget);
        expect(find.text('82.4 kg'), findsOneWidget);
        expect(find.text('4,200 steps'), findsOneWidget);
        expect(find.text('Running, 20 min'), findsOneWidget);
      },
    );

    testWidgets('weight failing alone still shows workout and steps', (
      tester,
    ) async {
      final bWeight = FakeBackend([failingSourcesUser()])
        ..failWeightHistory = true;
      await _pumpApp(
        tester,
        bWeight,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1400),
      );
      expect(find.byType(ErrorBanner), findsWidgets);
      expect(find.text('Push Day A'), findsOneWidget);
      expect(find.text('4,200 steps'), findsOneWidget);
    });

    testWidgets('steps failing alone still shows workout and weight', (
      tester,
    ) async {
      final bSteps = FakeBackend([failingSourcesUser()])..failStepsGet = true;
      await _pumpApp(
        tester,
        bSteps,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1400),
      );
      expect(find.byType(ErrorBanner), findsWidgets);
      expect(find.text('Push Day A'), findsOneWidget);
      expect(find.text('82.4 kg'), findsOneWidget);
    });

    testWidgets('routines failing alone still shows weight and steps', (
      tester,
    ) async {
      final bRoutines = FakeBackend([failingSourcesUser()])
        ..failRoutinesGet = true;
      await _pumpApp(
        tester,
        bRoutines,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1400),
      );
      expect(find.byType(ErrorBanner), findsWidgets);
      expect(find.text('82.4 kg'), findsOneWidget);
      expect(find.text('4,200 steps'), findsOneWidget);
      // Let Riverpod's AsyncNotifier retry timer finish before teardown.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('cardio failing alone still shows workout, weight, steps', (
      tester,
    ) async {
      final bCardio = FakeBackend([failingSourcesUser()])
        ..failCardioSessionsGet = true;
      await _pumpApp(
        tester,
        bCardio,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        size: const Size(390, 1400),
      );
      expect(find.byType(ErrorBanner), findsWidgets);
      expect(find.text('Push Day A'), findsOneWidget);
      expect(find.text('82.4 kg'), findsOneWidget);
      expect(find.text('4,200 steps'), findsOneWidget);
      expect(find.text('Running, 20 min'), findsNothing);

      bCardio.failCardioSessionsGet = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Running, 20 min'), findsOneWidget);
    });

    testWidgets(
      'workout detail failing alone still shows workout row without sets/effort',
      (tester) async {
        final userWithWorkout = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          workoutSessions: [
            {
              'id': 'ws1',
              'routine_name': 'Upper A',
              'start_time': '2026-12-15T10:00:00',
              'end_time': '2026-12-15T10:45:00',
              'status': 'completed',
              'local_date': '2026-12-15',
              'duration_minutes': 45,
            },
          ],
        );
        final bDetail = FakeBackend([userWithWorkout])
          ..failWorkoutDetail = true;
        await _pumpApp(
          tester,
          bDetail,
          clock: () => DateTime(2026, 12, 15, 14, 0),
          size: const Size(390, 1400),
        );
        expect(find.text('Upper A'), findsOneWidget);
        expect(find.text('45 min'), findsOneWidget);
        expect(find.textContaining('sets'), findsNothing);
        expect(find.textContaining('effort'), findsNothing);
      },
    );

    testWidgets('pull to refresh reloads all sources and midnight rolls day', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 15, 23, 59, 58);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        meals: [
          _meal(id: 'm1', date: '2026-12-15', name: 'Dinner', calories: 600),
        ],
      );
      final backend = FakeBackend([user]);
      final container = await _pumpApp(
        tester,
        backend,
        clock: () => now,
        size: const Size(390, 1200),
      );
      expect(find.text('Logged today'), findsOneWidget);

      final beforeWeight = backend.weightHistoryCallCount;
      final beforeSteps = backend.cardioStepsDaysQueries.length;
      await tester.fling(
        find.byType(ListView).first,
        const Offset(0, 350),
        1000,
      );
      await tester.pumpAndSettle();
      expect(backend.weightHistoryCallCount, greaterThan(beforeWeight));
      expect(backend.cardioStepsDaysQueries.length, greaterThan(beforeSteps));

      // Advance past midnight
      now = DateTime(2026, 12, 16, 0, 1);
      backend.serverTodayOverride = now;
      container.read(selectedTodayDateProvider.notifier).syncWithClock();
      await tester.pumpAndSettle();
      expect(find.text('Logged today'), findsNothing);
      expect(find.text('Breakfast'), findsOneWidget);
    });

    testWidgets('signing out clears Today state between two users', (
      tester,
    ) async {
      final userA = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(name: 'Alice'),
        meals: [
          _meal(
            id: 'ma',
            date: '2026-12-15',
            name: 'Alice Oats',
            calories: 400,
          ),
        ],
      );
      final userB = FakeUser(
        email: 'b@test.com',
        accessToken: 'tok-b',
        profile: _profile(name: 'Bob'),
        meals: [
          _meal(id: 'mb', date: '2026-12-15', name: 'Bob Eggs', calories: 350),
        ],
      );
      final backend = FakeBackend([userA, userB]);
      final container = await _pumpApp(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 15, 14, 0),
        accessToken: 'tok-a',
        size: const Size(390, 1200),
      );
      expect(find.textContaining('Alice Oats'), findsWidgets);

      unawaited(container.read(authControllerProvider.notifier).signOut());
      await tester.pumpAndSettle();
      unawaited(
        container
            .read(authControllerProvider.notifier)
            .signIn('b@test.com', 'password123'),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go('/today');
      await tester.pumpAndSettle();

      expect(find.textContaining('Alice Oats'), findsNothing);
      expect(find.textContaining('Bob Eggs'), findsWidgets);
    });
  });
}
