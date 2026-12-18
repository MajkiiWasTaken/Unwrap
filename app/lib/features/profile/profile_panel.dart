import 'package:flutter/material.dart';

import '../../core/settings/settings_controller.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_screen.dart';
import '../auth/auth_session.dart';
import '../startup/animation_preview.dart';
import 'profile_account.dart';
import 'about_panel.dart';
import 'delete_account_screen.dart';

/// Account actions, appearance and language preferences.
class ProfilePanel extends StatelessWidget {
  const ProfilePanel({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<AuthSession?>(
          valueListenable: authSession,
          builder: (context, account, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: sessionRestoreFailed,
                builder: (context, failed, _) => failed && account == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(l10n.authRestoreFailed),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: restoreSession,
                            child: Text(l10n.authRetry),
                          ),
                          const SizedBox(height: 16),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              if (account != null) ...[
                ProfileAccount(key: ValueKey(account.token), account: account),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () async {
                    try {
                      await signOut();
                    } catch (_) {
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.authServerError)),
                        );
                    }
                  },
                  child: Text(l10n.authSignOut),
                ),
              ] else ...[
                FilledButton(
                  onPressed: () => Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AuthScreen(register: false),
                    ),
                  ),
                  child: Text(l10n.signIn),
                ),
                const SizedBox(height: 20),
                OutlinedButton(
                  onPressed: () => Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AuthScreen(register: true),
                    ),
                  ),
                  child: Text(l10n.authRegister),
                ),
              ],
              const SizedBox(height: 16),
              if (account == null) Text(l10n.authLocalNotice),
              const SizedBox(height: 24),
            ],
          ),
        ),
        Text(l10n.appearance, style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        DropdownButtonFormField<ThemeMode>(
          initialValue: settings.themeMode,
          items: [
            DropdownMenuItem(
              value: ThemeMode.system,
              child: Text(l10n.systemTheme),
            ),
            DropdownMenuItem(
              value: ThemeMode.light,
              child: Text(l10n.lightTheme),
            ),
            DropdownMenuItem(
              value: ThemeMode.dark,
              child: Text(l10n.darkTheme),
            ),
          ],
          onChanged: (value) {
            if (value != null) settings.setTheme(value);
          },
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.startupAnimationSetting),
          subtitle: Text(l10n.startupAnimationHint),
          value: settings.playStartupAnimation,
          onChanged: settings.setPlayStartupAnimation,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.play_circle_outline),
          title: Text(l10n.startupAnimationPreview),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => const AnimationPreview(),
          ),
        ),
        const SizedBox(height: 24),
        Text(l10n.language, style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: settings.locale?.languageCode ?? 'system',
          items: [
            DropdownMenuItem(value: 'system', child: Text(l10n.systemLanguage)),
            const DropdownMenuItem(value: 'cs', child: Text('Čeština')),
            const DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: (value) {
            if (value != null) settings.setLanguage(value);
          },
        ),
        const SizedBox(height: 24),
        const AboutPanel(),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => settings.setOnboarded(false),
          child: Text(l10n.restartOnboarding),
        ),
      ],
    );
  }
}
