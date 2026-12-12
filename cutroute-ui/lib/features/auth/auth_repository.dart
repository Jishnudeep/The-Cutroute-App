import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/token_store.dart';

enum RestoreResult { signedIn, signedOut, unreachable }

sealed class AuthResult {
  const AuthResult();
}

class SignedUp extends AuthResult {
  final String? userId;
  final String? email;
  final Tokens? tokens;

  const SignedUp({this.userId, this.email, this.tokens});
}

class ConfirmationRequired extends AuthResult {
  final String email;

  const ConfirmationRequired({required this.email});
}

abstract class AuthRepository {
  Future<AuthResult> signUp(String email, String password);
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<RestoreResult> restore();
  TokenStore get tokenStore;
}

class DefaultAuthRepository implements AuthRepository {
  final ApiClient _client;
  final TokenStore _tokenStore;

  DefaultAuthRepository({
    required ApiClient client,
    required TokenStore tokenStore,
  }) : _client = client,
       _tokenStore = tokenStore;

  @override
  TokenStore get tokenStore => _tokenStore;

  @override
  Future<void> signIn(String email, String password) async {
    final res = await _client.postJson('/api/auth/signin', {
      'email': email,
      'password': password,
    });

    final accessToken = res['access_token'] as String;
    final refreshToken = res['refresh_token'] as String;

    final tokens = Tokens(access: accessToken, refresh: refreshToken);
    await _tokenStore.write(tokens);
    await _bootstrapProfile();
  }

  /// The backend creates the profile, its timezone and the starter exercises the first
  /// time it sees this call. A failure here must not block signing in: the next app
  /// start (`restore`) makes the same call again.
  Future<void> _bootstrapProfile() async {
    try {
      await _client.getJson('/api/profiles/me');
    } catch (error) {
      debugPrint('Profile bootstrap failed: $error');
    }
  }

  @override
  Future<AuthResult> signUp(String email, String password) async {
    final res = await _client.postJson('/api/auth/signup', {
      'email': email,
      'password': password,
    });

    if (res['status'] == 'confirmation_required') {
      return ConfirmationRequired(email: email);
    }

    final accessToken = res['access_token'] as String?;
    final refreshToken = res['refresh_token'] as String?;
    final user = res['user'] as Map<String, dynamic>?;

    Tokens? tokens;
    if (accessToken != null && refreshToken != null) {
      tokens = Tokens(access: accessToken, refresh: refreshToken);
      await _tokenStore.write(tokens);
      await _bootstrapProfile();
    }

    return SignedUp(
      userId: user?['id'] as String?,
      email: user?['email'] as String? ?? email,
      tokens: tokens,
    );
  }

  @override
  Future<RestoreResult> restore() async {
    final tokens = await _tokenStore.read();
    if (tokens == null || tokens.access.isEmpty) {
      return RestoreResult.signedOut;
    }
    try {
      await _client.getJson('/api/profiles/me');
      return RestoreResult.signedIn;
    } on ApiException catch (e) {
      debugPrint('Auth restore failed: $e');
      if (e.statusCode == 401 ||
          e.statusCode == 403 ||
          e.kind == ApiErrorKind.unauthorized) {
        await _tokenStore.clear();
        return RestoreResult.signedOut;
      }
      // Keep stored tokens on offline, timeout, or 5xx so launching offline stays signed in.
      return RestoreResult.unreachable;
    } catch (e) {
      debugPrint('Auth restore failed: $e');
      return RestoreResult.unreachable;
    }
  }

  /// Clears the tokens on this device first and returns, so signing out never
  /// waits for the network. The server is told afterwards, in the background;
  /// if that fails it is only logged (the tokens are already gone here).
  @override
  Future<void> signOut() async {
    Tokens? tokens;
    try {
      tokens = await _tokenStore.read();
    } catch (error) {
      debugPrint('Reading tokens before sign-out failed: $error');
    }
    await _tokenStore.clear();
    if (tokens == null || tokens.access.isEmpty) return;
    unawaited(
      _client.postSignOut(tokens.access).catchError((Object error) {
        debugPrint('Server sign-out failed: $error');
      }),
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return DefaultAuthRepository(client: client, tokenStore: client.store);
});
