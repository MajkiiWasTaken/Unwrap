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
    this.isOwner = false,
  });

  factory FamilyGroup.fromJson(Map<String, dynamic> json) {
    return FamilyGroup(
      id: json['id'] as String,
      name: json['name'] as String,
      isOwner: json['is_owner'] == true,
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
  final bool isOwner;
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
  // Public wishes are personal; their creator appears in every shared family.
  // The caller must already have checked membership in the selected family.
  if (wish['public_shared'] == true) {
    return wish['creator_id'] == memberId;
  }
  if (wish['family_id'] != familyId) return false;

  final recipients = wish['recipients'] as List;
  return recipients.any(
    (recipient) => recipient['id'] == memberId && recipient['accepted'] == true,
  );
}
