import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/screens/today_screen.dart';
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
  for (final f in [regular, medium, bold]) {
    if (!f.existsSync()) fail('Missing SDK font ${f.path}');
  }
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
      'Today layout at 360x640 @ ${scale}x has no overflow, 48 dp targets, and >= 12 sp text',
      (tester) async {
        await _loadSdkFonts();
        final today = DateTime(2026, 12, 15, 14, 0);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: {
            'name': 'Jishnu',
            'daily_calorie_target': 2100,
            'daily_protein_target_g': 180,
            'daily_carbs_target_g': 210,
            'daily_fat_target_g': 60,
            'cardio_adds_to_budget': true,
            'onboarding_completed': true,
          },
          meals: [
            {
              'id': 'm1',
              'user_id': 'a@test.com',
              'name': 'Lunch',
              'calories': 1460,
              'protein_g': 118.0,
              'carbs_g': 151.0,
              'fat_g': 43.0,
              'fiber_g': null,
              'meal_type': 'lunch',
              'date': '2026-12-15',
              'source': 'manual',
              'logged_at': '2026-12-15T12:00:00Z',
              'created_at': '2026-12-15T12:00:00Z',
              'updated_at': '2026-12-15T12:00:00Z',
            },
          ],
          cardioSessions: [
            {
              'id': 'c1',
              'user_id': 'a@test.com',
              'activity_type': 'running',
              'intensity': 'moderate',
              'duration_minutes': 25,
              'calories_burned': 140,
              'date': '2026-12-15',
              'created_at': '2026-12-15T08:00:00Z',
              'updated_at': '2026-12-15T08:00:00Z',
            },
          ],
        );
        final backend = FakeBackend([user])..serverTodayOverride = today;
        final store = InMemoryTokenStore(
          const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
        );
        final container = ProviderContainer(
          overrides: [
            tokenStoreProvider.overrideWithValue(store),
            timezoneProvider.overrideWithValue(() async => 'UTC'),
            todayClockProvider.overrideWithValue(() => today),
          ],
        );
        addTearDown(container.dispose);
        container.read(apiClientProvider).dio.httpClientAdapter = backend;

        await pumpAtScale(
          tester,
          const TodayScreen(),
          width: 360,
          height: 640,
          textScale: scale,
          container: container,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        // Header buttons >= 48 dp
        expectMinTapTarget(tester, find.byTooltip('Previous day'));
        expectMinTapTarget(tester, find.byTooltip('Next day'));
        expectMinTapTarget(tester, find.byTooltip('Profile'));

        // All 7 week strip buttons >= 48 x 48 dp at 360 wide
        expectMinTapTarget(
          tester,
          find.descendant(
            of: find.byKey(const Key('today-week-strip')),
            matching: find.byType(InkWell),
          ),
        );

        // Nothing below 12 sp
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

        // At 2.0x text scale the calorie and protein figures stack vertically.
        final kcalRect = tester.getRect(find.text('780'));
        final proRect = tester.getRect(find.text('62 g'));
        if (scale >= 2.0) {
          expect(
            proRect.top,
            greaterThanOrEqualTo(kcalRect.bottom - 1),
            reason: 'Expected protein figure to stack below kcal figure at 2x',
          );
        } else {
          expect(
            (proRect.top - kcalRect.top).abs(),
            lessThan(4.0),
            reason: 'Expected kcal and protein figures side by side at 1x',
          );
        }
      },
    );
  }

  Future<ProviderContainer> pumpTodayRouterApp(
    WidgetTester tester, {
    required double width,
    required double height,
    required double textScale,
    required FakeBackend backend,
    required DateTime today,
  }) async {
    tester.view.physicalSize = Size(width, height);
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    router.go('/today');
    await tester.pumpAndSettle();
    return container;
  }

  FakeUser makeSampleUser() => FakeUser(
    email: 'a@test.com',
    accessToken: 'tok-a',
    profile: {
      'name': 'Jishnu',
      'daily_calorie_target': 2100,
      'daily_protein_target_g': 180,
      'daily_carbs_target_g': 210,
      'daily_fat_target_g': 60,
      'cardio_adds_to_budget': true,
      'onboarding_completed': true,
    },
    meals: [
      {
        'id': 'm1',
        'user_id': 'a@test.com',
        'name': 'Lunch',
        'calories': 1460,
        'protein_g': 118.0,
        'carbs_g': 151.0,
        'fat_g': 43.0,
        'fiber_g': null,
        'meal_type': 'lunch',
        'date': '2026-12-15',
        'source': 'manual',
        'logged_at': '2026-12-15T12:00:00Z',
        'created_at': '2026-12-15T12:00:00Z',
        'updated_at': '2026-12-15T12:00:00Z',
      },
    ],
    cardioSessions: [
      {
        'id': 'c1',
        'user_id': 'a@test.com',
        'activity_type': 'running',
        'intensity': 'moderate',
        'duration_minutes': 25,
        'calories_burned': 140,
        'date': '2026-12-15',
        'created_at': '2026-12-15T08:00:00Z',
        'updated_at': '2026-12-15T08:00:00Z',
      },
    ],
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Today header at 360 wide @ ${scale}x keeps avatar within 16 px of right edge and Yesterday unshrunk',
      (tester) async {
        await _loadSdkFonts();
        final today = DateTime(2026, 12, 15, 14, 0);
        final backend = FakeBackend([makeSampleUser()]);
        await pumpTodayRouterApp(
          tester,
          width: 360,
          height: 640,
          textScale: scale,
          backend: backend,
          today: today,
        );
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final avatarCircle = find.descendant(
          of: find.byTooltip('Profile'),
          matching: find.byType(Container),
        );
        final avatarRect = tester.getRect(avatarCircle);
        expect(
          360.0 - avatarRect.right,
          lessThanOrEqualTo(16.0),
          reason:
              'Avatar circle right edge (${avatarRect.right}) must be within 16 px of 360',
        );

        final yesterdayText = tester.widget<Text>(find.text('Yesterday'));
        final renderedSize = (yesterdayText.style?.fontSize ?? 0) * scale;
        if (scale >= 2.0) {
          // At 360 wide beside three 48 dp buttons (196 px left), "Yesterday"
          // at 2x must not collapse down to its 1x rendered size (24 px).
          expect(
            renderedSize,
            greaterThan(24.0),
            reason:
                'Expected "Yesterday" at ${scale}x to render larger than 1x (24 px), got $renderedSize (base ${yesterdayText.style?.fontSize})',
          );
        } else {
          expect(
            renderedSize,
            greaterThanOrEqualTo(24.0),
            reason:
                'Expected "Yesterday" at ${scale}x to render at >= 24 px, got $renderedSize',
          );
        }
      },
    );
  }

  testWidgets(
    'Status card large bars stay level at 390 wide @ 1x with cardio note under calorie bar',
    (tester) async {
      await _loadSdkFonts();
      final today = DateTime(2026, 12, 15, 14, 0);
      final backend = FakeBackend([makeSampleUser()]);
      await pumpTodayRouterApp(
        tester,
        width: 390,
        height: 844,
        textScale: 1.0,
        backend: backend,
        today: today,
      );
      expectNoOverflow(tester);

      final noteFinder = find.text('includes 140\u00A0kcal from cardio');
      expect(noteFinder, findsOneWidget);

      final largeBars = tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .where((bar) => bar.minHeight == 6)
          .toList();
      expect(largeBars.length, 2);

      final barFinders = find.byWidgetPredicate(
        (w) => w is LinearProgressIndicator && w.minHeight == 6,
      );
      final kcalBarRect = tester.getRect(barFinders.at(0));
      final proteinBarRect = tester.getRect(barFinders.at(1));
      final noteRect = tester.getRect(noteFinder);

      expect(
        (kcalBarRect.top - proteinBarRect.top).abs(),
        lessThan(0.5),
        reason:
            'Calorie bar top (${kcalBarRect.top}) must equal protein bar top (${proteinBarRect.top})',
      );
      expect(
        noteRect.top,
        greaterThanOrEqualTo(kcalBarRect.bottom - 0.5),
        reason:
            'Cardio note (${noteRect.top}) must sit under the calorie bar (${kcalBarRect.bottom})',
      );
    },
  );

  for (final width in [390.0, 360.0]) {
    testWidgets(
      'past day status card keeps units attached and large bars level at ${width.round()} wide with real Roboto',
      (tester) async {
        await _loadSdkFonts();
        final today = DateTime(2026, 12, 15, 14, 0);
        final user = FakeUser(
          email: 'a@test.com',
          accessToken: 'tok-a',
          profile: {
            'name': 'Jishnu',
            'daily_calorie_target': 2100,
            'daily_protein_target_g': 180,
            'daily_carbs_target_g': 210,
            'daily_fat_target_g': 60,
            'cardio_adds_to_budget': true,
            'onboarding_completed': true,
          },
          meals: [
            {
              'id': 'm-yday',
              'user_id': 'a@test.com',
              'name': 'Breakfast',
              'calories': 1240,
              'protein_g': 78.0,
              'carbs_g': 120.0,
              'fat_g': 40.0,
              'fiber_g': null,
              'meal_type': 'breakfast',
              'date': '2026-12-14',
              'source': 'manual',
              'logged_at': '2026-12-14T08:00:00Z',
              'created_at': '2026-12-14T08:00:00Z',
              'updated_at': '2026-12-14T08:00:00Z',
            },
          ],
          cardioSessions: [
            {
              'id': 'c-yday',
              'user_id': 'a@test.com',
              'activity_type': 'running',
              'intensity': 'moderate',
              'duration_minutes': 25,
              'calories_burned': 140,
              'date': '2026-12-14',
              'created_at': '2026-12-14T09:00:00Z',
              'updated_at': '2026-12-14T09:00:00Z',
            },
          ],
        );
        final backend = FakeBackend([user]);
        await pumpTodayRouterApp(
          tester,
          width: width,
          height: 844,
          textScale: 1.0,
          backend: backend,
          today: today,
        );

        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        // Protein caption joins number and unit with non-breaking space.
        final captionFinder = find.text('protein under your 180\u00A0g');
        expect(captionFinder, findsOneWidget);
        expect(find.text('includes 140\u00A0kcal from cardio'), findsOneWidget);
        expect(find.text('Carbs 120 of 210\u00A0g'), findsOneWidget);
        expect(find.text('Fat 40 of 60\u00A0g'), findsOneWidget);

        // "180\u00A0g" must stay together on one line (never orphaned "g").
        final paragraph = tester.renderObject(captionFinder);
        final boxes = (paragraph as dynamic).getBoxesForSelection(
          const TextSelection(
            baseOffset: 0,
            extentOffset: 'protein under your 180\u00A0g'.length,
          ),
        );
        final startOfUnit = 'protein under your '.length;
        final unitBoxes = (paragraph as dynamic).getBoxesForSelection(
          TextSelection(
            baseOffset: startOfUnit,
            extentOffset: 'protein under your 180\u00A0g'.length,
          ),
        );
        final unitLines = {for (final b in unitBoxes) b.top.round()};
        expect(
          unitLines.length,
          1,
          reason: '"180 g" split across lines: $boxes',
        );

        // Both large bars start at the exact same vertical position.
        final barFinders = find.byWidgetPredicate(
          (w) => w is LinearProgressIndicator && w.minHeight == 6,
        );
        expect(barFinders, findsNWidgets(2));
        final kcalBarRect = tester.getRect(barFinders.at(0));
        final proteinBarRect = tester.getRect(barFinders.at(1));
        expect(
          (kcalBarRect.top - proteinBarRect.top).abs(),
          lessThan(0.5),
          reason:
              'Calorie bar top (${kcalBarRect.top}) must equal protein bar top (${proteinBarRect.top})',
        );
      },
    );
  }

  testWidgets(
    'side-by-side large bars stay level when one caption takes two lines and the other takes one',
    (tester) async {
      await _loadSdkFonts();
      final today = DateTime(2026, 12, 15, 14, 0);
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: {
          'name': 'Jishnu',
          'daily_calorie_target': 2100,
          'daily_protein_target_g': 180,
          'daily_carbs_target_g': 210,
          'daily_fat_target_g': 60,
          'cardio_adds_to_budget': false,
          'onboarding_completed': true,
        },
        meals: [
          {
            'id': 'm-yday',
            'user_id': 'a@test.com',
            'name': 'Breakfast',
            'calories': 2100,
            'protein_g': 78.0,
            'carbs_g': 120.0,
            'fat_g': 40.0,
            'fiber_g': null,
            'meal_type': 'breakfast',
            'date': '2026-12-14',
            'source': 'manual',
            'logged_at': '2026-12-14T08:00:00Z',
            'created_at': '2026-12-14T08:00:00Z',
            'updated_at': '2026-12-14T08:00:00Z',
          },
        ],
      );
      final backend = FakeBackend([user]);
      await pumpTodayRouterApp(
        tester,
        width: 360,
        height: 844,
        textScale: 1.0,
        backend: backend,
        today: today,
      );

      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();

      // Verify kcal caption is 1 line ("on target") and protein caption wraps to 2 lines.
      final kcalCaption = find.text('on target');
      final proCaption = find.text('protein under your 180\u00A0g');
      expect(kcalCaption, findsOneWidget);
      expect(proCaption, findsOneWidget);

      final kcalBoxes = (tester.renderObject(kcalCaption) as dynamic)
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 9),
          );
      final proBoxes = (tester.renderObject(proCaption) as dynamic)
          .getBoxesForSelection(
            const TextSelection(
              baseOffset: 0,
              extentOffset: 'protein under your 180\u00A0g'.length,
            ),
          );
      final kcalLines = {for (final b in kcalBoxes) b.top.round()}.length;
      final proLines = {for (final b in proBoxes) b.top.round()}.length;
      expect(kcalLines, 1);
      expect(proLines, 2);

      final barFinders = find.byWidgetPredicate(
        (w) => w is LinearProgressIndicator && w.minHeight == 6,
      );
      expect(barFinders, findsNWidgets(2));
      final kcalBarRect = tester.getRect(barFinders.at(0));
      final proteinBarRect = tester.getRect(barFinders.at(1));
      expect(
        (kcalBarRect.top - proteinBarRect.top).abs(),
        lessThan(0.5),
        reason:
            'Calorie bar top (${kcalBarRect.top}) must equal protein bar top (${proteinBarRect.top})',
      );
    },
  );
}
