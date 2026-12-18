import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferences and guest wishes stay on the device; account data belongs to the API.
class SettingsController extends ChangeNotifier {
  SettingsController(this._preferences);
  final SharedPreferences _preferences;

  ThemeMode get themeMode => ThemeMode.values.firstWhere(
    (mode) => mode.name == _preferences.getString('theme'),
    orElse: () => ThemeMode.dark,
  );
  Locale? get locale {
    final value = _preferences.getString('language');
    return value == 'cs' || value == 'en' ? Locale(value!) : null;
  }

  bool get playStartupAnimation =>
      _preferences.getBool('playStartupAnimation') ?? true;
  bool get onboarded => _preferences.getBool('onboarded') ?? false;
  List<String> get wishes => _preferences.getStringList('wishes') ?? [];

  Future<void> setTheme(ThemeMode mode) async {
    await _preferences.setString('theme', mode.name);
    notifyListeners();
  }

  Future<void> setLanguage(String value) async {
    await _preferences.setString('language', value);
    notifyListeners();
  }

  Future<void> setPlayStartupAnimation(bool value) async {
    await _preferences.setBool('playStartupAnimation', value);
    notifyListeners();
  }

  Future<void> setOnboarded(bool value) async {
    await _preferences.setBool('onboarded', value);
    notifyListeners();
  }

  Future<void> addWish(String value) async {
    await _preferences.setStringList('wishes', [...wishes, value]);
    notifyListeners();
  }

  Future<void> removeWish(int index) async {
    final updated = wishes..removeAt(index);
    await _preferences.setStringList('wishes', updated);
    notifyListeners();
  }
}
