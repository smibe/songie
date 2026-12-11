import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-configurable display preferences.
class SongieSettings extends ChangeNotifier {
  SongieSettings._(this._preferences);

  static const _showChordsKey = 'showGuitarChords';
  static const _lyricsFontSizeKey = 'lyricsFontSize';
  static const _themeModeKey = 'themeMode';
  static const _keepScreenOnKey = 'keepScreenOnWhileReading';
  static const _autoScrollEnabledKey = 'autoScrollEnabled';
  static const _autoScrollSpeedKey = 'autoScrollSpeed';
  static const minLyricsFontSize = 16.0;
  static const maxLyricsFontSize = 36.0;
  static const defaultLyricsFontSize = 24.0;
  static const minAutoScrollSpeed = 10.0;
  static const maxAutoScrollSpeed = 100.0;
  static const defaultAutoScrollSpeed = 35.0;

  final SharedPreferencesAsync _preferences;

  bool _showChords = true;
  double _lyricsFontSize = defaultLyricsFontSize;
  ThemeMode _themeMode = ThemeMode.system;
  bool _keepScreenOnWhileReading = true;
  bool _autoScrollEnabled = true;
  double _autoScrollSpeed = defaultAutoScrollSpeed;

  bool get showChords => _showChords;
  double get lyricsFontSize => _lyricsFontSize;
  ThemeMode get themeMode => _themeMode;
  bool get keepScreenOnWhileReading => _keepScreenOnWhileReading;
  bool get autoScrollEnabled => _autoScrollEnabled;
  double get autoScrollSpeed => _autoScrollSpeed;

  static Future<SongieSettings> load() async {
    final preferences = SharedPreferencesAsync();
    final settings = SongieSettings._(preferences);
    settings._showChords =
        await preferences.getBool(_showChordsKey) ?? true;
    settings._lyricsFontSize =
        await preferences.getDouble(_lyricsFontSizeKey) ??
        defaultLyricsFontSize;
    settings._themeMode = switch (await preferences.getString(_themeModeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    settings._keepScreenOnWhileReading =
        await preferences.getBool(_keepScreenOnKey) ?? true;
    settings._autoScrollEnabled =
        await preferences.getBool(_autoScrollEnabledKey) ?? true;
    settings._autoScrollSpeed =
        await preferences.getDouble(_autoScrollSpeedKey) ??
            defaultAutoScrollSpeed;
    return settings;
  }

  Future<void> setShowChords(bool value) async {
    if (_showChords == value) return;
    _showChords = value;
    notifyListeners();
    await _preferences.setBool(_showChordsKey, value);
  }

  Future<void> setLyricsFontSize(double value) async {
    final clamped =
        value.clamp(minLyricsFontSize, maxLyricsFontSize).toDouble();
    if (_lyricsFontSize == clamped) return;
    _lyricsFontSize = clamped;
    notifyListeners();
    await _preferences.setDouble(_lyricsFontSizeKey, clamped);
  }

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
    final storedValue = switch (value) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _preferences.setString(_themeModeKey, storedValue);
  }

  Future<void> setAutoScrollEnabled(bool value) async {
    if (_autoScrollEnabled == value) return;
    _autoScrollEnabled = value;
    notifyListeners();
    await _preferences.setBool(_autoScrollEnabledKey, value);
  }

  Future<void> setAutoScrollSpeed(double value) async {
    final clamped =
        value.clamp(minAutoScrollSpeed, maxAutoScrollSpeed).toDouble();
    if (_autoScrollSpeed == clamped) return;
    _autoScrollSpeed = clamped;
    notifyListeners();
    await _preferences.setDouble(_autoScrollSpeedKey, clamped);
  }

  Future<void> setKeepScreenOnWhileReading(bool value) async {
    if (_keepScreenOnWhileReading == value) return;
    _keepScreenOnWhileReading = value;
    notifyListeners();
    await _preferences.setBool(_keepScreenOnKey, value);
  }
}
