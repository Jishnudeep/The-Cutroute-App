import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/auth/auth_repository.dart';

class MockApiClient extends Mock implements ApiClient {}

void main() {
  group('DefaultAuthRepository', () {
    late MockApiClient mockClient;
    late InMemoryTokenStore tokenStore;
    late DefaultAuthRepository repository;

    setUp(() {
      mockClient = MockApiClient();
      tokenStore = InMemoryTokenStore();
      repository = DefaultAuthRepository(
        client: mockClient,
        tokenStore: tokenStore,
      );
    });

    test(
      'restore with stored tokens and successful profile returns signedIn',
      () async {
        await tokenStore.write(
          const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
        );
        when(() => mockClient.getJson('/api/profiles/me')).thenAnswer(
          (_) async => {'id': 'user-1', 'email': 'user@example.com'},
        );

        final result = await repository.restore();

        expect(result, RestoreResult.signedIn);
        verify(() => mockClient.getJson('/api/profiles/me')).called(1);
      },
    );

    test(
      'restore with no stored tokens returns signedOut without calling API',
      () async {
        final result = await repository.restore();

        expect(result, RestoreResult.signedOut);
        verifyNever(() => mockClient.getJson(any()));
      },
    );

    test('restore with 401 clears tokens and returns signedOut', () async {
      await tokenStore.write(
        const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
      );
      when(
        () => mockClient.getJson('/api/profiles/me'),
      ).thenThrow(const ApiException(401, 'Unauthorized'));

      final result = await repository.restore();

      expect(result, RestoreResult.signedOut);
      expect(await tokenStore.read(), isNull);
    });

    test('restore with 403 clears tokens and returns signedOut', () async {
      await tokenStore.write(
        const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
      );
      when(
        () => mockClient.getJson('/api/profiles/me'),
      ).thenThrow(const ApiException(403, 'Forbidden'));

      final result = await repository.restore();

      expect(result, RestoreResult.signedOut);
      expect(await tokenStore.read(), isNull);
    });

    test('restore when offline keeps tokens and returns unreachable', () async {
      await tokenStore.write(
        const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
      );
      when(
        () => mockClient.getJson('/api/profiles/me'),
      ).thenThrow(const ApiException.offline());

      final result = await repository.restore();

      expect(result, RestoreResult.unreachable);
      final tokensAfter = await tokenStore.read();
      expect(tokensAfter?.access, 'stored-acc');
      expect(tokensAfter?.refresh, 'stored-ref');
    });

    test('restore on timeout keeps tokens and returns unreachable', () async {
      await tokenStore.write(
        const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
      );
      when(
        () => mockClient.getJson('/api/profiles/me'),
      ).thenThrow(const ApiException.timeout());

      final result = await repository.restore();

      expect(result, RestoreResult.unreachable);
      expect((await tokenStore.read())?.access, 'stored-acc');
    });

    test('restore on 5xx keeps tokens and returns unreachable', () async {
      await tokenStore.write(
        const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
      );
      when(
        () => mockClient.getJson('/api/profiles/me'),
      ).thenThrow(const ApiException.server('Server error', 503));

      final result = await repository.restore();

      expect(result, RestoreResult.unreachable);
      expect((await tokenStore.read())?.access, 'stored-acc');
    });

    test(
      'restore on unexpected non-ApiException logs with debugPrint, keeps tokens, and returns unreachable',
      () async {
        await tokenStore.write(
          const Tokens(access: 'stored-acc', refresh: 'stored-ref'),
        );
        when(
          () => mockClient.getJson('/api/profiles/me'),
        ).thenThrow(const FormatException('Unexpected payload'));

        final logs = <String>[];
        final originalDebugPrint = debugPrint;
        debugPrint = (String? message, {int? wrapWidth}) {
          if (message != null) logs.add(message);
        };
        addTearDown(() {
          debugPrint = originalDebugPrint;
        });

        final result = await repository.restore();

        expect(result, RestoreResult.unreachable);
        expect((await tokenStore.read())?.access, 'stored-acc');
        expect(logs.join('\n'), contains('Auth restore failed'));
        expect(logs.join('\n'), contains('Unexpected payload'));
      },
    );

    test('signIn calls /api/auth/signin and writes tokens to store', () async {
      when(
        () => mockClient.postJson('/api/auth/signin', {
          'email': 'test@example.com',
          'password': 'password123',
        }),
      ).thenAnswer(
        (_) async => {
          'access_token': 'new-acc',
          'refresh_token': 'new-ref',
          'user': {'id': 'u1', 'email': 'test@example.com'},
        },
      );

      await repository.signIn('test@example.com', 'password123');

      final tokens = await tokenStore.read();
      expect(tokens?.access, 'new-acc');
      expect(tokens?.refresh, 'new-ref');
    });

    test(
      'signUp returns ConfirmationRequired on confirmation_required status',
      () async {
        when(
          () => mockClient.postJson('/api/auth/signup', {
            'email': 'new@example.com',
            'password': 'password123',
          }),
        ).thenAnswer((_) async => {'status': 'confirmation_required'});

        final result = await repository.signUp(
          'new@example.com',
          'password123',
        );

        expect(result, isA<ConfirmationRequired>());
        expect((result as ConfirmationRequired).email, 'new@example.com');
        expect(await tokenStore.read(), isNull);
      },
    );

    test('signUp returns SignedUp and writes tokens when returned', () async {
      when(
        () => mockClient.postJson('/api/auth/signup', {
          'email': 'confirmed@example.com',
          'password': 'password123',
        }),
      ).thenAnswer(
        (_) async => {
          'access_token': 'sign-acc',
          'refresh_token': 'sign-ref',
          'user': {'id': 'u2', 'email': 'confirmed@example.com'},
        },
      );

      final result = await repository.signUp(
        'confirmed@example.com',
        'password123',
      );

      expect(result, isA<SignedUp>());
      final signedUp = result as SignedUp;
      expect(signedUp.userId, 'u2');
      expect(signedUp.email, 'confirmed@example.com');
      final tokens = await tokenStore.read();
      expect(tokens?.access, 'sign-acc');
      expect(tokens?.refresh, 'sign-ref');
    });

    test(
      'signOut clears the token store and tells the server with the old token',
      () async {
        await tokenStore.write(const Tokens(access: 'acc', refresh: 'ref'));
        when(() => mockClient.postSignOut('acc')).thenAnswer((_) async {});

        await repository.signOut();

        expect(await tokenStore.read(), isNull);
        verify(() => mockClient.postSignOut('acc')).called(1);
      },
    );

    test(
      'signOut returns and clears tokens while the server call hangs',
      () async {
        await tokenStore.write(const Tokens(access: 'acc', refresh: 'ref'));
        final hang = Completer<void>();
        when(
          () => mockClient.postSignOut('acc'),
        ).thenAnswer((_) => hang.future);

        await repository.signOut().timeout(const Duration(seconds: 1));

        expect(await tokenStore.read(), isNull);
        hang.complete();
      },
    );

    test('signOut does not throw when the server call fails', () async {
      await tokenStore.write(const Tokens(access: 'acc', refresh: 'ref'));
      when(
        () => mockClient.postSignOut('acc'),
      ).thenAnswer((_) async => throw const ApiException.offline());

      await repository.signOut();
      await Future<void>.delayed(Duration.zero);

      expect(await tokenStore.read(), isNull);
    });

    // The backend creates the profile, its timezone and the starter exercises the first
    // time it sees GET /api/profiles/me, so a new account must make that call.
    group('profile bootstrap after authenticating', () {
      setUp(() {
        when(
          () => mockClient.getJson('/api/profiles/me'),
        ).thenAnswer((_) async => {'id': 'u1'});
      });

      test('signIn asks for the profile once the tokens are stored', () async {
        when(() => mockClient.postJson('/api/auth/signin', any())).thenAnswer(
          (_) async => {'access_token': 'acc', 'refresh_token': 'ref'},
        );

        await repository.signIn('a@example.com', 'password123');

        verify(() => mockClient.getJson('/api/profiles/me')).called(1);
      });

      test('signIn still succeeds when the profile call fails', () async {
        when(() => mockClient.postJson('/api/auth/signin', any())).thenAnswer(
          (_) async => {'access_token': 'acc', 'refresh_token': 'ref'},
        );
        when(
          () => mockClient.getJson('/api/profiles/me'),
        ).thenThrow(const ApiException(500, 'Something went wrong.'));

        await repository.signIn('a@example.com', 'password123');

        expect((await tokenStore.read())?.access, 'acc');
      });

      test('signUp that returns tokens asks for the profile', () async {
        when(() => mockClient.postJson('/api/auth/signup', any())).thenAnswer(
          (_) async => {'access_token': 'acc', 'refresh_token': 'ref'},
        );

        await repository.signUp('a@example.com', 'password123');

        verify(() => mockClient.getJson('/api/profiles/me')).called(1);
      });

      test(
        'signUp that needs confirmation does not ask for the profile',
        () async {
          when(
            () => mockClient.postJson('/api/auth/signup', any()),
          ).thenAnswer((_) async => {'status': 'confirmation_required'});

          await repository.signUp('a@example.com', 'password123');

          verifyNever(() => mockClient.getJson(any()));
        },
      );
    });
  });
}
