import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../events/event_models.dart';
import '../profile/profile_avatar.dart';
import '../wishes/wish_panel.dart';
import 'family_member.dart';

/// Member details reuse the standard wish cards and reservation controls.
class MemberScreen extends StatelessWidget {
  const MemberScreen({
    super.key,
    required this.account,
    required this.family,
    required this.member,
  });

  final AuthSession account;
  final FamilyGroup family;
  final FamilyMember member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(member.name)),
      body: ValueListenableBuilder<AuthSession?>(
        valueListenable: authSession,
        builder: (context, session, _) {
          if (session?.token != account.token) {
            return Center(child: Text(l10n.familyAccountRequired));
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: ProfileAvatar(
                      name: member.name,
                      token: account.token,
                      userId: member.id,
                      version: member.avatarVersion,
                      size: 96,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    member.name,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    family.name,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (birthdayDate(member.birthday) != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${l10n.profileBirthday}: ${DateFormat.MMMMd(l10n.localeName).format(birthdayDate(member.birthday)!)}',
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (member.bio.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(member.bio, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 32),
                  WishPanel(
                    account: account,
                    memberId: member.id,
                    memberFamilyId: family.id,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
