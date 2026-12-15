import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/auth/auth_validation.dart';

void main() {
  group('AuthValidation.email', () {
    test('accepts a normal address', () {
      expect(AuthValidation.email('a@example.com'), isNull);
      expect(AuthValidation.email('  a.b+c@mail.example.co  '), isNull);
    });

    test('rejects the usual mistakes', () {
      for (final bad in [
        '',
        'plain',
        'a@b',
        'a@@b.com',
        '@b.com',
        'a@.com',
        'a@b.',
        'a b@c.com',
      ]) {
        expect(
          AuthValidation.email(bad),
          'Enter a valid email address',
          reason: bad,
        );
      }
    });
  });

  test('password needs 8 characters', () {
    expect(AuthValidation.newPassword('1234567'), 'Use at least 8 characters');
    expect(AuthValidation.newPassword('12345678'), isNull);
  });

  test('confirm must match', () {
    expect(
      AuthValidation.confirmPassword('abcdefgh', 'abcdefgx'),
      "Passwords don't match",
    );
    expect(AuthValidation.confirmPassword('abcdefgh', 'abcdefgh'), isNull);
  });

  test('sign-in only needs something typed', () {
    expect(AuthValidation.signInEmail('  '), 'Enter your email');
    expect(AuthValidation.signInEmail('x'), isNull);
    expect(AuthValidation.signInPassword(''), 'Enter your password');
    expect(AuthValidation.signInPassword('x'), isNull);
  });
}
