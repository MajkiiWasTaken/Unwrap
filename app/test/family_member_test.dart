import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/family/family_member.dart';

void main() {
  test('family previews exclude the current account', () {
    final family = FamilyGroup.fromJson({
      'id': 'family',
      'name': 'Family',
      'members': [
        {'id': 'me', 'display_name': 'Me'},
        {'id': 'other', 'display_name': 'Other'},
      ],
    });

    expect(family.otherMembers('me').single.id, 'other');
  });

  test(
    'member wishes include accepted shared wishes in the selected family',
    () {
      final wish = {
        'family_id': 'family',
        'recipients': [
          {'id': 'me', 'accepted': true},
          {'id': 'member', 'accepted': true},
        ],
      };

      expect(
        isMemberWish(wish, memberId: 'member', familyId: 'family'),
        isTrue,
      );
      expect(
        isMemberWish(wish, memberId: 'other', familyId: 'family'),
        isFalse,
      );
      expect(
        isMemberWish(wish, memberId: 'member', familyId: 'another'),
        isFalse,
      );
    },
  );

  test(
    'pending and private wishes do not appear in another member profile',
    () {
      final pending = {
        'family_id': 'family',
        'recipients': [
          {'id': 'member', 'accepted': false},
        ],
      };

      final private = {
        'family_id': null,
        'recipients': [
          {'id': 'member', 'accepted': true},
        ],
      };

      expect(
        isMemberWish(pending, memberId: 'member', familyId: 'family'),
        isFalse,
      );
      expect(
        isMemberWish(private, memberId: 'member', familyId: 'family'),
        isFalse,
      );
    },
  );

  test('public wish appears in all shared family profiles of its author', () {
    final wish = {
      'public_shared': true,
      'creator_id': 'member',
      'family_id': null,
      'recipients': [],
    };
    expect(isMemberWish(wish, memberId: 'member', familyId: 'a'), isTrue);
    expect(isMemberWish(wish, memberId: 'member', familyId: 'b'), isTrue);
    expect(isMemberWish(wish, memberId: 'other', familyId: 'b'), isFalse);
  });
}
