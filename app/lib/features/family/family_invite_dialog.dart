import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import 'family_invite_code.dart';
import 'family_member.dart';

/// Open the same invitation flow from the dashboard or family management.
Future<void> showFamilyInvite(
  BuildContext context,
  AuthSession account,
  FamilyGroup family,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FamilyInviteDialog(account: account, family: family),
  );
}

class _FamilyInviteDialog extends StatefulWidget {
  const _FamilyInviteDialog({required this.account, required this.family});

  final AuthSession account;
  final FamilyGroup family;

  @override
  State<_FamilyInviteDialog> createState() => _FamilyInviteDialogState();
}

class _FamilyInviteDialogState extends State<_FamilyInviteDialog> {
  late Future<FamilyInvitation> _invitation;
  String? _feedback;

  bool get _active => authSession.value?.token == widget.account.token;

  @override
  void initState() {
    super.initState();
    _invitation = _load();
  }

  Future<FamilyInvitation> _load({bool rotate = false}) async {
    if (!_active) throw StateError('Account changed');

    final uri = Uri.parse(
      '$apiBase/api/v1/families/${widget.family.id}/invites',
    );
    final headers = {'Authorization': 'Bearer ${widget.account.token}'};

    // PUT reuses a valid invitation. POST is an explicit replacement.
    final request = rotate
        ? http.post(uri, headers: headers)
        : http.put(uri, headers: headers);
    final response = await request.timeout(const Duration(seconds: 10));
    if (!_active || response.statusCode != 200) {
      throw StateError('Invitation unavailable');
    }

    return FamilyInvitation.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  void _reload({bool rotate = false}) {
    setState(() {
      _feedback = null;
      _invitation = _load(rotate: rotate);
    });
  }

  Future<void> _replace() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.familyNewInvite),
        content: Text(l10n.familyNewInviteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.familyNewInvite),
          ),
        ],
      ),
    );
    if (mounted && _active && confirmed == true) {
      _reload(rotate: true);
    }
  }

  Future<void> _copy(
    FamilyInvitation invitation, {
    bool message = false,
  }) async {
    if (!_active) return;
    final l10n = AppLocalizations.of(context)!;

    if (invitation.isExpired(DateTime.now())) {
      _reload();
      return;
    }

    // The marker is intentionally identical in both supported languages.
    // Recipients may paste the complete message into either language's app.
    final text = message
        ? '${l10n.familyInviteMessage}\n\nUnwrap: ${invitation.code}'
        : invitation.code;

    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted && _active) {
        setState(() => _feedback = l10n.familyInviteCopied);
      }
    } catch (_) {
      if (mounted && _active) {
        setState(() => _feedback = l10n.familyClipboardUnavailable);
      }
    }
  }

  String _expiryLabel(BuildContext context, FamilyInvitation invitation) {
    final material = MaterialLocalizations.of(context);
    final local = invitation.expiresAt.toLocal();
    final date = material.formatCompactDate(local);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$date · $time';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<AuthSession?>(
      valueListenable: authSession,
      builder: (context, account, _) => FutureBuilder<FamilyInvitation>(
        future: _invitation,
        builder: (context, snapshot) {
          final loading =
              _active && snapshot.connectionState != ConnectionState.done;
          final invitation = _active && !loading && !snapshot.hasError
              ? snapshot.data
              : null;
          final expired = invitation?.isExpired(DateTime.now()) ?? false;

          return AlertDialog(
            scrollable: true,
            title: Text(l10n.familyInvite),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.family.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                if (loading)
                  const Center(child: CircularProgressIndicator())
                else if (invitation != null) ...[
                  SelectableText(
                    invitation.code,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    expired
                        ? l10n.familyInviteExpired
                        : '${l10n.familyInviteExpires}: ${_expiryLabel(context, invitation)}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.familyInviteHint),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: expired
                        ? null
                        : () => _copy(invitation, message: true),
                    icon: const Icon(Icons.send_outlined),
                    label: Text(l10n.familyCopyInvite),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: expired ? null : () => _copy(invitation),
                    icon: const Icon(Icons.copy),
                    label: Text(l10n.familyCopy),
                  ),
                  if (_feedback != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _feedback!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ] else
                  Text(l10n.authServerError),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.familyInviteClose),
              ),
              if (invitation != null)
                TextButton(
                  onPressed: expired ? () => _reload() : _replace,
                  child: Text(l10n.familyNewInvite),
                )
              else if (!loading && _active)
                FilledButton(
                  onPressed: () => _reload(),
                  child: Text(l10n.authRetry),
                ),
            ],
          );
        },
      ),
    );
  }
}
