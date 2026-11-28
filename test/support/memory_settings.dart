import 'package:funread_client/src/config/settings_store.dart';
import 'package:funread_client/src/models/models.dart';
import 'package:funread_client/src/theme/app_colors.dart';

/// 偏好的内存实现，顶掉 shared_preferences。
///
/// 真实的那个走平台通道，而 widget 测试里的平台通道要么抛
/// `MissingPluginException`、要么根本回不来 —— 两种都会让「这个测试为什么
/// 没反应」变成一道谜题。[writes] 顺带钉住「什么时候才真的落盘」。
class MemorySettings implements SettingsStore {
  MemorySettings({
    String apiBase = 'http://nas.test:18811',
    this.authToken,
    this.authTokenId,
    this.theme = const AppThemeConfig(),
  }) : _base = apiBase;

  String _base;
  String? authToken;
  int? authTokenId;

  ReaderSettings reader = const ReaderSettings();
  AppThemeConfig theme;
  List<String> searchHistory = <String>[];
  List<JsonMap> themePresets = <JsonMap>[];

  /// 写过几次。拖滑块只该在松手时写一次。
  int writes = 0;

  @override
  Future<String> loadApiBase() async => _base;

  @override
  Future<void> saveApiBase(String value) async {
    _base = value;
  }

  @override
  Future<({String? token, int? tokenId})> loadAuthToken() async {
    return (token: authToken, tokenId: authTokenId);
  }

  @override
  Future<void> saveAuthToken(String? token, {int? tokenId}) async {
    authToken = (token == null || token.isEmpty) ? null : token;
    authTokenId = authToken == null ? null : tokenId;
  }

  @override
  Future<ReaderSettings> loadReaderSettings() async => reader;

  @override
  Future<void> saveReaderSettings(ReaderSettings value) async {
    reader = value;
    writes++;
  }

  @override
  Future<AppThemeConfig> loadThemeConfig() async => theme;

  @override
  Future<void> saveThemeConfig(AppThemeConfig value) async {
    theme = value;
  }

  @override
  Future<List<String>> loadSearchHistory() async =>
      List<String>.of(searchHistory);

  @override
  Future<void> saveSearchHistory(List<String> items) async {
    searchHistory = List<String>.of(items);
  }

  @override
  Future<List<JsonMap>> loadThemePresets() async =>
      List<JsonMap>.of(themePresets);

  @override
  Future<void> saveThemePresets(List<JsonMap> presets) async {
    themePresets = List<JsonMap>.of(presets);
  }
}
