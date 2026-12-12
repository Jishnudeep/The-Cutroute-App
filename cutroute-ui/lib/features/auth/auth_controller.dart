import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_repository.dart';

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
    state = AuthState.signedIn;
  }

  Future<AuthResult> signUp(String email, String password) async {
    clearSessionExpiredMessage();
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.signUp(email, password);
    if (result is SignedUp) {
      state = AuthState.signedIn;
    } else {
      state = AuthState.signedOut;
    }
    return result;
  }

  Future<void> signOut() async {
    clearSessionExpiredMessage();
    final repo = ref.read(authRepositoryProvider);
    await repo.signOut();
    state = AuthState.signedOut;
  }

  void handleSignedOut({bool sessionExpired = false}) {
    if (sessionExpired) {
      ref
          .read(sessionExpiredMessageProvider.notifier)
          .setMessage('Your session ended. Please sign in again.');
    }
    state = AuthState.signedOut;
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
