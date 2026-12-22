import 'dart:io';

import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

Future<void> _loadRealisticFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  final sep = Platform.pathSeparator;
  final fontFile = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-medium.ttf',
  );
  if (!fontFile.existsSync()) return;
  final bytes = fontFile.readAsBytesSync();
  for (final weight in [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
  ]) {
    final family = GoogleFonts.inter(fontWeight: weight).fontFamily!;
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

void main() {
  final today = DateTime(2026, 12, 22, 14, 0);

  setUpAll(() async {
    await _loadRealisticFonts();
  });

  FakeBackend makeBackend() {
    final monday = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - DateTime.monday),
    );
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: {'step_goal': 10000},
      workoutStatsOverride: {
        'weeks': [
          for (var i = 51; i >= 0; i--)
            () {
              final ws = DateTime(
                monday.year,
                monday.month,
                monday.day - 7 * i,
              );
              final wire =
                  '${ws.year.toString().padLeft(4, '0')}-${ws.month.toString().padLeft(2, '0')}-${ws.day.toString().padLeft(2, '0')}';
              return {
                'week_start': wire,
                'volume_kg': i == 1 ? 33500.0 : 28000.0,
                'sets': 79,
                'minutes': 250,
                'sessions': 4,
              };
            }(),
        ],
        'last_7_days': {
          'volume_kg': 33500.0,
          'sets': 79,
          'minutes': 250,
          'sessions': 4,
        },
        'muscles': [
          {'muscle_group': 'quads', 'sets_7d': 14, 'avg_sets_4w': 13.5},
          {'muscle_group': 'hamstrings', 'sets_7d': 10, 'avg_sets_4w': 9.0},
          {'muscle_group': 'rear_delts', 'sets_7d': 6, 'avg_sets_4w': 5.5},
        ],
        'first_workout_date': '2025-11-10',
      },
      workoutSessions: [
        {
          'id': 'w1',
          'routine_name': 'Upper A',
          'start_time': '2026-12-21T10:00:00Z',
          'end_time': '2026-12-21T11:00:00Z',
          'status': 'completed',
          'local_date': '2026-12-21',
          'duration_minutes': 60,
          'sets': const <Map<String, dynamic>>[],
        },
      ],
      steps: [
        {
          'id': 's1',
          'user_id': 'a@test.com',
          'step_count': 8700,
          'date': '2026-12-15',
          'created_at': '2026-12-15T20:00:00Z',
          'updated_at': '2026-12-15T20:00:00Z',
        },
      ],
      liftsList: [
        {
          'exercise_id': 'ex-rdl',
          'name': 'Romanian deadlift with straps',
          'muscle_group': 'hamstrings',
          'bodyweight': false,
          'points': [
            {
              'session_id': 's1',
              'local_date': '2026-10-13',
              'top_weight_kg': 90.0,
              'top_reps': 8,
            },
            {
              'session_id': 's2',
              'local_date': '2026-12-22',
              'top_weight_kg': 105.0,
              'top_reps': 8,
            },
          ],
        },
        {
          'exercise_id': 'ex-pullup',
          'name': 'Pull-up',
          'muscle_group': 'lats',
          'bodyweight': true,
          'points': [
            {
              'session_id': 'p1',
              'local_date': '2026-11-10',
              'top_weight_kg': 0.0,
              'top_reps': 9,
            },
            {
              'session_id': 'p2',
              'local_date': '2026-12-22',
              'top_weight_kg': 0.0,
              'top_reps': 12,
            },
          ],
        },
      ],
    );
    return FakeBackend([user])..serverTodayOverride = today;
  }

  for (final size in const [Size(390, 844), Size(360, 640)]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets(
        'Workouts & Lifts views hold layout at ${size.width.toInt()}x${size.height.toInt()}, text scale $scale',
        (tester) async {
          final backend = makeBackend();
          final store = InMemoryTokenStore(
            const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
          );
          final container = ProviderContainer(
            overrides: [
              tokenStoreProvider.overrideWithValue(store),
              timezoneProvider.overrideWithValue(() async => 'UTC'),
              workoutsClockProvider.overrideWithValue(() => today),
              liftsClockProvider.overrideWithValue(() => today),
            ],
          );
          addTearDown(container.dispose);
          container.read(apiClientProvider).dio.httpClientAdapter = backend;

          await pumpAtScale(
            tester,
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(home: ProgressScreen()),
            ),
            width: size.width,
            height: size.height,
            textScale: scale,
          );
          await tester.pumpAndSettle();

          final workoutsTab = find.descendant(
            of: find.byType(SegmentedButton<ProgressTab>),
            matching: find.text('Workouts'),
          );
          await tester.ensureVisible(workoutsTab);
          await tester.pumpAndSettle();
          await tester.tap(workoutsTab);
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(tester.takeException(), isNull);

          // Check month grid day numbers stay on one line inside their circles.
          final gridCard = find.byKey(const Key('workouts-month-grid-card'));
          await tester.scrollUntilVisible(
            gridCard,
            300,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(
            find.bySemanticsLabel('Monday 21 December, trained'),
            findsOneWidget,
          );
          for (var day = 1; day <= 31; day++) {
            final dayFinder = find.descendant(
              of: gridCard,
              matching: find.text('$day'),
            );
            expect(
              dayFinder,
              findsOneWidget,
              reason: 'Expected day $day in month grid',
            );
            final textRender = tester.renderObject<RenderParagraph>(dayFinder);
            expect(
              textRender.didExceedMaxLines,
              isFalse,
              reason: 'Day $day exceeded max lines at ${size.width}x$scale',
            );
            final lineCount = textRender.textSize.height > 0
                ? (TextPainter(
                        text: textRender.text,
                        textDirection: textRender.textDirection,
                        textScaler: textRender.textScaler,
                        locale: textRender.locale,
                      )..layout(maxWidth: textRender.size.width))
                      .computeLineMetrics()
                      .length
                : 0;
            expect(
              lineCount,
              1,
              reason:
                  'Day $day wrapped to $lineCount lines at ${size.width}x$scale',
            );
            final circleFinder = find.ancestor(
              of: dayFinder,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Container &&
                    w.decoration is BoxDecoration &&
                    (w.decoration! as BoxDecoration).shape == BoxShape.circle,
              ),
            );
            expect(circleFinder, findsOneWidget);
            final circleRect = tester.getRect(circleFinder);
            final dayRect = tester.getRect(dayFinder);
            expect(
              dayRect.left,
              greaterThanOrEqualTo(circleRect.left - 0.5),
              reason: 'Day $day spilled left of its circle',
            );
            expect(
              dayRect.right,
              lessThanOrEqualTo(circleRect.right + 0.5),
              reason: 'Day $day spilled right of its circle',
            );
            expect(
              dayRect.top,
              greaterThanOrEqualTo(circleRect.top - 0.5),
              reason: 'Day $day spilled above its circle',
            );
            expect(
              dayRect.bottom,
              lessThanOrEqualTo(circleRect.bottom + 0.5),
              reason: 'Day $day spilled below its circle',
            );
            final cellFinder = find.ancestor(
              of: circleFinder,
              matching: find.byType(InkWell),
            );
            expect(
              tester.getSize(cellFinder.first).height,
              greaterThanOrEqualTo(48.0),
              reason: 'Day $day cell shorter than 48 dp',
            );
          }

          // Check 1 year range too.
          final yearChip = find.byKey(const Key('workouts-range-1y'));
          await tester.scrollUntilVisible(
            yearChip,
            -300,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.pumpAndSettle();
          await tester.tap(yearChip);
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(tester.takeException(), isNull);

          // Switch to Lifts view.
          final liftsTab = find.text('Lifts');
          await tester.ensureVisible(liftsTab);
          await tester.pumpAndSettle();
          await tester.tap(liftsTab);
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
