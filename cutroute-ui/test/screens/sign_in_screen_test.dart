import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/screens/sign_in_screen.dart';

class MockAuthRepository implements AuthRepository {
  bool throw401 = false;
  String? lastEmail;

  @override
  TokenStore get tokenStore => InMemoryTokenStore();

  @override
  Future<void> signIn(String email, String password) async {
    lastEmail = email;
    if (throw401) {
      throw const ApiException(401, 'Invalid credentials');
    }
  }

  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const ConfirmationRequired(email: 'test@example.com');

  @override
  Future<void> signOut() async {}

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;
}

void main() {
  testWidgets(
    'sign-in screen shows plain error for 401 and keeps typed email',
    (tester) async {
      final mockRepo = MockAuthRepository()..throw401 = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: const MaterialApp(home: SignInScreen()),
        ),
      );

      await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'wrongpass');
      await tester.pump();

      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Email or password is wrong.'), findsOneWidget);
      expect(find.text('user@example.com'), findsOneWidget);
    },
  );
}
