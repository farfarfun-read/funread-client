import 'package:flutter/foundation.dart';

import '../models/json.dart';

/// 本地单本离线缓存的书籍元信息。
@immutable
class OfflineBookMeta {
  const OfflineBookMeta({
    required this.bookKey,
    required this.name,
    this.author = '',
    this.coverUrl = '',
    this.urlId = 0,
    this.bookUrl = '',
    this.totalChapters = 0,
    this.updatedAtMs = 0,
  });

  final String bookKey;
  final String name;
  final String author;
  final String coverUrl;
  final int urlId;
  final String bookUrl;
  final int totalChapters;
  final int updatedAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'book_key': bookKey,
        'name': name,
        'author': author,
        'cover_url': coverUrl,
        'url_id': urlId,
        'book_url': bookUrl,
        'total_chapters': totalChapters,
        'updated_at_ms': updatedAtMs,
      };

  factory OfflineBookMeta.fromJson(JsonMap json) {
    return OfflineBookMeta(
      bookKey: asString(json['book_key']),
      name: asString(json['name']),
      author: asString(json['author']),
      coverUrl: asString(json['cover_url']),
      urlId: asInt(json['url_id']),
      bookUrl: asString(json['book_url']),
      totalChapters: asInt(json['total_chapters']),
      updatedAtMs: asInt(json['updated_at_ms']),
    );
  }
}

/// 本地单本离线缓存的单章正文。
@immutable
class OfflineChapter {
  const OfflineChapter({
    required this.index,
    required this.title,
    required this.text,
    this.url = '',
    this.cachedAtMs = 0,
  });

  final int index;
  final String title;
  final String text;
  final String url;
  final int cachedAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'index': index,
        'title': title,
        'text': text,
        'url': url,
        'cached_at_ms': cachedAtMs,
      };

  factory OfflineChapter.fromJson(JsonMap json) {
    return OfflineChapter(
      index: asInt(json['index']),
      title: asString(json['title']),
      text: asString(json['text']),
      url: asString(json['url']),
      cachedAtMs: asInt(json['cached_at_ms']),
    );
  }
}

/// 存储管理页与书籍详情页使用的单本离线统计摘要。
@immutable
class OfflineBookSummary {
  const OfflineBookSummary({
    required this.meta,
    required this.cachedCount,
    required this.bytes,
  });

  final OfflineBookMeta meta;
  final int cachedCount;
  final int bytes;

  String get formattedSize {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

/// 单本书正在运行的离线缓存任务进度。
@immutable
class OfflineDownloadJob {
  const OfflineDownloadJob({
    required this.bookKey,
    required this.total,
    required this.done,
    required this.failed,
    required this.running,
    this.cancelled = false,
    this.lastError = '',
  });

  final String bookKey;
  final int total;
  final int done;
  final int failed;
  final bool running;
  final bool cancelled;
  final String lastError;

  double get progress => total <= 0 ? 0 : (done + failed) / total;
}
