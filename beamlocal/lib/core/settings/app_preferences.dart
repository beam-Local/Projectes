import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

final AppPreferences appPreferences = AppPreferences();

final class AppPreferences extends ChangeNotifier {
  AppPreferences();

  static const _localeKey = 'fast_flow.locale';
  static const _themeKey = 'fast_flow.theme';
  // Older versions stored only a dark-mode flag; it is still read once so
  // nobody loses their saved choice after updating.
  static const _legacyDarkKey = 'fast_flow.dark';
  static const _sendNotificationsKey = 'fast_flow.send_notifications';
  static const _receiveNotificationsKey = 'fast_flow.receive_notifications';

  static const Set<String> _supportedLanguages = <String>{'en', 'ar', 'fr'};

  /// Starts in the device language when supported, otherwise English.
  Locale _locale = _deviceLocale();
  ThemeMode _themeMode = ThemeMode.system;
  bool _sendNotifications = true;
  bool _receiveNotifications = true;

  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;
  bool get sendNotifications => _sendNotifications;
  bool get receiveNotifications => _receiveNotifications;

  static Locale _deviceLocale() {
    final language = ui.PlatformDispatcher.instance.locale.languageCode;
    return Locale(_supportedLanguages.contains(language) ? language : 'en');
  }

  static ThemeMode _readThemeMode(SharedPreferences prefs) {
    switch (prefs.getString(_themeKey)) {
      case 'system':
        return ThemeMode.system;
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
    }
    final legacyDark = prefs.getBool(_legacyDarkKey);
    if (legacyDark == null) return ThemeMode.system;
    return legacyDark ? ThemeMode.dark : ThemeMode.light;
  }

  /// Loads the saved settings. Await it before `runApp` so the first frame
  /// already uses the saved language and theme (no flash of defaults).
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final language = prefs.getString(_localeKey);
      if (language != null && _supportedLanguages.contains(language)) {
        _locale = Locale(language);
      }
      _themeMode = _readThemeMode(prefs);
      _sendNotifications = prefs.getBool(_sendNotificationsKey) ?? true;
      _receiveNotifications = prefs.getBool(_receiveNotificationsKey) ?? true;
      notifyListeners();
    } catch (_) {
      // The default settings remain usable if local preferences are unavailable.
    }
  }

  Future<void> setLocale(Locale value) async {
    if (!_supportedLanguages.contains(value.languageCode)) return;
    if (_locale == value) return;
    _locale = value;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setString(
        _localeKey,
        value.languageCode,
      );
    } catch (_) {
      // The in-memory locale remains active until the app closes.
    }
  }

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setString(
        _themeKey,
        value.name,
      );
    } catch (_) {}
  }

  Future<void> setSendNotifications(bool value) async {
    _sendNotifications = value;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setBool(
        _sendNotificationsKey,
        value,
      );
    } catch (_) {}
  }

  Future<void> setReceiveNotifications(bool value) async {
    _receiveNotifications = value;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setBool(
        _receiveNotificationsKey,
        value,
      );
    } catch (_) {}
  }
}
