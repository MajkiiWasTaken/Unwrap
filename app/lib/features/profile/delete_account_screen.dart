import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_member.dart';

/// The user chooses who inherits each nonempty family before deletion.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key, required this.account});

  final AuthSession account;

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _password = TextEditingController();
  final _successors = <String, String>{};
  List<FamilyGroup>? _owned;
  bool _loading = true;
  bool _busy = false;
  bool _confirmed = false;
  int? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  bool get _sameAccount => authSession.value?.token == widget.account.token;

  List<FamilyMember> _candidates(FamilyGroup family) =>
      family.otherMembers(widget.account.userId);

  bool get _canDelete =>
      _sameAccount &&
      !_loading &&
      !_busy &&
      _owned != null &&
      _confirmed &&
      _password.text.isNotEmpty &&
      _owned!.every(
        (family) =>
            _candidates(family).isEmpty || _successors.containsKey(family.id),
      );

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _owned = null;
      _successors.clear();
      _confirmed = false;
    });
    try {
      final response = await http
          .get(
            Uri.parse('$apiBase/api/v1/families'),
            headers: {'Authorization': 'Bearer ${widget.account.token}'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw StateError('Family unavailable');
      final families = (jsonDecode(response.body) as List)
          .map((item) => FamilyGroup.fromJson(item as Map<String, dynamic>))
          .where((family) => family.isOwner)
          .toList();
      if (mounted && _sameAccount) setState(() => _owned = families);
    } catch (_) {
      if (mounted) setState(() => _error = 500);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete() async {
    if (!_canDelete) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await deleteAccount(
        account: widget.account,
        password: _password.text,
        successors: Map.of(_successors),
      );
      if (!mounted) return;
      _password.clear();
      setState(() => _busy = false);
      Navigator.pop(context, true);
    } on DeleteAccountException catch (error) {
      if (!mounted) return;
      if (error.status == 409) {
        // Another member might have left or joined since the choices were made.
        await _load();
      }
      if (mounted) setState(() => _error = error.status);
    } catch (_) {
      if (mounted) setState(() => _error = 500);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final error = switch (_error) {
      401 => l10n.authInvalidCredentials,
      409 => l10n.accountDeleteFamilyChanged,
      429 => l10n.authRateLimit,
      null => null,
      _ => l10n.authServerError,
    };
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.accountDelete)),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    l10n.accountDeleteTitle,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.accountDeleteHint),
                  const SizedBox(height: 20),
                  if (_loading) const LinearProgressIndicator(),
                  if (_owned == null && !_loading)
                    OutlinedButton(
                      onPressed: _busy ? null : _load,
                      child: Text(l10n.authRetry),
                    ),
                  if (_owned != null) ...[
                    if (_owned!.isNotEmpty) ...[
                      Text(
                        l10n.accountDeleteSuccessors,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(l10n.accountDeleteSuccessorsHint),
                      const SizedBox(height: 12),
                      for (final family in _owned!)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _candidates(family).isEmpty
                              ? ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(family.name),
                                  subtitle: Text(l10n.accountDeleteEmptyFamily),
                                )
                              : DropdownButtonFormField<String>(
                                  initialValue: _successors[family.id],
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: family.name,
                                  ),
                                  hint: Text(l10n.accountDeleteChooseOwner),
                                  items: [
                                    for (final member in _candidates(family))
                                      DropdownMenuItem(
                                        value: member.id,
                                        child: Text(
                                          member.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: _busy
                                      ? null
                                      : (value) {
                                          if (value != null) {
                                            setState(
                                              () => _successors[family.id] =
                                                  value,
                                            );
                                          }
                                        },
                                ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(labelText: l10n.authPassword),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _confirmed,
                      title: Text(l10n.accountDeleteConfirm),
                      onChanged: _busy
                          ? null
                          : (value) {
                              setState(() => _confirmed = value == true);
                            },
                    ),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (_owned != null)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                      ),
                      onPressed: _canDelete ? _delete : null,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.accountDelete),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
