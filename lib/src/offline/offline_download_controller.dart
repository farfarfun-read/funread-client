import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../api/funread_api.dart';
import '../models/models.dart';
import 'offline_store.dart';

/// 单本小说本地离线缓存任务调度器。
///
/// 通过后端 `POST /api/v1/reader/chapters/batch` 分批（每批 15 章）拉取正文写入
/// 本地 [OfflineBookStore]：自动跳过已缓存章节，支持断点续传、取消任务、查询已缓存索引集合。
class OfflineDownloadController extends ChangeNotifier {
  OfflineDownloadController({
    required FunreadApi api,
    required OfflineBookStore store,
    this.batchSize = 15,
  })  : _api = api,
        _store = store;

  final FunreadApi _api;
  final OfflineBookStore _store;
  final int batchSize;

  final Map<String, OfflineDownloadJob> _jobs = <String, OfflineDownloadJob>{};
  final Set<String> _cancelled = <String>{};
  final Map<String, Set<int>> _cachedCache = <String, Set<int>>{};

  OfflineBookStore get store => _store;

  OfflineDownloadJob? jobFor(String bookKey) => _jobs[bookKey];

  Set<int> cachedIndexesSync(String bookKey) =>
      _cachedCache[bookKey] ?? const <int>{};

  bool isChapterCachedSync(String bookKey, int chapterIndex) =>
      _cachedCache[bookKey]?.contains(chapterIndex) ?? false;

  Future<Set<int>> refreshCachedIndexes(String bookKey) async {
    if (bookKey.isEmpty) return const <int>{};
    final Set<int> indexes = await _store.cachedChapterIndexes(bookKey);
    _cachedCache[bookKey] = indexes;
    notifyListeners();
    return indexes;
  }

  /// 离线优先读单章：命中本地直接返回，未命中返回 null。
  Future<ChapterContent?> readCachedChapter(
    String bookKey,
    int chapterIndex,
  ) async {
    if (bookKey.isEmpty) return null;
    final OfflineChapter? local = await _store.loadChapter(bookKey, chapterIndex);
    if (local == null) return null;
    return ChapterContent(
      title: local.title,
      text: local.text,
      url: local.url,
    );
  }

  /// 阅读在线章节后顺手写一份到本地缓存，下次断网秒开。
  Future<void> cacheSingleChapter({
    required BookRef ref,
    required BookInfo info,
    required Chapter chapter,
    required ChapterContent content,
    int totalChapters = 0,
  }) async {
    if (ref.bookKey.isEmpty || content.text.isEmpty) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    await _store.saveBookMeta(
      OfflineBookMeta(
        bookKey: ref.bookKey,
        name: info.name.isEmpty ? ref.name : info.name,
        author: info.author.isEmpty ? ref.author : info.author,
        coverUrl: info.coverUrl,
        urlId: ref.urlId,
        bookUrl: ref.bookUrl,
        totalChapters: totalChapters,
        updatedAtMs: now,
      ),
    );
    await _store.saveChapter(
      ref.bookKey,
      OfflineChapter(
        index: chapter.index,
        title: content.title.isEmpty ? chapter.name : content.title,
        text: content.text,
        url: content.url.isEmpty ? chapter.url : content.url,
        cachedAtMs: now,
      ),
    );
    (_cachedCache[ref.bookKey] ??= <int>{}).add(chapter.index);
    notifyListeners();
  }

  /// 批量缓存指定范围的章节（自动跳过已缓存的章节，支持断点续传）。
  Future<OfflineDownloadJob> downloadChapters({
    required BookRef ref,
    required BookInfo info,
    required List<Chapter> allChapters,
    int startPosition = 0,
    int? endPosition,
  }) async {
    final String bookKey = ref.bookKey;
    if (bookKey.isEmpty || allChapters.isEmpty) {
      return OfflineDownloadJob(
        bookKey: bookKey,
        total: 0,
        done: 0,
        failed: 0,
        running: false,
      );
    }

    final int start = startPosition.clamp(0, allChapters.length - 1);
    final int end =
        (endPosition ?? (allChapters.length - 1)).clamp(start, allChapters.length - 1);
    final List<Chapter> slice = allChapters.sublist(start, end + 1);

    final int now = DateTime.now().millisecondsSinceEpoch;
    await _store.saveBookMeta(
      OfflineBookMeta(
        bookKey: bookKey,
        name: info.name.isEmpty ? ref.name : info.name,
        author: info.author.isEmpty ? ref.author : info.author,
        coverUrl: info.coverUrl,
        urlId: ref.urlId,
        bookUrl: ref.bookUrl,
        totalChapters: allChapters.length,
        updatedAtMs: now,
      ),
    );
    await _store.saveToc(bookKey, allChapters);

    final Set<int> existing = await _store.cachedChapterIndexes(bookKey);
    _cachedCache[bookKey] = existing;
    final List<Chapter> pending = <Chapter>[
      for (final Chapter chapter in slice)
        if (!existing.contains(chapter.index)) chapter,
    ];

    if (pending.isEmpty) {
      final OfflineDownloadJob finished = OfflineDownloadJob(
        bookKey: bookKey,
        total: slice.length,
        done: slice.length,
        failed: 0,
        running: false,
      );
      _jobs[bookKey] = finished;
      notifyListeners();
      return finished;
    }

    _cancelled.remove(bookKey);
    int done = slice.length - pending.length;
    int failed = 0;
    String lastError = '';

    void emit({required bool running, bool cancelled = false}) {
      _jobs[bookKey] = OfflineDownloadJob(
        bookKey: bookKey,
        total: slice.length,
        done: done,
        failed: failed,
        running: running,
        cancelled: cancelled,
        lastError: lastError,
      );
      notifyListeners();
    }

    emit(running: true);

    for (int offset = 0; offset < pending.length; offset += batchSize) {
      if (_cancelled.contains(bookKey)) {
        emit(running: false, cancelled: true);
        return _jobs[bookKey]!;
      }
      final List<Chapter> chunk = pending.sublist(
        offset,
        math.min(offset + batchSize, pending.length),
      );
      try {
        final BatchChaptersPage batch = await _api.reader.batchChapters(
          urlId: ref.urlId,
          bookKey: bookKey,
          chapters: chunk,
          book: info,
        );
        final int savedAt = DateTime.now().millisecondsSinceEpoch;
        final List<OfflineChapter> toSave = <OfflineChapter>[];
        for (final BatchChapterItem item in batch.items) {
          if (item.ok) {
            toSave.add(
              OfflineChapter(
                index: item.index,
                title: item.title.isEmpty ? item.name : item.title,
                text: item.text,
                url: item.url,
                cachedAtMs: savedAt,
              ),
            );
            (_cachedCache[bookKey] ??= <int>{}).add(item.index);
            done++;
          } else {
            failed++;
            if (item.error.isNotEmpty) lastError = item.error;
          }
        }
        if (toSave.isNotEmpty) {
          await _store.saveChapters(bookKey, toSave);
        }
      } on ApiException catch (error) {
        failed += chunk.length;
        lastError = error.message;
      }
      emit(running: true);
    }

    emit(running: false);
    return _jobs[bookKey]!;
  }

  void cancel(String bookKey) {
    _cancelled.add(bookKey);
    final OfflineDownloadJob? current = _jobs[bookKey];
    if (current != null && current.running) {
      _jobs[bookKey] = OfflineDownloadJob(
        bookKey: bookKey,
        total: current.total,
        done: current.done,
        failed: current.failed,
        running: false,
        cancelled: true,
        lastError: current.lastError,
      );
      notifyListeners();
    }
  }

  Future<void> clearBook(String bookKey) async {
    cancel(bookKey);
    await _store.clearBook(bookKey);
    _cachedCache.remove(bookKey);
    _jobs.remove(bookKey);
    notifyListeners();
  }

  Future<void> clearAll() async {
    for (final String key in List<String>.of(_jobs.keys)) {
      cancel(key);
    }
    await _store.clearAll();
    _cachedCache.clear();
    _jobs.clear();
    notifyListeners();
  }
}
