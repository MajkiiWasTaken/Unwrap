import 'package:flutter/material.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/unwrap_logo.dart';
import 'family_onboarding_screen.dart';
import '../auth/auth_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.settings});
  final SettingsController settings;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _family = false;
  Future<void> _authenticate(bool register) async {
    final success = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AuthScreen(register: register)),
    );
    if (!mounted || success != true) return;
    if (register) {
      setState(() => _family = true);
    } else {
      await widget.settings.setOnboarded(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_family)
      return FamilyOnboardingScreen(
        settings: widget.settings,
        onBack: () => setState(() => _family = false),
      );
    return Scaffold(
      backgroundColor: AppColors.forest,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: PopupMenuButton<String>(
                                icon: const Icon(
                                  Icons.language,
                                  color: AppColors.ivory,
                                ),
                                tooltip: l10n.language,
                                onSelected: widget.settings.setLanguage,
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'cs',
                                    child: Text('Čeština'),
                                  ),
                                  PopupMenuItem(
                                    value: 'en',
                                    child: Text('English'),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            const UnwrapLogo(color: AppColors.sand),
                            const SizedBox(height: 24),
                            const Text(
                              'unwrap.',
                              style: TextStyle(
                                color: AppColors.ivory,
                                fontSize: 52,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -2,
                              ),
                            ),
                            Text(
                              l10n.appSlogan,
                              style: const TextStyle(
                                color: AppColors.sand,
                                fontSize: 16,
                              ),
                            ),
                            const Spacer(),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.sand,
                                  foregroundColor: AppColors.forest,
                                ),
                                onPressed: () => _authenticate(true),
                                child: Text(l10n.getStarted),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: () => _authenticate(false),
                              child: Text(
                                '${l10n.alreadyHaveAccount} ${l10n.signIn}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppColors.sand),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: () => setState(() => _family = true),
                              child: Text(
                                l10n.authGuest,
                                style: const TextStyle(color: AppColors.ivory),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
