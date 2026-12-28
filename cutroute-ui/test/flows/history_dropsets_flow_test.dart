import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

/// `~` stands for the non-breaking space that keeps a dropset part together.
String nb(String text) => text.replaceAll('~', '\u00a0');

final _today = DateTime(2026, 12, 28, 19, 0);

Map<String, dynamic> _set(
  String id,
  String exerciseId,
  String name,
  int setNumber,
  double weight,
  int reps, {
  int? drop,
  int? group,
  required int minute,
}) => {
  'id': id,
  'client_id': 'c-$id',
  'exercise_id': exerciseId,
  'exercise_name': name,
  'set_number': setNumber,
  'drop_index': ?drop,
  'superset_group': ?group,
  'weight_kg': weight,
  'reps': reps,
  'completed': true,
  'logged_at':
      '2026-12-28T17:${minute.toString().padLeft(2, '0')}:00.000000+00:00',
};

/// Bench press with a dropset in the middle, in a superset with a row that has
/// one drop, then a curl on its own. Five main sets, eight rows.
List<Map<String, dynamic>> _dropsetSets() => [
  _set('b1', 'ex-bench', 'Bench press', 1, 80, 8, drop: 0, group: 1, minute: 1),
  _set('r1', 'ex-row', 'Barbell row', 1, 70, 10, drop: 0, group: 1, minute: 2),
  _set('r1d', 'ex-row', 'Barbell row', 1, 55, 8, drop: 1, group: 1, minute: 3),
  _set(
    'b2',
    'ex-bench',
    'Bench press',
    2,
    100,
    8,
    drop: 0,
    group: 1,
    minute: 4,
  ),
  _set('d1', 'ex-bench', 'Bench press', 2, 80, 6, drop: 1, group: 1, minute: 5),
  _set('d2', 'ex-bench', 'Bench press', 2, 60, 6, drop: 2, group: 1, minute: 6),
  _set('b3', 'ex-bench', 'Bench press', 3, 75, 7, drop: 0, group: 1, minute: 7),
  _set('c1', 'ex-curl', 'Bicep curl', 1, 20, 12, drop: 0, minute: 8),
];

/// A workout stored before drops and supersets existed.
List<Map<String, dynamic>> _oldSets() => [
  _set('o1', 'ex-bench', 'Bench press', 1, 80, 8, minute: 1),
  _set('o2', 'ex-bench', 'Bench press', 2, 80, 8, minute: 2),
];

Map<String, dynamic> _workout(
  List<Map<String, dynamic>> sets, {
  String status = 'completed',
}) => {
  'id': 'w-1',
  'routine_id': 'rt-1',
  'routine_name': 'Push day',
  'start_time': '2026-12-28T17:00:00',
  'end_time': status == 'completed' ? '2026-12-28T18:00:00' : null,
  'status': status,
  'local_date': '2026-12-28',
  'duration_minutes': 60,
  'record_exercise_ids': <String>[],
  'sets': sets,
};

Map<String, dynamic> _routine() => {
  'id': 'rt-1',
  'name': 'Push day',
  'exercises': [
    {
      'id': 're-1',
      'exercise_id': 'ex-bench',
      'name': 'Bench press',
      'muscle_group': 'chest',
      'sort_order': 1,
      'target_sets': 3,
      'target_reps_min': 8,
      'target_reps_max': 12,
      'start_weight_kg': 60.0,
    },
  ],
};

Map<String, dynamic> _liftPoint(List<Map<String, dynamic>> sets) => {
  'session_id': 'w-1',
  'local_date': '2026-12-28',
  'top_weight_kg': 100.0,
  'top_reps': 8,
  'est_1rm_kg': 126.67,
  'volume_kg': 2805.0,
  'is_pr': false,
  'sets': sets,
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadSdkFonts();
  });

  late FakeBackend backend;
  late FakeUser user;

  void setupBackend({
    List<Map<String, dynamic>>? sessions,
    Map<String, dynamic>? activeSession,
    List<Map<String, dynamic>>? history,
  }) {
    user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutSessions: sessions,
      activeSession: activeSession,
      routines: [_routine()],
      exerciseHistory: {'ex-bench': ?history},
    );
    backend = FakeBackend([user]);
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    required String route,
    Object? extra,
    double width = 390,
    double height = 844,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    DateTime clock() => _today;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(
          InMemoryTokenStore(
            const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
          ),
        ),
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
        liftsClockProvider.overrideWithValue(clock),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = backend;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CutRouteApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(route, extra: extra);
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final benchRow = find.byKey(const Key('exercise-row-ex-bench'));
  final rowRow = find.byKey(const Key('exercise-row-ex-row'));
  final curlRow = find.byKey(const Key('exercise-row-ex-curl'));
  Finder setRow(String id) => find.byKey(Key('past-set-row-$id'));

  String semanticsOf(WidgetTester tester, Finder finder) =>
      tester.getSemantics(finder).getSemanticsData().label;

  final benchLine = nb(
    '80 kg × 8; 100~kg~×~8 →~80~kg~×~6 →~60~kg~×~6; 75 kg × 7',
  );

  group('a finished workout', () {
    testWidgets('counts main sets, adds every row up and writes the dropset', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      setupBackend(sessions: [_workout(_dropsetSets())]);
      await pumpApp(tester, route: '/workout/w-1');

      // Eight rows, five of them main sets.
      expect(find.text('5'), findsOneWidget);
      expect(find.text('sets'), findsOneWidget);
      // 2,805 bench + 1,140 row + 240 curl.
      expect(find.text('4,185 kg'), findsOneWidget);
      expect(find.text('2,805 kg'), findsOneWidget);
      expect(find.text(benchLine), findsOneWidget);
      expect(
        semanticsOf(tester, benchRow),
        'Bench press, Superset A1, 80 kg × 8; 100 kilograms times 8, drop to '
        '80 kilograms times 6, drop to 60 kilograms times 6; 75 kg × 7, '
        '2,805 kg',
      );

      expect(
        find.descendant(of: benchRow, matching: find.text('Superset A1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rowRow, matching: find.text('Superset B1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: curlRow, matching: find.textContaining('Superset')),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('open rows list the drops under their set, and a drop edits', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      setupBackend(sessions: [_workout(_dropsetSets())]);
      await pumpApp(tester, route: '/workout/w-1');
      await tap(tester, benchRow);

      var previousBottom = 0.0;
      for (final id in ['b1', 'b2', 'd1', 'd2', 'b3']) {
        final rect = tester.getRect(setRow(id));
        expect(rect.top, greaterThanOrEqualTo(previousBottom - 0.01));
        expect(rect.height, greaterThanOrEqualTo(48));
        previousBottom = rect.bottom;
      }
      Finder inRow(String id, String text) =>
          find.descendant(of: setRow(id), matching: find.text(text));
      expect(inRow('b2', 'Set 2'), findsOneWidget);
      expect(inRow('b2', '100 × 8'), findsOneWidget);
      expect(inRow('d1', 'Drop 1'), findsOneWidget);
      expect(inRow('d1', '80 × 6'), findsOneWidget);
      expect(inRow('d2', 'Drop 2'), findsOneWidget);
      expect(
        tester.getRect(inRow('d1', 'Drop 1')).left,
        greaterThan(tester.getRect(inRow('b2', 'Set 2')).left + 8),
      );
      expect(semanticsOf(tester, setRow('b2')), 'Set 2, 100 kilograms times 8');
      expect(
        semanticsOf(tester, setRow('d1')),
        'Set 2, drop 1, 80 kilograms times 6',
      );

      await tap(tester, setRow('d1'));
      expect(find.text('Edit set 2, drop 1'), findsOneWidget);
      expect(find.textContaining('Delete'), findsNothing);
      await tap(tester, find.byTooltip('Increase Weight'));
      await tap(tester, find.widgetWithText(ElevatedButton, 'Save'));

      expect(find.byType(NumberStepper), findsNothing);
      expect(backend.workoutSetUpdateCalls.single.setId, 'd1');
      expect(inRow('d1', '82.5 × 6'), findsOneWidget);
      expect(
        find.text(
          nb('80 kg × 8; 100~kg~×~8 →~82.5~kg~×~6 →~60~kg~×~6; 75 kg × 7'),
        ),
        findsOneWidget,
      );
      expect(find.text('4,200 kg'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a main set with drops edits as a set', (tester) async {
      setupBackend(sessions: [_workout(_dropsetSets())]);
      await pumpApp(tester, route: '/workout/w-1');
      await tap(tester, benchRow);
      await tap(tester, setRow('b2'));
      expect(find.text('Edit set 2'), findsOneWidget);
      expect(find.textContaining('Delete'), findsNothing);
    });

    testWidgets('an old workout looks as it did', (tester) async {
      final handle = tester.ensureSemantics();
      setupBackend(sessions: [_workout(_oldSets())]);
      await pumpApp(tester, route: '/workout/w-1');

      expect(find.text('2'), findsOneWidget);
      expect(find.text('1,280 kg'), findsNWidgets(2));
      expect(find.text('80 kg × 8, 8'), findsOneWidget);
      expect(find.textContaining('Superset'), findsNothing);
      expect(
        semanticsOf(tester, benchRow),
        'Bench press, 80 kg × 8, 8, 1,280 kg',
      );
      await tap(tester, benchRow);
      expect(semanticsOf(tester, setRow('o2')), 'Set 2, 80 kilograms times 8');
      expect(find.textContaining('Drop'), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('lift history writes the dropset and speaks it', (tester) async {
    final handle = tester.ensureSemantics();
    setupBackend(
      history: [
        _liftPoint([
          {'set_number': 1, 'drop_index': 0, 'weight_kg': 80, 'reps': 8},
          {'set_number': 2, 'drop_index': 0, 'weight_kg': 100, 'reps': 8},
          {'set_number': 2, 'drop_index': 1, 'weight_kg': 80, 'reps': 6},
          {'set_number': 2, 'drop_index': 2, 'weight_kg': 60, 'reps': 6},
          {'set_number': 3, 'drop_index': 0, 'weight_kg': 75, 'reps': 7},
        ]),
      ],
    );
    await pumpApp(tester, route: '/lifts/ex-bench', extra: 'Bench press');

    final line = find.text(benchLine);
    await tester.scrollUntilVisible(
      line,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(line, findsOneWidget);
    expect(
      semanticsOf(tester, line),
      contains(
        '80 kg × 8; 100 kilograms times 8, drop to 80 kilograms times 6, drop '
        'to 60 kilograms times 6; 75 kg × 7',
      ),
    );
    expect(semanticsOf(tester, line), isNot(contains('→')));
    handle.dispose();
  });

  testWidgets('a bodyweight lift totals the reps of its drops', (tester) async {
    setupBackend(
      history: [
        {
          ..._liftPoint([
            {'set_number': 1, 'drop_index': 0, 'weight_kg': 0, 'reps': 10},
            {'set_number': 2, 'drop_index': 0, 'weight_kg': 0, 'reps': 8},
            {'set_number': 2, 'drop_index': 1, 'weight_kg': 0, 'reps': 6},
          ]),
          'top_weight_kg': 0.0,
          'top_reps': 10,
          'est_1rm_kg': 0.0,
          'volume_kg': 0.0,
        },
      ],
    );
    await pumpApp(tester, route: '/lifts/ex-bench', extra: 'Pull up');

    final line = find.text(nb('10, 8 →~6 reps'));
    await tester.scrollUntilVisible(
      line,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(line, findsOneWidget);
    expect(find.textContaining('24 reps in total'), findsOneWidget);
  });

  group('set counts', () {
    testWidgets('the Today screen counts main sets', (tester) async {
      setupBackend(
        sessions: [_workout(_dropsetSets())],
        activeSession: {
          ..._workout([
            _set('b1', 'ex-bench', 'Bench press', 1, 80, 8, drop: 0, minute: 1),
            _set('d1', 'ex-bench', 'Bench press', 1, 65, 6, drop: 1, minute: 2),
            _set('d2', 'ex-bench', 'Bench press', 1, 50, 6, drop: 2, minute: 3),
          ], status: 'in_progress'),
          'id': 'w-active',
        },
      );
      await pumpApp(tester, route: '/today');

      expect(find.text('1 set logged'), findsOneWidget);
      final finished = find.textContaining('5 sets');
      await tester.scrollUntilVisible(
        finished,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(finished, findsOneWidget);
    });

    testWidgets('the Workouts card and its discard message count main sets', (
      tester,
    ) async {
      // Its routine is gone, so the card offers to discard it.
      setupBackend(
        activeSession: {
          ..._workout([
            _set('b1', 'ex-bench', 'Bench press', 1, 80, 8, drop: 0, minute: 1),
            _set('d1', 'ex-bench', 'Bench press', 1, 65, 6, drop: 1, minute: 2),
          ], status: 'in_progress'),
          'routine_id': 'rt-gone',
        },
      );
      await pumpApp(tester, route: '/workouts');

      expect(find.text('1 set logged'), findsOneWidget);
      await tap(tester, find.widgetWithText(TextButton, 'Discard'));
      expect(
        find.text("You have logged 1 set. This can't be undone."),
        findsOneWidget,
      );
    });

    testWidgets('the rating screen shows the count the server sends', (
      tester,
    ) async {
      setupBackend(activeSession: _workout(_oldSets(), status: 'in_progress'));
      // Not what the app would count itself.
      backend.finishSetsLogged = 7;
      await pumpApp(tester, route: '/workouts');
      await tap(tester, find.text('Resume workout'));
      await tap(tester, find.widgetWithText(OutlinedButton, 'Finish'));
      await tap(tester, find.widgetWithText(ElevatedButton, 'Finish workout'));

      expect(find.byType(WorkoutFeedbackScreen), findsOneWidget);
      expect(find.text('7'), findsWidgets);
      expect(find.text('sets'), findsOneWidget);
      expect(backend.workoutFinishCalls, ['w-1']);
    });
  });

  group('layout at 360x640', () {
    const view = Size(360, 640);

    /// Each part is on one line, with its arrow.
    void expectUnbroken(
      WidgetTester tester,
      Finder finder,
      List<String> parts,
    ) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: finder,
          matching: find.byType(RichText),
          matchRoot: true,
        ),
      );
      final text = paragraph.text.toPlainText();
      var from = 0;
      for (final part in parts) {
        final start = text.indexOf(nb(part), from);
        expect(start, greaterThanOrEqualTo(0), reason: part);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + part.length),
        );
        final lowestTop = boxes
            .map((b) => b.top)
            .reduce((a, b) => a > b ? a : b);
        final highestBottom = boxes
            .map((b) => b.bottom)
            .reduce((a, b) => a < b ? a : b);
        expect(lowestTop, lessThan(highestBottom), reason: '$part was split');
        from = start + part.length;
      }
      expect(paragraph.didExceedMaxLines, isFalse);
      final rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(view.width + 0.01));
    }

    // Long numbers, so the line has to wrap in several places.
    List<Map<String, dynamic>> heavy() => [
      _set('b1', 'ex-bench', 'Bench press', 1, 182.5, 12, drop: 0, minute: 1),
      _set('d1', 'ex-bench', 'Bench press', 1, 147.5, 10, drop: 1, minute: 2),
      _set('d2', 'ex-bench', 'Bench press', 1, 117.5, 10, drop: 2, minute: 3),
      _set('d3', 'ex-bench', 'Bench press', 1, 92.5, 10, drop: 3, minute: 4),
    ];
    const heavyParts = [
      '182.5~kg~×~12',
      '→~147.5~kg~×~10',
      '→~117.5~kg~×~10',
      '→~92.5~kg~×~10',
    ];

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('finished workout with three drops at $scale', (
        tester,
      ) async {
        setupBackend(
          sessions: [
            _workout([
              for (final s in heavy()) {...s, 'superset_group': 1},
              _set(
                'r1',
                'ex-row',
                'Barbell row',
                1,
                70,
                8,
                group: 1,
                minute: 5,
              ),
            ]),
          ],
        );
        await pumpApp(
          tester,
          route: '/workout/w-1',
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        expectNoOverflow(tester);

        final line = find.descendant(
          of: benchRow,
          matching: find.textContaining(nb('182.5~kg')),
        );
        await tester.ensureVisible(line);
        await tester.pumpAndSettle();
        expectUnbroken(tester, line, heavyParts);
        final label = find.descendant(
          of: benchRow,
          matching: find.text('Superset A1'),
        );
        expect(
          tester.getRect(label).bottom,
          lessThanOrEqualTo(tester.getRect(line).top + 0.01),
        );

        await tap(tester, benchRow);
        for (final id in ['b1', 'd1', 'd2', 'd3']) {
          await tester.ensureVisible(setRow(id));
          await tester.pumpAndSettle();
          expectMinTapTarget(tester, setRow(id));
          final rowRect = tester.getRect(setRow(id));
          final texts = find.descendant(
            of: setRow(id),
            matching: find.byType(Text),
          );
          for (var i = 0; i < texts.evaluate().length; i++) {
            final rect = tester.getRect(texts.at(i));
            expect(rect.left, greaterThanOrEqualTo(rowRect.left));
            expect(rect.right, lessThanOrEqualTo(rowRect.right));
            expect(rect.bottom, lessThanOrEqualTo(rowRect.bottom));
          }
        }
        await tap(tester, setRow('d3'));
        expectNoOverflow(tester);
        expect(find.text('Edit set 1, drop 3'), findsOneWidget);
      });

      testWidgets('lift history with three drops at $scale', (tester) async {
        setupBackend(history: [_liftPoint(heavy())]);
        await pumpApp(
          tester,
          route: '/lifts/ex-bench',
          extra: 'Bench press',
          width: view.width,
          height: view.height,
          textScale: scale,
        );
        final line = find.textContaining(nb('182.5~kg~×~12'));
        await tester.scrollUntilVisible(
          line,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(line);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expectUnbroken(tester, line, heavyParts);
      });
    }
  });
}
