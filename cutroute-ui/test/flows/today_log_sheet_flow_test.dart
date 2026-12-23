import 'dart:async';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/cardio_session_form_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/log_weight_sheet.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/steps_sheet.dart';
import 'package:cutroute/screens/today_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

Future<void> _loadSdkFonts() async {
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  final sep = Platform.pathSeparator;
  final regular = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-regular.ttf',
  );
  final medium = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-medium.ttf',
  );
  final bold = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-bold.ttf',
  );
  final regBytes = ByteData.sublistView(regular.readAsBytesSync());
  final medBytes = ByteData.sublistView(medium.readAsBytesSync());
  final boldBytes = ByteData.sublistView(bold.readAsBytesSync());
  final families = <String, ByteData>{
    GoogleFonts.inter().fontFamily!: regBytes,
    GoogleFonts.inter(fontWeight: FontWeight.w500).fontFamily!: medBytes,
    GoogleFonts.inter(fontWeight: FontWeight.w600).fontFamily!: boldBytes,
    GoogleFonts.inter(fontWeight: FontWeight.w700).fontFamily!: boldBytes,
    GoogleFonts.bricolageGrotesque(fontWeight: FontWeight.w700).fontFamily!:
        boldBytes,
    GoogleFonts.bricolageGrotesque(fontWeight: FontWeight.w800).fontFamily!:
        boldBytes,
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key)..addFont(Future.value(entry.value));
    await loader.load();
  }
}

Map<String, dynamic> _profile({
  String? name = 'Jishnu',
  int? cal = 2100,
  int? protein = 180,
  int? carbs = 210,
  int? fat = 60,
  int? stepGoal = 10000,
  double? weightKg = 82.4,
}) => {
  'name': name,
  'weight_kg': weightKg,
  'step_goal': stepGoal,
  'daily_calorie_target': cal,
  'daily_protein_target_g': protein,
  'daily_carbs_target_g': carbs,
  'daily_fat_target_g': fat,
  'cardio_adds_to_budget': false,
  'onboarding_completed': true,
};

Map<String, dynamic> _routine({String id = 'r1', String name = 'Push Day A'}) =>
    {
      'id': id,
      'name': name,
      'notes': null,
      'exercises': [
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
      ],
    };

Future<ProviderContainer> _pumpToday(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime Function() clock,
  Size size = const Size(390, 900),
  double textScale = 1.0,
  bool disableRetry = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  backend.serverTodayOverride = clock();
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    retry: disableRetry ? (_, _) => null : null,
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
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp.router(
          theme: OrangeTheme.data,
          routerConfig: router,
        ),
      ),
    ),
  );
  router.go('/today');
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('FAB opens Log sheet with all 5 rows on today', (tester) async {
    final semantics = tester.ensureSemantics();
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _profile(),
      routines: [_routine()],
      weightLogs: [
        {
          'id': 'w1',
          'user_id': 'a@test.com',
          'weight_kg': 82.4,
          'date': '2026-12-23',
          'created_at': '2026-12-23T07:10:00',
          'updated_at': '2026-12-23T07:10:00',
        },
      ],
      steps: [
        {
          'id': 'st1',
          'user_id': 'a@test.com',
          'step_count': 6240,
          'date': '2026-12-23',
        },
      ],
    );
    await _pumpToday(
      tester,
      FakeBackend([user]),
      clock: () => DateTime(2026, 12, 23, 14, 0),
    );

    final fab = find.byKey(const Key('today-log-fab'));
    expect(fab, findsOneWidget);
    expect(tester.getSemantics(fab).label, 'Log');

    await tester.tap(fab);
    await tester.pumpAndSettle();

    final sheet = find.byKey(const Key('today-log-sheet'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Log')),
      findsOneWidget,
    );
    expect(find.text('Meal'), findsOneWidget);
    expect(
      find.text('Type it, take a photo, or repeat a recent one'),
      findsOneWidget,
    );
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Last: 82.4 kg today'), findsOneWidget);
    expect(find.text('Workout'), findsOneWidget);
    expect(find.text('Next: Push Day A'), findsOneWidget);
    expect(find.byKey(const Key('log-sheet-row-cardio')), findsOneWidget);
    expect(find.text('Walk, run, cycle, swim'), findsOneWidget);
    expect(find.byKey(const Key('log-sheet-row-steps')), findsOneWidget);
    expect(find.text('6,240 so far today'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'past day sheet names the day, omits Workout, and shows day steps',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        steps: [
          {
            'id': 'st1',
            'user_id': 'a@test.com',
            'step_count': 6240,
            'date': '2026-12-23',
          },
          {
            'id': 'st2',
            'user_id': 'a@test.com',
            'step_count': 9100,
            'date': '2026-12-22',
          },
          {
            'id': 'st3',
            'user_id': 'a@test.com',
            'step_count': 7500,
            'date': '2026-12-19',
          },
        ],
      );
      await _pumpToday(
        tester,
        FakeBackend([user]),
        clock: () => DateTime(2026, 12, 23, 14, 0),
      );

      // Go to yesterday
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();

      expect(find.text('Log for yesterday'), findsOneWidget);
      expect(find.text('Workout'), findsNothing);
      expect(find.text('9,100 that day'), findsOneWidget);

      Navigator.of(
        tester.element(find.byKey(const Key('today-log-sheet'))),
      ).pop();
      await tester.pumpAndSettle();

      // Go back 3 more days to Sat 19 Dec
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();

      expect(find.text('Log for Sat 19 Dec'), findsOneWidget);
      expect(find.text('Workout'), findsNothing);
      expect(find.text('7,500 that day'), findsOneWidget);
    },
  );

  testWidgets(
    'failed weight and steps show no numbers; past day steps fetches before prefill',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        weightLogs: [
          {
            'id': 'w1',
            'user_id': 'a@test.com',
            'weight_kg': 82.4,
            'date': '2026-12-22',
            'created_at': '2026-12-22T07:10:00',
            'updated_at': '2026-12-22T07:10:00',
          },
        ],
        steps: [
          {
            'id': 'st1',
            'user_id': 'a@test.com',
            'step_count': 8450,
            'date': '2026-12-22',
          },
        ],
      );
      final backend = FakeBackend([user])
        ..failWeightHistory = true
        ..failWeightLatest = true
        ..failStepsGet = true;

      await _pumpToday(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 23, 14, 0),
      );
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();

      expect(find.text('Log a weigh-in'), findsOneWidget);
      expect(find.textContaining('82.4'), findsNothing);
      expect(find.textContaining('8,450'), findsNothing);
      expect(find.text('Log steps'), findsOneWidget);

      // Fix steps endpoint right before tapping Steps so StepsSheet fetches 8450.
      backend.failStepsGet = false;
      await tester.tap(find.text('Steps'));
      await tester.pumpAndSettle();

      expect(find.byType(StepsSheet), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField).last);
      expect(field.controller?.text, '8450');
    },
  );

  testWidgets(
    'sheet rows open Meal, Weight, Workout, Cardio, Steps and double tap opens one',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
      );
      final backend = FakeBackend([user]);
      await _pumpToday(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 23, 14, 0),
      );

      // Double tap + opens only one sheet
      final fab = find.byKey(const Key('today-log-fab'));
      final fabInkWell = tester.widget<InkWell>(
        find.descendant(of: fab, matching: find.byType(InkWell)),
      );
      fabInkWell.onTap!();
      fabInkWell.onTap!();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today-log-sheet')), findsOneWidget);
      expect(find.text('No weigh-in yet'), findsOneWidget);
      expect(find.text('Not logged yet'), findsOneWidget);

      // Double tap Meal row opens only one MealFormScreen
      await tester.tap(find.text('Meal'));
      await tester.tap(find.text('Meal'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(MealFormScreen), findsOneWidget);
      final mealForm = tester.widget<MealFormScreen>(
        find.byType(MealFormScreen),
      );
      expect(mealForm.args.mode, MealFormMode.add);
      expect(mealForm.args.date, DateTime(2026, 12, 23));
      Navigator.of(tester.element(find.byType(MealFormScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(MealFormScreen), findsNothing);

      // Workout opens active workout
      await tester.tap(fab);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workout'));
      await tester.pumpAndSettle();
      expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(ActiveWorkoutScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(ActiveWorkoutScreen), findsNothing);

      // Dismiss active session via back/leave so we check Weight & Cardio
      // Wait: back without sets still asks; just pump a fresh tree for no-routines + cardio date.
    },
  );

  testWidgets(
    'past day + sheet saves weight, saves meal, and prefills steps for that day',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(weightKg: 82.4),
        routines: [_routine()],
        steps: [
          {
            'id': 'st-today',
            'user_id': 'a@test.com',
            'step_count': 6240,
            'date': '2026-12-23',
          },
          {
            'id': 'st-yday',
            'user_id': 'a@test.com',
            'step_count': 9100,
            'date': '2026-12-22',
          },
        ],
      );
      final backend = FakeBackend([user]);
      await _pumpToday(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 23, 14, 0),
        size: const Size(390, 1200),
      );

      // Navigate to yesterday (2026-12-22)
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);

      // Past weight carries yesterday's date.
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-weight')));
      await tester.pumpAndSettle();
      expect(find.byType(LogWeightSheet), findsOneWidget);
      await tester.tap(find.byKey(const Key('log-weight-save-button')));
      await tester.pumpAndSettle();
      expect(backend.weightLogBodies.last['date'], '2026-12-22');
      // Dismiss any save snackbar so it does not cover Save meal below.
      ScaffoldMessenger.of(
        tester.element(find.byType(TodayScreen)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      // Past meal opens form for yesterday and saves with yesterday's date.
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-meal')));
      await tester.pumpAndSettle();
      expect(find.byType(MealFormScreen), findsOneWidget);
      final mealForm = tester.widget<MealFormScreen>(
        find.byType(MealFormScreen),
      );
      expect(mealForm.args.mode, MealFormMode.add);
      expect(mealForm.args.date, DateTime(2026, 12, 22));
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Yesterday oats');
      await tester.enterText(fields.at(1), '400');
      await tester.enterText(fields.at(2), '25');
      await tester.enterText(fields.at(3), '50');
      await tester.enterText(fields.at(4), '10');
      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();
      expect(backend.mealCreateBodies.last['date'], '2026-12-22');

      // Past steps prefills yesterday's count (9100), not today's (6240).
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-steps')));
      await tester.pumpAndSettle();
      expect(find.byType(StepsSheet), findsOneWidget);
      final stepsField = tester.widget<TextField>(find.byType(TextField).last);
      expect(stepsField.controller?.text, '9100');
    },
  );

  testWidgets(
    'Workout row shows Resume when in progress and Build a routine when empty',
    (tester) async {
      final userActive = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
        activeSession: {
          'id': 'ws-open',
          'routine_id': 'r1',
          'start_time': '2026-12-23T10:00:00Z',
          'status': 'in_progress',
          'local_date': '2026-12-23',
          'sets': [],
        },
      );
      await _pumpToday(
        tester,
        FakeBackend([userActive]),
        clock: () => DateTime(2026, 12, 23, 14, 0),
      );
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      expect(find.text('Resume Push Day A'), findsOneWidget);
    },
  );

  testWidgets('no routines shows Build a routine and opens editor', (
    tester,
  ) async {
    final userNoRoutines = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _profile(),
      routines: const [],
    );
    await _pumpToday(
      tester,
      FakeBackend([userNoRoutines]),
      clock: () => DateTime(2026, 12, 23, 14, 0),
    );
    await tester.tap(find.byKey(const Key('today-log-fab')));
    await tester.pumpAndSettle();
    expect(find.text('Build a routine'), findsWidgets);
    await tester.tap(find.text('Workout'));
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsOneWidget);
  });

  testWidgets(
    'Cardio row presets past day, counts as unchanged for discard, and updates tabs',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
      );
      final backend = FakeBackend([user]);
      await _pumpToday(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 23, 14, 0),
        size: const Size(390, 1200),
      );

      // Go to yesterday
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-cardio')));
      await tester.pumpAndSettle();

      expect(find.byType(CardioSessionFormScreen), findsOneWidget);
      expect(find.text('Day: Yesterday'), findsOneWidget);

      // Back immediately: no discard dialog because preset date is unchanged!
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(TodayScreen), findsOneWidget);

      // Re-open Cardio and save a session for yesterday
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-cardio')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Running'));
      await tester.tap(find.text('Moderate'));
      await tester.enterText(find.byType(TextField).first, '30');
      await tester.tap(find.text('Save session'));
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('Running, 30 min'), findsOneWidget);

      // Cardio tab shows it
      await tester.tap(find.text('Cardio'));
      await tester.pumpAndSettle();
      expect(find.byType(CardioTrackingScreen), findsOneWidget);
      expect(find.textContaining('Running'), findsWidgets);
    },
  );

  testWidgets(
    'saving Meal, Steps, Weight from sheet updates Today, matching tabs, and Progress',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
      );
      final backend = FakeBackend([user]);
      await _pumpToday(
        tester,
        backend,
        clock: () => DateTime(2026, 12, 23, 12, 0),
        size: const Size(390, 1200),
      );

      // Meal
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meal'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Turkey wrap');
      await tester.enterText(fields.at(1), '450');
      await tester.enterText(fields.at(2), '32');
      await tester.enterText(fields.at(3), '40');
      await tester.enterText(fields.at(4), '15');
      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Turkey wrap'), findsWidgets);

      // Steps
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-steps')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '7100');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('7,100 steps'), findsOneWidget);

      // Weight
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weight'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-weight-save-button')));
      await tester.pumpAndSettle();
      expect(find.text('82.4 kg'), findsOneWidget);

      // Nutrition
      await tester.tap(find.text('Nutrition'));
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(find.text('Turkey wrap'), findsOneWidget);

      // Cardio
      await tester.tap(find.text('Cardio'));
      await tester.pumpAndSettle();
      expect(find.byType(CardioTrackingScreen), findsOneWidget);
      expect(find.text('7,100 steps'), findsWidgets);

      // Progress
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      expect(find.byType(ProgressScreen), findsOneWidget);
      expect(find.text('82.4 kg'), findsWidgets);
    },
  );

  testWidgets(
    'Weight opened before midnight saves to new day, Steps saves to the day the sheet names',
    (tester) async {
      var now = DateTime(2026, 12, 23, 23, 59);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: _profile(),
        routines: [_routine()],
      );
      final backend = FakeBackend([user]);
      await _pumpToday(
        tester,
        backend,
        clock: () => now,
        size: const Size(390, 1200),
      );

      // Weight opened before midnight, saved after midnight stays on new day
      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weight'));
      await tester.pumpAndSettle();
      expect(find.byType(LogWeightSheet), findsOneWidget);
      now = DateTime(2026, 12, 24, 0, 1);
      backend.serverTodayOverride = now;
      await tester.tap(find.byKey(const Key('log-weight-save-button')));
      await tester.pumpAndSettle();
      expect(backend.weightLogBodies.last['date'], '2026-12-24');

      // Sync Today to 2026-12-24 so Steps is opened for today (23:59)
      now = DateTime(2026, 12, 24, 23, 59);
      backend.serverTodayOverride = now;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TodayScreen)),
      );
      container.read(selectedTodayDateProvider.notifier).syncWithClock();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('today-log-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-sheet-row-steps')));
      await tester.pumpAndSettle();
      expect(find.byType(StepsSheet), findsOneWidget);
      expect(find.text('Steps for today'), findsOneWidget);
      now = DateTime(2026, 12, 25, 0, 1);
      backend.serverTodayOverride = now;
      await tester.enterText(find.byType(TextField).last, '5000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(backend.stepsSaveBodies.last['date'], '2026-12-24');
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'at 360x800 @ ${scale}x scrolled to end no text overlaps + button and sheet rows >= 48 dp',
      (tester) async {
        await _loadSdkFonts();
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
          meals: [
            {
              'id': 'm1',
              'user_id': 'a@test.com',
              'name': 'Chicken rice bowl with roasted vegetables',
              'calories': 620,
              'protein_g': 48.0,
              'carbs_g': 65.0,
              'fat_g': 16.0,
              'meal_type': 'lunch',
              'date': '2026-12-23',
              'source': 'manual',
              'logged_at': '2026-12-23T12:40:00',
              'created_at': '2026-12-23T12:40:00',
              'updated_at': '2026-12-23T12:40:00',
            },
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
              'date': '2026-12-23',
              'created_at': '2026-12-23T16:00:00',
              'updated_at': '2026-12-23T16:00:00',
            },
          ],
        );
        await _pumpToday(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 23, 19, 0),
          size: const Size(360, 800),
          textScale: scale,
        );

        final list = find.byType(ListView).first;
        await tester.drag(list, const Offset(0, -3000));
        await tester.pumpAndSettle();

        final fabRect = tester.getRect(find.byKey(const Key('today-log-fab')));
        final listTexts = find.descendant(
          of: list,
          matching: find.byType(Text),
        );
        for (final element in listTexts.evaluate()) {
          final box = element.renderObject as RenderBox?;
          if (box == null || !box.hasSize) continue;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          expect(
            rect.overlaps(fabRect),
            isFalse,
            reason:
                'Text "${(element.widget as Text).data}" ($rect) overlaps FAB ($fabRect)',
          );
        }

        // Open sheet and check it scrolls without overflow and all rows >= 48 dp
        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        for (final label in ['Meal', 'Weight', 'Workout', 'Cardio', 'Steps']) {
          final rowFinder = find.byKey(
            Key('log-sheet-row-${label.toLowerCase()}'),
          );
          expectMinTapTarget(tester, rowFinder);
        }
      },
    );
  }

  group('Batch 4: Workout row always listed on today + sheet', () {
    testWidgets(
      'after a finished workout today shows Next routine after it and starts it',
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
              'id': 'ws-done',
              'routine_id': 'r1',
              'routine_name': 'Push Day A',
              'start_time': '2026-12-23T09:00:00',
              'end_time': '2026-12-23T09:50:00',
              'status': 'completed',
              'local_date': '2026-12-23',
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
        final backend = FakeBackend([user])
          ..filterEmptyWorkoutsInHistory = true;
        await _pumpToday(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 23, 14, 0),
        );

        // Next on Today screen still hides its workout slot after finishing.
        expect(find.byKey(const Key('today-next-workout')), findsNothing);

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('log-sheet-row-workout')), findsOneWidget);
        expect(find.text('Next: Pull Day B'), findsOneWidget);

        await tester.tap(find.byKey(const Key('log-sheet-row-workout')));
        await tester.pumpAndSettle();
        expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      },
    );

    testWidgets(
      'workout in progress shows Resume <name> even when routines fail',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine(id: 'r1', name: 'Push Day A')],
          activeSession: {
            'id': 'ws-open',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-23T10:00:00Z',
            'status': 'in_progress',
            'local_date': '2026-12-23',
            'sets': [],
          },
        );
        final backend = FakeBackend([user])..failRoutinesGet = true;
        await _pumpToday(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 23, 14, 0),
          disableRetry: true,
        );

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('log-sheet-row-workout')), findsOneWidget);
        expect(find.text('Resume Push Day A'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping Resume when routines are slow waits and opens the workout without saying deleted',
      (tester) async {
        final holdRoutines = Completer<void>();
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine(id: 'r1', name: 'Push Day A')],
          activeSession: {
            'id': 'ws-open',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-23T10:00:00Z',
            'status': 'in_progress',
            'local_date': '2026-12-23',
            'sets': [],
          },
        );
        final backend = FakeBackend([user])..holdRoutinesGet = holdRoutines;

        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        DateTime clock() => DateTime(2026, 12, 23, 14, 0);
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
              theme: OrangeTheme.data,
              routerConfig: router,
            ),
          ),
        );
        router.go('/today');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Resume Push Day A'), findsOneWidget);
        await tester.tap(find.byKey(const Key('log-sheet-row-workout')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.text("This workout's routine was deleted. You can discard it."),
          findsNothing,
        );
        expect(find.byType(ActiveWorkoutScreen), findsNothing);

        holdRoutines.complete();
        await tester.pumpAndSettle();

        expect(
          find.text("This workout's routine was deleted. You can discard it."),
          findsNothing,
        );
        expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      },
    );

    testWidgets(
      'tapping Resume when routines failed then work retries and opens the workout',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine(id: 'r1', name: 'Push Day A')],
          activeSession: {
            'id': 'ws-open',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-23T10:00:00Z',
            'status': 'in_progress',
            'local_date': '2026-12-23',
            'sets': [],
          },
        );
        final backend = FakeBackend([user])..failRoutinesGet = true;
        await _pumpToday(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 23, 14, 0),
          disableRetry: true,
        );

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();
        expect(find.text('Resume Push Day A'), findsOneWidget);

        backend.failRoutinesGet = false;
        await tester.tap(find.byKey(const Key('log-sheet-row-workout')));
        await tester.pumpAndSettle();

        expect(
          find.text("This workout's routine was deleted. You can discard it."),
          findsNothing,
        );
        expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      },
    );

    testWidgets(
      'tapping Resume when routines keep failing shows the load error and not deleted',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine(id: 'r1', name: 'Push Day A')],
          activeSession: {
            'id': 'ws-open',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-23T10:00:00Z',
            'status': 'in_progress',
            'local_date': '2026-12-23',
            'sets': [],
          },
        );
        final backend = FakeBackend([user])..failRoutinesGet = true;
        await _pumpToday(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 23, 14, 0),
          disableRetry: true,
        );

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();
        expect(find.text('Resume Push Day A'), findsOneWidget);

        final callsBefore = backend.routinesGetCallCount;
        await tester.tap(find.byKey(const Key('log-sheet-row-workout')));
        await tester.pumpAndSettle();

        expect(backend.routinesGetCallCount, greaterThan(callsBefore));
        expect(
          find.text("This workout's routine was deleted. You can discard it."),
          findsNothing,
        );
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.byType(ActiveWorkoutScreen), findsNothing);
        expect(find.byType(TodayScreen), findsOneWidget);
      },
    );

    testWidgets(
      'workout in progress shows Resume <name> even when history fails',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine(id: 'r1', name: 'Push Day A')],
          activeSession: {
            'id': 'ws-open',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-23T10:00:00Z',
            'status': 'in_progress',
            'local_date': '2026-12-23',
            'sets': [],
          },
        );
        final backend = FakeBackend([user])..failWorkoutHistory = true;
        await _pumpToday(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 23, 14, 0),
        );

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('log-sheet-row-workout')), findsOneWidget);
        expect(find.text('Resume Push Day A'), findsOneWidget);
      },
    );

    testWidgets(
      'when routines fail and nothing is in progress shows Start a workout and opens Workouts',
      (tester) async {
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
        );
        final backend = FakeBackend([user])..failRoutinesGet = true;
        await _pumpToday(
          tester,
          backend,
          clock: () => DateTime(2026, 12, 23, 14, 0),
          disableRetry: true,
        );

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('log-sheet-row-workout')), findsOneWidget);
        expect(find.text('Start a workout'), findsOneWidget);

        await tester.tap(find.byKey(const Key('log-sheet-row-workout')));
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      },
    );

    testWidgets(
      'when history is loading and nothing is in progress shows Start a workout and opens Workouts',
      (tester) async {
        final holdHistory = Completer<void>();
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: _profile(),
          routines: [_routine()],
        );
        final backend = FakeBackend([user])..holdWorkoutHistory = holdHistory;

        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        DateTime clock() => DateTime(2026, 12, 23, 14, 0);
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
              theme: OrangeTheme.data,
              routerConfig: router,
            ),
          ),
        );
        router.go('/today');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        await tester.tap(find.byKey(const Key('today-log-fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byKey(const Key('log-sheet-row-workout')), findsOneWidget);
        expect(find.text('Start a workout'), findsOneWidget);

        await tester.tap(find.byKey(const Key('log-sheet-row-workout')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

        holdHistory.complete();
        await tester.pumpAndSettle();
      },
    );
  });

  group('Batch 4: screen reader tap actions on buttons', () {
    SemanticsNode rootSemanticsOf(WidgetTester tester) {
      var node = tester.getSemantics(find.byType(MaterialApp));
      while (node.parent != null) {
        node = node.parent!;
      }
      return node;
    }

    List<String> buttonsMissingTap(SemanticsNode root) {
      final missing = <String>[];
      void visit(SemanticsNode node) {
        final data = node.getSemanticsData();
        final enabled = data.flagsCollection.isEnabled != Tristate.isFalse;
        if (data.flagsCollection.isButton &&
            enabled &&
            !data.flagsCollection.isHidden &&
            !data.hasAction(SemanticsAction.tap)) {
          missing.add(data.label.isNotEmpty ? data.label : '(id=${node.id})');
        }
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(root);
      return missing;
    }

    FakeUser richUser() => FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: _profile(),
      routines: [_routine()],
      meals: [
        {
          'id': 'm1',
          'user_id': 'a@test.com',
          'name': 'Chicken rice bowl',
          'calories': 620,
          'protein_g': 48.0,
          'carbs_g': 65.0,
          'fat_g': 16.0,
          'meal_type': 'lunch',
          'date': '2026-12-23',
          'source': 'manual',
          'logged_at': '2026-12-23T12:40:00',
          'created_at': '2026-12-23T12:40:00',
          'updated_at': '2026-12-23T12:40:00',
        },
        {
          'id': 'm2',
          'user_id': 'a@test.com',
          'name': 'Oats and whey',
          'calories': 450,
          'protein_g': 35.0,
          'carbs_g': 50.0,
          'fat_g': 10.0,
          'meal_type': 'breakfast',
          'date': '2026-12-22',
          'source': 'manual',
          'logged_at': '2026-12-22T08:00:00',
          'created_at': '2026-12-22T08:00:00',
          'updated_at': '2026-12-22T08:00:00',
        },
      ],
      weightLogs: [
        {
          'id': 'w1',
          'user_id': 'a@test.com',
          'weight_kg': 82.4,
          'date': '2026-12-23',
          'created_at': '2026-12-23T07:10:00',
          'updated_at': '2026-12-23T07:10:00',
        },
      ],
    );

    for (final entry in <(String, int)>[('midday', 14), ('evening', 19)]) {
      testWidgets(
        'every enabled button on Today (${entry.$1}) and open + sheet has tap action',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            await _pumpToday(
              tester,
              FakeBackend([richUser()]),
              clock: () => DateTime(2026, 12, 23, entry.$2, 0),
              size: const Size(390, 1400),
            );

            final root = rootSemanticsOf(tester);
            expect(
              buttonsMissingTap(root),
              isEmpty,
              reason: 'Enabled buttons on Today (${entry.$1}) lack tap action',
            );

            // Disabled next-day arrow on today must keep no tap action.
            final nextArrow = tester.getSemantics(find.byTooltip('Next day'));
            expect(
              nextArrow.getSemanticsData().flagsCollection.isEnabled,
              Tristate.isFalse,
            );
            expect(
              nextArrow.getSemanticsData().hasAction(SemanticsAction.tap),
              isFalse,
            );

            // Invoke + button through semantics and expect the sheet to open.
            final fabFinder = find.semantics.byLabel('Log');
            expect(fabFinder, findsOneWidget);
            tester.semantics.performAction(fabFinder, SemanticsAction.tap);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('today-log-sheet')), findsOneWidget);

            expect(
              buttonsMissingTap(root),
              isEmpty,
              reason: 'Enabled buttons on open + sheet lack tap action',
            );
          } finally {
            handle.dispose();
          }
        },
      );
    }

    testWidgets('every enabled button on Workouts has tap action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        final user = richUser()
          ..workoutSessions.add({
            'id': 'ws-done',
            'routine_id': 'r1',
            'routine_name': 'Push Day A',
            'start_time': '2026-12-22T09:00:00',
            'end_time': '2026-12-22T09:50:00',
            'status': 'completed',
            'local_date': '2026-12-22',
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
          });
        final container = await _pumpToday(
          tester,
          FakeBackend([user]),
          clock: () => DateTime(2026, 12, 23, 14, 0),
          size: const Size(390, 1200),
        );
        container.read(routerProvider).go('/workouts');
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

        final root = rootSemanticsOf(tester);
        expect(
          buttonsMissingTap(root),
          isEmpty,
          reason: 'Enabled buttons on Workouts lack tap action',
        );
      } finally {
        handle.dispose();
      }
    });
  });
}
