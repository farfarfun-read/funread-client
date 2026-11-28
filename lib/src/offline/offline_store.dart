import 'dart:convert';

import '../models/models.dart';
import 'offline_models.dart';
import 'offline_store_stub.dart'
    if (dart.library.io) 'offline_store_io.dart'
    if (dart.library.js_interop) 'offline_store_web.dart' as platform;

export 'offline_models.dart';

/// 单本小说本地离线存储抽象：
/// 原生端（Android/iOS/Windows/macOS/Linux）落本地应用支持目录，
/// Web 端落浏览器 IndexedDB，测试环境用 [MemoryOfflineBookStore]。
abstract class OfflineBookStore {
  Future<void> saveBookMeta(OfflineBookMeta meta);
  Future<OfflineBookMeta?> loadBookMeta(String bookKey);

  Future<void> saveToc(String bookKey, List<Chapter> chapters);
  Future<List<Chapter>?> loadToc(String bookKey);

  Future<void> saveChapter(String bookKey, OfflineChapter chapter);
  Future<void> saveChapters(String bookKey, List<OfflineChapter> chapters);
  Future<OfflineChapter?> loadChapter(String bookKey, int chapterIndex);
  Future<Set<int>> cachedChapterIndexes(String bookKey);

  Future<List<OfflineBookSummary>> listBooks();
  Future<void> clearBook(String bookKey);
  Future<void> clearAll();
}

/// 按运行平台创建默认本地离线存储实现。
OfflineBookStore createOfflineBookStore() => platform.createPlatformOfflineStore();

/// 纯内存实现：用于单元测试、widget 测试以及不支持持久化的兜底环境。
class MemoryOfflineBookStore implements OfflineBookStore {
  final Map<String, OfflineBookMeta> _metas = <String, OfflineBookMeta>{};
  final Map<String, List<Chapter>> _tocs = <String, List<Chapter>>{};
  final Map<String, Map<int, OfflineChapter>> _chapters =
      <String, Map<int, OfflineChapter>>{};

  @override
  Future<void> saveBookMeta(OfflineBookMeta meta) async {
    _metas[meta.bookKey] = meta;
  }

  @override
  Future<OfflineBookMeta?> loadBookMeta(String bookKey) async => _metas[bookKey];

  @override
  Future<void> saveToc(String bookKey, List<Chapter> chapters) async {
    _tocs[bookKey] = List<Chapter>.unmodifiable(chapters);
  }

  @override
  Future<List<Chapter>?> loadToc(String bookKey) async => _tocs[bookKey];

  @override
  Future<void> saveChapter(String bookKey, OfflineChapter chapter) async {
    (_chapters[bookKey] ??= <int, OfflineChapter>{})[chapter.index] = chapter;
  }

  @override
  Future<void> saveChapters(
    String bookKey,
    List<OfflineChapter> chapters,
  ) async {
    final Map<int, OfflineChapter> map =
        _chapters[bookKey] ??= <int, OfflineChapter>{};
    for (final OfflineChapter chapter in chapters) {
      map[chapter.index] = chapter;
    }
  }

  @override
  Future<OfflineChapter?> loadChapter(String bookKey, int chapterIndex) async {
    return _chapters[bookKey]?[chapterIndex];
  }

  @override
  Future<Set<int>> cachedChapterIndexes(String bookKey) async {
    final Map<int, OfflineChapter>? map = _chapters[bookKey];
    if (map == null) return <int>{};
    return Set<int>.of(map.keys);
  }

  @override
  Future<List<OfflineBookSummary>> listBooks() async {
    final Set<String> keys = <String>{..._metas.keys, ..._chapters.keys};
    final List<OfflineBookSummary> items = <OfflineBookSummary>[];
    for (final String key in keys) {
      final Map<int, OfflineChapter> map =
          _chapters[key] ?? const <int, OfflineChapter>{};
      int bytes = 0;
      for (final OfflineChapter chapter in map.values) {
        bytes += utf8.encode(chapter.text).length;
      }
      final OfflineBookMeta meta = _metas[key] ??
          OfflineBookMeta(
            bookKey: key,
            name: key,
            totalChapters: _tocs[key]?.length ?? map.length,
          );
      items.add(
        OfflineBookSummary(
          meta: meta,
          cachedCount: map.length,
          bytes: bytes,
        ),
      );
    }
    items.sort((OfflineBookSummary a, OfflineBookSummary b) =>
        b.meta.updatedAtMs.compareTo(a.meta.updatedAtMs));
    return items;
  }

  @override
  Future<void> clearBook(String bookKey) async {
    _metas.remove(bookKey);
    _tocs.remove(bookKey);
    _chapters.remove(bookKey);
  }

  @override
  Future<void> clearAll() async {
    _metas.clear();
    _tocs.clear();
    _chapters.clear();
  }
}
