import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_member.dart';
import '../family/member_screen.dart';
import 'event_models.dart';
import 'family_events_screen.dart';

class UpcomingItem {
  const UpcomingItem({
    required this.family,
    required this.date,
    this.member,
    this.event,
  });

  final FamilyGroup family;
  final DateTime date;
  final FamilyMember? member;
  final FamilyEvent? event;
}

/// Shared birthdays appear once even if two people belong to several families.
List<UpcomingItem> upcomingItems(
  List<FamilyGroup> families,
  String? currentUser,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final seen = <String>{};
  final items = <UpcomingItem>[];

  for (final family in families) {
    for (final member in family.otherMembers(currentUser)) {
      final date = nextBirthday(member.birthday, today);
      if (date != null && seen.add(member.id)) {
        items.add(UpcomingItem(family: family, date: date, member: member));
      }
    }
    for (final event in family.events) {
      if (!event.date.isBefore(today)) {
        items.add(UpcomingItem(family: family, date: event.date, event: event));
      }
    }
  }

  items.sort((a, b) => a.date.compareTo(b.date));
  return items;
}

class UpcomingEvents extends StatefulWidget {
  const UpcomingEvents({
    super.key,
    required this.account,
    required this.families,
    required this.onClosed,
    required this.onManage,
  });

  final AuthSession account;
  final List<FamilyGroup> families;
  final VoidCallback onClosed;
  final VoidCallback onManage;

  @override
  State<UpcomingEvents> createState() => _UpcomingEventsState();
}

class _UpcomingEventsState extends State<UpcomingEvents> {
  bool _expanded = false;

  Future<void> _open(UpcomingItem item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => item.member != null
            ? MemberScreen(
                account: widget.account,
                family: item.family,
                member: item.member!,
              )
            : EventWishesScreen(
                account: widget.account,
                family: item.family,
                event: item.event!,
              ),
      ),
    );
    if (mounted) widget.onClosed();
  }

  Future<void> _manage() async {
    if (widget.families.length != 1) {
      widget.onManage();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FamilyEventsScreen(
          account: widget.account,
          family: widget.families.single,
        ),
      ),
    );
    if (mounted) widget.onClosed();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = upcomingItems(
      widget.families,
      widget.account.userId,
      DateTime.now(),
    );
    if (widget.families.isEmpty) return const SizedBox.shrink();

    final visible = _expanded ? items : items.take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.eventUpcoming,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: l10n.events,
              onPressed: _manage,
              icon: const Icon(Icons.calendar_month_outlined),
            ),
          ],
        ),
        if (items.isEmpty)
          Text(
            l10n.eventNoUpcoming,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        for (final item in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Card(
              child: ListTile(
                dense: true,
                leading: Icon(
                  item.member == null
                      ? Icons.event_outlined
                      : Icons.cake_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(
                  item.event?.title ??
                      '${item.member!.name} · ${l10n.profileBirthday}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  item.event != null && item.date.year != DateTime.now().year
                      ? DateFormat.yMMMd(l10n.localeName).format(item.date)
                      : DateFormat.MMMMd(l10n.localeName).format(item.date),
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => _open(item),
              ),
            ),
          ),
        if (items.length > 3)
          TextButton(
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(_expanded ? l10n.familyShowLess : l10n.familyShowMore),
          ),
      ],
    );
  }
}
