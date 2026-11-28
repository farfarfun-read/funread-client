import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../theme/app_colors.dart';
import 'app_config.dart';

/// 本地偏好：后端地址、设备 Token、主题模式与排版设置。
///
/// 所有方法均吞掉平台通道异常，避免测试环境或存储损坏时阻断启动。
class SettingsStore {
  static const String _apiBaseKey = 'api_base';
  static const String _authTokenKey = 'auth_token';
  static const String _authTokenIdKey = 'auth_token_id';
  static const String _readerKey = 'reader_settings';
  static const String _themeKey = 'theme_config';
  static const String _searchHistoryKey = 'search_history';
  static const String _themePresetsKey = 'theme_presets';

  Future<String> loadApiBase() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? saved = prefs.getString(_apiBaseKey);
      if (saved != null && saved.isNotEmpty) return saved;
    } catch (_) {
      return AppConfig.defaultApiBase;
    }
    return AppConfig.defaultApiBase;
  }

  Future<void> saveApiBase(String value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_apiBaseKey, value);
    } catch (_) {
      return;
    }
  }

  Future<({String? token, int? tokenId})> loadAuthToken() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? token = prefs.getString(_authTokenKey);
      final int? tokenId = prefs.getInt(_authTokenIdKey);
      if (token == null || token.isEmpty) {
        return (token: null, tokenId: null);
      }
      return (token: token, tokenId: tokenId);
    } catch (_) {
      return (token: null, tokenId: null);
    }
  }

  Future<void> saveAuthToken(String? token, {int? tokenId}) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (token == null || token.isEmpty) {
        await prefs.remove(_authTokenKey);
        await prefs.remove(_authTokenIdKey);
      } else {
        await prefs.setString(_authTokenKey, token);
        if (tokenId != null) {
          await prefs.setInt(_authTokenIdKey, tokenId);
        } else {
          await prefs.remove(_authTokenIdKey);
        }
      }
    } catch (_) {
      return;
    }
  }

  Future<ReaderSettings> loadReaderSettings() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_readerKey);
      if (raw == null || raw.isEmpty) return const ReaderSettings();
      return ReaderSettings.fromJson(asMap(jsonDecode(raw)));
    } catch (_) {
      return const ReaderSettings();
    }
  }

  Future<void> saveReaderSettings(ReaderSettings value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_readerKey, jsonEncode(value.toJson()));
    } catch (_) {
      return;
    }
  }

  Future<AppThemeConfig> loadThemeConfig() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_themeKey);
      if (raw == null || raw.isEmpty) return const AppThemeConfig();
      return AppThemeConfig.fromJson(asMap(jsonDecode(raw)));
    } catch (_) {
      return const AppThemeConfig();
    }
  }

  Future<void> saveThemeConfig(AppThemeConfig value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, jsonEncode(value.toJson()));
    } catch (_) {
      return;
    }
  }

  Future<List<String>> loadSearchHistory() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_searchHistoryKey) ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  Future<void> saveSearchHistory(List<String> items) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_searchHistoryKey, items.take(20).toList());
    } catch (_) {
      return;
    }
  }

  Future<List<JsonMap>> loadThemePresets() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_themePresetsKey);
      if (raw == null || raw.isEmpty) return const <JsonMap>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <JsonMap>[];
      return <JsonMap>[
        for (final Object? item in decoded)
          if (item is Map) item.cast<String, dynamic>(),
      ];
    } catch (_) {
      return const <JsonMap>[];
    }
  }

  Future<void> saveThemePresets(List<JsonMap> presets) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themePresetsKey, jsonEncode(presets));
    } catch (_) {
      return;
    }
  }
}
