enum PasswordStrength { weak, fair, strong }

/// Local registration requirements. The strength indicator is approximate
/// guidance, not a breached-password check or a security guarantee.
abstract final class PasswordPolicy {
  static const minimumLength = 8;

  static String? registrationError(String password) {
    if (password.trim().isEmpty) return 'Please enter your password.';
    if (password.runes.length < minimumLength) {
      return 'Password must be at least $minimumLength characters.';
    }
    return null;
  }

  static PasswordStrength strength(String password) {
    final length = password.runes.length;
    if (length < minimumLength) return PasswordStrength.weak;
    final variety = [
      RegExp(r'[a-z]').hasMatch(password),
      RegExp(r'[A-Z]').hasMatch(password),
      RegExp(r'[0-9]').hasMatch(password),
      RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(password),
    ].where((present) => present).length;
    if (length >= 12 && variety >= 3) return PasswordStrength.strong;
    if (length >= 12 || variety >= 2) return PasswordStrength.fair;
    return PasswordStrength.weak;
  }
}
