import 'package:dio/dio.dart';

import 'api_client.dart';
import 'auth_api.dart';
import 'client_features_api.dart';
import 'pool_api.dart';
import 'reader_api.dart';
import 'rss_api.dart';
import 'shelf_api.dart';

export 'api_client.dart';
export 'api_exception.dart';
export 'auth_api.dart';
export 'client_features_api.dart';
export 'pool_api.dart';
export 'reader_api.dart';
export 'rss_api.dart';
export 'shelf_api.dart';

/// 后端 API 聚合入口：所有页面和控制器只持有这一份实例。
class FunreadApi {
  FunreadApi({String? baseUrl, Dio? dio, String? bearerToken})
      : client = ApiClient(baseUrl: baseUrl, dio: dio, bearerToken: bearerToken) {
    auth = AuthApi(client);
    reader = ReaderApi(client);
    shelf = ShelfApi(client);
    features = ClientFeaturesApi(client);
    rss = RssApi(client);
    pool = PoolApi(client);
  }

  final ApiClient client;
  late final AuthApi auth;
  late final ReaderApi reader;
  late final ShelfApi shelf;
  late final ClientFeaturesApi features;
  late final RssApi rss;
  late final PoolApi pool;

  String get baseUrl => client.baseUrl;
  String? get bearerToken => client.bearerToken;

  void setBearerToken(String? token) => client.setBearerToken(token);

  void useBaseUrl(String value) => client.useBaseUrl(value);
}
