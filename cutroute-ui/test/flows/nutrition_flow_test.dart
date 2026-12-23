import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _mealJson({
  required String id,
  required String name,
  required int calories,
  double? proteinG = 24.0,
  double? carbsG = 32.0,
  double? fatG = 18.0,
  double? fiberG = 6.0,
  String? mealType = 'breakfast',
  String date = '2026-12-14',
  String? source = 'manual',
  String loggedAt = '2026-12-14T08:00:00Z',
}) => {
  'id': id,
  'user_id': 'a@example.com',
  'name': name,
  'calories': calories,
  'protein_g': proteinG,
  'carbs_g': carbsG,
  'fat_g': fatG,
  'fiber_g': fiberG,
  'meal_type': mealType,
  'date': date,
  'source': source,
  'logged_at': loggedAt,
  'created_at': loggedAt,
  'updated_at': loggedAt,
};

Finder _nutritionTodayLabel() => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Choose day: Today',
  ),
  matching: find.text('Today'),
);

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late ProviderContainer container;
  late DateTime fakeNow;

  Future<void> pumpNutritionApp(
    WidgetTester tester, {
    List<FakeUser>? users,
    DateTime? now,
    String initialRoute = '/nutrition',
  }) async {
    fakeNow = now ?? DateTime(2026, 12, 14, 12, 30);
    backend = FakeBackend(
      users ??
          [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              targets: {
                'daily_calorie_target': 2000,
                'daily_protein_target_g': 150,
                'daily_carbs_target_g': 200,
                'daily_fat_target_g': 65,
              },
            ),
            FakeUser(email: 'b@example.com', accessToken: 'tok-b'),
          ],
    );
    tokenStore = InMemoryTokenStore(
      const Tokens(access: 'tok-a', refresh: 'ref-a'),
    );
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        nutritionClockProvider.overrideWithValue(() => fakeNow),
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
      backend.mealsGetDates.clear();
      container.read(routerProvider).go(initialRoute);
      await tester.pumpAndSettle();
    }
  }

  Future<void> fillMealForm(
    WidgetTester tester, {
    String name = 'Chicken Bowl',
    String calories = '560',
    String protein = '48',
    String carbs = '52',
    String fat = '14',
    String? fiber,
  }) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), name);
    await tester.enterText(fields.at(1), calories);
    await tester.enterText(fields.at(2), protein);
    await tester.enterText(fields.at(3), carbs);
    await tester.enterText(fields.at(4), fat);
    if (fiber != null) {
      await tester.enterText(fields.at(5), fiber);
    }
    await tester.pump();
  }

  group('Day view, totals, grouping, race & midnight', () {
    testWidgets(
      'loads meals and totals together with one spinner, handles error & retry',
      (tester) async {
        final completer = Completer<void>();
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              targets: {
                'daily_calorie_target': 2000,
                'daily_protein_target_g': 150,
                'daily_carbs_target_g': 200,
                'daily_fat_target_g': 65,
              },
              meals: [
                _mealJson(
                  id: 'm1',
                  name: 'Avocado Toast',
                  calories: 420,
                  proteinG: 24,
                  carbsG: 32,
                  fatG: 18,
                  mealType: 'breakfast',
                ),
                _mealJson(
                  id: 'm2',
                  name: 'Iced Latte',
                  calories: 140,
                  proteinG: 6,
                  carbsG: null,
                  fatG: 5,
                  mealType: 'beverage',
                  source: 'photo',
                ),
                _mealJson(
                  id: 'm3',
                  name: 'Mystery Dish',
                  calories: 800,
                  proteinG: 40,
                  carbsG: 80,
                  fatG: 30,
                  mealType: 'brunch',
                  source: 'text',
                ),
              ],
            ),
          ],
        );

        // Hold the next refresh and trigger it with error first
        backend.failMealsGet = true;
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Try again'), findsOneWidget);
        backend.failMealsGet = false;
        backend.holdMealsByDate['2026-12-13'] = completer;

        await tester.tap(find.text('Try again'));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete();
        await tester.pumpAndSettle();

        expect(find.text('Nothing logged on this day.'), findsOneWidget);

        // Go back to Today
        await tester.tap(find.byTooltip('Next day'));
        await tester.pumpAndSettle();

        expect(find.text('640 kcal left'), findsOneWidget);
        expect(find.text('1,360 of 2,000 kcal eaten'), findsOneWidget);
        expect(find.text('Breakfast'), findsOneWidget);
        expect(find.text('Drinks'), findsOneWidget);
        expect(find.text('Other'), findsOneWidget);
        expect(find.text('Estimate'), findsNWidgets(2));
        expect(find.text('6 g protein, 5 g fat'), findsOneWidget);
      },
    );

    testWidgets(
      'tracking only shows eaten without left, percentage or bar; missing single target handled',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              targets: null,
              meals: [_mealJson(id: 'm1', name: 'Bowl', calories: 1360)],
            ),
          ],
        );

        expect(find.text('1,360 kcal eaten'), findsOneWidget);
        expect(find.textContaining('left'), findsNothing);
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);

        // Now one target present (protein only), calorie target missing
        backend.usersByEmail['a@example.com']!.targets = {
          'daily_calorie_target': null,
          'daily_protein_target_g': 150,
          'daily_carbs_target_g': null,
          'daily_fat_target_g': null,
        };
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(find.text('1,360 kcal eaten'), findsOneWidget);
        expect(find.text('of 150 g'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
      },
    );

    testWidgets('over target shows kcal over without error colour', (
      tester,
    ) async {
      await pumpNutritionApp(
        tester,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            targets: {
              'daily_calorie_target': 2000,
              'daily_protein_target_g': 150,
              'daily_carbs_target_g': 200,
              'daily_fat_target_g': 65,
            },
            meals: [_mealJson(id: 'm1', name: 'Feast', calories: 2120)],
          ),
        ],
      );

      final overText = tester.widget<Text>(find.text('120 kcal over'));
      expect(overText.style?.color, isNot(equals(OrangeColors.error)));
      expect(find.text('2,120 of 2,000 kcal eaten'), findsOneWidget);
    });

    testWidgets('late answer for old day never replaces newly selected day', (
      tester,
    ) async {
      await pumpNutritionApp(
        tester,
        users: [
          FakeUser(
            email: 'a@example.com',
            accessToken: 'tok-a',
            meals: [
              _mealJson(
                id: 'm-today',
                name: 'Today Omelette',
                calories: 400,
                date: '2026-12-14',
              ),
              _mealJson(
                id: 'm-yest',
                name: 'Yesterday Salad',
                calories: 350,
                date: '2026-12-13',
              ),
            ],
          ),
        ],
      );

      expect(find.text('Today Omelette'), findsOneWidget);

      // Go to Yesterday, then delay Today when tapping Next, then quickly tap Previous again
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Yesterday Salad'), findsOneWidget);

      final slowToday = Completer<void>();
      backend.holdMealsByDate['2026-12-14'] = slowToday;

      await tester.tap(find.byTooltip('Next day'));
      await tester.pump();
      // Quickly step back to Yesterday while 2026-12-14 is still in flight
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();

      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Yesterday Salad'), findsOneWidget);

      // Now the slow response for 2026-12-14 arrives late
      slowToday.complete();
      await tester.pumpAndSettle();

      // Must STILL show Yesterday's meal, never Today Omelette under Yesterday
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Yesterday Salad'), findsOneWidget);
      expect(find.text('Today Omelette'), findsNothing);
    });

    testWidgets(
      'past midnight follows today automatically when following today, keeps picked day, and follows again after returning to today',
      (tester) async {
        await pumpNutritionApp(
          tester,
          now: DateTime(2026, 12, 14, 23, 59),
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm13',
                  name: 'Dec 13 Meal',
                  calories: 300,
                  date: '2026-12-13',
                ),
                _mealJson(
                  id: 'm14',
                  name: 'Dec 14 Meal',
                  calories: 400,
                  date: '2026-12-14',
                ),
                _mealJson(
                  id: 'm15',
                  name: 'Dec 15 Meal',
                  calories: 500,
                  date: '2026-12-15',
                ),
                _mealJson(
                  id: 'm16',
                  name: 'Dec 16 Meal',
                  calories: 600,
                  date: '2026-12-16',
                ),
              ],
            ),
          ],
        );

        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('Dec 14 Meal'), findsOneWidget);
        final nextBtn = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.chevron_right),
        );
        expect(nextBtn.onPressed, isNull);

        // Clock crosses midnight to 2026-12-15 while following Today -> auto-moves to new Today and loads it
        fakeNow = DateTime(2026, 12, 15, 0, 5);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('Dec 15 Meal'), findsOneWidget);
        expect(find.text('Dec 14 Meal'), findsNothing);

        // User picks a past day on purpose (Dec 13)
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Dec 13 Meal'), findsOneWidget);

        // Crossing midnight to 2026-12-16 keeps the picked day (Dec 13)
        fakeNow = DateTime(2026, 12, 16, 0, 5);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('Dec 13 Meal'), findsOneWidget);
        expect(_nutritionTodayLabel(), findsNothing);

        // Picking Today again via date picker (or stepping to Today) re-enables following Today
        await tester.tap(find.byTooltip('Next day'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Next day'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Next day'));
        await tester.pumpAndSettle();
        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('Dec 16 Meal'), findsOneWidget);

        // Switch to Workouts tab, cross midnight to 2026-12-17, return to Nutrition -> shows new Today
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        fakeNow = DateTime(2026, 12, 17, 8, 0);
        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('Dec 16 Meal'), findsNothing);
      },
    );

    testWidgets(
      'first entry loads once, returning to tab refreshes while keeping existing content on screen',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm1',
                  name: 'Morning Eggs',
                  calories: 320,
                  date: '2026-12-14',
                ),
              ],
            ),
          ],
        );

        // First entry must load the day exactly once, not twice
        expect(backend.mealsGetDates, ['2026-12-14']);
        expect(find.text('Morning Eggs'), findsOneWidget);

        // Leave to Workouts tab; server gains a new meal
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        backend.usersByEmail['a@example.com']!.meals.add(
          _mealJson(
            id: 'm2',
            name: 'Afternoon Yogurt',
            calories: 180,
            mealType: 'snack',
            date: '2026-12-14',
          ),
        );

        // Hold the refresh when coming back to Nutrition tab
        final refreshHold = Completer<void>();
        backend.holdMealsByDate['2026-12-14'] = refreshHold;

        await tester.tap(find.text('Nutrition'));
        await tester.pump();
        await tester.pump();

        // Old content remains on screen while refresh is in flight
        expect(find.text('Morning Eggs'), findsOneWidget);

        refreshHold.complete();
        await tester.pumpAndSettle();
        expect(find.text('Morning Eggs'), findsOneWidget);
        expect(find.text('Afternoon Yogurt'), findsOneWidget);
        expect(backend.mealsGetDates, ['2026-12-14', '2026-12-14']);
      },
    );

    testWidgets(
      'failed refresh shows Try again banner that retries successfully',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm1',
                  name: 'Existing Meal',
                  calories: 400,
                  date: '2026-12-14',
                ),
              ],
            ),
          ],
        );
        expect(find.text('Existing Meal'), findsOneWidget);

        backend.failMealsGet = true;
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(find.text('Existing Meal'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);

        backend.failMealsGet = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsNothing);
      },
    );
  });

  group('Add, lost-answer, validation, hint, edit, delete, add again & recents', () {
    testWidgets(
      'empty today state, validation limits, advisory hint, double tap & save',
      (tester) async {
        await pumpNutritionApp(
          tester,
          now: DateTime(2026, 12, 14, 8, 30), // before 11:00 -> breakfast
        );

        expect(
          find.text('Nothing logged yet today. Add your first meal.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();

        expect(find.byType(MealFormScreen), findsOneWidget);
        expect(find.text('For today'), findsOneWidget);

        // Suggested meal type before 11:00 is Breakfast
        final breakfastChip = tester.getSemantics(
          find.byKey(const Key('meal-type-breakfast')),
        );
        expect(breakfastChip.flagsCollection.isSelected, Tristate.isTrue);

        final fields = find.byType(TextField);
        // Blur triggers field error before Save is tapped
        await tester.tap(fields.at(0));
        await tester.pump();
        await tester.tap(fields.at(1));
        await tester.pump();
        expect(find.text('Enter what you ate.'), findsOneWidget);

        // Next moves focus from name to calories
        await tester.enterText(fields.at(0), 'Oats');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, isNotNull);

        // Clear name back to empty for full-submit validation check
        await tester.enterText(fields.at(0), '');
        await tester.pump();

        // Empty save triggers inline errors
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();
        expect(find.text('Enter what you ate.'), findsOneWidget);
        expect(find.text('Enter calories from 0 to 5,000.'), findsOneWidget);
        expect(find.text('Enter protein from 0 to 1,000 g.'), findsOneWidget);
        expect(find.text('Enter carbs from 0 to 1,000 g.'), findsOneWidget);
        expect(find.text('Enter fat from 0 to 1,000 g.'), findsOneWidget);

        // Out of bounds messages + clearing while fixing
        await tester.enterText(fields.at(0), 'x' * 101);
        await tester.pump();
        expect(find.text('Use 100 characters or fewer.'), findsOneWidget);
        await tester.enterText(fields.at(0), 'Oats');
        await tester.pump();
        expect(find.text('Use 100 characters or fewer.'), findsNothing);

        await tester.enterText(fields.at(1), '5001');
        await tester.pump();
        expect(find.text('Enter calories from 0 to 5,000.'), findsOneWidget);

        await tester.enterText(fields.at(5), '1001');
        await tester.tap(find.text('Save meal'));
        await tester.pump();
        expect(find.text('Enter fiber from 0 to 1,000 g.'), findsOneWidget);
        await tester.enterText(fields.at(5), '');
        await tester.pump();

        // Valid values that trigger advisory hint (400 kcal, 40P/60C/26.7F = ~640 kcal)
        // Leave fiber untouched after clearing so Fat keeps focus and we observe the 700ms debounce
        await fillMealForm(
          tester,
          name: 'Power Bowl',
          calories: '400',
          protein: '40',
          carbs: '60',
          fat: '26,67',
        );
        // Hint must not flash immediately while still typing
        expect(
          find.text(
            'These amounts add up to about 640 kcal. You entered 400. Worth a quick check.',
          ),
          findsNothing,
        );
        await tester.pump(const Duration(milliseconds: 700));
        expect(
          find.text(
            'These amounts add up to about 640 kcal. You entered 400. Worth a quick check.',
          ),
          findsOneWidget,
        );

        // Hold create to verify double-tap sends only 1 request
        final hold = Completer<void>();
        backend.holdMealCreate = hold;

        await tester.tap(find.text('Save meal'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('Save meal'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(backend.mealCreateBodies, hasLength(1));

        hold.complete();
        await tester.pumpAndSettle();

        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('Power Bowl'), findsOneWidget);
        expect(find.text('1,600 kcal left'), findsOneWidget);
        expect(
          backend.usersByEmail['a@example.com']!.meals.single['source'],
          'manual',
        );
      },
    );

    testWidgets(
      'lost-answer story through real form preserves input, retries with same id, and PUTs updated numbers',
      (tester) async {
        await pumpNutritionApp(tester);
        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();

        await fillMealForm(
          tester,
          name: 'Salmon Rice',
          calories: '500',
          protein: '35',
          carbs: '50',
          fat: '15',
        );
        backend.dropNextMealCreateResponse = true;

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        // Still on form with ErrorBanner and typed values preserved
        expect(find.byType(MealFormScreen), findsOneWidget);
        expect(find.textContaining('Try again'), findsOneWidget);
        expect(find.text('Salmon Rice'), findsOneWidget);

        // User changes calories to 620 and taps Save again
        await tester.enterText(find.byType(TextField).at(1), '620');
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('620 kcal'), findsOneWidget);
        expect(
          backend.mealCreateBodies[0]['id'],
          backend.mealCreateBodies[1]['id'],
        );
        expect(backend.mealUpdateBodies, hasLength(1));
        expect(backend.mealUpdateBodies.single['calories'], 620);
      },
    );

    testWidgets(
      'edit sends only changed fields, clears fiber as null, handles 404 and Discard changes dialog',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm1',
                  name: 'Chicken Salad',
                  calories: 450,
                  proteinG: 40,
                  carbsG: 20,
                  fatG: 18,
                  fiberG: 7,
                  mealType: 'lunch',
                  source: 'photo',
                ),
              ],
            ),
          ],
        );

        // Tap row to edit; Back with no changes pops immediately
        await tester.tap(find.text('Chicken Salad'));
        await tester.pumpAndSettle();
        expect(find.text('Edit meal'), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);

        // Save with no changes sends no request
        await tester.tap(find.text('Chicken Salad'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(backend.mealUpdateBodies, isEmpty);

        // Reopen edit, change name, press Back -> Discard changes? -> Keep editing -> Save
        await tester.tap(find.text('Chicken Salad'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(1), '480');
        await tester.enterText(find.byType(TextField).at(5), ''); // clear fiber
        await tester.pump();

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expect(backend.mealUpdateBodies, [
          {'calories': 480, 'fiber_g': null},
        ]);
        expect(find.text('480 kcal'), findsOneWidget);

        // Edit when server deleted meal (404)
        await tester.tap(find.text('Chicken Salad'));
        await tester.pumpAndSettle();
        backend.usersByEmail['a@example.com']!.meals.clear();
        await tester.enterText(find.byType(TextField).at(1), '500');
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('This meal was deleted.'), findsOneWidget);
        expect(find.text('Chicken Salad'), findsNothing);
      },
    );

    testWidgets(
      'delete asks confirmation, keeps row on error, refreshes quietly on 404',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(id: 'm1', name: 'Protein Shake', calories: 220),
              ],
            ),
          ],
        );

        await tester.tap(find.byTooltip('Meal actions for Protein Shake'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Protein Shake?'), findsOneWidget);

        backend.failMealDelete = true;
        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Protein Shake'), findsOneWidget);
        expect(find.textContaining('Something went wrong'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);

        // 404 delete refreshes and shows no error
        backend.failMealDelete = false;
        backend.usersByEmail['a@example.com']!.meals.clear();
        await tester.tap(find.byTooltip('Meal actions for Protein Shake'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(find.text('Protein Shake'), findsNothing);
        expect(find.textContaining('Something went wrong'), findsNothing);
      },
    );

    testWidgets(
      'Add again logs for today from another day; Recent meals fills form with repeat',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                for (var i = 1; i <= 6; i++)
                  _mealJson(
                    id: 'm-$i',
                    name: 'Meal $i',
                    calories: 100 * i,
                    mealType: 'lunch',
                    date: '2026-12-13',
                    loggedAt: '2026-12-13T1$i:00:00Z',
                  ),
              ],
            ),
          ],
        );

        // Step to Yesterday (2026-12-13)
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Meal 6'), findsOneWidget);

        // Add again on Meal 6 -> opens form For Today
        await tester.tap(find.byTooltip('Meal actions for Meal 6'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add again'));
        await tester.pumpAndSettle();
        expect(find.text('For today'), findsOneWidget);

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        // Day view is now Today and shows Meal 6 with source repeat
        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('Meal 6'), findsOneWidget);
        expect(backend.mealCreateBodies.last['date'], '2026-12-14');
        expect(backend.mealCreateBodies.last['source'], 'repeat');

        // Step back to Yesterday and tap Add meal -> Recent meals shows up to 5, tapping keeps Yesterday
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();
        expect(find.text('For yesterday'), findsOneWidget);
        expect(find.text('Recent meals'), findsOneWidget);

        await tester.tap(find.textContaining('Meal 5'));
        await tester.pumpAndSettle();
        expect(find.text('500'), findsOneWidget);

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();
        expect(backend.mealCreateBodies.last['date'], '2026-12-13');
        expect(backend.mealCreateBodies.last['source'], 'repeat');
      },
    );

    testWidgets(
      'date picker disallows future days and recents error leaves form usable',
      (tester) async {
        await pumpNutritionApp(tester);

        // Open date picker and verify future day (Dec 15) cannot be picked
        await tester.tap(_nutritionTodayLabel());
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        final picker = tester.widget<DatePickerDialog>(
          find.byType(DatePickerDialog),
        );
        expect(picker.lastDate, DateTime(2026, 12, 14));
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Failing recent meals hides the section and shows no error on the form
        backend.failRecentMeals = true;
        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();
        expect(find.text('Recent meals'), findsNothing);
        expect(find.textContaining('Something went wrong'), findsNothing);
      },
    );

    testWidgets(
      'leaving unchanged Add again form during save still refreshes day view, and save closes before reload finishes',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm1',
                  name: 'Repeated Oats',
                  calories: 350,
                  date: '2026-12-13',
                ),
              ],
            ),
          ],
        );

        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Meal actions for Repeated Oats'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add again'));
        await tester.pumpAndSettle();

        final saveHold = Completer<void>();
        backend.holdMealCreate = saveHold;

        await tester.tap(find.text('Save meal'));
        await tester.pump();

        // Leave unchanged Add again form while save is still in flight
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);

        saveHold.complete();
        await tester.pumpAndSettle();

        // Day view must show Today with the saved meal (no disposed-ref crash)
        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('Repeated Oats'), findsOneWidget);

        // Save again and verify form pops as soon as save succeeds, before day reload finishes
        backend.holdMealCreate = null;
        await tester.tap(find.byTooltip('Meal actions for Repeated Oats'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add again'));
        await tester.pumpAndSettle();

        final reloadHold = Completer<void>();
        backend.holdMealsByDate['2026-12-14'] = reloadHold;
        await tester.enterText(find.byType(TextField).at(0), 'Fast Close Oats');
        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expect(find.byType(MealFormScreen), findsNothing);
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);

        reloadHold.complete();
        await tester.pumpAndSettle();
        expect(find.text('Fast Close Oats'), findsOneWidget);
      },
    );

    testWidgets('leaving the form after a failed create refreshes that day', (
      tester,
    ) async {
      await pumpNutritionApp(tester);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      await fillMealForm(
        tester,
        name: 'Ghost Server Meal',
        calories: '480',
        protein: '30',
        carbs: '50',
        fat: '16',
      );
      backend.dropNextMealCreateResponse = true;

      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();
      expect(find.byType(MealFormScreen), findsOneWidget);
      expect(find.textContaining('Try again'), findsOneWidget);

      // Leave the form via Back -> Discard
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(find.text('Ghost Server Meal'), findsOneWidget);
    });

    testWidgets(
      'Save with off-screen invalid field focuses it and scrolls it into view at 360x640; missing meal type scrolls to meal type',
      (tester) async {
        await pumpNutritionApp(tester);
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        addTearDown(() {
          tester.view.resetViewInsets();
        });

        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();

        // Scroll down to Fiber (bottom field) so Name (top field) is off-screen
        final fiberField = find.byType(TextField).at(5);
        await tester.ensureVisible(fiberField);
        await tester.tap(fiberField);
        await tester.pumpAndSettle();

        expect(tester.getTopLeft(find.byType(TextField).at(0)).dy, lessThan(0));

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        // Focus moved to Name field and Name field + error is now visible in viewport
        final nameEditable = tester.widget<EditableText>(
          find.descendant(
            of: find.byType(TextField).at(0),
            matching: find.byType(EditableText),
          ),
        );
        expect(nameEditable.focusNode.hasFocus, isTrue);
        expect(
          tester.getTopLeft(find.text('Enter what you ate.')).dy,
          greaterThanOrEqualTo(0),
        );
        expect(
          tester.getBottomLeft(find.text('Enter what you ate.')).dy,
          lessThanOrEqualTo(640),
        );

        // Return and open Edit on a legacy meal with null mealType
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        backend.usersByEmail['a@example.com']!.meals.add(
          _mealJson(
            id: 'm-legacy',
            name: 'Legacy Bowl',
            calories: 400,
            mealType: null,
            date: '2026-12-14',
          ),
        );
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Legacy Bowl'));
        await tester.tap(find.text('Legacy Bowl'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byType(TextField).at(5));
        await tester.tap(find.byType(TextField).at(5));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('Meal type')).dy, lessThan(0));

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.text('Choose a meal type.')).dy,
          greaterThanOrEqualTo(0),
        );
      },
    );

    testWidgets(
      'advisory hint waits 700ms while typing, shows immediately on blur, hides immediately when numbers agree, and leaves no pending timer on close',
      (tester) async {
        await pumpNutritionApp(tester);
        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Chicken');
        await tester.enterText(fields.at(2), '40');
        await tester.enterText(fields.at(3), '60');
        await tester.enterText(fields.at(4), '26.67');
        await tester.pump();

        // Typing '4', '40', '400' in calories must not flash the hint immediately
        for (final partial in ['4', '40', '400']) {
          await tester.enterText(fields.at(1), partial);
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.textContaining('Worth a quick check.'), findsNothing);
        }

        // After 700ms pause from last keystroke ('400'), hint appears
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.text(
            'These amounts add up to about 640 kcal. You entered 400. Worth a quick check.',
          ),
          findsOneWidget,
        );

        // Changing calories so numbers agree hides the hint immediately (0ms)
        await tester.enterText(fields.at(1), '640');
        await tester.pump();
        expect(find.textContaining('Worth a quick check.'), findsNothing);

        // Typing mismatched value again waits, then leaving field shows immediately
        await tester.enterText(fields.at(1), '400');
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.textContaining('Worth a quick check.'), findsNothing);

        await tester.tap(fields.at(0));
        await tester.pump();
        expect(
          find.text(
            'These amounts add up to about 640 kcal. You entered 400. Worth a quick check.',
          ),
          findsOneWidget,
        );

        // Typing starts a timer, then closing immediately leaves no pending timer
        await tester.enterText(fields.at(1), '450');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      },
    );

    testWidgets(
      'opening /nutrition/meal without arguments redirects to /nutrition',
      (tester) async {
        await pumpNutritionApp(tester, initialRoute: '/nutrition/meal');
        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      },
    );
  });

  group('Sign-out isolation', () {
    testWidgets(
      'two-user test: A logs meal and views another day, signs out, B sees today and none of A meals',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm-a',
                  name: 'User A Steak',
                  calories: 700,
                  date: '2026-12-14',
                ),
              ],
            ),
            FakeUser(email: 'b@example.com', accessToken: 'tok-b'),
          ],
        );

        expect(find.text('User A Steak'), findsOneWidget);
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Yesterday'), findsOneWidget);

        // Go to Workouts -> Profile -> Sign out
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile and settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);

        // Sign in as User B
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();

        expect(_nutritionTodayLabel(), findsOneWidget);
        expect(find.text('User A Steak'), findsNothing);
        expect(
          find.text('Nothing logged yet today. Add your first meal.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'user A slow day answer arriving after A signed out and B signed in is never shown to B',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm-a',
                  name: 'User A Steak',
                  calories: 700,
                  date: '2026-12-14',
                ),
              ],
            ),
            FakeUser(
              email: 'b@example.com',
              accessToken: 'tok-b',
              meals: [
                _mealJson(
                  id: 'm-b',
                  name: 'User B Salad',
                  calories: 320,
                  date: '2026-12-14',
                ),
              ],
            ),
          ],
        );
        expect(find.text('User A Steak'), findsOneWidget);

        // Start a slow refresh for user A on 2026-12-14
        final slowA = Completer<void>();
        backend.holdMealsByDate['2026-12-14'] = slowA;
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pump();

        // While A's request is in flight, A signs out
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile and settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        // Release hold for new requests so B can load cleanly, while keeping slowA?
        // Actually hold only applies when fetched, so remove from map BEFORE B loads,
        // and complete slowA AFTER B has loaded!
        backend.holdMealsByDate.remove('2026-12-14');

        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();
        expect(find.text('User B Salad'), findsOneWidget);

        // Now A's slow response resolves
        slowA.complete();
        await tester.pumpAndSettle();

        expect(find.text('User B Salad'), findsOneWidget);
        expect(find.text('User A Steak'), findsNothing);
      },
    );

    testWidgets(
      'signing out clears nutrition day state before user B loads: nothing of A is shown while B is held or after B fails',
      (tester) async {
        await pumpNutritionApp(
          tester,
          users: [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                _mealJson(
                  id: 'm-a',
                  name: 'User A Steak',
                  calories: 700,
                  date: '2026-12-14',
                ),
              ],
            ),
            FakeUser(email: 'b@example.com', accessToken: 'tok-b'),
          ],
        );
        expect(find.text('User A Steak'), findsOneWidget);

        // Sign out A
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile and settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        // Sign in B and hold Nutrition load for Today before opening Nutrition tab
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        final holdB = Completer<void>();
        backend.holdMealsByDate['2026-12-14'] = holdB;

        await tester.tap(find.text('Nutrition'));
        await tester.pump();
        await tester.pump();

        // While B is held, none of A's meals are shown
        expect(find.text('User A Steak'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsWidgets);

        // After B fails, still none of A's meals are shown
        backend.failMealsGet = true;
        holdB.complete();
        await tester.pumpAndSettle();

        expect(find.text('User A Steak'), findsNothing);
        expect(find.text('Try again'), findsWidgets);
      },
    );
  });
}
