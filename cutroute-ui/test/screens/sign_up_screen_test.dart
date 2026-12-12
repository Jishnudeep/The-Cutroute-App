import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/screens/sign_up_screen.dart';

class MockSignUpRepository implements AuthRepository {
  bool throw401 = false;

  @override
  TokenStore get tokenStore => InMemoryTokenStore();

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<AuthResult> signUp(String email, String password) async {
    if (throw401) {
      throw const ApiException.unauthorized('Unauthorized');
    }
    return const ConfirmationRequired(email: 'newuser@example.com');
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;
}

void main() {
  testWidgets(
    'sign-up screen shows "Check your email to confirm, then sign in." for ConfirmationRequired',
    (tester) async {
      final mockRepo = MockSignUpRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: const MaterialApp(home: SignUpScreen()),
        ),
      );

      await tester.enterText(
        find.byType(TextField).at(0),
        'newuser@example.com',
      );
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.enterText(find.byType(TextField).at(2), 'password123');
      await tester.pump();

      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();

      expect(
        find.text('Check your email to confirm, then sign in.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'sign-up screen maps 401 to account-creation message, never "Your session ended"',
    (tester) async {
      final mockRepo = MockSignUpRepository()..throw401 = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: const MaterialApp(home: SignUpScreen()),
        ),
      );

      await tester.enterText(
        find.byType(TextField).at(0),
        'newuser@example.com',
      );
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.enterText(find.byType(TextField).at(2), 'password123');
      await tester.ensureVisible(find.text('Sign Up'));
      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();

      expect(find.textContaining('session ended'), findsNothing);
      expect(
        find.text(
          'Could not create your account. Please check your details and try again.',
        ),
        findsOneWidget,
      );
    },
  );
}
