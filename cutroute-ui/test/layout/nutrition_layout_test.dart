import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockMealRepository extends Mock implements MealRepository {}

class _FixedPicker implements MealImagePicker {
  final PickedMealImage image;
  _FixedPicker(this.image);

  @override
  Future<PickedMealImage?> pick(MealImageSource source) async => image;

  @override
  Future<PickedMealImage?> retrieveLost() async => null;
}

Meal _sampleMeal(String name) => Meal(
  id: 'm1',
  userId: 'u1',
  name: name,
  calories: 560,
  proteinG: 48,
  carbsG: 52,
  fatG: 14,
  fiberG: 8,
  mealType: MealType.breakfast,
  date: '2026-12-14',
  source: MealSource.photo,
  createdAt: DateTime.utc(2026, 12, 14, 8),
  updatedAt: DateTime.utc(2026, 12, 14, 8),
);

DailySummary _summary({required bool withTargets}) => DailySummary(
  date: '2026-12-14',
  targets: withTargets
      ? const MealTargets(
          dailyCalorieTarget: 2000,
          dailyProteinTargetG: 150,
          dailyCarbsTargetG: 200,
          dailyFatTargetG: 65,
        )
      : null,
  consumed: const MealConsumed(
    calories: 1360,
    proteinG: 100,
    carbsG: 140,
    fatG: 44,
    fiberG: 18,
  ),
);

void main() {
  late _MockMealRepository repo;
  final fixedNow = DateTime(2026, 12, 14, 12, 30);

  setUp(() {
    repo = _MockMealRepository();
    when(() => repo.recent(limit: any(named: 'limit'))).thenAnswer(
      (_) async => [_sampleMeal('Oatmeal with Peanut Butter and Banana')],
    );
  });

  group('NutritionTrackingScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('with targets and long meal names at ${scale}x', (
        tester,
      ) async {
        when(() => repo.listForDate(any())).thenAnswer(
          (_) async => [
            _sampleMeal(
              'Grilled Chicken Breast with Quinoa, Roasted Sweet Potatoes and Tahini Dressing',
            ),
          ],
        );
        when(
          () => repo.summaryForDate(any()),
        ).thenAnswer((_) async => _summary(withTargets: true));

        await pumpAtScale(
          tester,
          const NutritionTrackingScreen(),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.byTooltip('Previous day'));
        expectMinTapTarget(tester, find.byTooltip('Next day'));
        expectMinTapTarget(
          tester,
          find.byTooltip(
            'Meal actions for Grilled Chicken Breast with Quinoa, Roasted Sweet Potatoes and Tahini Dressing',
          ),
        );
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Add meal'),
            matching: find.byType(InkWell),
          ),
        );
        expect(
          tester.getRect(find.text('Add meal')).bottom,
          lessThanOrEqualTo(640),
        );
      });

      testWidgets(
        'day view with largest numbers (5,000 kcal, 1,000 g) and meal menu at ${scale}x',
        (tester) async {
          const longMealName =
              'Extra Long Slow-Cooked Chicken Thighs with Roasted Sweet Potatoes and Avocado Quinoa Bowl';
          when(() => repo.listForDate(any())).thenAnswer(
            (_) async => [
              Meal(
                id: 'm-max',
                userId: 'u1',
                name: longMealName,
                calories: 5000,
                proteinG: 1000.0,
                carbsG: 1000.0,
                fatG: 1000.0,
                fiberG: 1000.0,
                mealType: MealType.dinner,
                date: '2026-12-14',
                source: MealSource.photo,
                createdAt: DateTime.utc(2026, 12, 14, 19),
                updatedAt: DateTime.utc(2026, 12, 14, 19),
              ),
            ],
          );
          when(() => repo.summaryForDate(any())).thenAnswer(
            (_) async => const DailySummary(
              date: '2026-12-14',
              targets: MealTargets(
                dailyCalorieTarget: 5000,
                dailyProteinTargetG: 1000,
                dailyCarbsTargetG: 1000,
                dailyFatTargetG: 1000,
              ),
              consumed: MealConsumed(
                calories: 5000,
                proteinG: 1000.0,
                carbsG: 1000.0,
                fatG: 1000.0,
                fiberG: 1000.0,
              ),
            ),
          );

          await pumpAtScale(
            tester,
            const NutritionTrackingScreen(),
            textScale: scale,
            overrides: [
              mealRepositoryProvider.overrideWithValue(repo),
              nutritionClockProvider.overrideWithValue(() => fixedNow),
            ],
          );
          await tester.pumpAndSettle();

          expectNoOverflow(tester);
          expect(
            tester.getRect(find.text('Add meal')).bottom,
            lessThanOrEqualTo(640),
          );

          // Open meal menu and verify items fit without overflow and >= 48 dp.
          final menuBtn = find.byTooltip('Meal actions for $longMealName');
          await tester.ensureVisible(menuBtn);
          await tester.tap(menuBtn);
          await tester.pumpAndSettle();

          expectNoOverflow(tester);
          for (final label in ['Edit', 'Add again', 'Delete']) {
            final item = find.text(label);
            expect(item, findsOneWidget);
            expectMinTapTarget(
              tester,
              find.ancestor(of: item, matching: find.byType(InkWell)),
            );
          }
        },
      );

      testWidgets('without targets (tracking only) at ${scale}x', (
        tester,
      ) async {
        when(
          () => repo.listForDate(any()),
        ).thenAnswer((_) async => [_sampleMeal('Egg Toast')]);
        when(
          () => repo.summaryForDate(any()),
        ).thenAnswer((_) async => _summary(withTargets: false));

        await pumpAtScale(
          tester,
          const NutritionTrackingScreen(),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
      });

      testWidgets('empty day at ${scale}x', (tester) async {
        when(() => repo.listForDate(any())).thenAnswer((_) async => []);
        when(() => repo.summaryForDate(any())).thenAnswer(
          (_) async => const DailySummary(
            date: '2026-12-14',
            targets: null,
            consumed: MealConsumed(
              calories: 0,
              proteinG: 0,
              carbsG: 0,
              fatG: 0,
              fiberG: 0,
            ),
          ),
        );

        await pumpAtScale(
          tester,
          const NutritionTrackingScreen(),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
      });
    }
  });

  group('MealFormScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('empty form with recents at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.byType(ActionChip));
        expectMinTapTarget(
          tester,
          find.byKey(const Key('meal-type-breakfast')),
        );
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Save meal'),
            matching: find.byType(InkWell),
          ),
        );
      });

      testWidgets('all errors showing at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
      });

      testWidgets('with advisory hint at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(
              mode: MealFormMode.edit,
              date: fixedNow,
              meal: Meal(
                id: 'm1',
                userId: 'u1',
                name: 'Bowl',
                calories: 400,
                proteinG: 40,
                carbsG: 60,
                fatG: 26.7,
                mealType: MealType.lunch,
                date: '2026-12-14',
                source: MealSource.manual,
                createdAt: DateTime.utc(2026, 12, 14),
                updatedAt: DateTime.utc(2026, 12, 14),
              ),
            ),
          ),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expect(find.textContaining('Worth a quick check'), findsOneWidget);
      });
    }

    testWidgets('Save button stays reachable at 360x640 with keyboard open', (
      tester,
    ) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(() => tester.view.resetViewInsets());

      await pumpAtScale(
        tester,
        MealFormScreen(
          args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
        ),
        width: 360,
        height: 640,
        textScale: 1.0,
        overrides: [
          mealRepositoryProvider.overrideWithValue(repo),
          nutritionClockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      await tester.pumpAndSettle();

      expectNoOverflow(tester);
      final saveRect = tester.getRect(find.text('Save meal'));
      expect(saveRect.bottom, lessThanOrEqualTo(640 - 260));
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('with Estimate block at 360x640 and ${scale}x', (
        tester,
      ) async {
        final picker = _FixedPicker(
          PickedMealImage(
            Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02]),
          ),
        );
        when(
          () => repo.estimate(
            text: any(named: 'text'),
            imageBytes: any(named: 'imageBytes'),
            mimeType: any(named: 'mimeType'),
            cancelToken: any(named: 'cancelToken'),
          ),
        ).thenAnswer(
          (_) async => const MealEstimate(
            dishes: [
              EstimatedDish(
                name: 'Grilled chicken breast',
                calories: 320,
                proteinG: 45,
                carbsG: 0,
                fatG: 14,
              ),
              EstimatedDish(
                name: 'Steamed rice',
                calories: 215,
                proteinG: 5,
                carbsG: 45,
                fatG: 2,
              ),
            ],
            total: EstimatedTotals(
              calories: 535,
              proteinG: 50,
              carbsG: 45,
              fatG: 16,
            ),
            confidence: EstimateConfidence.medium,
            source: MealSource.photo,
          ),
        );

        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
            mealImagePickerProvider.overrideWithValue(picker),
            photoConsentStoreProvider.overrideWithValue(
              InMemoryPhotoConsentStore(accepted: true),
            ),
            mealPhotoDraftStoreProvider.overrideWithValue(
              InMemoryMealPhotoDraftStore(),
            ),
          ],
        );
        await tester.pumpAndSettle();

        expectMinTapTarget(
          tester,
          find.widgetWithText(OutlinedButton, 'Take a photo'),
        );
        expectMinTapTarget(
          tester,
          find.widgetWithText(OutlinedButton, 'Choose a photo'),
        );
        expectMinTapTarget(
          tester,
          find.widgetWithText(OutlinedButton, 'Estimate from this description'),
        );

        await tester.ensureVisible(find.text('Take a photo'));
        await tester.tap(find.text('Take a photo'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final estimateButton = find.widgetWithText(OutlinedButton, 'Estimate');
        await tester.ensureVisible(estimateButton);
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, estimateButton);
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Remove photo'),
        );
        await tester.tap(estimateButton);
        await tester.pumpAndSettle();

        // The preview's button and the summary card's title.
        expect(find.text('Estimate'), findsNWidgets(2));
        expect(find.text('Fairly sure'), findsOneWidget);
        expect(
          tester.getRect(find.text('Save meal')).bottom,
          lessThanOrEqualTo(640),
        );
        expectNoOverflow(tester);
      });

      testWidgets(
        'meal form with largest numbers (5,000 kcal, 1,000 g) and long estimate at 360x640 and ${scale}x',
        (tester) async {
          final picker = _FixedPicker(
            PickedMealImage(
              Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02]),
            ),
          );
          when(
            () => repo.estimate(
              text: any(named: 'text'),
              imageBytes: any(named: 'imageBytes'),
              mimeType: any(named: 'mimeType'),
              cancelToken: any(named: 'cancelToken'),
            ),
          ).thenAnswer(
            (_) async => const MealEstimate(
              dishes: [
                EstimatedDish(
                  name: 'Massive Family Platter with Grilled Chicken and Rice',
                  calories: 5000,
                  proteinG: 1000.0,
                  carbsG: 1000.0,
                  fatG: 1000.0,
                ),
              ],
              total: EstimatedTotals(
                calories: 5000,
                proteinG: 1000.0,
                carbsG: 1000.0,
                fatG: 1000.0,
              ),
              confidence: EstimateConfidence.high,
              source: MealSource.photo,
              sources: [
                EstimateSource(
                  title:
                      'an-extremely-long-nutrition-reference-site.example.com',
                  url: 'https://example.com/a',
                ),
                EstimateSource(
                  title: 'A second source with a long, wrapping page title',
                  url: 'https://example.org/b',
                ),
              ],
            ),
          );

          await pumpAtScale(
            tester,
            MealFormScreen(
              args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
            ),
            textScale: scale,
            overrides: [
              mealRepositoryProvider.overrideWithValue(repo),
              nutritionClockProvider.overrideWithValue(() => fixedNow),
              mealImagePickerProvider.overrideWithValue(picker),
              photoConsentStoreProvider.overrideWithValue(
                InMemoryPhotoConsentStore(accepted: true),
              ),
              mealPhotoDraftStoreProvider.overrideWithValue(
                InMemoryMealPhotoDraftStore(),
              ),
            ],
          );
          await tester.pumpAndSettle();

          await tester.ensureVisible(find.text('Take a photo'));
          await tester.tap(find.text('Take a photo'));
          await tester.pumpAndSettle();
          final estimateButton = find.widgetWithText(
            OutlinedButton,
            'Estimate',
          );
          await tester.ensureVisible(estimateButton);
          await tester.pumpAndSettle();
          await tester.tap(estimateButton);
          await tester.pumpAndSettle();

          expect(find.text('5,000 kcal'), findsNWidgets(2));
          expect(find.text('Top source'), findsOneWidget);
          expect(
            tester.getRect(find.text('Save meal')).bottom,
            lessThanOrEqualTo(640),
          );
          expectNoOverflow(tester);
        },
      );

      testWidgets('photo notice dialog at 360x640 and ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          textScale: scale,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
            photoConsentStoreProvider.overrideWithValue(
              InMemoryPhotoConsentStore(accepted: false),
            ),
          ],
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Take a photo'));
        await tester.tap(find.text('Take a photo'));
        await tester.pumpAndSettle();

        expect(find.text('Photos are sent to Google'), findsOneWidget);
        expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Not now'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(FilledButton, 'Continue'),
        );
        expectNoOverflow(tester);
      });
    }

    testWidgets(
      'recent meal chip wraps without cutting off calories at 360 wide and 2x text',
      (tester) async {
        await loadSdkFonts();
        when(() => repo.recent(limit: any(named: 'limit'))).thenAnswer(
          (_) async => [
            Meal(
              id: 'm-rec',
              userId: 'u1',
              name: 'Skyr, almonds',
              calories: 300,
              proteinG: 22,
              carbsG: 14,
              fatG: 16,
              mealType: MealType.snack,
              date: '2026-12-14',
              source: MealSource.manual,
              createdAt: DateTime.utc(2026, 12, 14, 8),
              updatedAt: DateTime.utc(2026, 12, 14, 8),
            ),
          ],
        );

        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          width: 360,
          height: 640,
          textScale: 2.0,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final chipFinder = find.byType(ActionChip).first;
        await tester.ensureVisible(chipFinder);
        await tester.pumpAndSettle();

        final labelFinder = find.descendant(
          of: chipFinder,
          matching: find.text('Skyr, almonds (300 kcal)'),
        );
        expect(labelFinder, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(labelFinder);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.overflow, isNot(TextOverflow.ellipsis));
        expect(paragraph.overflow, isNot(TextOverflow.fade));
      },
    );

    testWidgets(
      'wrapped outlined button label keeps vertical room inside its border at 2x and matches 1x',
      (tester) async {
        await loadSdkFonts();

        // At 1x the button keeps its normal 48 dp height.
        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          width: 360,
          height: 640,
          textScale: 1.0,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();
        final btn1x = find.widgetWithText(
          OutlinedButton,
          'Estimate from this description',
        );
        await tester.ensureVisible(btn1x);
        await tester.pumpAndSettle();
        expect(tester.getSize(btn1x).height, 48.0);

        // At 2x the wrapped label must have >= 8 dp room top and bottom.
        await pumpAtScale(
          tester,
          MealFormScreen(
            args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
          ),
          width: 360,
          height: 640,
          textScale: 2.0,
          overrides: [
            mealRepositoryProvider.overrideWithValue(repo),
            nutritionClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final btn2x = find.widgetWithText(
          OutlinedButton,
          'Estimate from this description',
        );
        await tester.ensureVisible(btn2x);
        await tester.pumpAndSettle();

        final labelFinder = find.descendant(
          of: btn2x,
          matching: find.text('Estimate from this description'),
        );
        final btnRect = tester.getRect(btn2x);
        final labelRect = tester.getRect(labelFinder);
        expect(
          labelRect.top - btnRect.top,
          greaterThanOrEqualTo(8.0),
          reason:
              'Wrapped outlined button label is too close to the top border',
        );
        expect(
          btnRect.bottom - labelRect.bottom,
          greaterThanOrEqualTo(8.0),
          reason:
              'Wrapped outlined button label is too close to the bottom border',
        );
      },
    );

    testWidgets('photo buttons stay on the same row at 390 wide and 1x text', (
      tester,
    ) async {
      await loadSdkFonts();
      await pumpAtScale(
        tester,
        MealFormScreen(
          args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
        ),
        width: 390,
        height: 844,
        textScale: 1.0,
        overrides: [
          mealRepositoryProvider.overrideWithValue(repo),
          nutritionClockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      final takeBtn = find.widgetWithText(OutlinedButton, 'Take a photo');
      final chooseBtn = find.widgetWithText(OutlinedButton, 'Choose a photo');
      await tester.ensureVisible(takeBtn);
      await tester.pumpAndSettle();

      final takeRect = tester.getRect(takeBtn);
      final chooseRect = tester.getRect(chooseBtn);
      expect(
        takeRect.top,
        chooseRect.top,
        reason: 'Take a photo and Choose a photo must sit on the same row',
      );
      expect(takeRect.bottom, chooseRect.bottom);
      expect(takeRect.right, lessThanOrEqualTo(chooseRect.left));

      // Themed padding must not replace OutlinedButton.icon's own horizontal
      // padding (16 leading, 24 trailing at 1x); with 24/24 forced, the pair
      // is 16 dp wider (349.4 dp of 350 under Roboto, wrapping under Inter).
      for (final finder in [takeBtn, chooseBtn]) {
        final buttonPadding = tester
            .widget<Padding>(
              find.descendant(of: finder, matching: find.byType(Padding)).first,
            )
            .padding;
        expect(
          buttonPadding,
          const EdgeInsetsDirectional.fromSTEB(16, 0, 24, 0),
        );
      }
    });
  });
}
