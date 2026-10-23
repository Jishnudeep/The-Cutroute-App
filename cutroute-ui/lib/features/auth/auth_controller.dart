import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_repository.dart';

enum AuthState { unknown, signedOut, signedIn }

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    return AuthState.unknown;
  }

  Future<void> restore() async {
    final repo = ref.read(authRepositoryProvider);
    final ok = await repo.restore();
    state = ok ? AuthState.signedIn : AuthState.signedOut;
  }

  Future<void> signIn(String email, String password) async {
    final repo = ref.read(authRepositoryProvider);
    await repo.signIn(email, password);
    state = AuthState.signedIn;
  }

  Future<AuthResult> signUp(String email, String password) async {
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
    final repo = ref.read(authRepositoryProvider);
    await repo.signOut();
    state = AuthState.signedOut;
  }

  void handleSignedOut() {
    state = AuthState.signedOut;
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
