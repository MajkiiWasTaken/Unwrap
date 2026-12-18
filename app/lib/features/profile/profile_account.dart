import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../auth/email_recovery_screen.dart';
import '../events/event_models.dart';
import 'profile_api.dart';
import 'profile_avatar.dart';

class ProfileAccount extends StatefulWidget {
  const ProfileAccount({super.key, required this.account});

  final AuthSession account;

  @override
  State<ProfileAccount> createState() => _ProfileAccountState();
}

class _ProfileAccountState extends State<ProfileAccount> {
  final _api = ProfileApi();
  late final _name = TextEditingController(text: widget.account.name);
  late final _bio = TextEditingController(text: widget.account.bio);
  late String? _birthday = widget.account.birthday;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _perform(
    Future<AuthSession?> Function(AuthSession) action,
  ) async {
    if (_busy) return;
    final account = authSession.value;
    if (account == null) return;
    setState(() => _busy = true);
    try {
      final updated = await action(account);
      if (updated != null && authSession.value?.token == account.token) {
        authSession.value = updated;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.profileSaved)),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.authServerError),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto() => _perform((account) async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 768,
      maxHeight: 768,
      imageQuality: 85,
    );
    if (file == null) return null;
    if (await file.length() > 10 * 1024 * 1024) {
      throw StateError('Photo too large');
    }
    final photo = await compute(prepareAvatar, await file.readAsBytes());
    return _api.uploadAvatar(account, photo);
  });

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    await _perform(
      (account) => _api.update(
        account,
        name: name,
        bio: _bio.text.trim(),
        birthday: _birthday ?? '',
      ),
    );
  }

  Future<void> _pickBirthday() async {
    final l10n = AppLocalizations.of(context)!;
    final current = birthdayDate(_birthday) ?? DateTime(2000, 1, 1);
    var month = current.month;
    var day = current.day;

    final selected = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final maxDay = DateTime(2000, month + 1, 0).day;
          return AlertDialog(
            title: Text(l10n.profileBirthday),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: month,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.profileMonth),
                  items: [
                    for (var index = 1; index <= 12; index++)
                      DropdownMenuItem(
                        value: index,
                        child: Text(
                          DateFormat.MMMM(
                            l10n.localeName,
                          ).format(DateTime(2000, index)),
                        ),
                      ),
                  ],
                  onChanged: (value) => update(() {
                    if (value == null) return;
                    month = value;
                    final last = DateTime(2000, month + 1, 0).day;
                    if (day > last) day = last;
                  }),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: ValueKey(month),
                  initialValue: day,
                  decoration: InputDecoration(labelText: l10n.profileDay),
                  items: [
                    for (var index = 1; index <= maxDay; index++)
                      DropdownMenuItem(value: index, child: Text('$index')),
                  ],
                  onChanged: (value) => update(() {
                    if (value != null) day = value;
                  }),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  dateKey(DateTime(2000, month, day)).substring(5),
                ),
                child: Text(l10n.save),
              ),
            ],
          );
        },
      ),
    );
    if (mounted && selected != null) setState(() => _birthday = selected);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = widget.account;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ProfileAvatar(
                name: account.name,
                token: account.token,
                userId: account.userId,
                version: account.avatarVersion,
                size: 96,
              ),
              Positioned(
                right: -4,
                bottom: -4,
                child: IconButton.filled(
                  tooltip: l10n.profileChangePhoto,
                  onPressed: _busy ? null : _pickPhoto,
                  icon: const Icon(Icons.camera_alt_outlined),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          account.email,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (account.emailVerified)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.verified_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Flexible(child: Text(l10n.recoveryEmailVerified)),
            ],
          )
        else
          Column(
            children: [
              Text(l10n.recoveryEmailNotVerified),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              EmailRecoveryScreen.verify(account: account),
                        ),
                      ),
                child: Text(l10n.recoveryVerifyEmail),
              ),
            ],
          ),
        if (account.avatarVersion != null)
          TextButton(
            onPressed: _busy ? null : () => _perform(_api.removeAvatar),
            child: Text(l10n.profileRemovePhoto),
          ),
        const SizedBox(height: 20),
        TextField(
          controller: _name,
          enabled: !_busy,
          maxLength: 80,
          decoration: InputDecoration(labelText: l10n.profileName),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bio,
          enabled: !_busy,
          maxLength: 160,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: l10n.profileBio,
            helperText: l10n.profileBioVisibility,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.cake_outlined),
          title: Text(l10n.profileBirthday),
          subtitle: Text(
            _birthday == null
                ? l10n.profileBirthdayOptional
                : DateFormat.MMMMd(
                    l10n.localeName,
                  ).format(birthdayDate(_birthday)!),
          ),
          onTap: _busy ? null : _pickBirthday,
          trailing: _birthday == null
              ? const Icon(Icons.calendar_today_outlined)
              : IconButton(
                  tooltip: l10n.profileBirthdayRemove,
                  onPressed: _busy
                      ? null
                      : () => setState(() => _birthday = null),
                  icon: const Icon(Icons.close),
                ),
        ),
        Text(
          l10n.profileBirthdayHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed:
              _busy ||
                  _name.text.trim().isEmpty ||
                  (_name.text.trim() == account.name &&
                      _bio.text.trim() == account.bio &&
                      _birthday == account.birthday)
              ? null
              : _save,
          child: Text(l10n.save),
        ),
        if (_busy) const LinearProgressIndicator(),
      ],
    );
  }
}
