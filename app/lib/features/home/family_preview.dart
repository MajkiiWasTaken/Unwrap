import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_member.dart';
import '../family/member_screen.dart';
import '../family/family_invite_dialog.dart';
import '../profile/profile_avatar.dart';

/// Keep the homepage compact: show at most four people until expanded.
class FamilyPreview extends StatefulWidget {
  const FamilyPreview({
    super.key,
    required this.account,
    required this.families,
    required this.onManage,
    required this.onMemberClosed,
    this.onInvite,
  });

  final AuthSession account;
  final List<FamilyGroup> families;
  final VoidCallback onManage;
  final VoidCallback onMemberClosed;
  final Future<void> Function(FamilyGroup)? onInvite;

  @override
  State<FamilyPreview> createState() => _FamilyPreviewState();
}

class _FamilyPreviewState extends State<FamilyPreview> {
  String? _selectedId;
  bool _expanded = false;

  Future<void> _invite(FamilyGroup family) async {
    if (widget.onInvite != null) {
      await widget.onInvite!(family);
    } else {
      await showFamilyInvite(context, widget.account, family);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final families = widget.families;

    if (families.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.people_outline),
          title: Text(l10n.familyEmpty),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.onManage,
        ),
      );
    }

    final family = families.firstWhere(
      (family) => family.id == _selectedId,
      orElse: () => families.first,
    );
    final members = family.otherMembers(widget.account.userId);
    final visible = _expanded ? members : members.take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l10n.myFamily, style: theme.textTheme.titleLarge),
            ),
            TextButton(
              onPressed: widget.onManage,
              child: Text(l10n.familyManage),
            ),
          ],
        ),
        if (families.length > 1)
          DropdownButton<String>(
            value: family.id,
            isExpanded: true,
            items: [
              for (final item in families)
                DropdownMenuItem(
                  value: item.id,
                  child: Text(item.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) => setState(() {
              _selectedId = id;
              _expanded = false;
            }),
          )
        else
          Text(family.name, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        if (members.isEmpty)
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: Icon(
                Icons.person_add_alt_1_outlined,
                color: theme.colorScheme.primary,
              ),
              title: Text(
                family.isOwner ? l10n.familyInvite : l10n.familyNoOtherMembers,
              ),
              trailing: family.isOwner
                  ? const Icon(Icons.chevron_right, size: 18)
                  : null,
              onTap: family.isOwner ? () => _invite(family) : null,
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              // Four compact avatars on phones; wrap on very narrow screens.
              final columns = constraints.maxWidth < 250 ? 3 : 4;
              final width =
                  (constraints.maxWidth - 8 * (columns - 1)) / columns;

              return Wrap(
                spacing: 8,
                runSpacing: 12,
                children: [
                  for (final member in visible)
                    SizedBox(width: width, child: _memberCard(family, member)),
                ],
              );
            },
          ),
        if (family.isOwner && members.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _invite(family),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: Text(l10n.familyInvite),
            ),
          ),
        if (members.length > 4)
          TextButton.icon(
            onPressed: () => setState(() => _expanded = !_expanded),
            icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
            label: Text(_expanded ? l10n.familyShowLess : l10n.familyShowMore),
          ),
      ],
    );
  }

  Widget _memberCard(FamilyGroup family, FamilyMember member) {
    return Tooltip(
      message: member.name,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => MemberScreen(
                account: widget.account,
                family: family,
                member: member,
              ),
            ),
          );
          if (mounted) widget.onMemberClosed();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            children: [
              ProfileAvatar(
                name: member.name,
                token: widget.account.token,
                userId: member.id,
                version: member.avatarVersion,
                size: 48,
              ),
              const SizedBox(height: 7),
              Text(
                member.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
