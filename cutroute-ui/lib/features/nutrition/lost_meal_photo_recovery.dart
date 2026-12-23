import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/router/app_router.dart';
import '../../core/utils/date_formatting.dart';
import '../auth/auth_controller.dart';
import 'meal_image_picker.dart';
import 'meal_photo_draft_store.dart';
import 'nutrition_models.dart';
import 'nutrition_providers.dart';

const Duration lostPhotoDraftMaxAge = Duration(hours: 1);

sealed class LostPhotoDecision {
  const LostPhotoDecision();
}

class IgnoreLostPhoto extends LostPhotoDecision {
  const IgnoreLostPhoto();
}

class DiscardLostPhoto extends LostPhotoDecision {
  const DiscardLostPhoto();
}

class OpenRecoveredMealForm extends LostPhotoDecision {
  final MealPhotoDraft draft;
  final PickedMealImage? lostPhoto;

  const OpenRecoveredMealForm({required this.draft, required this.lostPhoto});
}

/// Pure decision function for startup lost-photo / draft recovery on Android.
LostPhotoDecision decideLostMealPhotoRecovery({
  required TargetPlatform platform,
  required bool isWeb,
  required bool isSignedIn,
  required PickedMealImage? lostPhoto,
  required MealPhotoDraft? draft,
  required DateTime now,
}) {
  if (isWeb || platform != TargetPlatform.android) {
    return const IgnoreLostPhoto();
  }
  if (!isSignedIn) {
    return const DiscardLostPhoto();
  }
  if (draft == null) {
    return const DiscardLostPhoto();
  }
  final age = now.difference(draft.savedAt);
  if (age >= lostPhotoDraftMaxAge) {
    return const DiscardLostPhoto();
  }
  if (lostPhoto != null) {
    return OpenRecoveredMealForm(draft: draft, lostPhoto: lostPhoto);
  }
  if (draft.hasTypedContent) {
    return OpenRecoveredMealForm(draft: draft, lostPhoto: null);
  }
  return const DiscardLostPhoto();
}

/// Runs once per app start after auth restore to recover any meal form draft or
/// camera/gallery photo lost when Android killed the process.
class LostMealPhotoRecovery {
  final Ref _ref;
  bool _ran = false;
  bool _disposed = false;

  LostMealPhotoRecovery(this._ref) {
    _ref.onDispose(() {
      _disposed = true;
    });
  }

  Future<void> recoverOnStartup() async {
    if (_ran || _disposed) return;
    _ran = true;

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    final picker = _ref.read(mealImagePickerProvider);
    final draftStore = _ref.read(mealPhotoDraftStoreProvider);

    final signedInBeforeRead =
        _ref.read(authControllerProvider) == AuthState.signedIn;
    if (!signedInBeforeRead) {
      await _discardBoth(picker, draftStore);
      return;
    }

    final PickedMealImage? lostPhoto;
    final MealPhotoDraft? draft;
    try {
      final results = await Future.wait<Object?>([
        _safeRetrieveLost(picker),
        _safeReadDraft(draftStore),
      ]);
      lostPhoto = results[0] as PickedMealImage?;
      draft = results[1] as MealPhotoDraft?;
    } catch (e) {
      debugPrint('Lost photo startup check failed: ${e.runtimeType}');
      await _safeClearDraft(draftStore);
      return;
    }

    await _safeClearDraft(draftStore);
    if (_disposed) return;

    final signedInAfterRead =
        _ref.read(authControllerProvider) == AuthState.signedIn;
    final now = _ref.read(nutritionClockProvider)();
    final decision = decideLostMealPhotoRecovery(
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
      isSignedIn: signedInAfterRead,
      lostPhoto: lostPhoto,
      draft: draft,
      now: now,
    );

    if (decision is! OpenRecoveredMealForm) {
      return;
    }

    final router = _ref.read(routerProvider);
    final currentPath = router.routerDelegate.currentConfiguration.uri.path;
    if (currentPath != '/today' &&
        currentPath != '/workouts' &&
        currentPath != '/') {
      return;
    }

    final targetDay = stripTime(decision.draft.date);
    _ref.read(selectedNutritionDateProvider.notifier).select(targetDay);
    router.go('/nutrition');
    unawaited(
      router.push(
        '/nutrition/meal',
        extra: MealFormArgs(
          mode: MealFormMode.add,
          date: targetDay,
          draft: decision.draft,
          lostPhoto: decision.lostPhoto,
        ),
      ),
    );
  }

  Future<void> _discardBoth(
    MealImagePicker picker,
    MealPhotoDraftStore draftStore,
  ) async {
    await Future.wait<void>([
      _safeRetrieveLost(picker).then((_) {}),
      _safeClearDraft(draftStore),
    ]);
  }

  Future<PickedMealImage?> _safeRetrieveLost(MealImagePicker picker) async {
    try {
      return await picker.retrieveLost();
    } catch (e) {
      debugPrint('Lost photo retrieval failed: ${e.runtimeType}');
      return null;
    }
  }

  Future<MealPhotoDraft?> _safeReadDraft(MealPhotoDraftStore draftStore) async {
    try {
      return await draftStore.read();
    } catch (e) {
      debugPrint('Meal photo draft read failed: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> _safeClearDraft(MealPhotoDraftStore draftStore) async {
    try {
      await draftStore.clear();
    } catch (e) {
      debugPrint('Meal photo draft clear failed: ${e.runtimeType}');
    }
  }
}

final lostMealPhotoRecoveryProvider = Provider<LostMealPhotoRecovery>((ref) {
  return LostMealPhotoRecovery(ref);
});
