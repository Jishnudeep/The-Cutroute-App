import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/colors.dart';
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
      expect(overText.style?.color, isNot(equals(AppColors.error)));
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

    testWidgets('past midnight re-evaluates today from injected clock', (
      tester,
    ) async {
      await pumpNutritionApp(tester, now: DateTime(2026, 12, 14, 23, 59));

      expect(find.text('Today'), findsOneWidget);
      final nextBtn = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_right),
      );
      expect(nextBtn.onPressed, isNull);

      // Clock crosses midnight to 2026-12-15
      fakeNow = DateTime(2026, 12, 15, 0, 5);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Yesterday'), findsOneWidget);
      final nextBtnAfter = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_right),
      );
      expect(nextBtnAfter.onPressed, isNotNull);

      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
    });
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
        expect(find.text('For Today'), findsOneWidget);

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

        // Valid values that trigger advisory hint (400 kcal, 40P/60C/26.7F = ~640 kcal)
        await fillMealForm(
          tester,
          name: 'Power Bowl',
          calories: '400',
          protein: '40',
          carbs: '60',
          fat: '26,67',
          fiber: '',
        );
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
        expect(find.text('For Today'), findsOneWidget);

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        // Day view is now Today and shows Meal 6 with source repeat
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Meal 6'), findsOneWidget);
        expect(backend.mealCreateBodies.last['date'], '2026-12-14');
        expect(backend.mealCreateBodies.last['source'], 'repeat');

        // Step back to Yesterday and tap Add meal -> Recent meals shows up to 5, tapping keeps Yesterday
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();
        expect(find.text('For Yesterday'), findsOneWidget);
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
        await tester.tap(find.text('Today'));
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
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign In'));
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Nutrition'));
        await tester.pumpAndSettle();

        expect(find.text('Today'), findsOneWidget);
        expect(find.text('User A Steak'), findsNothing);
        expect(
          find.text('Nothing logged yet today. Add your first meal.'),
          findsOneWidget,
        );
      },
    );
  });
}
