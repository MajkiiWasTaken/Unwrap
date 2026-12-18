import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import 'family_invite_code.dart';

/// Used in onboarding and in the family tab. Clipboard access is explicit.
class FamilyJoinDialog extends StatefulWidget {
  const FamilyJoinDialog({super.key});

  @override
  State<FamilyJoinDialog> createState() => _FamilyJoinDialogState();
}

class _FamilyJoinDialogState extends State<FamilyJoinDialog> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  String? _pasteError;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final l10n = AppLocalizations.of(context)!;
    String? code;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      code = parseFamilyInviteCode(data?.text ?? '');
    } catch (_) {
      // If clipboard access is unavailable, manual typing still works.
    }
    if (!mounted) return;

    final pastedCode = code;
    setState(() {
      _pasteError = pastedCode == null ? l10n.familyPasteInvalid : null;
      if (pastedCode != null) {
        _code.value = TextEditingValue(
          text: pastedCode,
          selection: TextSelection.collapsed(offset: pastedCode.length),
        );
      }
    });
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, parseFamilyInviteCode(_code.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      scrollable: true,
      title: Text(l10n.joinFamily),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _code,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_pasteError != null) setState(() => _pasteError = null);
              },
              validator: (value) => parseFamilyInviteCode(value ?? '') == null
                  ? l10n.familyCodeFormat
                  : null,
              decoration: InputDecoration(
                labelText: l10n.familyCode,
                hintText: 'a1b2c3',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _paste,
              icon: const Icon(Icons.content_paste),
              label: Text(l10n.familyPasteInvite),
            ),
            if (_pasteError != null) ...[
              const SizedBox(height: 8),
              Text(
                _pasteError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.joinFamily)),
      ],
    );
  }
}
