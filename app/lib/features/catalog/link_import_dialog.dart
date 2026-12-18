import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';

/// Accept a plain HTTPS link or the first HTTPS link in copied share text.
String? extractProductLink(String text) {
  final candidates = [
    text.trim(),
    ...RegExp(r'https://[^\s<>"\x27]+', caseSensitive: false)
        .allMatches(text)
        .map((match) => match.group(0)!.replaceFirst(RegExp(r'[.,;!?]+$'), '')),
  ];
  for (final candidate in candidates) {
    final uri = Uri.tryParse(candidate);
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.host.contains('.') &&
        uri.userInfo.isEmpty &&
        uri.port == 443 &&
        candidate.length <= 2048 &&
        !RegExp(r'\s').hasMatch(candidate)) {
      return candidate;
    }
  }
  return null;
}

class LinkImportDialog extends StatefulWidget {
  const LinkImportDialog({super.key});

  @override
  State<LinkImportDialog> createState() => _LinkImportDialogState();
}

class _LinkImportDialogState extends State<LinkImportDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final link = extractProductLink(data?.text ?? '');
      if (link == null) {
        setState(
          () => _error = AppLocalizations.of(context)!.catalogPasteInvalid,
        );
      } else {
        _controller.text = link;
        setState(() => _error = null);
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _error = AppLocalizations.of(context)!.catalogPasteInvalid,
        );
    }
  }

  void _confirm() {
    final link = extractProductLink(_controller.text);
    if (link == null) {
      setState(
        () => _error = AppLocalizations.of(context)!.catalogPasteInvalid,
      );
      return;
    }
    Navigator.pop(context, link);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.catalogImportLink),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.catalogPasteHint),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'https://…',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          TextButton.icon(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste),
            label: Text(l10n.catalogPasteLink),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _confirm, child: Text(l10n.continueLabel)),
      ],
    );
  }
}
