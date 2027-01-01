import 'package:flutter/foundation.dart';

import 'json.dart';
import 'search.dart';

/// 批量章节抓取单章结果（`POST /api/v1/reader/chapters/batch`）。
@immutable
class BatchChapterItem {
  const BatchChapterItem({
    required this.index,
    required this.name,
    required this.url,
    this.title = '',
    this.text = '',
    this.error = '',
    this.appliedRuleIds = const <int>[],
  });

  factory BatchChapterItem.fromJson(JsonMap json) {
    final Object? rawIds = json['applied_rule_ids'];
    return BatchChapterItem(
      index: asInt(json['index']),
      name: asString(json['name']),
      url: asString(json['url']),
      title: asString(json['title']),
      text: asString(json['text']),
      error: asString(json['error']),
      appliedRuleIds: rawIds is List
          ? <int>[for (final Object? item in rawIds) asInt(item)]
          : const <int>[],
    );
  }

  final int index;
  final String name;
  final String url;
  final String title;
  final String text;
  final String error;
  final List<int> appliedRuleIds;

  bool get ok => error.isEmpty && text.isNotEmpty;
}

@immutable
class BatchChaptersPage {
  const BatchChaptersPage({
    required this.items,
    required this.ok,
    required this.failed,
  });

  factory BatchChaptersPage.fromJson(JsonMap json) {
    return BatchChaptersPage(
      items: asList(json['items'], BatchChapterItem.fromJson),
      ok: asInt(json['ok']),
      failed: asInt(json['failed']),
    );
  }

  final List<BatchChapterItem> items;
  final int ok;
  final int failed;
}

/// 发现书源项（`GET /api/v1/reader/explore/sources`）。
@immutable
class ExploreSource {
  const ExploreSource({
    required this.urlId,
    required this.name,
    this.kinds = const <String>[],
  });

  factory ExploreSource.fromJson(JsonMap json) {
    final Object? rawKinds = json['kinds'];
    return ExploreSource(
      urlId: asInt(json['url_id']),
      name: asString(json['name']),
      kinds: rawKinds is List
          ? <String>[for (final Object? item in rawKinds) asString(item)]
          : const <String>[],
    );
  }

  final int urlId;
  final String name;
  final List<String> kinds;
}

@immutable
class ExploreKind {
  const ExploreKind({required this.name, required this.url});

  factory ExploreKind.fromJson(JsonMap json) {
    return ExploreKind(
      name: asString(json['name']),
      url: asString(json['url']),
    );
  }

  final String name;
  final String url;
}

@immutable
class ExploreBooksPage {
  const ExploreBooksPage({
    required this.items,
    required this.total,
    required this.page,
  });

  factory ExploreBooksPage.fromJson(JsonMap json) {
    return ExploreBooksPage(
      items: asList(json['items'], SearchBook.fromJson),
      total: asInt(json['total']),
      page: asInt(json['page']),
    );
  }

  final List<SearchBook> items;
  final int total;
  final int page;
}

/// 书签（`GET/POST/PUT/DELETE /api/v1/bookmarks`）。
@immutable
class BookmarkItem {
  const BookmarkItem({
    required this.id,
    required this.bookKey,
    this.bookName = '',
    this.bookAuthor = '',
    this.chapterIndex = 0,
    this.chapterName = '',
    this.charOffset = 0,
    this.bookText = '',
    this.content = '',
    this.createdAt = '',
  });

  factory BookmarkItem.fromJson(JsonMap json) {
    return BookmarkItem(
      id: asInt(json['id']),
      bookKey: asString(json['book_key']),
      bookName: asString(json['book_name']),
      bookAuthor: asString(json['book_author']),
      chapterIndex: asInt(json['chapter_index']),
      chapterName: asString(json['chapter_name']),
      charOffset: asInt(json['char_offset']),
      bookText: asString(json['book_text']),
      content: asString(json['content']),
      createdAt: asString(json['created_at']),
    );
  }

  final int id;
  final String bookKey;
  final String bookName;
  final String bookAuthor;
  final int chapterIndex;
  final String chapterName;
  final int charOffset;
  final String bookText;
  final String content;
  final String createdAt;
}

/// 单本书累计阅读时长。
@immutable
class BookReadRecord {
  const BookReadRecord({
    required this.bookKey,
    required this.bookName,
    required this.durationMs,
    this.lastReadAt = '',
  });

  factory BookReadRecord.fromJson(JsonMap json) {
    return BookReadRecord(
      bookKey: asString(json['book_key']),
      bookName: asString(json['book_name']),
      durationMs: asInt(json['duration_ms']),
      lastReadAt: asString(json['last_read_at']),
    );
  }

  final String bookKey;
  final String bookName;
  final int durationMs;
  final String lastReadAt;
}

@immutable
class DailyHeatmapPoint {
  const DailyHeatmapPoint({required this.date, required this.durationMs});

  factory DailyHeatmapPoint.fromJson(JsonMap json) {
    return DailyHeatmapPoint(
      date: asString(json['date']),
      durationMs: asInt(json['duration_ms']),
    );
  }

  final String date;
  final int durationMs;
}

@immutable
class ReadRecordsSummary {
  const ReadRecordsSummary({
    required this.totalMs,
    required this.books,
    required this.dailyHeatmap,
  });

  factory ReadRecordsSummary.fromJson(JsonMap json) {
    return ReadRecordsSummary(
      totalMs: asInt(json['total_ms']),
      books: asList(json['books'], BookReadRecord.fromJson),
      dailyHeatmap: asList(json['daily_heatmap'], DailyHeatmapPoint.fromJson),
    );
  }

  final int totalMs;
  final List<BookReadRecord> books;
  final List<DailyHeatmapPoint> dailyHeatmap;
}

/// 替换净化规则（对齐 funread-android ReplaceRule）。
@immutable
class ReplaceRule {
  const ReplaceRule({
    this.id = 0,
    required this.name,
    this.group = '',
    required this.pattern,
    this.replacement = '',
    this.scope = '',
    this.excludeScope = '',
    this.scopeTitle = false,
    this.scopeContent = true,
    this.isEnabled = true,
    this.isRegex = true,
    this.orderIndex = 0,
    this.updatedAt = '',
  });

  factory ReplaceRule.fromJson(JsonMap json) {
    return ReplaceRule(
      id: asInt(json['id']),
      name: asString(json['name']),
      group: asString(json['group']),
      pattern: asString(json['pattern']),
      replacement: asString(json['replacement']),
      scope: asString(json['scope']),
      excludeScope: asString(json['exclude_scope']),
      scopeTitle: asBool(json['scope_title']),
      scopeContent: json['scope_content'] == null
          ? true
          : asBool(json['scope_content']),
      isEnabled:
          json['is_enabled'] == null ? true : asBool(json['is_enabled']),
      isRegex: json['is_regex'] == null ? true : asBool(json['is_regex']),
      orderIndex: asInt(json['order_index']),
      updatedAt: asString(json['updated_at']),
    );
  }

  final int id;
  final String name;
  final String group;
  final String pattern;
  final String replacement;
  final String scope;
  final String excludeScope;
  final bool scopeTitle;
  final bool scopeContent;
  final bool isEnabled;
  final bool isRegex;
  final int orderIndex;
  final String updatedAt;

  JsonMap toJson() => <String, dynamic>{
        'name': name,
        'group': group,
        'pattern': pattern,
        'replacement': replacement,
        'scope': scope,
        'exclude_scope': excludeScope,
        'scope_title': scopeTitle,
        'scope_content': scopeContent,
        'is_enabled': isEnabled,
        'is_regex': isRegex,
        'order_index': orderIndex,
      };

  ReplaceRule copyWith({
    int? id,
    String? name,
    String? group,
    String? pattern,
    String? replacement,
    String? scope,
    String? excludeScope,
    bool? scopeTitle,
    bool? scopeContent,
    bool? isEnabled,
    bool? isRegex,
    int? orderIndex,
  }) {
    return ReplaceRule(
      id: id ?? this.id,
      name: name ?? this.name,
      group: group ?? this.group,
      pattern: pattern ?? this.pattern,
      replacement: replacement ?? this.replacement,
      scope: scope ?? this.scope,
      excludeScope: excludeScope ?? this.excludeScope,
      scopeTitle: scopeTitle ?? this.scopeTitle,
      scopeContent: scopeContent ?? this.scopeContent,
      isEnabled: isEnabled ?? this.isEnabled,
      isRegex: isRegex ?? this.isRegex,
      orderIndex: orderIndex ?? this.orderIndex,
      updatedAt: updatedAt,
    );
  }
}

@immutable
class ReplaceRuleTestResult {
  const ReplaceRuleTestResult({
    required this.result,
    required this.matched,
    this.error = '',
  });

  factory ReplaceRuleTestResult.fromJson(JsonMap json) {
    return ReplaceRuleTestResult(
      result: asString(json['result']),
      matched: asBool(json['matched']),
      error: asString(json['error']),
    );
  }

  final String result;
  final bool matched;
  final String error;
}

/// 置顶发现频道。
@immutable
class ExplorePin {
  const ExplorePin({
    required this.id,
    required this.urlId,
    required this.sourceName,
    required this.kindName,
    required this.kindUrl,
    this.sortOrder = 0,
  });

  factory ExplorePin.fromJson(JsonMap json) {
    return ExplorePin(
      id: asInt(json['id']),
      urlId: asInt(json['url_id']),
      sourceName: asString(json['source_name']),
      kindName: asString(json['kind_name']),
      kindUrl: asString(json['kind_url']),
      sortOrder: asInt(json['sort_order']),
    );
  }

  final int id;
  final int urlId;
  final String sourceName;
  final String kindName;
  final String kindUrl;
  final int sortOrder;
}

/// RSS 订阅源 / 订阅项 / 文章模型。
@immutable
class RssSourceItem {
  const RssSourceItem({
    required this.urlId,
    required this.name,
    this.group = '',
    this.icon = '',
  });

  factory RssSourceItem.fromJson(JsonMap json) {
    return RssSourceItem(
      urlId: asInt(json['url_id']),
      name: asString(json['name']),
      group: asString(json['group']),
      icon: asString(json['icon']),
    );
  }

  final int urlId;
  final String name;
  final String group;
  final String icon;
}

@immutable
class RssSubscription {
  const RssSubscription({
    required this.subId,
    required this.kind,
    required this.urlId,
    required this.feedUrl,
    required this.title,
    this.icon = '',
    this.group = '',
    this.lastFetchedAt = '',
    this.lastError = '',
    this.readCount = 0,
  });

  factory RssSubscription.fromJson(JsonMap json) {
    return RssSubscription(
      subId: asString(json['sub_id']),
      kind: asString(json['kind']),
      urlId: asInt(json['url_id']),
      feedUrl: asString(json['feed_url']),
      title: asString(json['title']),
      icon: asString(json['icon']),
      group: asString(json['group']),
      lastFetchedAt: asString(json['last_fetched_at']),
      lastError: asString(json['last_error']),
      readCount: asInt(json['read_count']),
    );
  }

  final String subId;
  final String kind;
  final int urlId;
  final String feedUrl;
  final String title;
  final String icon;
  final String group;
  final String lastFetchedAt;
  final String lastError;
  final int readCount;
}

@immutable
class RssCategory {
  const RssCategory({required this.name, required this.url});

  factory RssCategory.fromJson(JsonMap json) {
    return RssCategory(name: asString(json['name']), url: asString(json['url']));
  }

  final String name;
  final String url;
}

@immutable
class RssArticle {
  const RssArticle({
    required this.articleKey,
    required this.title,
    required this.link,
    this.pubDate = '',
    this.description = '',
    this.image = '',
    this.read = false,
    this.favorited = false,
    this.variables = const <String, String>{},
  });

  factory RssArticle.fromJson(JsonMap json) {
    return RssArticle(
      articleKey: asString(json['article_key']),
      title: asString(json['title']),
      link: asString(json['link']),
      pubDate: asString(json['pub_date']),
      description: asString(json['description']),
      image: asString(json['image']),
      read: asBool(json['read']),
      favorited: asBool(json['favorited']),
      variables: asStringMap(json['variables']),
    );
  }

  final String articleKey;
  final String title;
  final String link;
  final String pubDate;
  final String description;
  final String image;
  final bool read;
  final bool favorited;
  final Map<String, String> variables;
}

@immutable
class RssArticlePage {
  const RssArticlePage({
    required this.items,
    required this.nextUrl,
    required this.category,
    required this.hasContent,
  });

  factory RssArticlePage.fromJson(JsonMap json) {
    return RssArticlePage(
      items: asList(json['items'], RssArticle.fromJson),
      nextUrl: asString(json['next_url']),
      category: asString(json['category']),
      hasContent: asBool(json['has_content']),
    );
  }

  final List<RssArticle> items;
  final String nextUrl;
  final String category;
  final bool hasContent;
}

@immutable
class RssArticleDetail {
  const RssArticleDetail({
    required this.articleKey,
    required this.title,
    required this.link,
    this.pubDate = '',
    this.description = '',
    this.contentHtml = '',
    this.favorited = false,
  });

  factory RssArticleDetail.fromJson(JsonMap json) {
    return RssArticleDetail(
      articleKey: asString(json['article_key']),
      title: asString(json['title']),
      link: asString(json['link']),
      pubDate: asString(json['pub_date']),
      description: asString(json['description']),
      contentHtml: asString(json['content_html']),
      favorited: asBool(json['favorited']),
    );
  }

  final String articleKey;
  final String title;
  final String link;
  final String pubDate;
  final String description;
  final String contentHtml;
  final bool favorited;
}

/// 书源管理与调试模型（`/api/v1/pool/*`）。
@immutable
class PoolSource {
  const PoolSource({
    required this.sourceType,
    required this.urlId,
    required this.name,
    required this.enabled,
    required this.weight,
    this.hasExplore = false,
    this.needsJs = false,
    this.failCount = 0,
    this.sourceUrl = '',
    this.domain = '',
    this.lastError = '',
  });

  factory PoolSource.fromJson(JsonMap json) {
    return PoolSource(
      sourceType: asString(json['source_type']),
      urlId: asInt(json['url_id']),
      name: asString(json['name']),
      enabled: asBool(json['enabled']),
      weight: asInt(json['weight']),
      hasExplore: asBool(json['has_explore']),
      needsJs: asBool(json['needs_js']),
      failCount: asInt(json['fail_count']),
      sourceUrl: asString(json['source_url']),
      domain: asString(json['domain']),
      lastError: asString(json['last_error']),
    );
  }

  final String sourceType;
  final int urlId;
  final String name;
  final bool enabled;
  final int weight;
  final bool hasExplore;
  final bool needsJs;
  final int failCount;
  final String sourceUrl;
  final String domain;
  final String lastError;
}

@immutable
class PoolDebugStep {
  const PoolDebugStep({
    required this.stage,
    required this.ok,
    required this.elapsedMs,
    this.summary = '',
    this.error = '',
  });

  factory PoolDebugStep.fromJson(JsonMap json) {
    return PoolDebugStep(
      stage: asString(json['stage']),
      ok: asBool(json['ok']),
      elapsedMs: asInt(json['elapsed_ms']),
      summary: asString(json['summary']),
      error: asString(json['error']),
    );
  }

  final String stage;
  final bool ok;
  final int elapsedMs;
  final String summary;
  final String error;
}

@immutable
class PoolDebugResult {
  const PoolDebugResult({
    required this.urlId,
    required this.keyword,
    required this.ok,
    required this.steps,
  });

  factory PoolDebugResult.fromJson(JsonMap json) {
    return PoolDebugResult(
      urlId: asInt(json['url_id']),
      keyword: asString(json['keyword']),
      ok: asBool(json['ok']),
      steps: asList(json['steps'], PoolDebugStep.fromJson),
    );
  }

  final int urlId;
  final String keyword;
  final bool ok;
  final List<PoolDebugStep> steps;
}
