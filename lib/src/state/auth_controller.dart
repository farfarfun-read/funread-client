import 'package:flutter/foundation.dart';

import '../api/funread_api.dart';
import '../config/settings_store.dart';
import '../models/models.dart';

/// 启动闸门的四种状态。
enum AuthStage {
  checking,
  loggedOut,
  loggedIn,
  unreachable,
}

/// 会话状态：管理后端基址与 Bearer 设备 Token 生命周期。
class AuthController extends ChangeNotifier {
  AuthController({required FunreadApi api, SettingsStore? settings})
      : _api = api,
        _settings = settings ?? SettingsStore();

  final FunreadApi _api;
  final SettingsStore _settings;

  AuthStage _stage = AuthStage.checking;
  SessionState _session = SessionState.anonymous;
  int? _tokenId;
  String? _error;
  bool _busy = false;

  AuthStage get stage => _stage;
  SessionState get session => _session;
  String? get error => _error;
  bool get busy => _busy;
  String get baseUrl => _api.baseUrl;

  /// 冷启动：先装回上次保存的后端地址与设备 Token，再探 `/auth/me`。
  Future<void> bootstrap() async {
    final String savedBase = await _settings.loadApiBase();
    _api.useBaseUrl(savedBase);
    final ({String? token, int? tokenId}) savedAuth =
        await _settings.loadAuthToken();
    _tokenId = savedAuth.tokenId;
    _api.setBearerToken(savedAuth.token);
    await refresh();
  }

  /// 探测 `/auth/me`。
  Future<void> refresh() async {
    _stage = AuthStage.checking;
    _error = null;
    notifyListeners();
    try {
      final SessionState state = await _api.auth.me();
      _session = state;
      if (state.authenticated) {
        _stage = AuthStage.loggedIn;
      } else {
        // 已失效的本地 token 清掉，避免后续请求继续携带。
        if (_api.bearerToken != null) {
          _api.setBearerToken(null);
          _tokenId = null;
          await _settings.saveAuthToken(null);
        }
        _stage = AuthStage.loggedOut;
      }
    } on ApiException catch (error) {
      _session = SessionState.anonymous;
      _stage = error.isNetwork ? AuthStage.unreachable : AuthStage.loggedOut;
      _error = error.message;
    }
    notifyListeners();
  }

  /// 切后端地址：清掉旧服务器的设备 Token 并重探会话。
  Future<void> setBaseUrl(String value) async {
    _api.useBaseUrl(value);
    _api.setBearerToken(null);
    _tokenId = null;
    await _settings.saveApiBase(_api.baseUrl);
    await _settings.saveAuthToken(null);
    await refresh();
  }

  /// 用口令换取设备 Bearer Token 并建立会话。
  Future<bool> login(String username, String password) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final DeviceTokenCreated created = await _api.auth.issueToken(
        username,
        password,
        deviceName: _deviceLabel(),
      );
      _api.setBearerToken(created.token);
      _tokenId = created.id;
      await _settings.saveAuthToken(created.token, tokenId: created.id);
      _session = await _api.auth.me();
      _stage = AuthStage.loggedIn;
      return true;
    } on ApiException catch (error) {
      _api.setBearerToken(null);
      _tokenId = null;
      _error = error.message;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    final int? currentTokenId = _tokenId;
    try {
      await _api.auth.logout(tokenId: currentTokenId);
    } on ApiException catch (error) {
      _error = error.message;
    } finally {
      _api.setBearerToken(null);
      _tokenId = null;
      await _settings.saveAuthToken(null);
      _session = SessionState.anonymous;
      _stage = AuthStage.loggedOut;
      _busy = false;
      notifyListeners();
    }
  }

  void continueAsGuest() {
    if (!_session.readerPublic) return;
    _stage = AuthStage.loggedIn;
    _error = null;
    notifyListeners();
  }

  void onUnauthorized() {
    if (_stage == AuthStage.loggedOut) return;
    _api.setBearerToken(null);
    _tokenId = null;
    _session = SessionState.anonymous;
    _stage = AuthStage.loggedOut;
    _error = '登录已过期，请重新登录。';
    notifyListeners();
  }

  static String _deviceLabel() {
    if (kIsWeb) return 'FunRead Web';
    return 'FunRead ${defaultTargetPlatform.name}';
  }
}
