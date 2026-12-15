import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../auth/auth_screen.dart';

/// Gate family management behind the current authenticated session.
class FamilyPanel extends StatelessWidget {
  const FamilyPanel({super.key, this.initialAction, this.onCompleted});
  final String? initialAction;
  final VoidCallback? onCompleted;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AuthSession?>(
    valueListenable: authSession,
    builder: (context, account, _) {
      final l = AppLocalizations.of(context)!;
      if (account == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.familyAccountRequired),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => const AuthScreen(register: false),
                ),
              ),
              child: Text(l.signIn),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () => Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => const AuthScreen(register: true),
                ),
              ),
              child: Text(l.authRegister),
            ),
          ],
        );
      }
      return _FamilyContent(
        key: ValueKey(account.token),
        account: account,
        initialAction: initialAction,
        onCompleted: onCompleted,
      );
    },
  );
}

class _FamilyContent extends StatefulWidget {
  const _FamilyContent({
    super.key,
    required this.account,
    this.initialAction,
    this.onCompleted,
  });
  final AuthSession account;
  final String? initialAction;
  final VoidCallback? onCompleted;

  @override
  State<_FamilyContent> createState() => _FamilyContentState();
}

class _FamilyContentState extends State<_FamilyContent> {
  List<dynamic> _families = [];
  bool _busy = false;
  String? _error;
  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${widget.account.token}',
    'Content-Type': 'application/json',
  };
  Uri _uri(String path) => Uri.parse('$apiBase/api/v1/families$path');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _load();
      if (mounted && widget.initialAction != null)
        await _edit(widget.initialAction == 'join');
    });
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await http
          .get(_uri(''), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw StateError('request');
      final data = jsonDecode(response.body) as List<dynamic>;
      if (mounted) setState(() => _families = data);
    } catch (_) {
      if (mounted) setState(() => _error = 'server');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _post(String path, Map<String, dynamic> body) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await http
          .post(_uri(path), headers: _headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 10));
      if (!mounted) return false;
      if (response.statusCode == 201 || response.statusCode == 204) {
        await _load();
        return true;
      }
      if (response.statusCode == 200 && path.endsWith('/invites')) {
        final code =
            (jsonDecode(response.body) as Map<String, dynamic>)['code']
                as String;
        final l = AppLocalizations.of(context)!;
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(l.familyInvite),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SelectableText(code),
                const SizedBox(height: 16),
                Text(l.familyInviteHint),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (dialog.mounted) Navigator.pop(dialog);
                },
                child: Text(l.familyCopy),
              ),
            ],
          ),
        );
        return true;
      }
      setState(
        () => _error = switch (response.statusCode) {
          400 => 'input',
          404 => 'invite',
          409 => 'member',
          _ => 'server',
        },
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'server');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  Future<void> _edit(bool join) async {
    final l = AppLocalizations.of(context)!;
    var draft = '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(join ? l.joinFamily : l.createFamily),
        content: TextField(
          autofocus: true,
          onChanged: (v) => draft = v,
          decoration: InputDecoration(
            labelText: join ? l.familyCode : l.familyName,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, draft.trim()),
            child: Text(l.continueLabel),
          ),
        ],
      ),
    );
    if (!mounted || value == null || value.isEmpty) return;
    if (await _post(join ? '/join' : '', {
      if (join) 'code': value else 'name': value,
    })) {
      if (mounted) widget.onCompleted?.call();
    }
  }

  Future<void> _leave(String id) async {
    final l = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.familyLeave),
        content: Text(l.familyLeaveConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l.familyLeave),
          ),
        ],
      ),
    );
    if (mounted && confirm == true) await _post('/$id/leave', {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l.myFamily, style: theme.textTheme.headlineMedium),
            ),
            IconButton(
              onPressed: _busy ? null : _load,
              tooltip: l.authRetry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(switch (_error) {
              'input' => l.familyInvalidName,
              'invite' => l.familyInvalidInvite,
              'member' => l.familyAlreadyMember,
              _ => l.authServerError,
            }, style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (_families.isEmpty && !_busy && _error == null) Text(l.familyEmpty),
        for (final family in _families)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      family['name'] as String,
                      style: theme.textTheme.titleLarge,
                    ),
                    Text(
                      family['is_owner'] == true
                          ? l.familyOwner
                          : l.familyMember,
                    ),
                    const SizedBox(height: 16),
                    for (final member in family['members'] as List<dynamic>)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(member['display_name'] as String),
                      ),
                    const SizedBox(height: 16),
                    if (family['is_owner'] == true)
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _post('/${family['id']}/invites', {}),
                        child: Text(l.familyInvite),
                      )
                    else
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _leave(family['id'] as String),
                        child: Text(l.familyLeave),
                      ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : () => _edit(false),
          child: Text(l.createFamily),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: _busy ? null : () => _edit(true),
          child: Text(l.joinFamily),
        ),
      ],
    );
  }
}
