import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/auth/auth_session.dart';
import 'package:unwrap/features/notifications/notification_api.dart';
import 'package:unwrap/features/notifications/notification_screen.dart';
import 'package:unwrap/l10n/app_localizations.dart';

class FakeNotificationApi extends NotificationApi {
  bool read = false;
  NotificationPreferences preferences = const NotificationPreferences();

  @override
  Future<NotificationInbox> inbox(AuthSession account) async {
    return NotificationInbox(
      unreadCount: read ? 0 : 1,
      preferences: preferences,
      items: [
        FamilyNotification(
          id: 'one',
          kind: 'new_wish',
          actorId: 'member',
          actorName: 'Member',
          wishTitle: 'Headphones',
          createdAt: DateTime(2026, 12, 17),
          isRead: read,
        ),
      ],
    );
  }

  @override
  Future<void> markAllRead(AuthSession account) async {
    read = true;
  }

  @override
  Future<void> savePreferences(
    AuthSession account,
    NotificationPreferences value,
  ) async {
    preferences = value;
  }
}

void main() {
  test('notification preferences retain other switches', () {
    final prefs = const NotificationPreferences().copyWith(birthdays: false);
    expect(prefs.toJson(), {
      'new_wishes': true,
      'shared_invites': true,
      'birthdays': false,
    });
  });

  test('inbox parses unread count and scoped actor data', () {
    final inbox = NotificationInbox.fromJson({
      'unread_count': 1,
      'preferences': const NotificationPreferences().toJson(),
      'notifications': [
        {
          'id': 'example',
          'kind': 'birthday',
          'actor_id': 'member',
          'actor_name': 'Member',
          'created_at': '2026-12-17T10:00:00Z',
          'is_read': false,
          'occurrence': '2026-12-20',
        },
      ],
    });
    expect(inbox.unreadCount, 1);
    expect(inbox.items.single.wishId, isNull);
    expect(inbox.items.single.occurrence, '2026-12-20');
  });

  testWidgets('mark all and unread filter update the inbox', (tester) async {
    const account = AuthSession('token', 'Test', 'test@example.test');
    authSession.value = account;
    addTearDown(() => authSession.value = null);
    final api = FakeNotificationApi();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NotificationScreen(account: account, api: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New wish'), findsOneWidget);
    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();
    expect(find.text('New wish'), findsOneWidget);
    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pumpAndSettle();
    expect(find.text('New wish'), findsNothing);
    expect(find.text('No notifications.'), findsOneWidget);
  });
}
