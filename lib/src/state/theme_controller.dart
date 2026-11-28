import 'package:flutter/material.dart';

import '../config/settings_store.dart';
import '../theme/app_colors.dart';

/// 全局主题控制器：管理 4 档主题模式（跟随系统 / 浅色 / 深色 / E-Ink）与底栏偏好。
class ThemeController extends ChangeNotifier {
  ThemeController({SettingsStore? store}) : _store = store ?? SettingsStore();

  final SettingsStore _store;
  AppThemeConfig _config = const AppThemeConfig();

  AppThemeConfig get config => _config;
  AppThemeMode get mode => _config.mode;

  ThemeMode get flutterThemeMode {
    switch (_config.mode) {
      case AppThemeMode.system:
        return ThemeMode.system;
      case AppThemeMode.light:
      case AppThemeMode.eInk:
        return ThemeMode.light;
      case AppThemeMode.dark:
        return ThemeMode.dark;
    }
  }

  Future<void> load() async {
    _config = await _store.loadThemeConfig();
    notifyListeners();
  }

  Future<void> setMode(AppThemeMode mode) async {
    if (_config.mode == mode) return;
    _config = _config.copyWith(mode: mode);
    notifyListeners();
    await _store.saveThemeConfig(_config);
  }

  Future<void> update(AppThemeConfig next) async {
    _config = next;
    notifyListeners();
    await _store.saveThemeConfig(_config);
  }
}
