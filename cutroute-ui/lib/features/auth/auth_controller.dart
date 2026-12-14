import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../nutrition/meal_photo_draft_store.dart';
import '../nutrition/photo_consent_store.dart';
import '../reviews/review_providers.dart';
import 'auth_repository.dart';
import 'user_state_reset.dart';

enum AuthState { unknown, signedOut, signedIn }

class SessionExpiredMessageNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setMessage(String? message) {
    state = message;
  }
}

final sessionExpiredMessageProvider =
    NotifierProvider<SessionExpiredMessageNotifier, String?>(
      SessionExpiredMessageNotifier.new,
    );

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    return AuthState.unknown;
  }

  String? get sessionExpiredMessage => ref.read(sessionExpiredMessageProvider);

  void clearSessionExpiredMessage() {
    ref.read(sessionExpiredMessageProvider.notifier).setMessage(null);
  }

  Future<void> restore() async {
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.restore();
    state = switch (result) {
      RestoreResult.signedIn || RestoreResult.unreachable => AuthState.signedIn,
      RestoreResult.signedOut => AuthState.signedOut,
    };
  }

  Future<void> signIn(String email, String password) async {
    clearSessionExpiredMessage();
    final repo = ref.read(authRepositoryProvider);
    await repo.signIn(email, password);
    clearSessionExpiredMessage();
    resetUserScopedProviders(ref);
    state = AuthState.signedIn;
  }

  Future<AuthResult> signUp(String email, String password) async {
    clearSessionExpiredMessage();
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.signUp(email, password);
    if (result is SignedUp) {
      resetUserScopedProviders(ref);
      state = AuthState.signedIn;
    } else {
      state = AuthState.signedOut;
    }
    return result;
  }

  Future<void> signOut() async {
    clearSessionExpiredMessage();
    final repo = ref.read(authRepositoryProvider);
    final photoConsent = ref.read(photoConsentStoreProvider);
    final photoDraft = ref.read(mealPhotoDraftStoreProvider);
    final reviewConsent = ref.read(reviewConsentStoreProvider);
    try {
      // Clears the tokens on this device; the server is told in the background.
      await repo.signOut();
    } catch (error) {
      debugPrint('Sign-out cleanup failed: $error');
    }
    unawaited(
      photoConsent.clear().catchError((Object error) {
        debugPrint('Photo consent cleanup failed: ${error.runtimeType}');
      }),
    );
    unawaited(
      photoDraft.clear().catchError((Object error) {
        debugPrint('Photo draft cleanup failed: ${error.runtimeType}');
      }),
    );
    unawaited(
      reviewConsent.clear().catchError((Object error) {
        debugPrint('Review consent cleanup failed: ${error.runtimeType}');
      }),
    );
    resetUserScopedProviders(ref);
    state = AuthState.signedOut;
  }

  void handleSignedOut({bool sessionExpired = false}) {
    if (sessionExpired) {
      ref
          .read(sessionExpiredMessageProvider.notifier)
          .setMessage('Your session ended. Please sign in again.');
    }
    unawaited(
      ref.read(photoConsentStoreProvider).clear().catchError((Object error) {
        debugPrint('Photo consent cleanup failed: ${error.runtimeType}');
      }),
    );
    unawaited(
      ref.read(mealPhotoDraftStoreProvider).clear().catchError((Object error) {
        debugPrint('Photo draft cleanup failed: ${error.runtimeType}');
      }),
    );
    unawaited(
      ref.read(reviewConsentStoreProvider).clear().catchError((Object error) {
        debugPrint('Review consent cleanup failed: ${error.runtimeType}');
      }),
    );
    resetUserScopedProviders(ref);
    state = AuthState.signedOut;
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
