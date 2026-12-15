import 'package:flutter/material.dart';

import '../../core/settings/settings_controller.dart';
import '../../l10n/app_localizations.dart';
import '../family/family_panel.dart';

class FamilyOnboardingScreen extends StatelessWidget {
  const FamilyOnboardingScreen({
    super.key,
    required this.settings,
    required this.onBack,
  });
  final SettingsController settings;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    void openFamily(String action) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    FamilyPanel(
                      initialAction: action,
                      onCompleted: () {
                        Navigator.pop(routeContext);
                        settings.setOnboarded(true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Scaffold(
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
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                onPressed: onBack,
                                icon: const Icon(Icons.arrow_back),
                              ),
                            ),
                            const Spacer(),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color:
                                      theme.navigationBarTheme.indicatorColor,
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: Icon(
                                  Icons.people_outline,
                                  size: 40,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              l10n.betterTogether,
                              style: theme.textTheme.headlineLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n.familyDescription,
                              style: theme.textTheme.bodyLarge,
                            ),
                            const Spacer(),
                            FilledButton(
                              onPressed: () => openFamily('create'),
                              child: Text(l10n.createFamily),
                            ),
                            const SizedBox(height: 24),
                            OutlinedButton(
                              onPressed: () => openFamily('join'),
                              child: Text(l10n.joinFamily),
                            ),
                            const SizedBox(height: 24),
                            TextButton(
                              onPressed: () => settings.setOnboarded(true),
                              child: Text(l10n.maybeLater),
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
