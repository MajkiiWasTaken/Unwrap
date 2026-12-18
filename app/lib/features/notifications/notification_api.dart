import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_session.dart';

class NotificationPreferences {
  const NotificationPreferences({
    this.newWishes = true,
    this.sharedInvites = true,
    this.birthdays = true,
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      newWishes: json['new_wishes'] as bool,
      sharedInvites: json['shared_invites'] as bool,
      birthdays: json['birthdays'] as bool,
    );
  }

  final bool newWishes;
  final bool sharedInvites;
  final bool birthdays;

  NotificationPreferences copyWith({
    bool? newWishes,
    bool? sharedInvites,
    bool? birthdays,
  }) {
    return NotificationPreferences(
      newWishes: newWishes ?? this.newWishes,
      sharedInvites: sharedInvites ?? this.sharedInvites,
      birthdays: birthdays ?? this.birthdays,
    );
  }

  Map<String, bool> toJson() => {
    'new_wishes': newWishes,
    'shared_invites': sharedInvites,
    'birthdays': birthdays,
  };
}

class FamilyNotification {
  const FamilyNotification({
    required this.id,
    required this.kind,
    required this.actorId,
    required this.actorName,
    required this.createdAt,
    required this.isRead,
    this.wishId,
    this.wishTitle,
    this.familyId,
    this.occurrence,
  });

  factory FamilyNotification.fromJson(Map<String, dynamic> json) {
    return FamilyNotification(
      id: json['id'] as String,
      kind: json['kind'] as String,
      actorId: json['actor_id'] as String,
      actorName: json['actor_name'] as String,
      wishId: json['wish_id'] as String?,
      wishTitle: json['wish_title'] as String?,
      familyId: json['family_id'] as String?,
      occurrence: json['occurrence'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      isRead: json['is_read'] as bool,
    );
  }

  final String id;
  final String kind;
  final String actorId;
  final String actorName;
  final String? wishId;
  final String? wishTitle;
  final String? familyId;
  final String? occurrence;
  final DateTime createdAt;
  final bool isRead;
}

class NotificationInbox {
  const NotificationInbox({
    required this.unreadCount,
    required this.preferences,
    required this.items,
  });

  factory NotificationInbox.fromJson(Map<String, dynamic> json) {
    return NotificationInbox(
      unreadCount: json['unread_count'] as int,
      preferences: NotificationPreferences.fromJson(
        json['preferences'] as Map<String, dynamic>,
      ),
      items: (json['notifications'] as List)
          .map(
            (item) => FamilyNotification.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final int unreadCount;
  final NotificationPreferences preferences;
  final List<FamilyNotification> items;
}

class NotificationApi {
  Map<String, String> _headers(AuthSession account) => {
    'Authorization': 'Bearer ${account.token}',
    'Content-Type': 'application/json',
  };

  Future<NotificationInbox> inbox(AuthSession account) async {
    final response = await http
        .get(
          Uri.parse('$apiBase/api/v1/notifications'),
          headers: _headers(account),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw StateError('Notification inbox unavailable');
    }
    return NotificationInbox.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> _put(AuthSession account, String path, {Object? body}) async {
    final response = await http
        .put(
          Uri.parse('$apiBase/api/v1/notifications/$path'),
          headers: _headers(account),
          body: body == null ? null : jsonEncode(body),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 204) {
      throw StateError('Notification update failed');
    }
  }

  Future<void> markRead(AuthSession account, String id) {
    return _put(account, '${Uri.encodeComponent(id)}/read');
  }

  Future<void> markAllRead(AuthSession account) => _put(account, 'read-all');

  Future<void> savePreferences(
    AuthSession account,
    NotificationPreferences preferences,
  ) {
    return _put(account, 'settings', body: preferences.toJson());
  }
}
