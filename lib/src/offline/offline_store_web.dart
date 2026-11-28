import 'dart:convert';

import 'package:idb_shim/idb_browser.dart';

import '../models/models.dart';
import 'offline_store.dart';

OfflineBookStore createPlatformOfflineStore() => WebOfflineBookStore();

/// Web 端单本小说离线缓存引擎，基于 IndexedDB（大容量本地持久化）。
class WebOfflineBookStore implements OfflineBookStore {
  static const String _dbName = 'funread_offline_v1';
  static const String _booksStore = 'books';
  static const String _tocsStore = 'tocs';
  static const String _chaptersStore = 'chapters';

  Future<Database>? _dbFuture;

  Future<Database> _open() {
    return _dbFuture ??= idbFactoryBrowser.open(
      _dbName,
      version: 1,
      onUpgradeNeeded: (VersionChangeEvent event) {
        final Database db = event.database;
        if (!db.objectStoreNames.contains(_booksStore)) {
          db.createObjectStore(_booksStore);
        }
        if (!db.objectStoreNames.contains(_tocsStore)) {
          db.createObjectStore(_tocsStore);
        }
        if (!db.objectStoreNames.contains(_chaptersStore)) {
          db.createObjectStore(_chaptersStore);
        }
      },
    );
  }

  String _chapterKey(String bookKey, int index) => '$bookKey::$index';

  @override
  Future<void> saveBookMeta(OfflineBookMeta meta) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_booksStore, idbModeReadWrite);
    await tx.objectStore(_booksStore).put(jsonEncode(meta.toJson()), meta.bookKey);
    await tx.completed;
  }

  @override
  Future<OfflineBookMeta?> loadBookMeta(String bookKey) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_booksStore, idbModeReadOnly);
    final Object? raw = await tx.objectStore(_booksStore).getObject(bookKey);
    await tx.completed;
    if (raw is! String) return null;
    try {
      return OfflineBookMeta.fromJson(asMap(jsonDecode(raw)));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveToc(String bookKey, List<Chapter> chapters) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_tocsStore, idbModeReadWrite);
    final List<Map<String, dynamic>> data = <Map<String, dynamic>>[
      for (final Chapter chapter in chapters) chapter.toJson(),
    ];
    await tx.objectStore(_tocsStore).put(jsonEncode(data), bookKey);
    await tx.completed;
  }

  @override
  Future<List<Chapter>?> loadToc(String bookKey) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_tocsStore, idbModeReadOnly);
    final Object? raw = await tx.objectStore(_tocsStore).getObject(bookKey);
    await tx.completed;
    if (raw is! String) return null;
    try {
      return asList(jsonDecode(raw), Chapter.fromJson);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveChapter(String bookKey, OfflineChapter chapter) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_chaptersStore, idbModeReadWrite);
    await tx
        .objectStore(_chaptersStore)
        .put(jsonEncode(chapter.toJson()), _chapterKey(bookKey, chapter.index));
    await tx.completed;
  }

  @override
  Future<void> saveChapters(
    String bookKey,
    List<OfflineChapter> chapters,
  ) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_chaptersStore, idbModeReadWrite);
    final ObjectStore store = tx.objectStore(_chaptersStore);
    for (final OfflineChapter chapter in chapters) {
      await store.put(
        jsonEncode(chapter.toJson()),
        _chapterKey(bookKey, chapter.index),
      );
    }
    await tx.completed;
  }

  @override
  Future<OfflineChapter?> loadChapter(String bookKey, int chapterIndex) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_chaptersStore, idbModeReadOnly);
    final Object? raw = await tx
        .objectStore(_chaptersStore)
        .getObject(_chapterKey(bookKey, chapterIndex));
    await tx.completed;
    if (raw is! String) return null;
    try {
      return OfflineChapter.fromJson(asMap(jsonDecode(raw)));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<int>> cachedChapterIndexes(String bookKey) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(_chaptersStore, idbModeReadOnly);
    final List<Object> keys = await tx.objectStore(_chaptersStore).getAllKeys();
    await tx.completed;
    final String prefix = '$bookKey::';
    final Set<int> result = <int>{};
    for (final Object key in keys) {
      if (key is String && key.startsWith(prefix)) {
        final int? idx = int.tryParse(key.substring(prefix.length));
        if (idx != null) result.add(idx);
      }
    }
    return result;
  }

  @override
  Future<List<OfflineBookSummary>> listBooks() async {
    final Database db = await _open();
    final Transaction tx = db.transaction(
      <String>[_booksStore, _chaptersStore],
      idbModeReadOnly,
    );
    final Map<String, OfflineBookMeta> metas = <String, OfflineBookMeta>{};
    await for (final CursorWithValue cursor
        in tx.objectStore(_booksStore).openCursor(autoAdvance: true)) {
      if (cursor.key is String && cursor.value is String) {
        try {
          metas[cursor.key as String] = OfflineBookMeta.fromJson(
            asMap(jsonDecode(cursor.value as String)),
          );
        } catch (_) {}
      }
    }
    final Map<String, int> counts = <String, int>{};
    final Map<String, int> sizes = <String, int>{};
    await for (final CursorWithValue cursor
        in tx.objectStore(_chaptersStore).openCursor(autoAdvance: true)) {
      if (cursor.key is String) {
        final String fullKey = cursor.key as String;
        final int sep = fullKey.indexOf('::');
        if (sep > 0) {
          final String bookKey = fullKey.substring(0, sep);
          counts[bookKey] = (counts[bookKey] ?? 0) + 1;
          if (cursor.value is String) {
            sizes[bookKey] =
                (sizes[bookKey] ?? 0) + utf8.encode(cursor.value as String).length;
          }
        }
      }
    }
    await tx.completed;

    final Set<String> allKeys = <String>{...metas.keys, ...counts.keys};
    final List<OfflineBookSummary> list = <OfflineBookSummary>[
      for (final String key in allKeys)
        OfflineBookSummary(
          meta: metas[key] ?? OfflineBookMeta(bookKey: key, name: key),
          cachedCount: counts[key] ?? 0,
          bytes: sizes[key] ?? 0,
        ),
    ];
    list.sort((OfflineBookSummary a, OfflineBookSummary b) =>
        b.meta.updatedAtMs.compareTo(a.meta.updatedAtMs));
    return list;
  }

  @override
  Future<void> clearBook(String bookKey) async {
    final Database db = await _open();
    final Transaction tx = db.transaction(
      <String>[_booksStore, _tocsStore, _chaptersStore],
      idbModeReadWrite,
    );
    await tx.objectStore(_booksStore).delete(bookKey);
    await tx.objectStore(_tocsStore).delete(bookKey);
    final ObjectStore chapters = tx.objectStore(_chaptersStore);
    final List<Object> keys = await chapters.getAllKeys();
    final String prefix = '$bookKey::';
    for (final Object key in keys) {
      if (key is String && key.startsWith(prefix)) {
        await chapters.delete(key);
      }
    }
    await tx.completed;
  }

  @override
  Future<void> clearAll() async {
    final Database db = await _open();
    final Transaction tx = db.transaction(
      <String>[_booksStore, _tocsStore, _chaptersStore],
      idbModeReadWrite,
    );
    await tx.objectStore(_booksStore).clear();
    await tx.objectStore(_tocsStore).clear();
    await tx.objectStore(_chaptersStore).clear();
    await tx.completed;
  }
}
