import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'api_exception.dart';

/// 所有 HTTP 细节收口在这里：基址拼接、Bearer 设备 Token 凭证、超时、错误翻译。
///
/// 上面的 `AuthApi` / `ShelfApi` / `ReaderApi` 只负责「哪个路径、什么形状」，
/// 不碰 dio。凭证统一走 `Authorization: Bearer <token>`（与后端 `POST /auth/tokens/issue`
/// 契约一致），跨原生与 Web 平台无需 cookie jar。
class ApiClient {
  ApiClient({String? baseUrl, Dio? dio, String? bearerToken})
      : _dio = dio ?? Dio(),
        _baseUrl = _normalize(baseUrl ?? AppConfig.defaultApiBase) {
    _dio.options
      ..baseUrl = _endpoint(_baseUrl)
      ..connectTimeout = const Duration(seconds: 8)
      ..receiveTimeout = const Duration(seconds: 30)
      ..sendTimeout = const Duration(seconds: 30)
      ..headers = <String, dynamic>{'Accept': 'application/json'}
      ..responseType = ResponseType.json
      ..validateStatus = ((int? status) => status != null && status < 500);
    if (bearerToken != null && bearerToken.isNotEmpty) {
      setBearerToken(bearerToken);
    }
  }

  final Dio _dio;
  String _baseUrl;
  String? _bearerToken;

  /// 当前后端地址（不含 `/api/v1`）。空串 = 同源（只在 web 上有意义）。
  String get baseUrl => _baseUrl;

  /// 当前设备 Bearer Token；为空表示未携带设备凭据。
  String? get bearerToken => _bearerToken;

  /// 写入或清空 Bearer Token，立即作用于后续全部请求。
  void setBearerToken(String? token) {
    final String trimmed = token?.trim() ?? '';
    if (trimmed.isEmpty) {
      _bearerToken = null;
      _dio.options.headers.remove('Authorization');
    } else {
      _bearerToken = trimmed;
      _dio.options.headers['Authorization'] = 'Bearer $trimmed';
    }
  }

  /// 切后端。地址是用户可改的（自托管没有「官方服务器」），
  /// 改完之后原来的会话多半不再适用，所以调用方要跟着重新探一次 `/auth/me`。
  void useBaseUrl(String value) {
    _baseUrl = _normalize(value);
    _dio.options.baseUrl = _endpoint(_baseUrl);
  }

  static String _normalize(String value) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) return kIsWeb ? '' : AppConfig.nativeDefaultApiBase;
    String cleaned = trimmed;
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (cleaned.endsWith(AppConfig.apiPrefix)) {
      cleaned = cleaned.substring(0, cleaned.length - AppConfig.apiPrefix.length);
    }
    if (cleaned.isEmpty) return kIsWeb ? '' : AppConfig.nativeDefaultApiBase;
    if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
      cleaned = 'http://$cleaned';
    }
    return cleaned;
  }

  static String _endpoint(String base) => '$base${AppConfig.apiPrefix}';

  Future<Object?> get(
    String path, {
    Map<String, dynamic>? query,
    Duration? receiveTimeout,
  }) {
    return _send(path, method: 'GET', query: query, receiveTimeout: receiveTimeout);
  }

  Future<Object?> post(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    Duration? receiveTimeout,
  }) {
    return _send(
      path,
      method: 'POST',
      body: body,
      query: query,
      receiveTimeout: receiveTimeout,
    );
  }

  Future<Object?> put(String path, {Object? body}) {
    return _send(path, method: 'PUT', body: body);
  }

  Future<Object?> patch(String path, {Object? body}) {
    return _send(path, method: 'PATCH', body: body);
  }

  Future<Object?> delete(String path, {Map<String, dynamic>? query}) {
    return _send(path, method: 'DELETE', query: query);
  }

  Future<Object?> _send(
    String path, {
    required String method,
    Object? body,
    Map<String, dynamic>? query,
    Duration? receiveTimeout,
  }) async {
    Response<dynamic> response;
    try {
      response = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: _clean(query),
        options: Options(method: method, receiveTimeout: receiveTimeout),
      );
    } on DioException catch (error) {
      throw _translate(error);
    }

    final int status = response.statusCode ?? 0;
    if (status >= 400) throw _fromStatus(status, response.data);
    if (status == 204) return null;
    return response.data;
  }

  /// 丢掉 `null` 的查询参数，**但保留空串**（如 `GET /shelf?group=` 表示未分组）。
  static Map<String, dynamic>? _clean(Map<String, dynamic>? query) {
    if (query == null) return null;
    final Map<String, dynamic> cleaned = <String, dynamic>{};
    for (final MapEntry<String, dynamic> entry in query.entries) {
      if (entry.value != null) cleaned[entry.key] = entry.value;
    }
    return cleaned;
  }

  ApiException _translate(DioException error) {
    final Response<dynamic>? response = error.response;
    if (response != null) {
      return _fromStatus(response.statusCode ?? 0, response.data);
    }
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return ApiException(
          '连接 ${_display()} 超时。确认服务在跑、端口没被防火墙挡住。',
          isNetwork: true,
        );
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(
          '服务器没有在预期时间内响应。聚合搜索本来就慢，但这一次超过了上限。',
          isNetwork: true,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          '连不上 ${_display()}。检查地址是否正确、设备和服务端是否在同一网络。',
          isNetwork: true,
        );
      case DioExceptionType.badCertificate:
        return const ApiException('服务器证书不被信任。', isNetwork: true);
      case DioExceptionType.cancel:
        return const ApiException('请求已取消。');
      case DioExceptionType.badResponse:
        return const ApiException('服务器返回了无法解析的响应。');
      case DioExceptionType.unknown:
        return ApiException(
          '请求失败：${error.message ?? '未知错误'}',
          isNetwork: true,
        );
    }
  }

  String _display() => _baseUrl.isEmpty ? '当前站点' : _baseUrl;

  static ApiException _fromStatus(int status, Object? data) {
    final String detail = _detailOf(data) ?? '请求失败（HTTP $status）';
    if (status == 401) return UnauthorizedException(detail);
    if (status == 403) return ForbiddenException(detail);
    return ApiException(detail, statusCode: status);
  }

  static String? _detailOf(Object? data) {
    if (data is Map) {
      final Object? detail = data['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty) {
        final List<String> parts = <String>[];
        for (final Object? item in detail) {
          if (item is Map) {
            final Object? loc = item['loc'];
            final String field = loc is List && loc.isNotEmpty ? '${loc.last}' : '';
            final String msg = '${item['msg'] ?? ''}';
            parts.add(field.isEmpty ? msg : '$field: $msg');
          } else {
            parts.add('$item');
          }
        }
        return parts.join('；');
      }
    }
    if (data is String && data.isNotEmpty) return data;
    return null;
  }
}
