import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/auth/auth_controller.dart';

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
      'signedIn user on public routes (/, /signin, /signup) redirects to /workouts',
      () {
        const state = AuthState.signedIn;
        expect(computeRedirect(state, '/'), '/workouts');
        expect(computeRedirect(state, '/signin'), '/workouts');
        expect(computeRedirect(state, '/signup'), '/workouts');
      },
    );

    test('signedIn user on guarded routes is not redirected', () {
      const state = AuthState.signedIn;
      expect(computeRedirect(state, '/workouts'), isNull);
      expect(computeRedirect(state, '/dashboard'), isNull);
      expect(computeRedirect(state, '/active-workout'), isNull);
    });

    test('unknown auth state does not redirect', () {
      const state = AuthState.unknown;
      expect(computeRedirect(state, '/'), isNull);
      expect(computeRedirect(state, '/workouts'), isNull);
      expect(computeRedirect(state, '/signin'), isNull);
    });
  });
}
