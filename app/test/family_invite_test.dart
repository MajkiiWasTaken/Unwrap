import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/family/family_invite_code.dart';

void main() {
  test('a typed or pasted code is normalized', () {
    expect(parseFamilyInviteCode(' A1B2C3 '), 'a1b2c3');
    expect(parseFamilyInviteCode('a1b2c3'), 'a1b2c3');
  });

  test('both languages use the same explicit marker', () {
    expect(
      parseFamilyInviteCode('Připoj se ke mně.\n\nUnwrap: A1B2C3'),
      'a1b2c3',
    );
    expect(parseFamilyInviteCode('Join me.\r\n\r\nUnwrap: 123abc'), '123abc');
  });

  test('invalid or ambiguous inputs do not produce a code', () {
    for (final input in [
      '',
      'abc1234',
      'abc-12',
      'nějaký kód abc123',
      'https://example.com/abc123',
      'Unwrap: abc123\nUnwrap: def456',
      'Unwrap: abc1234',
    ]) {
      expect(parseFamilyInviteCode(input), isNull, reason: input);
    }
  });

  test('invitation expiration uses the server timestamp', () {
    final invite = FamilyInvitation.fromJson({
      'code': 'a1b2c3',
      'expires_at': 1800000000,
    });
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      1800000000000,
      isUtc: true,
    );
    expect(invite.expiresAt, expiry);
    expect(invite.isExpired(expiry), isTrue);
    expect(
      invite.isExpired(expiry.subtract(const Duration(seconds: 1))),
      isFalse,
    );
  });

  test('malformed invitation response is rejected', () {
    expect(
      () => FamilyInvitation.fromJson({'code': 'invalid', 'expires_at': 1}),
      throwsFormatException,
    );
    expect(
      () => FamilyInvitation.fromJson({'code': 'abcdef'}),
      throwsFormatException,
    );
  });
}
