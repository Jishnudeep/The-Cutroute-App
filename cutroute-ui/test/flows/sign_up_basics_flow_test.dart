import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import '../test_utils/fake_backend.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/screens/confirm_email_screen.dart';
import '../test_utils/layout_harness.dart';

class _CountingAuthRepo implements AuthRepository {
  int signUpCalls = 0;
  int signInCalls = 0;
  AuthResult signUpResult = const ConfirmationRequired(
    email: 'newuser@example.com',
  );

  @override
  TokenStore get tokenStore => InMemoryTokenStore();

  @override
  Future<void> signIn(String email, String password) async {
    signInCalls++;
  }

  @override
  Future<AuthResult> signUp(String email, String password) async {
    signUpCalls++;
    return signUpResult;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;
}

void main() {
  late _CountingAuthRepo repo;

  Future<void> pumpAt(WidgetTester tester, String location) async {
    final router = GoRouter(
      initialLocation: location,
      routes: [
        ...appRoutes,
        GoRoute(
          path: '/workouts-stub',
          builder: (_, _) => const Scaffold(body: Text('WORKOUTS')),
        ),
      ],
    );
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        tokenStoreProvider.overrideWithValue(
          InMemoryTokenStore(const Tokens(access: 'tok-a', refresh: 'ref-a')),
        ),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = FakeBackend([
      FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
    ]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fillSignUp(
    WidgetTester tester, {
    String email = 'newuser@example.com',
    String password = 'password123',
    String confirm = 'password123',
  }) async {
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.enterText(find.byType(TextField).at(2), confirm);
    await tester.pump();
  }

  Future<void> tapSignUp(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Sign Up').first);
    await tester.tap(find.widgetWithText(Semantics, 'Sign Up').first);
    await tester.pumpAndSettle();
  }

  setUp(() => repo = _CountingAuthRepo());

  group('Sign-up checks before any request', () {
    testWidgets('an invalid email is blocked with a message under the field', (
      tester,
    ) async {
      await pumpAt(tester, '/signup');
      await fillSignUp(tester, email: 'not-an-email');
      await tapSignUp(tester);

      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(repo.signUpCalls, 0);
    });

    testWidgets('a short password is blocked', (tester) async {
      await pumpAt(tester, '/signup');
      await fillSignUp(tester, password: 'short', confirm: 'short');
      await tapSignUp(tester);

      expect(find.text('Use at least 8 characters'), findsOneWidget);
      expect(repo.signUpCalls, 0);
    });

    testWidgets('a mismatched confirmation is blocked', (tester) async {
      await pumpAt(tester, '/signup');
      await fillSignUp(tester, confirm: 'password124');
      await tapSignUp(tester);

      expect(find.text("Passwords don't match"), findsOneWidget);
      expect(repo.signUpCalls, 0);
    });

    testWidgets('the message goes away once the field is fixed', (
      tester,
    ) async {
      await pumpAt(tester, '/signup');
      await fillSignUp(tester, email: 'nope');
      await tapSignUp(tester);
      expect(find.text('Enter a valid email address'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
      await tester.pump();
      expect(find.text('Enter a valid email address'), findsNothing);
    });
  });

  group('Sign-in checks', () {
    testWidgets('empty fields are blocked with messages and no request', (
      tester,
    ) async {
      await pumpAt(tester, '/signin');
      await tester.tap(find.widgetWithText(Semantics, 'Sign In').first);
      await tester.pumpAndSettle();

      expect(find.text('Enter your email'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(repo.signInCalls, 0);
    });
  });

  group('Password field and keyboard', () {
    testWidgets('the toggle shows and hides the password (48 dp, tooltip)', (
      tester,
    ) async {
      await pumpAt(tester, '/signup');
      bool obscured(int i) => tester
          .widget<EditableText>(find.byType(EditableText).at(i))
          .obscureText;
      expect(obscured(1), isTrue);

      final show = find.byTooltip('Show password');
      expect(show, findsNWidgets(2));
      expectMinTapTarget(tester, show.first);
      await tester.tap(show.first);
      await tester.pump();

      expect(obscured(1), isFalse);
      expect(obscured(2), isTrue);
      expect(find.byTooltip('Hide password'), findsOneWidget);

      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(obscured(1), isTrue);
    });

    testWidgets('fields declare autofill hints, keyboard type and actions', (
      tester,
    ) async {
      await pumpAt(tester, '/signup');
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(fields[0].autofillHints, contains(AutofillHints.email));
      expect(fields[0].keyboardType, TextInputType.emailAddress);
      expect(fields[0].textInputAction, TextInputAction.next);
      expect(fields[1].autofillHints, contains(AutofillHints.newPassword));
      expect(fields[2].textInputAction, TextInputAction.done);
      expect(find.byType(AutofillGroup), findsOneWidget);

      await pumpAt(tester, '/signin');
      final signIn = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(signIn[0].autofillHints, contains(AutofillHints.username));
      expect(signIn[1].autofillHints, contains(AutofillHints.password));
      expect(signIn[1].textInputAction, TextInputAction.done);
    });

    testWidgets('keyboard Done on the last sign-up field submits once', (
      tester,
    ) async {
      await pumpAt(tester, '/signup');
      await fillSignUp(tester);
      await tester.showKeyboard(find.byType(TextField).at(2));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repo.signUpCalls, 1);
    });

    testWidgets('keyboard Done on the sign-in password submits once', (
      tester,
    ) async {
      await pumpAt(tester, '/signin');
      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.showKeyboard(find.byType(TextField).at(1));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repo.signInCalls, 1);
    });
  });

  group('Confirm your email', () {
    testWidgets(
      'opens after a ConfirmationRequired result and shows the address',
      (tester) async {
        await pumpAt(tester, '/signup');
        await fillSignUp(tester);
        await tapSignUp(tester);

        expect(find.byType(ConfirmEmailScreen), findsOneWidget);
        expect(find.textContaining('newuser@example.com'), findsOneWidget);
        expect(find.text('Back to sign in'), findsOneWidget);

        await tester.tap(find.text('Back to sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome Back'), findsOneWidget);
      },
    );
  });
}
