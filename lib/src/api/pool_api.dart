import '../models/models.dart';
import 'api_client.dart';

/// `/api/v1/pool/*` 书源池管理、导入与单源调试接口（管理员账号）。
class PoolApi {
  const PoolApi(this._client);

  final ApiClient _client;

  Future<({List<PoolSource> items, int total})> listSources({
    String sourceType = 'book',
    String q = '',
    bool? enabled,
    int limit = 50,
    int offset = 0,
  }) async {
    final Object? data = await _client.get(
      '/pool',
      query: <String, dynamic>{
        'source_type': sourceType,
        'q': q.isEmpty ? null : q,
        'enabled': enabled,
        'limit': limit,
        'offset': offset,
      },
    );
    final JsonMap map = asMap(data);
    return (
      items: asList(map['items'], PoolSource.fromJson),
      total: map['total'] is int ? map['total'] as int : 0,
    );
  }

  Future<PoolSource> patchSource(
    String sourceType,
    int urlId, {
    bool? enabled,
    int? weight,
    bool resetFailures = false,
  }) async {
    final Object? data = await _client.patch(
      '/pool/$sourceType/$urlId',
      body: <String, dynamic>{
        'enabled': ?enabled,
        'weight': ?weight,
        'reset_failures': resetFailures,
      },
    );
    return PoolSource.fromJson(asMap(data));
  }

  Future<int> importSources(
    List<Map<String, dynamic>> sources, {
    String sourceType = 'book',
  }) async {
    final Object? data = await _client.post(
      '/pool/import',
      body: <String, dynamic>{
        'source_type': sourceType,
        'sources': sources,
      },
    );
    final Object? count = asMap(data)['imported'];
    return count is int ? count : sources.length;
  }

  Future<PoolDebugResult> debugSource({
    required int urlId,
    required String keyword,
  }) async {
    final Object? data = await _client.post(
      '/pool/debug',
      body: <String, dynamic>{'url_id': urlId, 'keyword': keyword},
      receiveTimeout: const Duration(seconds: 90),
    );
    return PoolDebugResult.fromJson(asMap(data));
  }

  Future<({JsonMap rules, String updatedAt})> getRules(
    String sourceType,
    int urlId,
  ) async {
    final Object? data = await _client.get('/pool/$sourceType/$urlId/rules');
    final JsonMap map = asMap(data);
    return (
      rules: asMap(map['rules']),
      updatedAt: map['updated_at'] is String ? map['updated_at'] as String : '',
    );
  }

  Future<({JsonMap rules, String updatedAt})> saveRules(
    String sourceType,
    int urlId, {
    required JsonMap rules,
    required String updatedAt,
  }) async {
    final Object? data = await _client.put(
      '/pool/$sourceType/$urlId/rules',
      body: <String, dynamic>{
        'rules': rules,
        'updated_at': updatedAt,
      },
    );
    final JsonMap map = asMap(data);
    return (
      rules: asMap(map['rules']),
      updatedAt: map['updated_at'] is String ? map['updated_at'] as String : '',
    );
  }
}
