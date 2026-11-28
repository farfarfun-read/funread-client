import 'package:dio/dio.dart';

import 'api_client.dart';
import 'auth_api.dart';
import 'reader_api.dart';
import 'shelf_api.dart';

export 'api_client.dart';
export 'api_exception.dart';
export 'auth_api.dart';
export 'reader_api.dart';
export 'shelf_api.dart';

/// 界面依赖的唯一 API 入口，按后端 router 分组（auth / shelf / reader）。
class FunreadApi {
  FunreadApi({String? baseUrl, Dio? dio, String? bearerToken})
      : this.fromClient(
          ApiClient(
            baseUrl: baseUrl,
            dio: dio,
            bearerToken: bearerToken,
          ),
        );

  FunreadApi.fromClient(this.client)
      : auth = AuthApi(client),
        shelf = ShelfApi(client),
        reader = ReaderApi(client);

  final ApiClient client;
  final AuthApi auth;
  final ShelfApi shelf;
  final ReaderApi reader;

  String get baseUrl => client.baseUrl;

  String? get bearerToken => client.bearerToken;

  void useBaseUrl(String value) => client.useBaseUrl(value);

  void setBearerToken(String? token) => client.setBearerToken(token);
}
