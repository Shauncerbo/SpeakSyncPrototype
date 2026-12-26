import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/services/password_policy.dart';

void main() {
  test('new registration requires eight characters and nonblank input', () {
    expect(PasswordPolicy.registrationError('1234567'), isNotNull);
    expect(PasswordPolicy.registrationError('        '), isNotNull);
    expect(PasswordPolicy.registrationError('abcdefgh'), isNull);
    expect(PasswordPolicy.registrationError('a longer passphrase'), isNull);
  });

  test('strength is a local length and variety estimate', () {
    expect(PasswordPolicy.strength('abc'), PasswordStrength.weak);
    expect(PasswordPolicy.strength('abcd1234'), PasswordStrength.fair);
    expect(
      PasswordPolicy.strength('Speech!River2026'),
      PasswordStrength.strong,
    );
  });
}
