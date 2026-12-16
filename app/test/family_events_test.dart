import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/events/event_models.dart';
import 'package:unwrap/features/events/upcoming_events.dart';
import 'package:unwrap/features/family/family_member.dart';

void main() {
  test('calendar date validation rejects overflowed dates', () {
    expect(parseCalendarDate('2026-02-29'), isNull);
    expect(parseCalendarDate('2028-02-29'), DateTime(2028, 2, 29));
    expect(dateKey(DateTime(2026, 1, 2)), '2026-01-02');
  });

  test('birthdays roll over at year end and handle leap days', () {
    expect(nextBirthday('01-01', DateTime(2026, 12, 31)), DateTime(2027, 1, 1));
    expect(nextBirthday('02-29', DateTime(2026, 1, 1)), DateTime(2026, 2, 28));
    expect(nextBirthday('02-29', DateTime(2028, 1, 1)), DateTime(2028, 2, 29));
    expect(
      nextBirthday('12-16', DateTime(2026, 12, 16, 23)),
      DateTime(2026, 12, 16),
    );
  });

  test(
    'upcoming list deduplicates members and excludes past custom events',
    () {
      const member = FamilyMember(
        id: 'person',
        name: 'Person',
        birthday: '12-18',
      );
      final first = FamilyGroup(
        id: 'a',
        name: 'A',
        members: const [member],
        events: [
          FamilyEvent(
            id: 'past',
            title: 'Past',
            date: DateTime(2026, 12, 1),
            canEdit: true,
          ),
          FamilyEvent(
            id: 'next',
            title: 'Next',
            date: DateTime(2026, 12, 17),
            canEdit: true,
          ),
        ],
      );
      const second = FamilyGroup(id: 'b', name: 'B', members: [member]);
      final upcoming = upcomingItems(
        [first, second],
        'me',
        DateTime(2026, 12, 16),
      );
      expect(upcoming.length, 2);
      expect(upcoming.first.event?.id, 'next');
      expect(upcoming.last.member?.id, 'person');
    },
  );
}
