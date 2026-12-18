import 'package:flutter/material.dart';
import 'core/settings/settings_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/welcome_screen.dart';
import 'features/home/home_shell.dart';
import 'features/startup/startup_gate.dart';
import 'l10n/app_localizations.dart';

class UnwrapApp extends StatelessWidget {
  const UnwrapApp({super.key, required this.settings});
  final SettingsController settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, child) => MaterialApp(
      title: 'Unwrap',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(Brightness.light),
      darkTheme: AppTheme.build(Brightness.dark),
      themeMode: settings.themeMode,
      locale: settings.locale,
      // An explicit choice wins, otherwise prefer Czech for Czech devices.
      localeListResolutionCallback: (locales, supportedLocales) {
        final selected = settings.locale;
        if (selected != null) return selected;

        final deviceLocales = locales ?? const <Locale>[];
        final isCzech = deviceLocales.any(
          (locale) =>
              locale.languageCode == 'cs' ||
              locale.countryCode?.toUpperCase() == 'CZ',
        );

        return isCzech ? const Locale('cs') : const Locale('en');
      },
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: StartupGate(
        playAnimation: settings.playStartupAnimation,
        child: settings.onboarded
            ? HomeShell(settings: settings)
            : WelcomeScreen(settings: settings),
      ),
    ),
  );
}
