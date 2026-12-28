import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/core/widgets/kinetic_card.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

Map<String, dynamic> _exJson(
  String id,
  String exerciseId,
  String name,
  String muscle,
  int sortOrder, {
  int sets = 3,
  int? supersetGroup,
}) => {
  'id': id,
  'exercise_id': exerciseId,
  'name': name,
  'muscle_group': muscle,
  'sort_order': sortOrder,
  'target_sets': sets,
  'target_reps_min': 8,
  'target_reps_max': 12,
  'start_weight_kg': 60.0,
  'superset_group': ?supersetGroup,
};

Map<String, dynamic> _fourExerciseRoutine({
  String id = 'r-1',
  String name = 'Upper A',
  List<int?> groups = const [null, null, null, null],
}) => {
  'id': id,
  'name': name,
  'exercises': [
    _exJson(
      're-1',
      'ex-bench',
      'Bench Press',
      'chest',
      1,
      supersetGroup: groups[0],
    ),
    _exJson(
      're-2',
      'ex-row',
      'Barbell Row',
      'back',
      2,
      supersetGroup: groups[1],
    ),
    _exJson(
      're-3',
      'ex-curl',
      'Bicep Curl',
      'biceps',
      3,
      supersetGroup: groups[2],
    ),
    _exJson(
      're-4',
      'ex-press',
      'Overhead Press',
      'shoulders',
      4,
      supersetGroup: groups[3],
    ),
  ],
};

void main() {
  late FakeBackend backend;
  late ProviderContainer container;
  late List<String> announcements;

  Future<void> pumpRealApp(
    WidgetTester tester, {
    List<Map<String, dynamic>>? routines,
    Size size = const Size(800, 2200),
    double textScale = 1.0,
    bool interceptSave422 = false,
  }) async {
    announcements = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
          message,
        ) async {
          if (message is Map && message['type'] == 'announce') {
            final data = message['data'];
            if (data is Map && data['message'] is String) {
              announcements.add(data['message'] as String);
            }
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ),
    );

    backend = FakeBackend([
      FakeUser(
        email: 'a@example.com',
        accessToken: 'tok-a',
        routines: routines ?? [_fourExerciseRoutine()],
      ),
    ]);
    backend.exercises.addAll([
      {'id': 'ex-row', 'name': 'Barbell Row', 'muscle_group': 'back'},
      {'id': 'ex-curl', 'name': 'Bicep Curl', 'muscle_group': 'biceps'},
      {'id': 'ex-press', 'name': 'Overhead Press', 'muscle_group': 'shoulders'},
      {
        'id': 'ex-incline',
        'name': 'Incline Dumbbell Press',
        'muscle_group': 'chest',
      },
    ]);

    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(
          InMemoryTokenStore(const Tokens(access: 'tok-a', refresh: 'ref-a')),
        ),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
      ],
    );
    addTearDown(container.dispose);

    final dio = container.read(apiClientProvider).dio;
    if (interceptSave422) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'PUT' &&
                options.path.startsWith('/api/routines/')) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response(
                    requestOptions: options,
                    statusCode: 422,
                    data: {
                      'detail':
                          'A superset needs two or more exercises next to each other in the routine.',
                    },
                  ),
                ),
              );
              return;
            }
            handler.next(options);
          },
        ),
      );
    }
    dio.httpClientAdapter = backend;

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CutRouteApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/workouts');
    await tester.pumpAndSettle();
    expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
  }

  Future<void> openRoutinePreview(WidgetTester tester, String name) async {
    final routineFinder = find.text(name);
    await tester.ensureVisible(routineFinder);
    await tester.pumpAndSettle();
    await tester.tap(routineFinder);
    await tester.pumpAndSettle();
  }

  Future<void> openEditRoutine(WidgetTester tester, String name) async {
    await openRoutinePreview(tester, name);
    final editFinder = find.text('Edit');
    await tester.ensureVisible(editFinder);
    await tester.pumpAndSettle();
    await tester.tap(editFinder);
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsOneWidget);
  }

  Finder linkButtonBetween(String upper, String lower) =>
      find.bySemanticsLabel('Link $upper and $lower as a superset');

  Finder unlinkButtonBetween(String upper, String lower) =>
      find.bySemanticsLabel('Unlink $upper and $lower');

  Future<void> dragCard(WidgetTester tester, int fromIndex, int toIndex) async {
    final handles = find.byType(ReorderableDragStartListener);
    final start = tester.getCenter(handles.at(fromIndex));
    final cards = find.byType(KineticCard);
    final targetRect = tester.getRect(cards.at(toIndex));
    // Aim at the center of the target card (slightly past its midpoint in the
    // drag direction) so ReorderableListView places the card at toIndex
    // rather than overshooting by one.
    final targetY = toIndex > fromIndex
        ? targetRect.center.dy + 10
        : targetRect.center.dy - 10;
    final totalDeltaY = targetY - start.dy;
    final gesture = await tester.startGesture(start);
    await tester.pump();
    const steps = 16;
    for (var i = 1; i <= steps; i++) {
      await gesture.moveBy(Offset(0, totalDeltaY / steps));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  List<String> exerciseOrderInEditor() => container
      .read(routineEditorControllerProvider)
      .exercises
      .map((e) => e.name ?? '')
      .toList();

  group('Supersets in routine editor', () {
    testWidgets(
      'link two, link three, unlink middle of three and four, save and reopen',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpRealApp(tester);
          await openEditRoutine(tester, 'Upper A');

          // 3 gap buttons for 4 exercises (none under the last card).
          expect(find.text('Link as superset'), findsNWidgets(3));
          expect(find.text('Unlink'), findsNothing);

          // Link Bench Press and Barbell Row.
          await tester.tap(linkButtonBetween('Bench Press', 'Barbell Row'));
          await tester.pumpAndSettle();

          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(find.textContaining('Superset'), findsNWidgets(2));
          expect(find.text('Unlink'), findsOneWidget);
          expect(find.text('Link as superset'), findsNWidgets(2));
          expect(
            announcements,
            contains('Bench Press and Barbell Row are now a superset'),
          );

          // Link third (Bicep Curl) to form A1, B1, C1.
          await tester.tap(linkButtonBetween('Barbell Row', 'Bicep Curl'));
          await tester.pumpAndSettle();

          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(find.text('C1'), findsOneWidget);

          // Middle card (B1) has square left corners so the accent bar is straight.
          final middleCardId = container
              .read(routineEditorControllerProvider)
              .exercises[1]
              .cardId!;
          final middleClip = tester.widget<ClipRRect>(
            find.ancestor(
              of: find.byKey(ValueKey('superset-bar-$middleCardId')),
              matching: find.byType(ClipRRect),
            ),
          );
          expect(
            middleClip.borderRadius.resolve(TextDirection.ltr),
            const BorderRadius.only(
              topLeft: Radius.zero,
              topRight: Radius.circular(16),
              bottomLeft: Radius.zero,
              bottomRight: Radius.circular(16),
            ),
          );

          // Unlink gap between B1 and C1 -> A1, B1 remain linked; C1 becomes 3.
          await tester.tap(unlinkButtonBetween('Barbell Row', 'Bicep Curl'));
          await tester.pumpAndSettle();

          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(find.text('C1'), findsNothing);
          expect(find.text('3.'), findsOneWidget);
          expect(
            announcements,
            contains('Barbell Row and Bicep Curl are no longer linked'),
          );

          // Link all four, then unlink middle gap -> A1, B1 and A2, B2.
          await tester.tap(linkButtonBetween('Barbell Row', 'Bicep Curl'));
          await tester.pumpAndSettle();
          await tester.tap(linkButtonBetween('Bicep Curl', 'Overhead Press'));
          await tester.pumpAndSettle();
          expect(find.text('D1'), findsOneWidget);

          await tester.tap(unlinkButtonBetween('Barbell Row', 'Bicep Curl'));
          await tester.pumpAndSettle();

          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(find.text('A2'), findsOneWidget);
          expect(find.text('B2'), findsOneWidget);

          // Check bar ends between the two supersets (only 2 gap bars: gap 0 and gap 2).
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith(
                    'superset-gap-bar-',
                  ),
            ),
            findsNWidgets(2),
          );

          // Linked left corners are square (radius 0); unlinked corners stay 16.
          final editorExercises = container
              .read(routineEditorControllerProvider)
              .exercises;
          BorderRadius radiusFor(int index) {
            final cardId = editorExercises[index].cardId!;
            final clip = tester.widget<ClipRRect>(
              find.ancestor(
                of: find.byKey(ValueKey('superset-bar-$cardId')),
                matching: find.byType(ClipRRect),
              ),
            );
            return clip.borderRadius.resolve(TextDirection.ltr);
          }

          expect(
            radiusFor(0),
            const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.zero,
              bottomRight: Radius.circular(16),
            ),
          );
          expect(
            radiusFor(1),
            const BorderRadius.only(
              topLeft: Radius.zero,
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          );
          expect(
            radiusFor(2),
            const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.zero,
              bottomRight: Radius.circular(16),
            ),
          );
          expect(
            radiusFor(3),
            const BorderRadius.only(
              topLeft: Radius.zero,
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          );

          // Check card semantics.
          final benchNode = tester.getSemantics(
            find.byTooltip('Superset A1, change Bench Press'),
          );
          expect(benchNode.label, contains('Superset A1, change Bench Press'));

          // Save sends superset_group and reopening shows them.
          await tester.tap(find.text('Save routine'));
          await tester.pumpAndSettle();

          expect(backend.updateBodies, hasLength(1));
          final sent = (backend.updateBodies.single['exercises'] as List)
              .cast<Map<String, dynamic>>();
          expect(sent.map((e) => e['superset_group']).toList(), [1, 1, 2, 2]);

          await openEditRoutine(tester, 'Upper A');
          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(find.text('A2'), findsOneWidget);
          expect(find.text('B2'), findsOneWidget);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'Discard changes? appears after only linking and not after link plus unlink',
      (tester) async {
        await pumpRealApp(tester);
        await openEditRoutine(tester, 'Upper A');

        await tester.tap(linkButtonBetween('Bench Press', 'Barbell Row'));
        await tester.pumpAndSettle();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);

        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();

        await tester.tap(unlinkButtonBetween('Bench Press', 'Barbell Row'));
        await tester.pumpAndSettle();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      },
    );

    testWidgets(
      'reorder member out, outside exercise in between, and inside superset',
      (tester) async {
        await pumpRealApp(
          tester,
          routines: [
            _fourExerciseRoutine(groups: [1, 1, 1, null]),
          ],
        );
        await openEditRoutine(tester, 'Upper A');
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);
        expect(find.text('C1'), findsOneWidget);

        // Reorder inside superset (A1 -> B1 position).
        await dragCard(tester, 0, 1);
        expect(exerciseOrderInEditor(), [
          'Barbell Row',
          'Bench Press',
          'Bicep Curl',
          'Overhead Press',
        ]);
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);
        expect(find.text('C1'), findsOneWidget);
        expect(
          find.byTooltip('Superset A1, change Barbell Row'),
          findsOneWidget,
        );
        expect(
          find.byTooltip('Superset B1, change Bench Press'),
          findsOneWidget,
        );

        // Reorder outside exercise (Overhead Press, index 3) in between index 0 and 1.
        await dragCard(tester, 3, 1);
        expect(exerciseOrderInEditor(), [
          'Barbell Row',
          'Overhead Press',
          'Bench Press',
          'Bicep Curl',
        ]);
        // Now: [Barbell Row(null), Overhead Press(null), Bench Press(A1), Bicep Curl(B1)].
        expect(find.text('1.'), findsOneWidget);
        expect(find.text('2.'), findsOneWidget);
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);
        expect(find.text('C1'), findsNothing);

        // Reorder a member out (Bicep Curl at index 3 to index 0).
        await dragCard(tester, 3, 0);
        expect(exerciseOrderInEditor(), [
          'Bicep Curl',
          'Barbell Row',
          'Overhead Press',
          'Bench Press',
        ]);
        expect(find.text('A1'), findsNothing);
        expect(find.text('B1'), findsNothing);
      },
    );

    testWidgets(
      'remove plus Undo for pair, middle of triple, after reorder, and after duplicate re-add',
      (tester) async {
        await pumpRealApp(
          tester,
          routines: [
            _fourExerciseRoutine(groups: [1, 1, null, null]),
          ],
        );
        await openEditRoutine(tester, 'Upper A');

        // Remove second member of pair -> first becomes unlinked; Undo relinks.
        await tester.tap(find.byTooltip('Remove exercise').at(1));
        await tester.pumpAndSettle();
        expect(find.text('A1'), findsNothing);
        expect(find.text('1.'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);

        // Link third (C1), remove middle (B1) -> A1 & B1 remain; Undo restores A1, B1, C1.
        await tester.tap(linkButtonBetween('Barbell Row', 'Bicep Curl'));
        await tester.pumpAndSettle();
        expect(find.text('C1'), findsOneWidget);
        await tester.tap(find.byTooltip('Remove exercise').at(1));
        await tester.pumpAndSettle();
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);
        expect(find.text('C1'), findsNothing);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('A1'), findsOneWidget);
        expect(find.text('B1'), findsOneWidget);
        expect(find.text('C1'), findsOneWidget);

        // Remove middle, reorder Bench Press and Bicep Curl, Undo -> does not falsely relink.
        await tester.tap(find.byTooltip('Remove exercise').at(1));
        await tester.pumpAndSettle();
        final undoAfterReorder = tester
            .widget<SnackBar>(find.byType(SnackBar))
            .action!
            .onPressed;
        await dragCard(tester, 0, 1);
        undoAfterReorder();
        await tester.pumpAndSettle();
        expect(find.text('A1'), findsNothing);

        // Remove Bench Press (index 2 after the swap + Undo above), add it back
        // via Add exercise, then Undo -> duplicate message.
        expect(exerciseOrderInEditor(), [
          'Bicep Curl',
          'Barbell Row',
          'Bench Press',
          'Overhead Press',
        ]);
        await tester.tap(find.byTooltip('Remove exercise').at(2));
        await tester.pumpAndSettle();
        final undoAfterReAdd = tester
            .widget<SnackBar>(find.byType(SnackBar))
            .action!
            .onPressed;
        await tester.tap(find.text('Add exercise'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Bench Press'),
          ),
        );
        await tester.pumpAndSettle();
        undoAfterReAdd();
        await tester.pumpAndSettle();
        expect(
          find.text('Bench Press is already in this routine'),
          findsOneWidget,
        );
        expect(find.text('Bench Press'), findsOneWidget);
      },
    );

    testWidgets('change exercise keeps link and Undo keeps link', (
      tester,
    ) async {
      await pumpRealApp(
        tester,
        routines: [
          _fourExerciseRoutine(groups: [1, 1, null, null]),
        ],
      );
      await openEditRoutine(tester, 'Upper A');

      await tester.tap(find.byTooltip('Superset A1, change Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Incline Dumbbell Press'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byTooltip('Superset A1, change Incline Dumbbell Press'),
        findsOneWidget,
      );
      expect(find.text('B1'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Superset A1, change Bench Press'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);
    });

    testWidgets(
      'Add exercise disables existing exercises and refuses server-deduped create',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpRealApp(tester);
          await openEditRoutine(tester, 'Upper A');

          await tester.tap(find.text('Add exercise'));
          await tester.pumpAndSettle();

          expect(find.text('Already in this routine'), findsNWidgets(4));
          final benchTile = find.ancestor(
            of: find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text('Bench Press'),
            ),
            matching: find.byType(ListTile),
          );
          expect(tester.widget<ListTile>(benchTile).enabled, isFalse);
          expect(
            tester.getSemantics(benchTile).flagsCollection.isEnabled,
            Tristate.isFalse,
          );

          await tester.tap(benchTile);
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);

          // Create with the name of an exercise that is already in (different spacing/case).
          await tester.enterText(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(TextField),
            ),
            '  bench press  ',
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text("Create 'bench press'"));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
          await tester.pumpAndSettle();

          expect(
            find.text('Bench Press is already in this routine'),
            findsOneWidget,
          );
          expect(find.text('Exercises (4)'), findsOneWidget);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets('routine with a duplicate opens, links, saves', (tester) async {
      await pumpRealApp(
        tester,
        routines: [
          {
            'id': 'r-dup',
            'name': 'Double Bench',
            'exercises': [
              _exJson('re-1', 'ex-bench', 'Bench Press', 'chest', 1),
              _exJson('re-2', 'ex-bench', 'Bench Press', 'chest', 2, sets: 4),
            ],
          },
        ],
      );
      await openEditRoutine(tester, 'Double Bench');

      await tester.tap(linkButtonBetween('Bench Press', 'Bench Press'));
      await tester.pumpAndSettle();
      expect(find.text('A1'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);

      await tester.tap(find.text('Save routine'));
      await tester.pumpAndSettle();
      expect(backend.updateBodies, hasLength(1));
      final sent = (backend.updateBodies.single['exercises'] as List)
          .cast<Map<String, dynamic>>();
      expect(sent.map((e) => e['superset_group']).toList(), [1, 1]);
    });

    testWidgets('server refusal shows error banner and keeps draft intact', (
      tester,
    ) async {
      await pumpRealApp(
        tester,
        interceptSave422: true,
        routines: [
          _fourExerciseRoutine(groups: [1, 1, null, null]),
        ],
      );
      await openEditRoutine(tester, 'Upper A');

      await tester.tap(find.text('Save routine'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'A superset needs two or more exercises next to each other in the routine.',
        ),
        findsOneWidget,
      );
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('A1'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);
    });

    testWidgets(
      'second tap on Save sends nothing twice while editing supersets',
      (tester) async {
        await pumpRealApp(tester, routines: [_fourExerciseRoutine()]);
        // Hold PUT via interceptor inside the test.
        final hold = Completer<void>();
        var putCount = 0;
        container
            .read(apiClientProvider)
            .dio
            .interceptors
            .insert(
              0,
              InterceptorsWrapper(
                onRequest: (options, handler) async {
                  if (options.method == 'PUT' &&
                      options.path.startsWith('/api/routines/')) {
                    putCount++;
                    await hold.future;
                  }
                  handler.next(options);
                },
              ),
            );
        await openEditRoutine(tester, 'Upper A');
        await tester.tap(linkButtonBetween('Bench Press', 'Barbell Row'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save routine'));
        await tester.pump();
        await tester.tap(find.byType(KineticButton), warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        expect(
          tester.widget<KineticButton>(find.byType(KineticButton)).isLoading,
          isTrue,
        );
        expect(putCount, 1);

        hold.complete();
        await tester.pumpAndSettle();
        expect(putCount, 1);
        expect(backend.updateBodies, hasLength(1));
      },
    );

    testWidgets(
      'routine preview sheet shows labels, bars, and spoken semantics',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpRealApp(
            tester,
            routines: [
              _fourExerciseRoutine(groups: [1, 1, null, null]),
            ],
          );
          await openRoutinePreview(tester, 'Upper A');

          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith(
                    'preview-superset-bar-',
                  ),
            ),
            findsNWidgets(2),
          );
          expect(
            find.bySemanticsLabel('superset A1, Bench Press, 3 sets'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('superset B1, Barbell Row, 3 sets'),
            findsOneWidget,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'routine preview sheet sorts out-of-order exercises by sort_order',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpRealApp(
            tester,
            routines: [
              {
                'id': 'r-unordered',
                'name': 'Unordered Upper',
                'exercises': [
                  _exJson(
                    're-1',
                    'ex-bench',
                    'Bench Press',
                    'chest',
                    1,
                    supersetGroup: 1,
                  ),
                  _exJson('re-3', 'ex-curl', 'Bicep Curl', 'biceps', 3),
                  _exJson(
                    're-2',
                    'ex-row',
                    'Barbell Row',
                    'back',
                    2,
                    supersetGroup: 1,
                  ),
                ],
              },
            ],
          );
          await openRoutinePreview(tester, 'Unordered Upper');

          final sheet = find.byType(BottomSheet);
          final benchY = tester
              .getTopLeft(
                find.descendant(of: sheet, matching: find.text('Bench Press')),
              )
              .dy;
          final rowY = tester
              .getTopLeft(
                find.descendant(of: sheet, matching: find.text('Barbell Row')),
              )
              .dy;
          final curlY = tester
              .getTopLeft(
                find.descendant(of: sheet, matching: find.text('Bicep Curl')),
              )
              .dy;
          expect(benchY, lessThan(rowY));
          expect(rowY, lessThan(curlY));

          expect(find.text('A1'), findsOneWidget);
          expect(find.text('B1'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('preview-superset-bar-re-1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('preview-superset-bar-re-2')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('preview-superset-bar-re-3')),
            findsNothing,
          );
          expect(
            find.bySemanticsLabel('superset A1, Bench Press, 3 sets'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('superset B1, Barbell Row, 3 sets'),
            findsOneWidget,
          );
        } finally {
          handle.dispose();
        }
      },
    );
  });

  group('Supersets layout (360x640)', () {
    setUpAll(loadSdkFonts);

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets(
        'two supersets with long names have no overflow and >= 48dp targets at ${scale}x',
        (tester) async {
          await pumpRealApp(
            tester,
            size: const Size(360, 640),
            textScale: scale,
            routines: [
              {
                'id': 'r-long',
                'name': 'Upper Body Hypertrophy & Strength',
                'exercises': [
                  _exJson(
                    're-1',
                    'ex-bench',
                    'Close-Grip Incline Barbell Bench Press',
                    'chest',
                    1,
                    supersetGroup: 1,
                  ),
                  _exJson(
                    're-2',
                    'ex-row',
                    'Chest-Supported Single-Arm Dumbbell Row',
                    'back',
                    2,
                    supersetGroup: 1,
                  ),
                  _exJson(
                    're-3',
                    'ex-curl',
                    'Incline Alternating Hammer Bicep Curl',
                    'biceps',
                    3,
                    supersetGroup: 2,
                  ),
                  _exJson(
                    're-4',
                    'ex-press',
                    'Standing Overhead Barbell Military Press',
                    'shoulders',
                    4,
                    supersetGroup: 2,
                  ),
                ],
              },
            ],
          );

          await openRoutinePreview(tester, 'Upper Body Hypertrophy & Strength');
          expectNoOverflow(tester);
          await tester.ensureVisible(find.text('Edit'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Edit'));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Unlink'));
          expectMinTapTarget(
            tester,
            find.widgetWithText(TextButton, 'Link as superset'),
          );
          // Verify accent and secondary button colors match OrangeColors.
          final unlinkStyle = tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Unlink').first,
              )
              .style;
          expect(
            unlinkStyle?.foregroundColor?.resolve({}),
            OrangeColors.accent,
          );
          final linkStyle = tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Link as superset').first,
              )
              .style;
          expect(
            linkStyle?.foregroundColor?.resolve({}),
            OrangeColors.textSecondary,
          );
        },
      );
    }
  });
}
