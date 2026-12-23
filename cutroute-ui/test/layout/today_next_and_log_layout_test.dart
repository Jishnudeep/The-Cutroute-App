import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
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

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Today Next and Logged today hold at 360x640 @ ${scale}x with headings, 48 dp targets, and >= 12 sp text',
      (tester) async {
        await _loadSdkFonts();
        final semanticsHandle = tester.ensureSemantics();

        final today = DateTime(2026, 12, 15, 19, 0);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: {
            'name': 'Jishnu',
            'step_goal': 10000,
            'daily_calorie_target': 2100,
            'daily_protein_target_g': 180,
            'daily_carbs_target_g': 210,
            'daily_fat_target_g': 60,
            'onboarding_completed': true,
          },
          routines: [
            {
              'id': 'r1',
              'name': 'Push Day A',
              'exercises': [
                {
                  'id': 're1',
                  'exercise_id': 'ex-bench',
                  'name': 'Bench Press',
                  'muscle_group': 'chest',
                  'sort_order': 0,
                  'target_sets': 3,
                  'target_reps_min': 8,
                  'target_reps_max': 12,
                },
              ],
            },
          ],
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
              'date': '2026-12-15',
              'source': 'photo',
              'logged_at': '2026-12-15T12:40:00',
              'created_at': '2026-12-15T12:40:00',
              'updated_at': '2026-12-15T12:40:00',
            },
            {
              'id': 'm2',
              'user_id': 'a@test.com',
              'name': 'Salmon, rice and broccoli',
              'calories': 580,
              'protein_g': 44.0,
              'carbs_g': 52.0,
              'fat_g': 18.0,
              'meal_type': 'dinner',
              'date': '2026-12-14',
              'source': 'manual',
              'logged_at': '2026-12-14T19:00:00',
              'created_at': '2026-12-14T19:00:00',
              'updated_at': '2026-12-14T19:00:00',
            },
          ],
          steps: [
            {
              'id': 's1',
              'user_id': 'a@test.com',
              'step_count': 6240,
              'date': '2026-12-15',
            },
          ],
          weightLogs: [
            {
              'id': 'w1',
              'user_id': 'a@test.com',
              'weight_kg': 82.4,
              'date': '2026-12-14',
              'created_at': '2026-12-14T07:10:00',
              'updated_at': '2026-12-14T07:10:00',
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
              'date': '2026-12-15',
              'created_at': '2026-12-15T16:00:00',
              'updated_at': '2026-12-15T16:00:00',
            },
          ],
        );

        final backend = FakeBackend([user])..serverTodayOverride = today;
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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
            child: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 640),
                textScaler: TextScaler.linear(scale),
              ),
              child: MaterialApp.router(
                theme: AppTheme.darkTheme,
                routerConfig: router,
              ),
            ),
          ),
        );
        router.go('/today');
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        await tester.scrollUntilVisible(
          find.text('Next'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(find.text('Next')).flagsCollection.isHeader,
          isTrue,
        );
        await tester.scrollUntilVisible(
          find.widgetWithText(OutlinedButton, 'Start'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expectMinTapTarget(
          tester,
          find.widgetWithText(OutlinedButton, 'Start'),
        );
        await tester.scrollUntilVisible(
          find.widgetWithText(FilledButton, 'Review'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, find.widgetWithText(FilledButton, 'Review'));

        await tester.scrollUntilVisible(
          find.text('Logged today'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expect(
          tester
              .getSemantics(find.text('Logged today'))
              .flagsCollection
              .isHeader,
          isTrue,
        );

        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          final size = text.style?.fontSize;
          if (size != null) {
            expect(
              size,
              greaterThanOrEqualTo(12.0),
              reason: 'Text "${text.data}" has fontSize $size < 12',
            );
          }
        }
        semanticsHandle.dispose();
      },
    );
  }

  testWidgets('12-hour times at 1x align all logged row icons on one left edge', (
    tester,
  ) async {
    await _loadSdkFonts();
    final today = DateTime(2026, 12, 15, 19, 0);
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: {
        'name': 'Jishnu',
        'daily_calorie_target': 2100,
        'daily_protein_target_g': 180,
        'onboarding_completed': true,
      },
      weightLogs: [
        {
          'id': 'w1',
          'user_id': 'a@test.com',
          'weight_kg': 82.4,
          'date': '2026-12-15',
          'created_at': '2026-12-15T08:05:00',
          'updated_at': '2026-12-15T08:05:00',
        },
      ],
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
          'date': '2026-12-15',
          'source': 'manual',
          'logged_at': '2026-12-15T12:40:00',
          'created_at': '2026-12-15T12:40:00',
          'updated_at': '2026-12-15T12:40:00',
        },
      ],
      workoutSessions: [
        {
          'id': 'ws1',
          'routine_name': 'Push Day A',
          'start_time': '2026-12-15T18:00:00',
          'end_time': '2026-12-15T18:45:00',
          'status': 'completed',
          'local_date': '2026-12-15',
          'duration_minutes': 45,
        },
      ],
      cardioSessions: [
        {
          'id': 'c1',
          'user_id': 'a@test.com',
          'activity_type': 'running',
          'duration_minutes': 30,
          'date': '2026-12-15',
          'created_at': '2026-12-16T09:00:00',
          'updated_at': '2026-12-16T09:00:00',
        },
      ],
    );

    final backend = FakeBackend([user])..serverTodayOverride = today;
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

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
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 1400),
            textScaler: TextScaler.linear(1.0),
            alwaysUse24HourFormat: false,
          ),
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      ),
    );
    router.go('/today');
    await tester.pumpAndSettle();

    final list = find.byType(ListView).first;
    final iconXs = [
      tester
          .getTopLeft(
            find.descendant(
              of: list,
              matching: find.byIcon(Icons.monitor_weight_outlined),
            ),
          )
          .dx,
      tester
          .getTopLeft(
            find.descendant(
              of: list,
              matching: find.byIcon(Icons.restaurant_outlined),
            ),
          )
          .dx,
      tester
          .getTopLeft(
            find.descendant(
              of: list,
              matching: find.byIcon(Icons.fitness_center),
            ),
          )
          .dx,
      tester
          .getTopLeft(
            find.descendant(
              of: list,
              matching: find.byIcon(Icons.directions_run),
            ),
          )
          .dx,
    ];
    for (final x in iconXs.skip(1)) {
      expect(x, iconXs.first);
    }

    for (final timeLabel in const ['8:05 AM', '12:40 PM', '6:00 PM']) {
      final timeFinder = find.text(timeLabel);
      expect(timeFinder, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(timeFinder);
      final el = tester.element(timeFinder);
      final style = DefaultTextStyle.of(el).style.merge(paragraph.text.style);
      final painter = TextPainter(
        text: TextSpan(text: timeLabel, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(el),
        maxLines: 1,
      )..layout();
      try {
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(painter.width),
          reason:
              'Time "$timeLabel" box (${paragraph.size.width}) is narrower than text (${painter.width})',
        );
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: 'Time "$timeLabel" exceeded one line',
        );
      } finally {
        painter.dispose();
      }
    }
  });

  testWidgets(
    'at 360 wide and 2x with real Roboto, Review my day is one line and logged title is at least 220 px wide',
    (tester) async {
      await _loadSdkFonts();
      final today = DateTime(2026, 12, 15, 19, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: {
          'name': 'Jishnu',
          'step_goal': 10000,
          'daily_calorie_target': 2100,
          'daily_protein_target_g': 180,
          'onboarding_completed': true,
        },
        routines: [
          {
            'id': 'r1',
            'name': 'Push Day A',
            'exercises': [
              {
                'id': 're1',
                'exercise_id': 'ex-bench',
                'name': 'Bench Press',
                'muscle_group': 'chest',
                'sort_order': 0,
                'target_sets': 3,
                'target_reps_min': 8,
                'target_reps_max': 12,
              },
            ],
          },
        ],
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
            'date': '2026-12-15',
            'source': 'manual',
            'logged_at': '2026-12-15T12:40:00',
            'created_at': '2026-12-15T12:40:00',
            'updated_at': '2026-12-15T12:40:00',
          },
        ],
      );

      final backend = FakeBackend([user])..serverTodayOverride = today;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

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
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2.0),
              alwaysUse24HourFormat: false,
            ),
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        ),
      );
      router.go('/today');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Review my day'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final reviewParagraph = tester.renderObject<RenderParagraph>(
        find.text('Review my day'),
      );
      final reviewBoxes = reviewParagraph.getBoxesForSelection(
        const TextSelection(
          baseOffset: 0,
          extentOffset: 'Review my day'.length,
        ),
      );
      final reviewLines = {for (final b in reviewBoxes) b.top.round()};
      expect(reviewLines.length, 1);
      final reviewBtnFinder = find.widgetWithText(FilledButton, 'Review');
      expect(
        tester.getTopLeft(reviewBtnFinder).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.text('Review my day')).dy,
        ),
      );

      await tester.scrollUntilVisible(
        find.text('Lunch, 620 kcal'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final titleBox = tester.renderObject<RenderBox>(
        find.text('Lunch, 620 kcal'),
      );
      expect(titleBox.constraints.maxWidth, greaterThanOrEqualTo(220.0));
      expect(
        tester.getBottomLeft(find.text('12:40 PM')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Lunch, 620 kcal')).dy),
      );
      expect(
        tester.getTopLeft(find.byIcon(Icons.restaurant_outlined)).dx,
        lessThan(tester.getTopLeft(find.text('Lunch, 620 kcal')).dx),
      );
      expectNoOverflow(tester);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'logged row text and badge stay left of the + button at 360x800 @ ${scale}x with long meal name',
      (tester) async {
        await _loadSdkFonts();
        final today = DateTime(2026, 12, 15, 19, 0);
        const longName =
            'Chicken rice bowl with roasted vegetables and peanut sauce';
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: {
            'name': 'Jishnu',
            'step_goal': 10000,
            'daily_calorie_target': 2100,
            'daily_protein_target_g': 180,
            'onboarding_completed': true,
          },
          meals: [
            {
              'id': 'm1',
              'user_id': 'a@test.com',
              'name': longName,
              'calories': 620,
              'protein_g': 48.0,
              'carbs_g': 65.0,
              'fat_g': 16.0,
              'meal_type': 'lunch',
              'date': '2026-12-15',
              'source': 'photo',
              'logged_at': '2026-12-15T12:40:00',
              'created_at': '2026-12-15T12:40:00',
              'updated_at': '2026-12-15T12:40:00',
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
              'date': '2026-12-15',
              'created_at': '2026-12-15T16:00:00',
              'updated_at': '2026-12-15T16:00:00',
            },
          ],
        );

        final backend = FakeBackend([user])..serverTodayOverride = today;
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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
            child: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 800),
                textScaler: TextScaler.linear(scale),
                alwaysUse24HourFormat: false,
              ),
              child: MaterialApp.router(
                theme: AppTheme.darkTheme,
                routerConfig: router,
              ),
            ),
          ),
        );
        router.go('/today');
        await tester.pumpAndSettle();

        final fabRect = tester.getRect(find.byKey(const Key('today-log-fab')));
        final mealSubtitle = find.textContaining('48 g protein');
        final list = find.byType(ListView).first;
        await tester.scrollUntilVisible(
          mealSubtitle,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        for (final label in [
          'Lunch, 620 kcal',
          'Estimate',
          '$longName, 48 g protein',
          'Running, 30 min',
        ]) {
          final finder = find.descendant(of: list, matching: find.text(label));
          expect(finder, findsOneWidget, reason: 'Missing "$label"');
          final rect = tester.getRect(finder);
          expect(
            rect.right,
            lessThanOrEqualTo(fabRect.left),
            reason:
                '"$label" right edge (${rect.right}) must be left of + button (${fabRect.left})',
          );
        }

        if (scale >= 2.0) {
          final titleBox = tester.renderObject<RenderBox>(
            find.text('Lunch, 620 kcal'),
          );
          expect(titleBox.constraints.maxWidth, greaterThanOrEqualTo(220.0));
        }
        expectNoOverflow(tester);
      },
    );
  }
}
