import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'offline_store.dart';

OfflineBookStore createPlatformOfflineStore() {
  if (Platform.environment['FLUTTER_TEST'] == 'true') {
    return MemoryOfflineBookStore();
  }
  return IoOfflineBookStore();
}

/// 原生 5 端（Android/iOS/Windows/macOS/Linux）单本小说本地文件缓存引擎。
///
/// 目录结构：`<appSupport>/funread_offline/<bookKey>/{meta.json, toc.json, chapters/<idx>.json}`。
/// 按书分目录实现 O(1) 章节读写、精确体积统计与一键单本清理。
class IoOfflineBookStore implements OfflineBookStore {
  IoOfflineBookStore({Future<Directory> Function()? rootProvider})
      : _rootProvider = rootProvider ?? _defaultRoot;

  final Future<Directory> Function() _rootProvider;
  Directory? _cachedRoot;

  static Future<Directory> _defaultRoot() async {
    final Directory base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}funread_offline');
  }

  Future<Directory?> _rootDir() async {
    if (_cachedRoot != null) return _cachedRoot;
    try {
      final Directory dir = await _rootProvider();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cachedRoot = dir;
      return dir;
    } catch (_) {
      // 测试环境缺失 path_provider 通道时安全降级为空。
      return null;
    }
  }

  String _safeKey(String bookKey) =>
      bookKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<Directory?> _bookDir(String bookKey, {bool create = false}) async {
    final Directory? root = await _rootDir();
    if (root == null) return null;
    final Directory dir =
        Directory('${root.path}${Platform.pathSeparator}${_safeKey(bookKey)}');
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory?> _chaptersDir(String bookKey, {bool create = false}) async {
    final Directory? book = await _bookDir(bookKey, create: create);
    if (book == null) return null;
    final Directory dir =
        Directory('${book.path}${Platform.pathSeparator}chapters');
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<void> saveBookMeta(OfflineBookMeta meta) async {
    final Directory? dir = await _bookDir(meta.bookKey, create: true);
    if (dir == null) return;
    final File file = File('${dir.path}${Platform.pathSeparator}meta.json');
    await file.writeAsString(jsonEncode(meta.toJson()));
  }

  @override
  Future<OfflineBookMeta?> loadBookMeta(String bookKey) async {
    final Directory? dir = await _bookDir(bookKey);
    if (dir == null) return null;
    final File file = File('${dir.path}${Platform.pathSeparator}meta.json');
    if (!await file.exists()) return null;
    try {
      return OfflineBookMeta.fromJson(asMap(jsonDecode(await file.readAsString())));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveToc(String bookKey, List<Chapter> chapters) async {
    final Directory? dir = await _bookDir(bookKey, create: true);
    if (dir == null) return;
    final File file = File('${dir.path}${Platform.pathSeparator}toc.json');
    final List<Map<String, dynamic>> data = <Map<String, dynamic>>[
      for (final Chapter chapter in chapters) chapter.toJson(),
    ];
    await file.writeAsString(jsonEncode(data));
  }

  @override
  Future<List<Chapter>?> loadToc(String bookKey) async {
    final Directory? dir = await _bookDir(bookKey);
    if (dir == null) return null;
    final File file = File('${dir.path}${Platform.pathSeparator}toc.json');
    if (!await file.exists()) return null;
    try {
      return asList(jsonDecode(await file.readAsString()), Chapter.fromJson);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveChapter(String bookKey, OfflineChapter chapter) async {
    final Directory? dir = await _chaptersDir(bookKey, create: true);
    if (dir == null) return;
    final File file =
        File('${dir.path}${Platform.pathSeparator}${chapter.index}.json');
    await file.writeAsString(jsonEncode(chapter.toJson()));
  }

  @override
  Future<void> saveChapters(
    String bookKey,
    List<OfflineChapter> chapters,
  ) async {
    final Directory? dir = await _chaptersDir(bookKey, create: true);
    if (dir == null) return;
    for (final OfflineChapter chapter in chapters) {
      final File file =
          File('${dir.path}${Platform.pathSeparator}${chapter.index}.json');
      await file.writeAsString(jsonEncode(chapter.toJson()));
    }
  }

  @override
  Future<OfflineChapter?> loadChapter(String bookKey, int chapterIndex) async {
    final Directory? dir = await _chaptersDir(bookKey);
    if (dir == null) return null;
    final File file =
        File('${dir.path}${Platform.pathSeparator}$chapterIndex.json');
    if (!await file.exists()) return null;
    try {
      return OfflineChapter.fromJson(asMap(jsonDecode(await file.readAsString())));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<int>> cachedChapterIndexes(String bookKey) async {
    final Directory? dir = await _chaptersDir(bookKey);
    if (dir == null || !await dir.exists()) return <int>{};
    final Set<int> indexes = <int>{};
    await for (final FileSystemEntity entity in dir.list()) {
      if (entity is! File) continue;
      final String name = entity.uri.pathSegments.last;
      if (!name.endsWith('.json')) continue;
      final int? parsed = int.tryParse(name.substring(0, name.length - 5));
      if (parsed != null) indexes.add(parsed);
    }
    return indexes;
  }

  @override
  Future<List<OfflineBookSummary>> listBooks() async {
    final Directory? root = await _rootDir();
    if (root == null || !await root.exists()) return const <OfflineBookSummary>[];
    final List<OfflineBookSummary> summaries = <OfflineBookSummary>[];
    await for (final FileSystemEntity entity in root.list()) {
      if (entity is! Directory) continue;
      final String dirKey = entity.uri.pathSegments
          .where((String s) => s.isNotEmpty)
          .last;
      OfflineBookMeta? meta;
      final File metaFile =
          File('${entity.path}${Platform.pathSeparator}meta.json');
      if (await metaFile.exists()) {
        try {
          meta = OfflineBookMeta.fromJson(
            asMap(jsonDecode(await metaFile.readAsString())),
          );
        } catch (_) {
          meta = null;
        }
      }
      int count = 0;
      int bytes = 0;
      final Directory chapters =
          Directory('${entity.path}${Platform.pathSeparator}chapters');
      if (await chapters.exists()) {
        await for (final FileSystemEntity item in chapters.list()) {
          if (item is File && item.path.endsWith('.json')) {
            count++;
            bytes += await item.length();
          }
        }
      }
      summaries.add(
        OfflineBookSummary(
          meta: meta ?? OfflineBookMeta(bookKey: dirKey, name: dirKey),
          cachedCount: count,
          bytes: bytes,
        ),
      );
    }
    summaries.sort((OfflineBookSummary a, OfflineBookSummary b) =>
        b.meta.updatedAtMs.compareTo(a.meta.updatedAtMs));
    return summaries;
  }

  @override
  Future<void> clearBook(String bookKey) async {
    final Directory? dir = await _bookDir(bookKey);
    if (dir == null || !await dir.exists()) return;
    await dir.delete(recursive: true);
  }

  @override
  Future<void> clearAll() async {
    final Directory? root = await _rootDir();
    if (root == null || !await root.exists()) return;
    await for (final FileSystemEntity entity in root.list()) {
      await entity.delete(recursive: true);
    }
  }
}
