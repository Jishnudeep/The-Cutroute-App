import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/screens/today_screen.dart';
import '../../test_utils/fake_backend.dart';

void main() {
  group('Route Guard Redirect', () {
    test('signedOut user going to guarded route redirects to /', () {
      const state = AuthState.signedOut;
      expect(computeRedirect(state, '/workouts'), '/');
      expect(computeRedirect(state, '/dashboard'), '/');
      expect(computeRedirect(state, '/onboarding'), '/');
    });

    test(
      'signedOut user on public routes (/, /signin, /signup) is not redirected',
      () {
        const state = AuthState.signedOut;
        expect(computeRedirect(state, '/'), isNull);
        expect(computeRedirect(state, '/signin'), isNull);
        expect(computeRedirect(state, '/signup'), isNull);
      },
    );

    test('signedOut user may stay on /confirm-email', () {
      expect(computeRedirect(AuthState.signedOut, '/confirm-email'), isNull);
    });

    test(
      'signedIn user on public routes (/, /signin, /signup) redirects to /today',
      () {
        const state = AuthState.signedIn;
        expect(computeRedirect(state, '/'), '/today');
        expect(computeRedirect(state, '/signin'), '/today');
        expect(computeRedirect(state, '/signup'), '/today');
      },
    );

    test('signedIn user on guarded routes is not redirected', () {
      const state = AuthState.signedIn;
      expect(computeRedirect(state, '/today'), isNull);
      expect(computeRedirect(state, '/workouts'), isNull);
      expect(computeRedirect(state, '/active-workout'), isNull);
    });

    test('unknown auth state does not redirect', () {
      const state = AuthState.unknown;
      expect(computeRedirect(state, '/'), isNull);
      expect(computeRedirect(state, '/workouts'), isNull);
      expect(computeRedirect(state, '/signin'), isNull);
    });

    testWidgets('/dashboard redirects to /today', (tester) async {
      final router = GoRouter(initialLocation: '/dashboard', routes: appRoutes);
      addTearDown(router.dispose);
      final backend = FakeBackend([
        FakeUser(email: 'a@test.com', accessToken: 'tok-a'),
      ]);
      final container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(
            InMemoryTokenStore(const Tokens(access: 'tok-a', refresh: 'ref-a')),
          ),
          timezoneProvider.overrideWithValue(() async => 'UTC'),
        ],
      );
      addTearDown(container.dispose);
      container.read(apiClientProvider).dio.httpClientAdapter = backend;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(router.state.uri.path, '/today');
    });
  });
}
