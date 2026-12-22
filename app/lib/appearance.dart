import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppearanceSettings extends ChangeNotifier {
  final bool persistent;
  AppearanceSettings({this.persistent = true});
  ThemeMode mode = ThemeMode.dark;
  bool _disposed = false;
  Future<void> initialize() async {
    if (!persistent) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString('ronicTheme');
      if (_disposed) return;
      mode = ThemeMode.values
          .firstWhere((v) => v.name == stored, orElse: () => ThemeMode.dark);
      notifyListeners();
    } catch (_) {
      /* Keep the existing dark appearance if storage is unavailable. */
    }
  }

  Future<void> setMode(ThemeMode value) async {
    if (persistent) {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString('ronicTheme', value.name)) {
        throw StateError('Nu am putut salva tema aplicației.');
      }
    }
    if (_disposed) return;
    mode = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
