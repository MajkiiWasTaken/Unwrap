import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/auth/auth_session.dart';
import 'package:unwrap/features/auth/email_recovery_api.dart';

void main() {
  test('email verification defaults to false for older accounts', () {
    final account = AuthSession.fromUser('token', {
      'id': 'user',
      'email': 'test@example.test',
      'display_name': 'Test',
    });
    expect(account.emailVerified, isFalse);
    final verified = account.withVerifiedEmail();
    expect(verified.emailVerified, isTrue);
    expect(verified.token, account.token);
    expect(verified.userId, account.userId);
  });

  test('server verification status is read correctly', () {
    final account = AuthSession.fromUser('token', {
      'email': 'test@example.test',
      'display_name': 'Test',
      'email_verified': true,
    });
    expect(account.emailVerified, isTrue);
  });

  test('the numeric code keeps its leading zeros', () {
    expect(validRecoveryCode('01234567'), isTrue);
    expect(validRecoveryCode('1234567'), isFalse);
    expect(validRecoveryCode('A1234567'), isFalse);
    expect(validRecoveryCode('123456789'), isFalse);
  });

  test('password validation matches the server', () {
    expect(validRecoveryPassword('123456'), isTrue);
    expect(validRecoveryPassword('12345'), isFalse);
    expect(validRecoveryPassword(List.filled(1025, 'a').join()), isFalse);
  });
}
