import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';

/// Public project information and feedback links. No account data is sent.
class AboutPanel extends StatelessWidget {
  const AboutPanel({super.key});

  static const version = '0.18.0';
  static const repository = 'https://github.com/MajkiiWasTaken/Unwrap';

  Future<void> _openLink(BuildContext context, String url) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // A browser may not be installed or available on this device.
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.aboutLinkUnavailable)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.aboutApp, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.info_outline),
          title: Text(l10n.aboutVersion),
          trailing: const Text(version),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.code),
          title: Text(l10n.aboutSourceCode),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => _openLink(context, repository),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.bug_report_outlined),
          title: Text(l10n.aboutReportIssue),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => _openLink(context, '$repository/issues'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.description_outlined),
          title: Text(l10n.openSourceLicenses),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'Unwrap',
            applicationVersion: version,
          ),
        ),
      ],
    );
  }
}
