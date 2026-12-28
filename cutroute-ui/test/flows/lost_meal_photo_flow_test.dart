import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/today_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import '../test_utils/fake_backend.dart';

class _LostFakeMealImagePicker implements MealImagePicker {
  final List<MealImageSource> pickCalls = [];
  int retrieveLostCalls = 0;
  PickedMealImage? nextPickImage;
  Object? nextPickError;
  Completer<PickedMealImage?>? nextPickCompleter;
  PickedMealImage? lostImage;
  Completer<void>? holdRetrieveLost;

  @override
  Future<PickedMealImage?> pick(MealImageSource source) async {
    pickCalls.add(source);
    final completer = nextPickCompleter;
    if (completer != null) {
      nextPickCompleter = null;
      return completer.future;
    }
    if (nextPickError != null) {
      final err = nextPickError!;
      nextPickError = null;
      throw err;
    }
    return nextPickImage;
  }

  @override
  Future<PickedMealImage?> retrieveLost() async {
    retrieveLostCalls++;
    final hold = holdRetrieveLost;
    if (hold != null) {
      await hold.future;
    }
    final img = lostImage;
    lostImage = null;
    return img;
  }
}

Uint8List _validJpeg([int length = 16]) {
  final list = Uint8List(length);
  list[0] = 0xFF;
  list[1] = 0xD8;
  list[2] = 0xFF;
  list[3] = 0xE0;
  return list;
}

Finder _estimatePhotoButton() =>
    find.widgetWithText(OutlinedButton, 'Estimate');

Finder _detailsField() => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Add details',
  ),
  matching: find.byType(TextField),
);

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late _LostFakeMealImagePicker fakePicker;
  late InMemoryPhotoConsentStore consentStore;
  late InMemoryMealPhotoDraftStore draftStore;
  late ProviderContainer container;
  late DateTime fakeNow;

  Future<void> runWithPlatform(
    TargetPlatform platform,
    Future<void> Function() body,
  ) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> startApp(
    WidgetTester tester, {
    Tokens? initialTokens = const Tokens(
      access: 'tok-a',
      refresh: 'refresh-tok-a',
    ),
    bool startWithConsent = true,
    MealPhotoDraft? initialDraft,
    PickedMealImage? lostPhoto,
    Completer<void>? holdRetrieveLost,
    Map<String, dynamic>? estimateResponse,
    DateTime? now,
    bool settle = true,
  }) async {
    fakeNow = now ?? DateTime(2026, 12, 14, 0, 15);
    backend = FakeBackend([
      FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
    ]);
    if (estimateResponse != null) {
      backend.mealEstimateResponse = estimateResponse;
    }
    tokenStore = InMemoryTokenStore(initialTokens);
    fakePicker = _LostFakeMealImagePicker()
      ..lostImage = lostPhoto
      ..holdRetrieveLost = holdRetrieveLost;
    consentStore = InMemoryPhotoConsentStore(accepted: startWithConsent);
    draftStore = InMemoryMealPhotoDraftStore(draft: initialDraft);

    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        nutritionClockProvider.overrideWithValue(() => fakeNow),
        mealImagePickerProvider.overrideWithValue(fakePicker),
        photoConsentStoreProvider.overrideWithValue(consentStore),
        mealPhotoDraftStoreProvider.overrideWithValue(draftStore),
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
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets(
    'restores lost photo and yesterday draft on start to preview without auto-submit, then estimates and saves on draft day',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        final yesterday = DateTime(2026, 12, 13);
        final draft = MealPhotoDraft(
          date: yesterday,
          mealType: MealType.dinner,
          name: 'Chicken salad',
          calories: '',
          protein: '',
          carbs: '',
          fat: '',
          fiber: '',
          source: MealSource.manual,
          savedAt: DateTime(2026, 12, 13, 23, 55),
        );
        final photoBytes = _validJpeg(24);

        await startApp(
          tester,
          initialDraft: draft,
          lostPhoto: PickedMealImage(photoBytes),
          estimateResponse: {
            'dishes': [
              {
                'name': 'Grilled chicken salad',
                'calories': 430,
                'protein_g': 38.0,
                'carbs_g': 18.0,
                'fat_g': 22.0,
              },
            ],
            'total': {
              'calories': 430,
              'protein_g': 38.0,
              'carbs_g': 18.0,
              'fat_g': 22.0,
            },
            'confidence': 'high',
            'source': 'photo',
          },
        );

        expect(find.byType(MealFormScreen), findsOneWidget);
        expect(find.text('For yesterday'), findsOneWidget);
        expect(find.text('Chicken salad'), findsNWidgets(2));
        expect(
          tester.widget<TextField>(_detailsField()).controller!.text,
          'Chicken salad',
        );
        expect(backend.mealEstimateBodies, isEmpty);
        expect(_estimatePhotoButton(), findsOneWidget);
        expect(find.text('Remove photo'), findsOneWidget);
        expect(await draftStore.read(), isNull);

        await tester.tap(_estimatePhotoButton());
        await tester.pumpAndSettle();

        expect(backend.mealEstimateBodies.length, 1);
        expect(
          backend.mealEstimateBodies.single['image_base64'],
          base64Encode(photoBytes),
        );
        expect(backend.mealEstimateBodies.single['text'], 'Chicken salad');
        expect(find.text('430'), findsOneWidget);

        await tester.tap(find.text('Save meal'));
        await tester.pumpAndSettle();

        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(backend.usersByEmail['a@example.com']!.meals.length, 1);
        final savedMeal = backend.usersByEmail['a@example.com']!.meals.single;
        expect(savedMeal['date'], '2026-12-13');
        expect(savedMeal['meal_type'], 'dinner');
        expect(savedMeal['source'], 'photo');
      });
    },
  );

  testWidgets(
    'restored lost photo keeps stored draft details instead of overwriting with meal name',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        final draft = MealPhotoDraft(
          date: DateTime(2026, 12, 14),
          mealType: MealType.lunch,
          name: 'Chicken salad',
          calories: '',
          protein: '',
          carbs: '',
          fat: '',
          fiber: '',
          details: 'no dressing, extra olives',
          source: MealSource.manual,
          savedAt: DateTime(2026, 12, 14, 0, 5),
        );

        await startApp(
          tester,
          initialDraft: draft,
          lostPhoto: PickedMealImage(_validJpeg()),
        );

        expect(find.byType(MealFormScreen), findsOneWidget);
        expect(
          tester.widget<TextField>(_detailsField()).controller!.text,
          'no dressing, extra olives',
        );
        expect(backend.mealEstimateBodies, isEmpty);
      });
    },
  );

  testWidgets(
    'restored lost photo asks Google consent first when consent is missing, then lands on preview',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        final draft = MealPhotoDraft(
          date: DateTime(2026, 12, 14),
          mealType: MealType.lunch,
          name: 'Tacos',
          calories: '500',
          protein: '25',
          carbs: '45',
          fat: '20',
          fiber: '',
          source: MealSource.manual,
          savedAt: DateTime(2026, 12, 14, 0, 5),
        );

        await startApp(
          tester,
          startWithConsent: false,
          initialDraft: draft,
          lostPhoto: PickedMealImage(_validJpeg()),
        );

        expect(find.byType(MealFormScreen), findsOneWidget);
        expect(find.text('Photos are sent to Google'), findsOneWidget);
        expect(backend.mealEstimateBodies, isEmpty);

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        expect(backend.mealEstimateBodies, isEmpty);
        expect(_estimatePhotoButton(), findsOneWidget);

        await tester.tap(_estimatePhotoButton());
        await tester.pumpAndSettle();

        expect(backend.mealEstimateBodies.length, 1);
        expect(
          find.text('Replace your numbers with the estimate?'),
          findsOneWidget,
        );
      });
    },
  );

  testWidgets(
    'cancelled camera with fresh typed draft reopens form without estimate and Back asks to discard',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        final draft = MealPhotoDraft(
          date: DateTime(2026, 12, 13),
          mealType: MealType.snack,
          name: 'Protein bar',
          calories: '210',
          protein: '20',
          carbs: '22',
          fat: '7',
          fiber: '5',
          source: MealSource.manual,
          savedAt: DateTime(2026, 12, 13, 23, 50),
        );

        await startApp(tester, initialDraft: draft, lostPhoto: null);

        expect(find.byType(MealFormScreen), findsOneWidget);
        expect(find.text('Protein bar'), findsOneWidget);
        expect(find.text('210'), findsOneWidget);
        expect(backend.mealEstimateBodies, isEmpty);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        expect(find.text('Discard changes?'), findsOneWidget);
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();

        expect(find.byType(NutritionTrackingScreen), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
      });
    },
  );

  testWidgets(
    'signed out at start sends nothing, clears both draft and lost photo, and opens Welcome',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        final draft = MealPhotoDraft(
          date: DateTime(2026, 12, 14),
          mealType: MealType.lunch,
          name: 'Pasta',
          calories: '',
          protein: '',
          carbs: '',
          fat: '',
          fiber: '',
          source: MealSource.manual,
          savedAt: DateTime(2026, 12, 14, 0, 5),
        );

        await startApp(
          tester,
          initialTokens: null,
          initialDraft: draft,
          lostPhoto: PickedMealImage(_validJpeg()),
        );

        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.byType(MealFormScreen), findsNothing);
        expect(backend.mealEstimateBodies, isEmpty);
        expect(fakePicker.retrieveLostCalls, 1);
        expect(fakePicker.lostImage, isNull);
        expect(await draftStore.read(), isNull);
      });
    },
  );

  testWidgets('draft older than one hour is discarded along with lost photo', (
    tester,
  ) async {
    await runWithPlatform(TargetPlatform.android, () async {
      final oldDraft = MealPhotoDraft(
        date: DateTime(2026, 12, 13),
        mealType: MealType.dinner,
        name: 'Old meal',
        calories: '',
        protein: '',
        carbs: '',
        fat: '',
        fiber: '',
        source: MealSource.manual,
        savedAt: DateTime(2026, 12, 13, 23, 0),
      );

      await startApp(
        tester,
        initialDraft: oldDraft,
        lostPhoto: PickedMealImage(_validJpeg()),
      );

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(MealFormScreen), findsNothing);
      expect(backend.mealEstimateBodies, isEmpty);
      expect(fakePicker.lostImage, isNull);
      expect(await draftStore.read(), isNull);
    });
  });

  testWidgets('lost photo without a draft is discarded and opens Workouts', (
    tester,
  ) async {
    await runWithPlatform(TargetPlatform.android, () async {
      await startApp(
        tester,
        initialDraft: null,
        lostPhoto: PickedMealImage(_validJpeg()),
      );

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(MealFormScreen), findsNothing);
      expect(backend.mealEstimateBodies, isEmpty);
      expect(fakePicker.lostImage, isNull);
    });
  });

  testWidgets(
    'does not pull user away if they moved to another screen before lost photo was read',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        final hold = Completer<void>();
        final draft = MealPhotoDraft(
          date: DateTime(2026, 12, 14),
          mealType: MealType.lunch,
          name: 'Salad',
          calories: '',
          protein: '',
          carbs: '',
          fat: '',
          fiber: '',
          source: MealSource.manual,
          savedAt: DateTime(2026, 12, 14, 0, 10),
        );

        await startApp(
          tester,
          initialDraft: draft,
          lostPhoto: PickedMealImage(_validJpeg()),
          holdRetrieveLost: hold,
          settle: false,
        );

        await tester.tap(find.text('Cardio'));
        await tester.pumpAndSettle();
        expect(find.byType(CardioTrackingScreen), findsOneWidget);

        hold.complete();
        await tester.pumpAndSettle();

        expect(find.byType(CardioTrackingScreen), findsOneWidget);
        expect(find.byType(MealFormScreen), findsNothing);
        expect(backend.mealEstimateBodies, isEmpty);
        expect(await draftStore.read(), isNull);
      });
    },
  );

  testWidgets('sign-out and session expiry clear the stored draft', (
    tester,
  ) async {
    await runWithPlatform(TargetPlatform.windows, () async {
      final draft = MealPhotoDraft(
        date: DateTime(2026, 12, 14),
        mealType: MealType.lunch,
        name: 'Soup',
        calories: '',
        protein: '',
        carbs: '',
        fat: '',
        fiber: '',
        source: MealSource.manual,
        savedAt: DateTime(2026, 12, 14, 0, 10),
      );

      await startApp(tester);
      await draftStore.write(draft);
      expect(await draftStore.read(), isNotNull);

      await container.read(authControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(await draftStore.read(), isNull);

      await draftStore.write(draft);
      expect(await draftStore.read(), isNotNull);

      container
          .read(authControllerProvider.notifier)
          .handleSignedOut(sessionExpired: true);
      await tester.pumpAndSettle();
      expect(await draftStore.read(), isNull);
    });
  });

  testWidgets(
    'normal pick writes draft before picker on Android, deletes it when picker returns or errors, and ignores storage failure',
    (tester) async {
      await runWithPlatform(TargetPlatform.android, () async {
        await startApp(tester);
        container.read(routerProvider).go('/nutrition');
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add meal'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Omelette');

        // 1. Hold pick to verify draft was written while picker is open, then cancel.
        final cancelCompleter = Completer<PickedMealImage?>();
        fakePicker.nextPickCompleter = cancelCompleter;
        await tester.tap(find.text('Take a photo'));
        await tester.pump();
        await tester.pump();

        final stored = await draftStore.read();
        expect(stored, isNotNull);
        expect(stored!.name, 'Omelette');
        expect(stored.date, DateTime(2026, 12, 14));

        cancelCompleter.complete(null);
        await tester.pumpAndSettle();
        expect(await draftStore.read(), isNull);

        // 2. Error from picker also deletes draft immediately.
        final errCompleter = Completer<PickedMealImage?>();
        fakePicker.nextPickCompleter = errCompleter;
        await tester.tap(find.text('Take a photo'));
        await tester.pump();
        expect(await draftStore.read(), isNotNull);
        errCompleter.completeError(StateError('picker failed'));
        await tester.pumpAndSettle();
        expect(await draftStore.read(), isNull);

        // 3. Storage write/clear failure never blocks the photo preview & estimate flow.
        draftStore.failWrites = true;
        draftStore.failClears = true;
        fakePicker.nextPickImage = PickedMealImage(_validJpeg());
        await tester.tap(find.text('Take a photo'));
        await tester.pumpAndSettle();
        expect(backend.mealEstimateBodies, isEmpty);
        await tester.tap(_estimatePhotoButton());
        await tester.pumpAndSettle();

        expect(backend.mealEstimateBodies.length, 1);

        // 4. Retake writes draft including details text so it survives a process kill.
        draftStore.failWrites = false;
        draftStore.failClears = false;
        await tester.enterText(_detailsField(), 'extra ghee');
        await tester.pump();
        final retakeCompleter = Completer<PickedMealImage?>();
        fakePicker.nextPickCompleter = retakeCompleter;
        await tester.tap(find.text('Retake photo'));
        await tester.pump();
        await tester.pump();

        final retakeDraft = await draftStore.read();
        expect(retakeDraft, isNotNull);
        expect(retakeDraft!.details, 'extra ghee');

        retakeCompleter.complete(null);
        await tester.pumpAndSettle();
        expect(await draftStore.read(), isNull);
      });
    },
  );
}
