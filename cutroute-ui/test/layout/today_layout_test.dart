import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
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
}
