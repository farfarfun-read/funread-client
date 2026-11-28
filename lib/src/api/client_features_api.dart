import '../models/models.dart';
import 'api_client.dart';

/// `/api/v1/bookmarks`, `/read-records`, `/replace-rules`, `/explore/pins`,
/// `/home/layout`, `/user/preferences`.
class ClientFeaturesApi {
  const ClientFeaturesApi(this._client);

  final ApiClient _client;

  // Bookmarks
  Future<List<BookmarkItem>> listBookmarks({String? bookKey, String? q}) async {
    final Object? data = await _client.get(
      '/bookmarks',
      query: <String, dynamic>{
        'book_key': bookKey,
        'q': (q == null || q.isEmpty) ? null : q,
      },
    );
    return asList(data, BookmarkItem.fromJson);
  }

  Future<BookmarkItem> createBookmark({
    required String bookKey,
    required String bookName,
    String bookAuthor = '',
    required int chapterIndex,
    required String chapterName,
    int charOffset = 0,
    String bookText = '',
    String content = '',
  }) async {
    final Object? data = await _client.post(
      '/bookmarks',
      body: <String, dynamic>{
        'book_key': bookKey,
        'book_name': bookName,
        'book_author': bookAuthor,
        'chapter_index': chapterIndex,
        'chapter_name': chapterName,
        'char_offset': charOffset,
        'book_text': bookText,
        'content': content,
      },
    );
    return BookmarkItem.fromJson(asMap(data));
  }

  Future<BookmarkItem> updateBookmark(
    int id, {
    String? bookText,
    String? content,
  }) async {
    final Object? data = await _client.put(
      '/bookmarks/$id',
      body: <String, dynamic>{
        if (bookText != null) 'book_text': bookText,
        if (content != null) 'content': content,
      },
    );
    return BookmarkItem.fromJson(asMap(data));
  }

  Future<void> deleteBookmark(int id) async {
    await _client.delete('/bookmarks/$id');
  }

  // Read records & heatmap
  Future<void> recordReadHeartbeat({
    required String bookKey,
    required String bookName,
    required int deltaMs,
    String? readDate,
  }) async {
    await _client.post(
      '/read-records/heartbeat',
      body: <String, dynamic>{
        'book_key': bookKey,
        'book_name': bookName,
        'delta_ms': deltaMs,
        if (readDate != null) 'read_date': readDate,
      },
    );
  }

  Future<ReadRecordsSummary> listReadRecords({String? month}) async {
    final Object? data = await _client.get(
      '/read-records',
      query: <String, dynamic>{'month': month},
    );
    return ReadRecordsSummary.fromJson(asMap(data));
  }

  Future<void> deleteReadRecord(String bookKey) async {
    await _client.delete('/read-records/$bookKey');
  }

  // Replace rules
  Future<List<ReplaceRule>> listReplaceRules({String? group}) async {
    final Object? data = await _client.get(
      '/replace-rules',
      query: <String, dynamic>{'group': group},
    );
    return asList(data, ReplaceRule.fromJson);
  }

  Future<ReplaceRule> createReplaceRule(ReplaceRule rule) async {
    final Object? data = await _client.post(
      '/replace-rules',
      body: rule.toJson(),
    );
    return ReplaceRule.fromJson(asMap(data));
  }

  Future<ReplaceRule> updateReplaceRule(int id, ReplaceRule rule) async {
    final Object? data = await _client.put(
      '/replace-rules/$id',
      body: rule.toJson(),
    );
    return ReplaceRule.fromJson(asMap(data));
  }

  Future<void> deleteReplaceRule(int id) async {
    await _client.delete('/replace-rules/$id');
  }

  Future<ReplaceRuleTestResult> testReplaceRule({
    required String text,
    required String pattern,
    String replacement = '',
    bool isRegex = true,
  }) async {
    final Object? data = await _client.post(
      '/replace-rules/test',
      body: <String, dynamic>{
        'text': text,
        'pattern': pattern,
        'replacement': replacement,
        'is_regex': isRegex,
      },
    );
    return ReplaceRuleTestResult.fromJson(asMap(data));
  }

  // Explore pins
  Future<List<ExplorePin>> listExplorePins() async {
    final Object? data = await _client.get('/explore/pins');
    return asList(data, ExplorePin.fromJson);
  }

  Future<ExplorePin> createExplorePin({
    required int urlId,
    required String sourceName,
    required String kindName,
    required String kindUrl,
  }) async {
    final Object? data = await _client.post(
      '/explore/pins',
      body: <String, dynamic>{
        'url_id': urlId,
        'source_name': sourceName,
        'kind_name': kindName,
        'kind_url': kindUrl,
      },
    );
    return ExplorePin.fromJson(asMap(data));
  }

  Future<void> deleteExplorePin(int id) async {
    await _client.delete('/explore/pins/$id');
  }

  // Cloud preferences & home layout
  Future<JsonMap> getPreferences() async {
    final Object? data = await _client.get('/user/preferences');
    return asMap(asMap(data)['data']);
  }

  Future<JsonMap> savePreferences(JsonMap payload) async {
    final Object? data = await _client.put(
      '/user/preferences',
      body: <String, dynamic>{'data': payload},
    );
    return asMap(asMap(data)['data']);
  }

  Future<JsonMap> getHomeLayout() async {
    final Object? data = await _client.get('/home/layout');
    return asMap(asMap(data)['data']);
  }

  Future<JsonMap> saveHomeLayout(JsonMap payload) async {
    final Object? data = await _client.put(
      '/home/layout',
      body: <String, dynamic>{'data': payload},
    );
    return asMap(asMap(data)['data']);
  }
}
