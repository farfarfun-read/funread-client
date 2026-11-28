import '../models/json.dart';
import '../models/models.dart';
import 'api_client.dart';

/// 签发设备 Token 的出参（`POST /api/v1/auth/tokens/issue`）。
class DeviceTokenCreated {
  const DeviceTokenCreated({
    required this.id,
    required this.token,
    this.deviceName = '',
    this.createdAt = '',
    this.lastSeenAt = '',
  });

  final int id;
  final String token;
  final String deviceName;
  final String createdAt;
  final String lastSeenAt;

  factory DeviceTokenCreated.fromJson(Map<String, dynamic> json) {
    return DeviceTokenCreated(
      id: asInt(json['id']),
      token: asString(json['token']),
      deviceName: asString(json['device_name']),
      createdAt: asString(json['created_at']),
      lastSeenAt: asString(json['last_seen_at']),
    );
  }
}

/// `/api/v1/auth/*`。
class AuthApi {
  const AuthApi(this._client);

  final ApiClient _client;

  /// 当前会话。**不会抛 401** —— 未登录也返回 200，由 `authenticated` 字段表达。
  Future<SessionState> me() async {
    final Object? data = await _client.get('/auth/me');
    return SessionState.fromJson(asMap(data));
  }

  /// 首次运行探针：没有任何账号时 `bootstrap` 为真，注册表单不需要邀请码。
  Future<AccountSummary> accounts() async {
    final Object? data = await _client.get('/auth/accounts');
    return AccountSummary.fromJson(asMap(data));
  }

  /// 用账号口令直接换取设备 Bearer Token（`POST /api/v1/auth/tokens/issue`）。
  ///
  /// 原生端与 Web 端统一走设备 Token，无需 session cookie。
  Future<DeviceTokenCreated> issueToken(
    String username,
    String password, {
    String deviceName = 'FunRead Client',
  }) async {
    final Object? data = await _client.post(
      '/auth/tokens/issue',
      body: <String, dynamic>{
        'username': username,
        'password': password,
        'device_name': deviceName,
      },
    );
    return DeviceTokenCreated.fromJson(asMap(data));
  }

  /// 吊销指定设备 Token（`DELETE /api/v1/auth/tokens/{token_id}`）。
  Future<void> revokeToken(int tokenId) async {
    await _client.delete('/auth/tokens/$tokenId');
  }

  /// 兼容传统会话登录接口（`POST /api/v1/auth/login`）。
  Future<SessionState> login(String username, String password) async {
    final Object? data = await _client.post(
      '/auth/login',
      body: <String, dynamic>{'username': username, 'password': password},
    );
    return SessionState.fromJson(asMap(data));
  }

  /// 注册。首次运行（零账号）传空串邀请码即可。
  Future<SessionState> register(
    String username,
    String password, {
    String code = '',
  }) async {
    final Object? data = await _client.post(
      '/auth/register',
      body: <String, dynamic>{
        'username': username,
        'password': password,
        'code': code,
      },
    );
    return SessionState.fromJson(asMap(data));
  }

  /// 登出：若持有设备 Token ID 则优先吊销该设备凭据，否则调用 `/auth/logout`；
  /// 无论服务端是否可达，finally 一律清除本地内存中的 Bearer Token。
  Future<void> logout({int? tokenId}) async {
    try {
      if (tokenId != null) {
        await revokeToken(tokenId);
      } else {
        await _client.post('/auth/logout');
      }
    } finally {
      _client.setBearerToken(null);
    }
  }
}
