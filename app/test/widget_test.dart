import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unwrap/core/settings/settings_controller.dart';
import 'package:flutter/material.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Dark theme is the default and explicit choices persist', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final settings = SettingsController(preferences);
    expect(settings.themeMode, ThemeMode.dark);
    expect(settings.playStartupAnimation, isTrue);
    await settings.setPlayStartupAnimation(false);
    expect(SettingsController(preferences).playStartupAnimation, isFalse);
    await settings.setPlayStartupAnimation(true);
    expect(SettingsController(preferences).playStartupAnimation, isTrue);
    await settings.setTheme(ThemeMode.light);
    expect(SettingsController(preferences).themeMode, ThemeMode.light);
    await settings.setTheme(ThemeMode.system);
    expect(SettingsController(preferences).themeMode, ThemeMode.system);
  });
  test('Settings and wishes persist', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final settings = SettingsController(preferences);
    await settings.setLanguage('cs');
    await settings.setTheme(ThemeMode.dark);
    await settings.setOnboarded(true);
    await settings.addWish('Coffee machine');
    final restored = SettingsController(preferences);
    expect(restored.locale, const Locale('cs'));
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.onboarded, isTrue);
    expect(restored.wishes, ['Coffee machine']);
    await restored.removeWish(0);
    expect(restored.wishes, isEmpty);
  });
}
