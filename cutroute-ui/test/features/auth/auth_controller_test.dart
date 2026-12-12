import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/auth/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  final TokenStore _tokenStore;
  final RestoreResult restoreResult;
  final AuthResult signUpResult;
  bool signOutCalled = false;
  String? lastSignedInEmail;

  FakeAuthRepository({
    TokenStore? tokenStore,
    this.restoreResult = RestoreResult.signedOut,
    this.signUpResult = const ConfirmationRequired(email: 'user@example.com'),
  }) : _tokenStore = tokenStore ?? InMemoryTokenStore();

  @override
  TokenStore get tokenStore => _tokenStore;

  @override
  Future<RestoreResult> restore() async {
    return restoreResult;
  }

  @override
  Future<void> signIn(String email, String password) async {
    lastSignedInEmail = email;
  }

  @override
  Future<AuthResult> signUp(String email, String password) async {
    return signUpResult;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
  }
}

void main() {
  group('AuthController', () {
    test(
      'restore with stored tokens and successful profile fetch moves state to signedIn',
      () async {
        final fakeRepo = FakeAuthRepository(
          restoreResult: RestoreResult.signedIn,
        );
        final container = ProviderContainer(
          overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        expect(container.read(authControllerProvider), AuthState.unknown);
        await container.read(authControllerProvider.notifier).restore();
        expect(container.read(authControllerProvider), AuthState.signedIn);
      },
    );

    test('restore returning unreachable moves state to signedIn', () async {
      final fakeRepo = FakeAuthRepository(
        restoreResult: RestoreResult.unreachable,
      );
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      expect(container.read(authControllerProvider), AuthState.unknown);
      await container.read(authControllerProvider.notifier).restore();
      expect(container.read(authControllerProvider), AuthState.signedIn);
    });

    test('restore with no tokens moves state to signedOut', () async {
      final fakeRepo = FakeAuthRepository(
        restoreResult: RestoreResult.signedOut,
      );
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      expect(container.read(authControllerProvider), AuthState.unknown);
      await container.read(authControllerProvider.notifier).restore();
      expect(container.read(authControllerProvider), AuthState.signedOut);
    });

    test('signIn transitions state to signedIn', () async {
      final fakeRepo = FakeAuthRepository();
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      await container
          .read(authControllerProvider.notifier)
          .signIn('user@example.com', 'password');
      expect(container.read(authControllerProvider), AuthState.signedIn);
      expect(fakeRepo.lastSignedInEmail, 'user@example.com');
    });

    test('signUp with SignedUp transitions state to signedIn', () async {
      final fakeRepo = FakeAuthRepository(
        signUpResult: const SignedUp(
          userId: 'u1',
          email: 'new@example.com',
          tokens: Tokens(access: 'acc', refresh: 'ref'),
        ),
      );
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(authControllerProvider.notifier)
          .signUp('new@example.com', 'password');

      expect(result, isA<SignedUp>());
      expect(container.read(authControllerProvider), AuthState.signedIn);
    });

    test(
      'signUp with ConfirmationRequired transitions state to signedOut',
      () async {
        final fakeRepo = FakeAuthRepository(
          signUpResult: const ConfirmationRequired(email: 'new@example.com'),
        );
        final container = ProviderContainer(
          overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        final result = await container
            .read(authControllerProvider.notifier)
            .signUp('new@example.com', 'password');

        expect(result, isA<ConfirmationRequired>());
        expect(container.read(authControllerProvider), AuthState.signedOut);
      },
    );

    test('signOut clears state to signedOut and notifies repository', () async {
      final fakeRepo = FakeAuthRepository();
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      await container
          .read(authControllerProvider.notifier)
          .signIn('user@example.com', 'password');
      expect(container.read(authControllerProvider), AuthState.signedIn);

      await container.read(authControllerProvider.notifier).signOut();
      expect(container.read(authControllerProvider), AuthState.signedOut);
      expect(fakeRepo.signOutCalled, isTrue);
    });

    test('handleSignedOut sets state to signedOut', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(authControllerProvider.notifier).handleSignedOut();
      expect(container.read(authControllerProvider), AuthState.signedOut);
    });
  });
}
