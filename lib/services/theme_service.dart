import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'offline_service.dart';

class ThemeService {
  static final ThemeService _instance = ThemeService._internal();
  factory ThemeService() => _instance;
  ThemeService._internal();

  static const String _themeKey = 'app_theme_mode_dark';

  late final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(_loadInitialTheme());

  ThemeMode _loadInitialTheme() {
    try {
      final box = Hive.box(OfflineService.boxName);
      final isDark = box.get(_themeKey, defaultValue: false) == true;
      return isDark ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {
      return ThemeMode.light;
    }
  }

  bool get isDarkMode => themeModeNotifier.value == ThemeMode.dark;

  Future<void> setDarkMode(bool isDark) async {
    themeModeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
    try {
      final box = Hive.box(OfflineService.boxName);
      await box.put(_themeKey, isDark);
    } catch (e) {
      debugPrint('Failed to save theme preference: $e');
    }
  }
}
