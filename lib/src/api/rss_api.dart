import '../models/models.dart';
import 'api_client.dart';

/// `/api/v1/rss/*` 订阅与文章阅读接口。
class RssApi {
  const RssApi(this._client);

  final ApiClient _client;

  Future<List<RssSourceItem>> listSources({
    String q = '',
    int limit = 50,
    int offset = 0,
  }) async {
    final Object? data = await _client.get(
      '/rss/sources',
      query: <String, dynamic>{
        'q': q.isEmpty ? null : q,
        'limit': limit,
        'offset': offset,
      },
    );
    return asList(asMap(data)['items'], RssSourceItem.fromJson);
  }

  Future<List<RssSubscription>> listSubscriptions() async {
    final Object? data = await _client.get('/rss/subscriptions');
    return asList(data, RssSubscription.fromJson);
  }

  Future<RssSubscription> subscribeFeed(String feedUrl, {String title = ''}) async {
    final Object? data = await _client.post(
      '/rss/subscriptions',
      body: <String, dynamic>{
        'kind': 'feed',
        'feed_url': feedUrl,
        'title': title,
      },
    );
    return RssSubscription.fromJson(asMap(data));
  }

  Future<RssSubscription> subscribeLegado(int urlId, {String title = ''}) async {
    final Object? data = await _client.post(
      '/rss/subscriptions',
      body: <String, dynamic>{
        'kind': 'legado',
        'url_id': urlId,
        'title': title,
      },
    );
    return RssSubscription.fromJson(asMap(data));
  }

  Future<void> unsubscribe(String subId) async {
    await _client.delete('/rss/subscriptions/$subId');
  }

  Future<List<RssCategory>> categories(String subId) async {
    final Object? data = await _client.get('/rss/subscriptions/$subId/categories');
    return asList(data, RssCategory.fromJson);
  }

  Future<RssArticlePage> articles(
    String subId, {
    String category = '',
    String nextUrl = '',
    int limit = 30,
  }) async {
    final Object? data = await _client.get(
      '/rss/subscriptions/$subId/articles',
      query: <String, dynamic>{
        'category': category.isEmpty ? null : category,
        'next_url': nextUrl.isEmpty ? null : nextUrl,
        'limit': limit,
      },
      receiveTimeout: const Duration(seconds: 60),
    );
    return RssArticlePage.fromJson(asMap(data));
  }

  Future<RssArticleDetail> articleDetail(
    String subId, {
    required String link,
    String title = '',
  }) async {
    final Object? data = await _client.get(
      '/rss/subscriptions/$subId/article',
      query: <String, dynamic>{'link': link, 'title': title},
      receiveTimeout: const Duration(seconds: 60),
    );
    return RssArticleDetail.fromJson(asMap(data));
  }

  Future<void> markRead(
    String subId,
    String articleKey, {
    bool read = true,
    String title = '',
    String link = '',
  }) async {
    await _client.put(
      '/rss/subscriptions/$subId/articles/$articleKey/read',
      body: <String, dynamic>{'read': read, 'title': title, 'link': link},
    );
  }

  Future<void> setFavorite(
    String subId,
    String articleKey, {
    required bool favorited,
    String title = '',
    String link = '',
  }) async {
    await _client.put(
      '/rss/subscriptions/$subId/articles/$articleKey/favorite',
      body: <String, dynamic>{
        'favorited': favorited,
        'title': title,
        'link': link,
      },
    );
  }
}
