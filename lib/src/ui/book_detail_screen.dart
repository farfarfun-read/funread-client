import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../offline/offline_download_controller.dart';
import '../offline/offline_models.dart';
import '../state/book_detail_controller.dart';
import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';
import 'book_cover.dart';
import 'reader_screen.dart';
import 'source_switch_sheet.dart';
import 'toc/toc_screen.dart';
import 'widgets/funread_icon.dart';

/// 书籍详情页（1:1 复刻 funread-android `BookInfoScreen`）：
/// 高斯模糊封面头、书名/作者/分类/来源、简介展开、换源、一键整本离线缓存到本地、目录与书签入口。
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({required this.ref, super.key});

  final BookRef ref;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  BookDetailController? _detail;
  bool _introExpanded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_detail != null) return;
    final AppServices services = AppScope.of(context);
    final BookDetailController detail = BookDetailController(
      api: services.api,
      ref: widget.ref,
    );
    _detail = detail;
    unawaited(detail.load());
    if (widget.ref.bookKey.isNotEmpty) {
      unawaited(services.offline.refreshCachedIndexes(widget.ref.bookKey));
    }
  }

  @override
  void dispose() {
    _detail?.dispose();
    super.dispose();
  }

  void _say(String message) {
    if (message.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onShelfPressed() {
    final BookDetailController detail = _detail!;
    return detail.onShelf ? _removeFromShelf() : _addToShelf();
  }

  Future<void> _addToShelf() async {
    final String message = await _detail!.addToShelf();
    if (!mounted) return;
    _say(message);
  }

  Future<void> _removeFromShelf() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('移出书架'),
        content: const Text('移出书架会同时删掉阅读进度，确定吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('移出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final String message = await _detail!.removeFromShelf();
    if (!mounted) return;
    _say(message);
  }

  Future<void> _switchSource() async {
    final BookDetailController detail = _detail!;
    final AppServices services = AppScope.of(context);
    final SourceSwitchOutcome? outcome = await showSourceSwitchSheet(
      context,
      api: services.api,
      bookKey: detail.ref.bookKey,
      onShelf: detail.onShelf,
    );
    if (outcome == null || !mounted) return;
    await services.offline.clearBook(detail.ref.bookKey);
    if (!mounted) return;
    _say(outcome.result.describe(outcome.candidate.displayName));
    await detail.adoptSource(
      urlId: outcome.candidate.urlId,
      bookUrl: outcome.candidate.bookUrl,
    );
  }

  Future<void> _editBookInfo() async {
    final BookDetailController detail = _detail!;
    final BookInfo? info = detail.info;
    if (info == null || !detail.onShelf) return;
    final TextEditingController nameCtrl =
        TextEditingController(text: info.name);
    final TextEditingController authorCtrl =
        TextEditingController(text: info.author);
    final TextEditingController coverCtrl =
        TextEditingController(text: info.coverUrl);
    final TextEditingController introCtrl =
        TextEditingController(text: info.intro);
    final TextEditingController groupCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('编辑书籍信息与封面'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '书名'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: authorCtrl,
                decoration: const InputDecoration(labelText: '作者'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: coverCtrl,
                decoration: const InputDecoration(labelText: '自定义封面 URL'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: groupCtrl,
                decoration: const InputDecoration(
                  labelText: '分组（留空不修改）',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: introCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '简介'),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    final String nextName = nameCtrl.text.trim();
    final String nextAuthor = authorCtrl.text.trim();
    final String nextCover = coverCtrl.text.trim();
    final String nextIntro = introCtrl.text.trim();
    final String nextGroup = groupCtrl.text.trim();
    nameCtrl.dispose();
    authorCtrl.dispose();
    coverCtrl.dispose();
    introCtrl.dispose();
    groupCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.shelf.patch(
            detail.ref.bookKey,
            name: nextName.isEmpty ? null : nextName,
            author: nextAuthor.isEmpty ? null : nextAuthor,
            coverUrl: nextCover.isEmpty ? null : nextCover,
            intro: nextIntro.isEmpty ? null : nextIntro,
            group: nextGroup.isEmpty ? null : nextGroup,
          );
      if (!mounted) return;
      _say('已保存书籍自定义信息');
    } catch (error) {
      if (!mounted) return;
      _say('保存失败：$error');
    }
  }

  void _openFullToc() {
    final BookDetailController detail = _detail!;
    if (detail.chapters.isEmpty) return;
    unawaited(
      Navigator.of(context)
          .push<int>(
        MaterialPageRoute<int>(
          builder: (BuildContext context) => TocScreen(
            bookKey: detail.ref.bookKey,
            bookName: detail.info?.name ?? detail.ref.name,
            chapters: detail.chapters,
            currentPosition: detail.progressPosition,
          ),
        ),
      )
          .then((int? picked) {
        if (picked != null && mounted) {
          _read(picked);
        }
      }),
    );
  }

  void _showOfflineCacheSheet() {
    final BookDetailController detail = _detail!;
    final BookInfo? info = detail.info;
    if (info == null || detail.chapters.isEmpty) return;
    final OfflineDownloadController offline = AppScope.of(context).offline;
    final int resumePos = detail.progressPosition < 0 ? 0 : detail.progressPosition;

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext sheetContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const FunReadIcon('ic_download', size: 22),
                  title: Text('缓存全本（共 ${detail.chapters.length} 章）'),
                  subtitle: const Text('自动跳过本机已缓存章节，支持断点续传'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(
                      offline.downloadChapters(
                        ref: detail.ref,
                        info: info,
                        allChapters: detail.chapters,
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const FunReadIcon('ic_download_line', size: 22),
                  title: const Text('缓存后续 100 章'),
                  subtitle: Text('从第 ${resumePos + 1} 章开始缓存至本机'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(
                      offline.downloadChapters(
                        ref: detail.ref,
                        info: info,
                        allChapters: detail.chapters,
                        startPosition: resumePos,
                        endPosition: resumePos + 99,
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const FunReadIcon('ic_clear_all', size: 22),
                  title: const Text('清理本书本地缓存'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(offline.clearBook(detail.ref.bookKey));
                    _say('已清理本地缓存');
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _read(int position) {
    final BookDetailController detail = _detail!;
    final BookInfo? info = detail.info;
    if (info == null || detail.chapters.isEmpty) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => ReaderScreen(
            bookRef: detail.ref,
            info: info,
            chapters: detail.chapters,
            position: position,
            charOffset:
                position == detail.progressPosition ? detail.progressOffset : 0,
            onShelf: detail.onShelf,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final BookDetailController detail = _detail!;
    final OfflineDownloadController offline = AppScope.of(context).offline;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[detail, offline]),
      builder: (BuildContext context, Widget? child) {
        final BookInfo? info = detail.info;
        final String title =
            info != null && info.name.isNotEmpty ? info.name : widget.ref.name;
        return Scaffold(
          appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: <Widget>[
              if (detail.onShelf && detail.info != null)
                IconButton(
                  tooltip: '编辑信息与封面',
                  onPressed: () => unawaited(_editBookInfo()),
                  icon: const FunReadIcon('ic_edit', size: 20),
                ),
              if (detail.chapters.isNotEmpty)
                IconButton(
                  tooltip: '离线缓存',
                  onPressed: _showOfflineCacheSheet,
                  icon: const FunReadIcon('ic_download', size: 22),
                ),
              IconButton(
                tooltip: detail.onShelf ? '换源' : '换源需要先把这本书加入书架',
                onPressed: detail.onShelf && detail.info != null
                    ? () => unawaited(_switchSource())
                    : null,
                icon: const Icon(Icons.swap_horiz),
              ),
            ],
          ),
          body: _body(context, detail, offline),
          bottomNavigationBar: info == null ? null : _dock(detail),
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    BookDetailController detail,
    OfflineDownloadController offline,
  ) {
    if (detail.loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在向源站取详情…'),
          ],
        ),
      );
    }
    final String? error = detail.error;
    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          child: _Failure(
            title: '打不开这本书',
            detail: error,
            onRetry: () => unawaited(detail.load()),
          ),
        ),
      );
    }
    final BookInfo? info = detail.info;
    if (info == null) return const SizedBox.shrink();

    final String? tocError = detail.tocError;
    final Set<int> cachedIndexes =
        offline.cachedIndexesSync(detail.ref.bookKey);
    final OfflineDownloadJob? job = offline.jobFor(detail.ref.bookKey);

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: _header(context, detail, info, cachedIndexes.length, job),
        ),
        SliverToBoxAdapter(child: _tocHeader(context, detail)),
        if (detail.tocLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (tocError != null)
          SliverToBoxAdapter(
            child: _Failure(
              title: '目录读不出来',
              detail: tocError,
              onRetry: () => unawaited(detail.loadToc()),
            ),
          )
        else
          SliverList.builder(
            itemCount: detail.chapters.length,
            itemBuilder: (BuildContext context, int index) {
              final Chapter chapter = detail.chapters[index];
              final bool reading = index == detail.progressPosition;
              final bool isCached = cachedIndexes.contains(chapter.index);
              return ListTile(
                dense: true,
                title: Text(
                  chapter.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: reading
                      ? TextStyle(color: Theme.of(context).colorScheme.primary)
                      : null,
                ),
                leading: Text('${index + 1}',
                    style: Theme.of(context).textTheme.bodySmall),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (isCached)
                      Text(
                        '已缓存',
                        style: TextStyle(
                          color: AppColors.of(context).accent,
                          fontSize: 11,
                        ),
                      ),
                    if (reading) ...<Widget>[
                      const SizedBox(width: 6),
                      const Icon(Icons.bookmark, size: 16),
                    ],
                  ],
                ),
                onTap: () => _read(index),
              );
            },
          ),
      ],
    );
  }

  Widget _header(
    BuildContext context,
    BookDetailController detail,
    BookInfo info,
    int cachedCount,
    OfflineDownloadJob? job,
  ) {
    final ThemeData theme = Theme.of(context);
    final AppColors colors = AppColors.of(context);
    final List<String> tags = <String>[
      if (info.kind.isNotEmpty) info.kind,
      if (info.wordCount.isNotEmpty) info.wordCount,
    ];
    final String source = info.sourceName.isEmpty
        ? '源 #${detail.ref.urlId}'
        : info.sourceName;
    return Stack(
      children: <Widget>[
        if (info.coverUrl.isNotEmpty && !colors.isEInk)
          Positioned.fill(
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Opacity(
                  opacity: colors.isDark ? 0.16 : 0.12,
                  child: Image.network(
                    info.coverUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                        const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: DesignTokens.borderRadiusDefault,
                    child: BookCover(
                      url: info.coverUrl,
                      title: info.name.isEmpty ? widget.ref.name : info.name,
                      author: info.author,
                      width: 84,
                      height: 116,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          info.name.isEmpty ? widget.ref.name : info.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          info.author.isEmpty ? '未知作者' : info.author,
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (tags.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 6),
                          Text(tags.join(' · '),
                              style: theme.textTheme.bodySmall),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          '来源：$source',
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (detail.chapters.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            '本地缓存：$cachedCount / ${detail.chapters.length} 章',
                            style: TextStyle(
                              color: colors.accent,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        if (!detail.onShelf) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            '换源需要先加入书架（后端要靠书架记录恢复书名才能跨源搜索）。',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (job != null && job.running) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: LinearProgressIndicator(value: job.progress),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${job.done}/${job.total}',
                      style: theme.textTheme.bodySmall,
                    ),
                    TextButton(
                      onPressed: () =>
                          AppScope.of(context).offline.cancel(detail.ref.bookKey),
                      child: const Text('取消'),
                    ),
                  ],
                ),
              ],
              if (info.lastChapter.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  '最新：${info.lastChapter}',
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (info.intro.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  info.intro,
                  style: theme.textTheme.bodyMedium,
                  maxLines: _introExpanded ? null : 3,
                  overflow: _introExpanded ? null : TextOverflow.ellipsis,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () =>
                        setState(() => _introExpanded = !_introExpanded),
                    child: Text(_introExpanded ? '收起' : '展开'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _tocHeader(BuildContext context, BookDetailController detail) {
    final ThemeData theme = Theme.of(context);
    final String count =
        detail.chapters.isEmpty ? '' : '（共 ${detail.chapters.length} 章）';
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text('目录$count', style: theme.textTheme.titleSmall),
            ),
            if (detail.chapters.isNotEmpty)
              TextButton.icon(
                onPressed: _openFullToc,
                icon: const Icon(Icons.search, size: 16),
                label: const Text('搜章 / 书签'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dock(BookDetailController detail) {
    final int resume = detail.progressPosition;
    final bool canRead = detail.chapters.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: <Widget>[
            TextButton(
              onPressed:
                  detail.shelfBusy ? null : () => unawaited(_onShelfPressed()),
              child: Text(detail.onShelf ? '移出书架' : '加入书架'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed:
                    canRead ? () => _read(resume < 0 ? 0 : resume) : null,
                child: Text(resume < 0 ? '开始阅读' : '续读第 ${resume + 1} 章'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({
    required this.title,
    required this.detail,
    required this.onRetry,
  });

  final String title;
  final String detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.error_outline, size: 36, color: theme.disabledColor),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('重试')),
          const SizedBox(height: 4),
          Text(
            '一直失败就返回换一个源 —— 同一本书在不同源下的存活率差很多。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
