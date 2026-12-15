/// Checks run on the device before a sign-in or sign-up request is sent, so
/// people get a plain message under the field instead of a server failure.
class AuthValidation {
  static const int minPasswordLength = 8;

  const AuthValidation._();

  /// One `@`, some text before it, and a dot inside the part after it.
  static String? email(String value) {
    const message = 'Enter a valid email address';
    final text = value.trim();
    final at = text.indexOf('@');
    if (at <= 0 || at != text.lastIndexOf('@')) return message;
    if (text.contains(RegExp(r'\s'))) return message;
    final domain = text.substring(at + 1);
    final dot = domain.indexOf('.');
    if (dot <= 0 || domain.endsWith('.')) return message;
    return null;
  }

  static String? newPassword(String value) {
    if (value.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters';
    }
    return null;
  }

  static String? confirmPassword(String password, String confirm) {
    if (password != confirm) return "Passwords don't match";
    return null;
  }

  /// Sign-in only asks that something was typed: the server decides the rest.
  static String? signInEmail(String value) =>
      value.trim().isEmpty ? 'Enter your email' : null;

  static String? signInPassword(String value) =>
      value.isEmpty ? 'Enter your password' : null;
}
