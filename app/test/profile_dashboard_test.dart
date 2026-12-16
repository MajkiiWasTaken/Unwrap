import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unwrap/features/auth/auth_session.dart';
import 'package:unwrap/features/home/home_dashboard.dart';
import 'package:unwrap/features/profile/profile_api.dart';

void main() {
  test('profile data is read from the authenticated account', () {
    final account = AuthSession.fromUser('token', {
      'id': 'user-id',
      'display_name': 'Michal',
      'email': 'test@example.test',
      'bio': 'Gift ideas',
      'avatar_version': 'revision',
    });
    expect(account.userId, 'user-id');
    expect(account.bio, 'Gift ideas');
    expect(account.avatarVersion, 'revision');
  });

  test('avatar is resized into a bounded square JPEG', () {
    final original = img.Image(width: 700, height: 500);
    final encoded = prepareAvatar(img.encodePng(original));
    final decoded = img.decodeJpg(encoded)!;
    expect(decoded.width, 384);
    expect(decoded.height, 384);
    expect(encoded.length, lessThan(512 * 1024));
  });

  test('dashboard reads real counters without gift buyer data', () {
    final summary = DashboardSummary.fromJson({
      'wish_count': 3,
      'family_count': 1,
      'reserved_count': 2,
      'pending_count': 1,
      'recent_titles': ['Headphones'],
    });
    expect(summary.wishes, 3);
    expect(summary.families, 1);
    expect(summary.reservations, 2);
    expect(summary.pending, 1);
    expect(summary.recent, ['Headphones']);
  });
}
