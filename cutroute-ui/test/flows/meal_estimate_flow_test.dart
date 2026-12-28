import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/nutrition/meal_estimate_sources.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import '../test_utils/fake_backend.dart';

class FakeMealImagePicker implements MealImagePicker {
  final List<MealImageSource> calls = [];
  PickedMealImage? nextImage;
  Object? nextError;
  Completer<void>? holdPick;

  @override
  Future<PickedMealImage?> pick(MealImageSource source) async {
    calls.add(source);
    final hold = holdPick;
    if (hold != null) {
      await hold.future;
    }
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    return nextImage;
  }

  @override
  Future<PickedMealImage?> retrieveLost() async => null;
}

class _DelayedConsentStore implements PhotoConsentStore {
  Completer<bool>? holdHasAccepted;
  bool accepted = false;

  @override
  Future<bool> hasAccepted() async {
    final hold = holdHasAccepted;
    if (hold != null) {
      return hold.future;
    }
    return accepted;
  }

  @override
  Future<void> markAccepted() async {
    accepted = true;
  }

  @override
  Future<void> clear() async {
    accepted = false;
  }
}

class _IgnoredCancelMealRepository implements MealRepository {
  final MealRepository _inner;
  final List<Completer<MealEstimate>> pendingEstimates = [];

  _IgnoredCancelMealRepository(this._inner);

  @override
  Future<MealEstimate> estimate({
    String? text,
    Uint8List? imageBytes,
    String? mimeType,
    CancelToken? cancelToken,
  }) {
    final completer = Completer<MealEstimate>();
    pendingEstimates.add(completer);
    // Deliberately ignore cancelToken to test sequence-guard isolation.
    return completer.future;
  }

  @override
  Future<Meal> create(MealDraft draft) => _inner.create(draft);

  @override
  Future<void> delete(String id) => _inner.delete(id);

  @override
  Future<List<Meal>> listForDate(String date) => _inner.listForDate(date);

  @override
  Future<List<Meal>> recent({int limit = 5}) => _inner.recent(limit: limit);

  @override
  Future<DailySummary> summaryForDate(String date) =>
      _inner.summaryForDate(date);

  @override
  Future<List<DailyMealTotal>> getDaily({required int days}) =>
      _inner.getDaily(days: days);

  @override
  Future<Meal> update(String id, Map<String, dynamic> fields) =>
      _inner.update(id, fields);
}

Uint8List _validJpeg([int length = 16]) {
  final list = Uint8List(length);
  list[0] = 0xFF;
  list[1] = 0xD8;
  list[2] = 0xFF;
  list[3] = 0xE0;
  return list;
}

Uint8List _validPng([int length = 16]) {
  final list = Uint8List(length);
  list.setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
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
  late FakeMealImagePicker fakePicker;
  late InMemoryPhotoConsentStore consentStore;
  late ProviderContainer container;
  late DateTime fakeNow;

  Future<void> pumpApp(
    WidgetTester tester, {
    List<FakeUser>? users,
    bool startWithConsent = false,
    Future<bool> Function(Uri uri)? urlOpener,
    Widget Function(String html)? suggestionsBuilder,
    bool overrideSuggestionsToNull = false,
  }) async {
    fakeNow = DateTime(2026, 12, 14, 12, 30);
    backend = FakeBackend(
      users ??
          [
            FakeUser(
              email: 'a@example.com',
              accessToken: 'tok-a',
              meals: [
                {
                  'id': 'm-existing',
                  'user_id': 'a@example.com',
                  'name': 'Existing Oats',
                  'calories': 300,
                  'protein_g': 10.0,
                  'carbs_g': 50.0,
                  'fat_g': 6.0,
                  'fiber_g': 4.0,
                  'meal_type': 'breakfast',
                  'date': '2026-12-14',
                  'source': 'manual',
                  'logged_at': '2026-12-14T08:00:00Z',
                  'created_at': '2026-12-14T08:00:00Z',
                  'updated_at': '2026-12-14T08:00:00Z',
                },
              ],
            ),
            FakeUser(email: 'b@example.com', accessToken: 'tok-b'),
          ],
    );
    tokenStore = InMemoryTokenStore(
      const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
    );
    fakePicker = FakeMealImagePicker();
    consentStore = InMemoryPhotoConsentStore(accepted: startWithConsent);
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
        nutritionClockProvider.overrideWithValue(() => fakeNow),
        mealImagePickerProvider.overrideWithValue(fakePicker),
        photoConsentStoreProvider.overrideWithValue(consentStore),
        mealPhotoDraftStoreProvider.overrideWithValue(
          InMemoryMealPhotoDraftStore(),
        ),
        if (urlOpener != null)
          externalUrlOpenerProvider.overrideWithValue(urlOpener),
        if (overrideSuggestionsToNull)
          searchSuggestionsBuilderProvider.overrideWithValue(null)
        else if (suggestionsBuilder != null)
          searchSuggestionsBuilderProvider.overrideWithValue(
            suggestionsBuilder,
          ),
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
    container.read(routerProvider).go('/nutrition');
    await tester.pumpAndSettle();
  }

  testWidgets(
    'add shows estimate controls and disclosure; edit hides them; description button enables with text',
    (tester) async {
      await pumpApp(tester);

      // Edit mode hides photo and description estimate controls
      await tester.tap(find.text('Existing Oats'));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsNothing);
      expect(find.text('Choose a photo'), findsNothing);
      expect(find.text('Estimate from this description'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Add mode shows them; description button disabled until text entered
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose a photo'), findsOneWidget);
      expect(
        find.text(
          'Your description, photo and details are sent to Google for the estimate, which uses Google Search.',
        ),
        findsOneWidget,
      );

      final descBtnBefore = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Estimate from this description'),
      );
      expect(descBtnBefore.onPressed, isNull);

      await tester.enterText(find.byType(TextField).at(0), '2 eggs and toast');
      await tester.pump();
      final descBtnAfter = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Estimate from this description'),
      );
      expect(descBtnAfter.onPressed, isNotNull);
    },
  );

  testWidgets(
    'one-time photo notice: Not now sends nothing, Continue remembers, second photo skips notice, storage failure re-shows, sign-out forgets',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      fakePicker.nextImage = PickedMealImage(_validJpeg());

      // First tap -> notice shown BEFORE picker opens
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photos are sent to Google'), findsOneWidget);
      expect(find.textContaining('any details you add'), findsOneWidget);
      expect(
        find.textContaining('uses Google Search to look up nutrition figures.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('CutRoute does not keep the photo.'),
        findsOneWidget,
      );
      expect(fakePicker.calls, isEmpty);

      // "Not now" -> nothing sent, picker never opened, form stays
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(fakePicker.calls, isEmpty);
      expect(backend.mealEstimateBodies, isEmpty);
      expect(find.byType(MealFormScreen), findsOneWidget);

      // Second tap -> notice still shown, tap "Continue" -> remembered, opens picker, lands on preview without sending
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photos are sent to Google'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(fakePicker.calls, [MealImageSource.gallery]);
      expect(backend.mealEstimateBodies, isEmpty);
      expect(_estimatePhotoButton(), findsOneWidget);

      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      expect(backend.mealEstimateBodies, hasLength(1));

      // Next photo skips notice (button reads 'Retake photo' while pending)
      fakePicker.nextImage = PickedMealImage(_validPng());
      await tester.tap(find.text('Retake photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photos are sent to Google'), findsNothing);
      expect(fakePicker.calls, [
        MealImageSource.gallery,
        MealImageSource.camera,
      ]);
      expect(backend.mealEstimateBodies, hasLength(1));
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      // Number fields were filled by the first photo, so dismiss the replace prompt.
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();

      // Storage read failure shows notice again instead of skipping
      consentStore.failReads = true;
      await tester.tap(find.text('Choose another photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photos are sent to Google'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      consentStore.failReads = false;

      // Sign out forgets consent so User B sees the notice again
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workouts'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nutrition'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photos are sent to Google'), findsOneWidget);
    },
  );

  testWidgets(
    'photo estimate fills empty name, numbers (leaves fiber alone), shows Estimate block, keeps source photo after edits, and saves',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Enter fiber to ensure it is left alone
      await tester.enterText(find.byType(TextField).at(5), '9.5');
      await tester.pump();

      fakePicker.nextImage = PickedMealImage(_validJpeg());
      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Grilled chicken',
            'calories': 320,
            'protein_g': 45.0,
            'carbs_g': 0.0,
            'fat_g': 14.0,
          },
          {
            'name': 'Brown rice',
            'calories': 215,
            'protein_g': 5.0,
            'carbs_g': 45.0,
            'fat_g': 2.0,
          },
        ],
        'total': {
          'calories': 535,
          'protein_g': 50.0,
          'carbs_g': 45.0,
          'fat_g': 16.0,
        },
        'confidence': 'high',
        'source': 'photo',
      };

      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(backend.mealEstimateBodies, isEmpty);
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();

      expect(find.text('Grilled chicken, Brown rice'), findsOneWidget);
      expect(find.text('535'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('45'), findsOneWidget);
      expect(find.text('16'), findsOneWidget);
      expect(find.text('9.5'), findsOneWidget);

      // Pending photo and Estimate button stay alongside the summary card
      expect(_estimatePhotoButton(), findsOneWidget);
      expect(find.text('Estimate'), findsNWidgets(2));
      expect(find.text('Quite sure'), findsOneWidget);
      expect(
        find.text('Check the numbers and change anything that looks wrong.'),
        findsOneWidget,
      );
      expect(
        find.text('No web source was found for this estimate.'),
        findsOneWidget,
      );

      // User edits calories after estimate (index shifted by details field); source stays 'photo'
      await tester.enterText(find.byType(TextField).at(2), '550');
      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();

      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(backend.mealCreateBodies.last['source'], 'photo');
      expect(backend.mealCreateBodies.last['calories'], 550);
    },
  );

  testWidgets(
    'text estimate fills numbers and saves with source text; Keep mine leaves numbers and source manual alone',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Chicken bowl');
      await tester.enterText(find.byType(TextField).at(1), '420');
      await tester.pump();

      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();

      // Existing number triggers confirmation dialog
      expect(
        find.text('Replace your numbers with the estimate?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      expect(find.text('420'), findsOneWidget);
      expect(find.text('535'), findsNothing);

      // Estimate again and choose Replace -> overwrites numbers, keeps typed name
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      expect(find.text('Chicken bowl'), findsOneWidget);
      expect(find.text('535'), findsOneWidget);
      expect(find.text('Fairly sure'), findsOneWidget);

      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();
      expect(backend.mealCreateBodies.last['source'], 'text');
    },
  );

  testWidgets(
    'typing numbers while estimate is running asks Replace your numbers with the estimate?',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      final hold = Completer<void>();
      backend.holdMealEstimate = hold;

      await tester.enterText(find.byType(TextField).at(0), 'Pasta');
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();

      expect(find.text('Estimating...'), findsOneWidget);
      // Second estimate cannot start while one is running
      final descBtnRunning = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Estimate from this description'),
      );
      expect(descBtnRunning.onPressed, isNull);

      // Fields stay usable while estimating
      await tester.enterText(find.byType(TextField).at(1), '610');
      await tester.pump();

      hold.complete();
      await tester.pumpAndSettle();

      expect(
        find.text('Replace your numbers with the estimate?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      expect(find.text('610'), findsOneWidget);
    },
  );

  testWidgets(
    'cancel drops late answer and leaving form during estimate drops late answer cleanly',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      final hold = Completer<void>();
      backend.holdMealEstimate = hold;

      await tester.enterText(find.byType(TextField).at(0), 'Soup');
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();
      expect(find.text('Estimating...'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(find.text('Estimating...'), findsNothing);

      hold.complete();
      await tester.pumpAndSettle();
      expect(find.text('535'), findsNothing);
      expect(find.text('Estimate'), findsNothing);

      // Now start another estimate and leave the form while it is running
      final hold2 = Completer<void>();
      backend.holdMealEstimate = hold2;
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      hold2.complete();
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
    },
  );

  testWidgets(
    'client image checks: too large, wrong magic bytes, camera denied, picker cancelled',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Cancelled picker does nothing
      fakePicker.nextImage = null;
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();
      expect(backend.mealEstimateBodies, isEmpty);

      // Too large (> 1,000,000 bytes)
      fakePicker.nextImage = PickedMealImage(_validJpeg(1000001));
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();
      expect(
        find.text('That photo is too large. Try another one.'),
        findsOneWidget,
      );
      expect(backend.mealEstimateBodies, isEmpty);

      // Wrong magic bytes (GIF bytes)
      fakePicker.nextImage = PickedMealImage(
        Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]),
      );
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();
      expect(
        find.text("That kind of picture isn't supported. Try another one."),
        findsOneWidget,
      );
      expect(backend.mealEstimateBodies, isEmpty);

      // Camera permission denied
      fakePicker.nextError = const CameraPermissionDeniedException();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "CutRoute can't use the camera. Allow it in your phone's settings, or choose a photo.",
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'estimate failures (422, 429, 503, offline, timeout) show plain banner and keep typed values & Save working',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Oatmeal');
      await tester.enterText(find.byType(TextField).at(1), '310');
      await tester.enterText(find.byType(TextField).at(2), '12');
      await tester.enterText(find.byType(TextField).at(3), '48');
      await tester.enterText(find.byType(TextField).at(4), '6');
      await tester.pump();

      // 413 payload too large
      backend.mealEstimateStatus = 413;
      backend.mealEstimateErrorDetail =
          'That photo is too large. Try another one.';
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      expect(
        find.text('That photo is too large. Try another one.'),
        findsOneWidget,
      );

      // 422
      backend.mealEstimateStatus = 422;
      backend.mealEstimateErrorDetail =
          "We couldn't find any food in that. Try another photo or type what you ate.";
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "We couldn't find any food in that. Try another photo or type what you ate.",
        ),
        findsOneWidget,
      );

      // 429
      backend.mealEstimateStatus = 429;
      backend.mealEstimateErrorDetail =
          "That's a lot of estimates at once. Wait a minute and try again.";
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "That's a lot of estimates at once. Wait a minute and try again.",
        ),
        findsOneWidget,
      );

      // 503
      backend.mealEstimateStatus = 503;
      backend.mealEstimateErrorDetail =
          "Estimates aren't available right now. You can still type the numbers in.";
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Estimates aren't available right now. You can still type the numbers in.",
        ),
        findsOneWidget,
      );

      // Offline
      backend.mealEstimateStatus = 200;
      backend.failMealEstimateOffline = true;
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No connection. Check your internet and try again. You can still type the numbers in.',
        ),
        findsOneWidget,
      );
      backend.failMealEstimateOffline = false;

      // Timeout
      backend.failMealEstimateTimeout = true;
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'That took too long. Check your connection and try again. You can still type the numbers in.',
        ),
        findsOneWidget,
      );
      backend.failMealEstimateTimeout = false;

      // Typed values survived and Save still works
      expect(find.text('Oatmeal'), findsOneWidget);
      expect(find.text('310'), findsOneWidget);
      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(backend.mealCreateBodies.last['source'], 'manual');
    },
  );

  testWidgets(
    '401 refresh retry works with photo body through real estimate flow',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      final jpg = _validJpeg();
      fakePicker.nextImage = PickedMealImage(jpg);
      backend.failMealEstimate401Once = true;

      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(backend.mealEstimateBodies, isEmpty);
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();

      expect(find.text('535'), findsOneWidget);
      expect(backend.mealEstimateBodies, hasLength(2));
      expect(backend.mealEstimateBodies[1]['image_base64'], base64Encode(jpg));
    },
  );

  testWidgets(
    'save cancels running estimate, disables estimate buttons, avoids replace dialog, and saves typed numbers',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      final holdEstimate = Completer<void>();
      final holdCreate = Completer<void>();
      backend.holdMealEstimate = holdEstimate;
      backend.holdMealCreate = holdCreate;

      await tester.enterText(find.byType(TextField).at(0), 'Turkey wrap');
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();
      expect(find.text('Estimating...'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(1), '410');
      await tester.enterText(find.byType(TextField).at(2), '35');
      await tester.enterText(find.byType(TextField).at(3), '42');
      await tester.enterText(find.byType(TextField).at(4), '11');
      await tester.pump();

      await tester.tap(find.text('Save meal'));
      await tester.pump();

      // Three estimate buttons disabled while saving
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Take a photo'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Choose a photo'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(
                OutlinedButton,
                'Estimate from this description',
              ),
            )
            .onPressed,
        isNull,
      );

      // Estimate answers while save is still in flight
      holdEstimate.complete();
      await tester.pump();
      expect(
        find.text('Replace your numbers with the estimate?'),
        findsNothing,
      );

      // Save finishes and pops the form itself
      holdCreate.complete();
      await tester.pumpAndSettle();

      expect(find.byType(MealFormScreen), findsNothing);
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
      expect(backend.mealCreateBodies.last['name'], 'Turkey wrap');
      expect(backend.mealCreateBodies.last['calories'], 410);
      expect(backend.mealCreateBodies.last['source'], 'manual');
    },
  );

  testWidgets(
    'second photo does not send auto-filled name and replaces it; user-edited name is sent and kept',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Photo 1 fills empty name with "Rice, Dal"
      fakePicker.nextImage = PickedMealImage(_validJpeg());
      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Rice',
            'calories': 250,
            'protein_g': 5.0,
            'carbs_g': 50.0,
            'fat_g': 1.0,
          },
          {
            'name': 'Dal',
            'calories': 180,
            'protein_g': 10.0,
            'carbs_g': 24.0,
            'fat_g': 4.0,
          },
        ],
        'total': {
          'calories': 430,
          'protein_g': 15.0,
          'carbs_g': 74.0,
          'fat_g': 5.0,
        },
        'confidence': 'medium',
        'source': 'photo',
      };
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      expect(find.text('Rice, Dal'), findsOneWidget);
      expect(backend.mealEstimateBodies[0]['text'], isNull);

      // Retake with Photo 2 without editing name -> does not prefill "Rice, Dal", sends null, and replaces name
      fakePicker.nextImage = PickedMealImage(_validPng());
      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Pasta',
            'calories': 400,
            'protein_g': 14.0,
            'carbs_g': 68.0,
            'fat_g': 8.0,
          },
          {
            'name': 'Salad',
            'calories': 90,
            'protein_g': 2.0,
            'carbs_g': 10.0,
            'fat_g': 5.0,
          },
        ],
        'total': {
          'calories': 490,
          'protein_g': 16.0,
          'carbs_g': 78.0,
          'fat_g': 13.0,
        },
        'confidence': 'high',
        'source': 'photo',
      };
      await tester.tap(find.text('Retake photo'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_detailsField()).controller!.text,
        isEmpty,
      );
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      expect(backend.mealEstimateBodies[1]['text'], isNull);
      expect(find.text('Pasta, Salad'), findsOneWidget);
      expect(find.text('Rice, Dal'), findsNothing);

      // Remove photo, user types a name -> Photo 3 prefills details, sends it, and keeps the name
      await tester.tap(find.text('Remove photo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'My lunch');
      await tester.pump();
      fakePicker.nextImage = PickedMealImage(_validJpeg());
      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Soup',
            'calories': 210,
            'protein_g': 8.0,
            'carbs_g': 25.0,
            'fat_g': 7.0,
          },
        ],
        'total': {
          'calories': 210,
          'protein_g': 8.0,
          'carbs_g': 25.0,
          'fat_g': 7.0,
        },
        'confidence': 'low',
        'source': 'photo',
      };
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_detailsField()).controller!.text,
        'My lunch',
      );
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      expect(backend.mealEstimateBodies[2]['text'], 'My lunch');
      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
        'My lunch',
      );
    },
  );

  testWidgets(
    'double tap on Take a photo opens only one notice and one picker, and resets on cancel or error',
    (tester) async {
      final delayedConsent = _DelayedConsentStore();
      fakeNow = DateTime(2026, 12, 14, 12, 30);
      backend = FakeBackend([
        FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
      ]);
      tokenStore = InMemoryTokenStore(
        const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
      );
      fakePicker = FakeMealImagePicker();
      container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(tokenStore),
          timezoneProvider.overrideWithValue(() async => 'UTC'),
          nutritionClockProvider.overrideWithValue(() => fakeNow),
          mealImagePickerProvider.overrideWithValue(fakePicker),
          photoConsentStoreProvider.overrideWithValue(delayedConsent),
          mealPhotoDraftStoreProvider.overrideWithValue(
            InMemoryMealPhotoDraftStore(),
          ),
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
      container.read(routerProvider).go('/nutrition');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Double tap during consent check -> only one notice dialog
      delayedConsent.holdHasAccepted = Completer<bool>();
      await tester.tap(find.text('Take a photo'));
      await tester.tap(find.text('Take a photo'), warnIfMissed: false);
      delayedConsent.holdHasAccepted!.complete(false);
      delayedConsent.holdHasAccepted = null;
      await tester.pumpAndSettle();

      expect(find.text('Photos are sent to Google'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Photos are sent to Google'), findsNothing);

      // Accept consent and double tap while picker is open -> only one pick
      delayedConsent.accepted = true;
      fakePicker.holdPick = Completer<void>();
      fakePicker.nextImage = null;
      await tester.tap(find.text('Take a photo'));
      await tester.tap(find.text('Take a photo'), warnIfMissed: false);
      await tester.pump();
      expect(fakePicker.calls, hasLength(1));

      // Cancel picker -> guard clears so tapping again works (and errors also clear guard)
      fakePicker.holdPick!.complete();
      fakePicker.holdPick = null;
      await tester.pumpAndSettle();

      fakePicker.nextError = Exception('boom');
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't open that photo. Try another one."),
        findsOneWidget,
      );

      fakePicker.nextImage = PickedMealImage(_validJpeg());
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(fakePicker.calls, hasLength(3));
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      expect(find.text('535'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping recent meal clears applied estimate card, estimate error, and cancels running estimate',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // 1. Apply an estimate -> Estimate card shows
      fakePicker.nextImage = PickedMealImage(_validJpeg());
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      expect(find.text('Estimate'), findsNWidgets(2));

      // 2. Trigger an estimate error so _estimateError is also set
      backend.mealEstimateStatus = 422;
      backend.mealEstimateErrorDetail = 'No food found.';
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      expect(find.text('No food found.'), findsOneWidget);

      // 3. Start a running estimate, then tap a recent meal (name is auto-filled; clear it first)
      backend.mealEstimateStatus = 200;
      final hold = Completer<void>();
      backend.holdMealEstimate = hold;
      await tester.tap(_estimatePhotoButton());
      await tester.pump();
      expect(find.text('Estimating...'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), '');
      await tester.pump();
      await tester.ensureVisible(find.text('Existing Oats (300 kcal)'));
      await tester.tap(find.text('Existing Oats (300 kcal)'));
      await tester.pumpAndSettle();

      // Pending photo, applied estimate card, error, and running indicator are all gone
      expect(_estimatePhotoButton(), findsNothing);
      expect(find.text('Remove photo'), findsNothing);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Estimate'), findsNothing);
      expect(find.text('No food found.'), findsNothing);
      expect(find.text('Estimating...'), findsNothing);

      // Completing the cancelled estimate changes nothing
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.text('Estimate'), findsNothing);
      expect(find.text('Existing Oats'), findsOneWidget);

      await tester.tap(find.text('Save meal'));
      await tester.pumpAndSettle();
      expect(backend.mealCreateBodies.last['source'], 'repeat');
    },
  );

  testWidgets(
    'sequence guard drops late success when repository ignores cancelToken after Cancel and second estimate',
    (tester) async {
      fakeNow = DateTime(2026, 12, 14, 12, 30);
      backend = FakeBackend([
        FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
      ]);
      tokenStore = InMemoryTokenStore(
        const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
      );
      fakePicker = FakeMealImagePicker();
      consentStore = InMemoryPhotoConsentStore(accepted: true);

      late _IgnoredCancelMealRepository repoOverride;
      container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(tokenStore),
          timezoneProvider.overrideWithValue(() async => 'UTC'),
          nutritionClockProvider.overrideWithValue(() => fakeNow),
          mealImagePickerProvider.overrideWithValue(fakePicker),
          photoConsentStoreProvider.overrideWithValue(consentStore),
          mealPhotoDraftStoreProvider.overrideWithValue(
            InMemoryMealPhotoDraftStore(),
          ),
          mealRepositoryProvider.overrideWith((ref) {
            repoOverride = _IgnoredCancelMealRepository(
              DefaultMealRepository(client: ref.watch(apiClientProvider)),
            );
            return repoOverride;
          }),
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
      container.read(routerProvider).go('/nutrition');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Start estimate 1, tap Cancel, complete estimate 1 anyway -> nothing changes
      await tester.enterText(find.byType(TextField).at(0), 'Soup');
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pump();

      repoOverride.pendingEstimates[0].complete(
        const MealEstimate(
          dishes: [
            EstimatedDish(
              name: 'Old Dish',
              calories: 555,
              proteinG: 20,
              carbsG: 60,
              fatG: 15,
            ),
          ],
          total: EstimatedTotals(
            calories: 555,
            proteinG: 20,
            carbsG: 60,
            fatG: 15,
          ),
          confidence: EstimateConfidence.high,
          source: MealSource.text,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('555'), findsNothing);
      expect(find.text('Estimate'), findsNothing);

      // Start estimate 2, cancel, start estimate 3, resolve 2 before 3 -> only 3 applies
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();

      repoOverride.pendingEstimates[1].complete(
        const MealEstimate(
          dishes: [
            EstimatedDish(
              name: 'Stale Dish',
              calories: 777,
              proteinG: 30,
              carbsG: 70,
              fatG: 20,
            ),
          ],
          total: EstimatedTotals(
            calories: 777,
            proteinG: 30,
            carbsG: 70,
            fatG: 20,
          ),
          confidence: EstimateConfidence.low,
          source: MealSource.text,
        ),
      );
      await tester.pump();
      expect(find.text('777'), findsNothing);
      expect(find.text('Estimate'), findsNothing);

      repoOverride.pendingEstimates[2].complete(
        const MealEstimate(
          dishes: [
            EstimatedDish(
              name: 'Fresh Dish',
              calories: 222,
              proteinG: 18,
              carbsG: 22,
              fatG: 6,
            ),
          ],
          total: EstimatedTotals(
            calories: 222,
            proteinG: 18,
            carbsG: 22,
            fatG: 6,
          ),
          confidence: EstimateConfidence.medium,
          source: MealSource.text,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('222'), findsOneWidget);
      expect(find.text('777'), findsNothing);
      expect(find.text('Estimate'), findsOneWidget);
    },
  );

  testWidgets(
    'estimate controls and feedback sit under description field and scroll into view at 360x640 with 300 dp keyboard inset',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(() => tester.view.resetViewInsets());

      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Grouping order: description field -> buttons -> Google note
      final nameFieldRect = tester.getRect(find.byType(TextField).at(0));
      final descBtnRect = tester.getRect(
        find.text('Estimate from this description'),
      );
      final takePhotoRect = tester.getRect(find.text('Take a photo'));
      final choosePhotoRect = tester.getRect(find.text('Choose a photo'));
      final googleNoteRect = tester.getRect(
        find.text(
          'Your description, photo and details are sent to Google for the estimate, which uses Google Search.',
        ),
      );
      expect(descBtnRect.top, greaterThanOrEqualTo(nameFieldRect.bottom));
      expect(takePhotoRect.top, greaterThanOrEqualTo(nameFieldRect.bottom));
      expect(choosePhotoRect.top, greaterThanOrEqualTo(nameFieldRect.bottom));
      expect(googleNoteRect.top, greaterThanOrEqualTo(descBtnRect.bottom));

      await tester.enterText(find.byType(TextField).at(0), 'Chicken bowl');
      await tester.pump();

      final hold = Completer<void>();
      backend.holdMealEstimate = hold;
      backend.mealEstimateStatus = 503;

      await tester.ensureVisible(find.text('Estimate from this description'));
      await tester.tap(find.text('Estimate from this description'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final visibleTop = tester
          .getRect(find.byType(SingleChildScrollView).first)
          .top;
      final visibleBottom = tester
          .getRect(find.byType(SingleChildScrollView).first)
          .bottom;

      final progressRect = tester.getRect(
        find
            .ancestor(
              of: find.text('Estimating...'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(progressRect.top, greaterThanOrEqualTo(visibleTop - 1));
      expect(progressRect.bottom, lessThanOrEqualTo(visibleBottom + 1));

      hold.complete();
      await tester.pumpAndSettle();

      final errorFinder = find.text(
        "Estimates aren't available right now. You can still type the numbers in.",
      );
      expect(errorFinder, findsOneWidget);
      final errorRect = tester.getRect(errorFinder);
      expect(errorRect.top, greaterThanOrEqualTo(visibleTop - 1));
      expect(errorRect.bottom, lessThanOrEqualTo(visibleBottom + 1));
    },
  );

  testWidgets(
    'photo preview: details sent verbatim (trimmed), replace keeps details, cancel picker keeps photo, remove clears details and cancels request, dirty flag works',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      final jpg = _validJpeg(24);
      final png = _validPng(24);
      fakePicker.nextImage = PickedMealImage(jpg);
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();

      // Preview UI state
      expect(find.text('Estimate from this description'), findsNothing);
      expect(find.text('Retake photo'), findsOneWidget);
      expect(find.text('Choose another photo'), findsOneWidget);
      expect(find.text('Remove photo'), findsOneWidget);
      expect(_estimatePhotoButton(), findsOneWidget);
      // The fake bytes don't decode, so look for the Image rather than its
      // semantics node.
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.semanticLabel == 'Selected meal photo preview',
        ),
        findsOneWidget,
      );
      expect(backend.mealEstimateBodies, isEmpty);

      // Type details and verify replace keeps details
      await tester.enterText(_detailsField(), '  cooked in ghee, ate half  ');
      await tester.pump();
      fakePicker.nextImage = PickedMealImage(png);
      await tester.tap(find.text('Choose another photo'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_detailsField()).controller!.text,
        '  cooked in ghee, ate half  ',
      );

      // Cancel picker keeps current photo and details
      fakePicker.nextImage = null;
      await tester.tap(find.text('Retake photo'));
      await tester.pumpAndSettle();
      expect(_estimatePhotoButton(), findsOneWidget);
      expect(
        tester.widget<TextField>(_detailsField()).controller!.text,
        '  cooked in ghee, ate half  ',
      );

      // Pending photo marks form dirty
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();

      // Failure keeps photo & details; retry sends trimmed details + latest PNG
      backend.mealEstimateStatus = 503;
      await tester.tap(_estimatePhotoButton());
      await tester.pumpAndSettle();
      expect(backend.mealEstimateBodies, hasLength(1));
      expect(backend.mealEstimateBodies[0]['text'], 'cooked in ghee, ate half');
      expect(backend.mealEstimateBodies[0]['image_base64'], base64Encode(png));
      expect(backend.mealEstimateBodies[0]['mime_type'], 'image/png');
      expect(_estimatePhotoButton(), findsOneWidget);
      expect(
        tester.widget<TextField>(_detailsField()).controller!.text,
        '  cooked in ghee, ate half  ',
      );

      // While estimating, Estimate button and details field are disabled; Cancel keeps both
      backend.mealEstimateStatus = 200;
      final hold = Completer<void>();
      backend.holdMealEstimate = hold;
      await tester.tap(_estimatePhotoButton());
      await tester.pump();
      expect(
        tester.widget<OutlinedButton>(_estimatePhotoButton()).onPressed,
        isNull,
      );
      expect(tester.widget<TextField>(_detailsField()).enabled, isFalse);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();
      expect(_estimatePhotoButton(), findsOneWidget);
      expect(
        tester.widget<TextField>(_detailsField()).controller!.text,
        '  cooked in ghee, ate half  ',
      );

      // Start another request and remove photo -> cancels request, clears details, restores buttons
      final hold2 = Completer<void>();
      backend.holdMealEstimate = hold2;
      await tester.tap(_estimatePhotoButton());
      await tester.pump();
      await tester.tap(find.text('Remove photo'));
      await tester.pump();
      hold2.complete();
      await tester.pumpAndSettle();

      expect(_estimatePhotoButton(), findsNothing);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Estimate from this description'), findsOneWidget);
      expect(find.text('535'), findsNothing);

      // Clean form after removing photo pops without Discard dialog
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(NutritionTrackingScreen), findsOneWidget);
    },
  );

  testWidgets(
    'prefill truncates typed name to 300 code points and details field enforces 300 code points',
    (tester) async {
      await pumpApp(tester, startWithConsent: true);
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // Enter 350 code points into name (with emoji)
      final longTyped = 'a' * 290 + '🍛' * 20; // 310 code points
      await tester.enterText(find.byType(TextField).at(0), longTyped);
      await tester.pump();

      fakePicker.nextImage = PickedMealImage(_validJpeg());
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();

      final prefilled = tester
          .widget<TextField>(_detailsField())
          .controller!
          .text;
      expect(prefilled.runes.length, 300);

      // Typing more than 300 code points into details keeps at most 300
      final tooLong = 'b' * 305;
      await tester.enterText(_detailsField(), tooLong);
      await tester.pump();
      final capped = tester.widget<TextField>(_detailsField()).controller!.text;
      expect(capped.runes.length, 300);
    },
  );

  testWidgets(
    'sources show Top source / Other sources, open via fake opener, reject non-https, show snack bar on failure, and pass unmodified HTML to suggestions builder',
    (tester) async {
      final openedUris = <Uri>[];
      var openerResult = true;
      String? receivedHtml;
      const rawHtml =
          '  <div><a href="https://www.google.com/search?q=dal">Dal</a></div>\n';

      await pumpApp(
        tester,
        startWithConsent: true,
        urlOpener: (uri) async {
          openedUris.add(uri);
          return openerResult;
        },
        suggestionsBuilder: (html) {
          receivedHtml = html;
          return Text('SUGGESTIONS:${html.length}');
        },
      );
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Dal',
            'calories': 200,
            'protein_g': 12.0,
            'carbs_g': 28.0,
            'fat_g': 4.0,
          },
        ],
        'total': {
          'calories': 200,
          'protein_g': 12.0,
          'carbs_g': 28.0,
          'fat_g': 4.0,
        },
        'confidence': 'high',
        'source': 'text',
        'sources': [
          {'title': 'USDA Dal', 'url': 'https://fdc.nal.usda.gov/dal'},
          {'title': 'Nutritionix', 'url': 'https://www.nutritionix.com/dal'},
          {'title': 'Unsafe Link', 'url': 'http://insecure.example.com/dal'},
        ],
        'search_suggestions_html': rawHtml,
      };

      await tester.enterText(find.byType(TextField).at(0), 'Dal');
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();

      expect(find.text('Top source'), findsOneWidget);
      expect(find.text('Other sources'), findsOneWidget);
      expect(find.text('USDA Dal'), findsOneWidget);
      expect(find.text('Nutritionix'), findsOneWidget);
      expect(find.text('Unsafe Link'), findsOneWidget);
      expect(receivedHtml, rawHtml);
      expect(find.text('SUGGESTIONS:${rawHtml.length}'), findsOneWidget);

      final topSourceLink = find.text('USDA Dal');
      expect(
        tester
            .getSize(
              find
                  .ancestor(of: topSourceLink, matching: find.byType(InkWell))
                  .first,
            )
            .height,
        greaterThanOrEqualTo(48),
      );

      await tester.ensureVisible(topSourceLink);
      await tester.tap(topSourceLink);
      await tester.pumpAndSettle();
      expect(openedUris, [Uri.parse('https://fdc.nal.usda.gov/dal')]);

      // Opener failure shows snack bar
      openerResult = false;
      await tester.ensureVisible(find.text('Nutritionix'));
      await tester.tap(find.text('Nutritionix'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open that link."), findsOneWidget);

      // Non-https URL is never passed to opener and shows snack bar
      openedUris.clear();
      await tester.ensureVisible(find.text('Unsafe Link'));
      await tester.tap(find.text('Unsafe Link'));
      await tester.pumpAndSettle();
      expect(openedUris, isEmpty);
      expect(find.text("Couldn't open that link."), findsOneWidget);
    },
  );

  testWidgets(
    'unsupported platform hides sources when suggestions HTML is present and shows sources normally without HTML',
    (tester) async {
      await pumpApp(
        tester,
        startWithConsent: true,
        overrideSuggestionsToNull: true,
      );
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();

      // With suggestions HTML -> hide sources, show message
      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Dal',
            'calories': 200,
            'protein_g': 12.0,
            'carbs_g': 28.0,
            'fat_g': 4.0,
          },
        ],
        'total': {
          'calories': 200,
          'protein_g': 12.0,
          'carbs_g': 28.0,
          'fat_g': 4.0,
        },
        'confidence': 'high',
        'source': 'text',
        'sources': [
          {'title': 'USDA Dal', 'url': 'https://fdc.nal.usda.gov/dal'},
        ],
        'search_suggestions_html': '<div>chips</div>',
      };
      await tester.enterText(find.byType(TextField).at(0), 'Dal');
      await tester.pump();
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();

      expect(
        find.text('Web sources are shown in the Android and iOS apps.'),
        findsOneWidget,
      );
      expect(find.text('Top source'), findsNothing);
      expect(find.text('USDA Dal'), findsNothing);

      // Without suggestions HTML -> show sources normally
      backend.mealEstimateResponse = {
        'dishes': [
          {
            'name': 'Dal',
            'calories': 200,
            'protein_g': 12.0,
            'carbs_g': 28.0,
            'fat_g': 4.0,
          },
        ],
        'total': {
          'calories': 200,
          'protein_g': 12.0,
          'carbs_g': 28.0,
          'fat_g': 4.0,
        },
        'confidence': 'high',
        'source': 'text',
        'sources': [
          {'title': 'USDA Dal', 'url': 'https://fdc.nal.usda.gov/dal'},
        ],
        'search_suggestions_html': null,
      };
      await tester.tap(find.text('Estimate from this description'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      expect(
        find.text('Web sources are shown in the Android and iOS apps.'),
        findsNothing,
      );
      expect(find.text('Top source'), findsOneWidget);
      expect(find.text('USDA Dal'), findsOneWidget);
    },
  );
}
