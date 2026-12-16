import '../events/event_models.dart';

/// A member's public profile within a family.
class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.name,
    this.bio = '',
    this.avatarVersion,
    this.birthday,
  });

  factory FamilyMember.fromJson(Map<String, dynamic> json) {
    return FamilyMember(
      id: json['id'] as String,
      name: json['display_name'] as String,
      bio: json['bio'] as String? ?? '',
      avatarVersion: json['avatar_version'] as String?,
      birthday: json['birthday'] as String?,
    );
  }

  final String id;
  final String name;
  final String bio;
  final String? avatarVersion;
  final String? birthday;
}

class FamilyGroup {
  const FamilyGroup({
    required this.id,
    required this.name,
    required this.members,
    this.events = const [],
  });

  factory FamilyGroup.fromJson(Map<String, dynamic> json) {
    return FamilyGroup(
      id: json['id'] as String,
      name: json['name'] as String,
      members: (json['members'] as List)
          .map(
            (member) => FamilyMember.fromJson(member as Map<String, dynamic>),
          )
          .toList(),
      events: (json['events'] as List? ?? [])
          .map((event) => FamilyEvent.fromJson(event as Map<String, dynamic>))
          .toList(),
    );
  }

  final String id;
  final String name;
  final List<FamilyMember> members;
  final List<FamilyEvent> events;

  List<FamilyMember> otherMembers(String? currentUserId) {
    return members.where((member) => member.id != currentUserId).toList();
  }
}

/// Narrow an already authorized list to accepted wishes in this family.
/// Never infer reservation availability or expose private wishes here.
bool isMemberWish(
  Map<String, dynamic> wish, {
  required String memberId,
  required String familyId,
}) {
  if (wish['family_id'] != familyId) return false;

  final recipients = wish['recipients'] as List;
  return recipients.any(
    (recipient) => recipient['id'] == memberId && recipient['accepted'] == true,
  );
}
