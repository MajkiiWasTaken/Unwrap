import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../events/event_models.dart';
import '../family/family_member.dart';
import '../family/member_screen.dart';
import '../wishes/wish_panel.dart';
import 'notification_api.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({
    super.key,
    required this.account,
    required this.api,
  });

  final AuthSession account;
  final NotificationApi api;

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  NotificationInbox? _inbox;
  bool _busy = false;
  bool _failed = false;
  bool _unreadOnly = false;

  bool get _signedIn => authSession.value?.token == widget.account.token;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() => _perform(() async {});

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy || !_signedIn) return;

    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await action();
      final inbox = await widget.api.inbox(widget.account);
      if (mounted && _signedIn) setState(() => _inbox = inbox);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSettings() async {
    final preferences = _inbox?.preferences;
    if (preferences == null || _busy) return;

    final result = await showModalBottomSheet<NotificationPreferences>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _PreferenceSheet(preferences: preferences),
    );
    if (mounted && result != null) {
      await _perform(() => widget.api.savePreferences(widget.account, result));
    }
  }

  Future<void> _openItem(FamilyNotification item) async {
    if (_busy || !_signedIn) return;
    if (!item.isRead) {
      await _perform(() => widget.api.markRead(widget.account, item.id));
    }
    if (!mounted || !_signedIn) return;

    if (item.wishId != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _NotificationWishScreen(
            account: widget.account,
            wishId: item.wishId!,
          ),
        ),
      );
    } else if (item.kind == 'birthday') {
      await _openBirthday(item.actorId);
    }
    if (mounted) await _load();
  }

  Future<void> _openBirthday(String actorId) async {
    setState(() => _busy = true);
    try {
      final response = await http
          .get(
            Uri.parse('$apiBase/api/v1/families'),
            headers: {'Authorization': 'Bearer ${widget.account.token}'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw StateError('Family unavailable');

      final families = (jsonDecode(response.body) as List).map(
        (item) => FamilyGroup.fromJson(item as Map<String, dynamic>),
      );
      if (!mounted || !_signedIn) return;

      for (final family in families) {
        for (final member in family.members) {
          if (member.id == actorId) {
            await Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => MemberScreen(
                  account: widget.account,
                  family: family,
                  member: member,
                ),
              ),
            );
            return;
          }
        }
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _title(AppLocalizations l10n, FamilyNotification item) {
    return switch (item.kind) {
      'shared_invite' => l10n.notificationSharedInvite,
      'birthday' => l10n.profileBirthday,
      _ => l10n.notificationNewWish,
    };
  }

  IconData _icon(FamilyNotification item) {
    return switch (item.kind) {
      'shared_invite' => Icons.group_add_outlined,
      'birthday' => Icons.cake_outlined,
      _ => Icons.favorite_border,
    };
  }

  Widget _item(BuildContext context, FamilyNotification item) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final birthday = parseCalendarDate(item.occurrence);
    final detail = [
      item.actorName,
      if (item.wishTitle != null) item.wishTitle!,
      if (birthday != null)
        DateFormat.MMMMd(l10n.localeName).format(birthday)
      else
        DateFormat.MMMd(l10n.localeName).add_Hm().format(item.createdAt),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: item.isRead ? null : theme.colorScheme.primaryContainer,
        child: ListTile(
          leading: Icon(
            _icon(item),
            color: item.isRead
                ? theme.colorScheme.primary
                : theme.colorScheme.onPrimaryContainer,
          ),
          title: Text(
            _title(l10n, item),
            style: TextStyle(
              fontWeight: item.isRead ? FontWeight.normal : FontWeight.w700,
            ),
          ),
          subtitle: Text(detail, maxLines: 3, overflow: TextOverflow.ellipsis),
          trailing: item.isRead
              ? const Icon(Icons.chevron_right, size: 18)
              : Icon(Icons.circle, size: 10, color: theme.colorScheme.primary),
          onTap: _busy ? null : () => _openItem(item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<AuthSession?>(
      valueListenable: authSession,
      builder: (context, account, _) {
        final items = (_inbox?.items ?? const <FamilyNotification>[]).where(
          (item) => !_unreadOnly || !item.isRead,
        );
        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.notifications),
            actions: [
              IconButton(
                tooltip: l10n.notificationSettings,
                onPressed: !_signedIn || _busy || _inbox == null
                    ? null
                    : _openSettings,
                icon: const Icon(Icons.tune),
              ),
              IconButton(
                tooltip: l10n.notificationReadAll,
                onPressed:
                    !_signedIn || _busy || (_inbox?.unreadCount ?? 0) == 0
                    ? null
                    : () => _perform(
                        () => widget.api.markAllRead(widget.account),
                      ),
                icon: const Icon(Icons.done_all),
              ),
            ],
          ),
          body: !_signedIn
              ? Center(child: Text(l10n.familyAccountRequired))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (_busy) const LinearProgressIndicator(),
                          if (_failed)
                            ListTile(
                              title: Text(l10n.authServerError),
                              trailing: IconButton(
                                tooltip: l10n.authRetry,
                                onPressed: _busy ? null : _load,
                                icon: const Icon(Icons.refresh),
                              ),
                            ),
                          Wrap(
                            spacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text(l10n.catalogAll),
                                selected: !_unreadOnly,
                                onSelected: (_) =>
                                    setState(() => _unreadOnly = false),
                              ),
                              ChoiceChip(
                                label: Text(l10n.notificationUnread),
                                selected: _unreadOnly,
                                onSelected: (_) =>
                                    setState(() => _unreadOnly = true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (!_busy && !_failed && items.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(l10n.notificationEmpty),
                              ),
                            ),
                          for (final item in items) _item(context, item),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _PreferenceSheet extends StatefulWidget {
  const _PreferenceSheet({required this.preferences});

  final NotificationPreferences preferences;

  @override
  State<_PreferenceSheet> createState() => _PreferenceSheetState();
}

class _PreferenceSheetState extends State<_PreferenceSheet> {
  late NotificationPreferences _preferences = widget.preferences;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.notificationSettings,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(l10n.notificationSettingsHint),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.notificationNewWish),
              value: _preferences.newWishes,
              onChanged: (value) => setState(() {
                _preferences = _preferences.copyWith(newWishes: value);
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.notificationSharedInvite),
              value: _preferences.sharedInvites,
              onChanged: (value) => setState(() {
                _preferences = _preferences.copyWith(sharedInvites: value);
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.profileBirthday),
              subtitle: Text(l10n.notificationBirthdayHint),
              value: _preferences.birthdays,
              onChanged: (value) => setState(() {
                _preferences = _preferences.copyWith(birthdays: value);
              }),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context, _preferences),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationWishScreen extends StatelessWidget {
  const _NotificationWishScreen({required this.account, required this.wishId});

  final AuthSession account;
  final String wishId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.wishes)),
      body: ValueListenableBuilder<AuthSession?>(
        valueListenable: authSession,
        builder: (context, session, _) {
          if (session?.token != account.token) {
            return Center(child: Text(l10n.familyAccountRequired));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [WishPanel(account: account, focusedWishId: wishId)],
              ),
            ),
          );
        },
      ),
    );
  }
}
