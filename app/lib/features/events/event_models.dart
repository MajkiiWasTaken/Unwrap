/// Calendar-only dates avoid UTC shifting a birthday by one day.
String dateKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-$month-$day';
}

DateTime? parseCalendarDate(String? value) {
  if (value == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final parsed = DateTime.tryParse(value);
  return parsed != null && dateKey(parsed) == value ? parsed : null;
}

DateTime? birthdayDate(String? birthday) {
  return birthday == null ? null : parseCalendarDate('2000-$birthday');
}

/// February 29 birthdays are displayed on February 28 in non-leap years.
DateTime? nextBirthday(String? birthday, DateTime now) {
  final saved = birthdayDate(birthday);
  if (saved == null) return null;
  final today = DateTime(now.year, now.month, now.day);

  DateTime occurrence(int year) {
    final lastDay = DateTime(year, saved.month + 1, 0).day;
    final day = saved.day > lastDay ? lastDay : saved.day;
    return DateTime(year, saved.month, day);
  }

  final thisYear = occurrence(now.year);
  return thisYear.isBefore(today) ? occurrence(now.year + 1) : thisYear;
}

class FamilyEvent {
  const FamilyEvent({
    required this.id,
    required this.title,
    required this.date,
    required this.canEdit,
  });

  factory FamilyEvent.fromJson(Map<String, dynamic> json) {
    return FamilyEvent(
      id: json['id'] as String,
      title: json['title'] as String,
      date: parseCalendarDate(json['event_date'] as String)!,
      canEdit: json['can_edit'] == true,
    );
  }

  final String id;
  final String title;
  final DateTime date;
  final bool canEdit;
}
