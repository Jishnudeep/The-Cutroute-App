import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/nutrition/lost_meal_photo_recovery.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';

void main() {
  final now = DateTime(2026, 12, 14, 14, 0);
  final freshSavedAt = now.subtract(const Duration(minutes: 20));
  final oldSavedAt = now.subtract(const Duration(hours: 1));
  final photo = PickedMealImage(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]));

  MealPhotoDraft makeDraft({
    String name = '',
    String calories = '',
    DateTime? savedAt,
  }) {
    return MealPhotoDraft(
      date: DateTime(2026, 12, 13),
      mealType: MealType.dinner,
      name: name,
      calories: calories,
      protein: '',
      carbs: '',
      fat: '',
      fiber: '',
      source: MealSource.manual,
      savedAt: savedAt ?? freshSavedAt,
    );
  }

  group('decideLostMealPhotoRecovery', () {
    test('ignores non-Android platforms and web', () {
      for (final platform in [
        TargetPlatform.iOS,
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        expect(
          decideLostMealPhotoRecovery(
            platform: platform,
            isWeb: false,
            isSignedIn: true,
            lostPhoto: photo,
            draft: makeDraft(name: 'Steak'),
            now: now,
          ),
          isA<IgnoreLostPhoto>(),
        );
      }

      expect(
        decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: true,
          isSignedIn: true,
          lostPhoto: photo,
          draft: makeDraft(name: 'Steak'),
          now: now,
        ),
        isA<IgnoreLostPhoto>(),
      );
    });

    test('discards everything when signed out on Android', () {
      expect(
        decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: false,
          lostPhoto: photo,
          draft: makeDraft(name: 'Steak'),
          now: now,
        ),
        isA<DiscardLostPhoto>(),
      );
    });

    test('discards lost photo without a draft', () {
      expect(
        decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: true,
          lostPhoto: photo,
          draft: null,
          now: now,
        ),
        isA<DiscardLostPhoto>(),
      );
    });

    test('discards draft at or older than one hour', () {
      expect(
        decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: true,
          lostPhoto: photo,
          draft: makeDraft(name: 'Steak', savedAt: oldSavedAt),
          now: now,
        ),
        isA<DiscardLostPhoto>(),
      );

      expect(
        decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: true,
          lostPhoto: null,
          draft: makeDraft(
            name: 'Steak',
            savedAt: now.subtract(const Duration(minutes: 61)),
          ),
          now: now,
        ),
        isA<DiscardLostPhoto>(),
      );
    });

    test(
      'opens form with photo for fresh draft even when nothing was typed',
      () {
        final draft = makeDraft();
        final decision = decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: true,
          lostPhoto: photo,
          draft: draft,
          now: now,
        );

        expect(decision, isA<OpenRecoveredMealForm>());
        final open = decision as OpenRecoveredMealForm;
        expect(open.draft, draft);
        expect(open.lostPhoto, photo);
      },
    );

    test(
      'opens form without estimate for fresh draft when something was typed',
      () {
        final draft = makeDraft(name: 'Rice bowl');
        final decision = decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: true,
          lostPhoto: null,
          draft: draft,
          now: now,
        );

        expect(decision, isA<OpenRecoveredMealForm>());
        final open = decision as OpenRecoveredMealForm;
        expect(open.draft, draft);
        expect(open.lostPhoto, isNull);
      },
    );

    test('discards fresh untyped draft when there is no lost photo', () {
      expect(
        decideLostMealPhotoRecovery(
          platform: TargetPlatform.android,
          isWeb: false,
          isSignedIn: true,
          lostPhoto: null,
          draft: makeDraft(),
          now: now,
        ),
        isA<DiscardLostPhoto>(),
      );
    });
  });

  group('MealPhotoDraft serialization', () {
    test('round-trips date, fields, source, and timestamp without photo', () {
      final original = MealPhotoDraft(
        date: DateTime(2026, 12, 13),
        mealType: MealType.breakfast,
        name: 'Oats & berries',
        calories: '380',
        protein: '16.5',
        carbs: '58',
        fat: '8',
        fiber: '9',
        details: 'cooked in milk, ate half',
        source: MealSource.repeat,
        savedAt: DateTime(2026, 12, 13, 23, 55),
      );

      final json = original.toJson();
      final decoded = MealPhotoDraft.fromJson(json);

      expect(decoded, isNotNull);
      expect(decoded!.date, DateTime(2026, 12, 13));
      expect(decoded.mealType, MealType.breakfast);
      expect(decoded.name, 'Oats & berries');
      expect(decoded.calories, '380');
      expect(decoded.protein, '16.5');
      expect(decoded.carbs, '58');
      expect(decoded.fat, '8');
      expect(decoded.fiber, '9');
      expect(decoded.details, 'cooked in milk, ate half');
      expect(decoded.source, MealSource.repeat);
      expect(decoded.savedAt, DateTime(2026, 12, 13, 23, 55));
      expect(decoded.hasTypedContent, isTrue);
    });

    test('reads older stored drafts without details field', () {
      final oldJson = {
        'date': '2026-12-13',
        'meal_type': 'lunch',
        'name': 'Soup',
        'calories': '250',
        'protein': '12',
        'carbs': '30',
        'fat': '8',
        'fiber': '4',
        'source': 'manual',
        'saved_at_ms': DateTime(2026, 12, 13, 12, 0).millisecondsSinceEpoch,
      };
      final decoded = MealPhotoDraft.fromJson(oldJson);
      expect(decoded, isNotNull);
      expect(decoded!.details, '');
      expect(decoded.name, 'Soup');
      expect(decoded.hasTypedContent, isTrue);

      final wrongTypeDetails = Map<String, dynamic>.from(oldJson)
        ..['details'] = 42;
      expect(MealPhotoDraft.fromJson(wrongTypeDetails)?.details, '');
    });

    test('details alone counts as typed content', () {
      final draft = MealPhotoDraft(
        date: DateTime(2026, 12, 13),
        mealType: MealType.dinner,
        name: '',
        calories: '',
        protein: '',
        carbs: '',
        fat: '',
        fiber: '',
        details: 'ate half',
        source: MealSource.manual,
        savedAt: freshSavedAt,
      );
      expect(draft.hasTypedContent, isTrue);
    });

    test('returns null on malformed json', () {
      expect(MealPhotoDraft.fromJson({}), isNull);
      expect(
        MealPhotoDraft.fromJson({'date': 'bad', 'saved_at_ms': 1000}),
        isNull,
      );
    });
  });
}
