import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../state/reader_controller.dart';
import '../state/reader_settings_controller.dart';
import 'chapter_layout.dart';
import 'reader_paginator.dart';
import 'reader_palette.dart';
import 'reader_settings_sheet.dart';
import 'source_switch_sheet.dart';
import 'toc/toc_screen.dart';
import 'widgets/funread_icon.dart';

/// 正文阅读页（1:1 对齐 funread-app 阅读体验）：
/// - 滚动模式 + 逐行精确分页（滑动 / 覆盖阴影 / 无动画）
/// - 9 宫格触控（左右翻页/翻章，中间切换沉浸式菜单）与双层底部操作菜单
/// - 页眉页脚状态栏、正文划词菜单（复制 / 高亮书签 / 快速建替换规则）、章内搜正文、自动阅读、阅读时长心跳上报
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    required this.bookRef,
    required this.info,
    required this.chapters,
    required this.position,
    this.charOffset = 0,
    this.onShelf = false,
    super.key,
  });

  final BookRef bookRef;
  final BookInfo info;
  final List<Chapter> chapters;
  final int position;
  final int charOffset;
  final bool onShelf;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();
  ReaderController? _reader;

  int _restoredRevision = 0;
  bool _asking = false;

  ChapterLayout? _layout;
  _LayoutKey? _layoutKey;
  int _lastCharOffset = 0;

  /// 双层阅读菜单显隐：默认展开便于快速操作；轻点正文中间即可切换沉浸式全屏。
  bool _menuVisible = true;

  /// 当前划词选中的文本（用于划词菜单：高亮书签 / 新建替换净化）。
  String _selectedText = '';

  /// 自动阅读状态与定时步进器。
  bool _autoReading = false;
  Timer? _autoReadTimer;

  ReaderSettingsController? _settings;
  Listenable? _repaint;

  static const double _topPadding = 16;
  static const double _bottomPadding = 48;
  static const double _maxLineChars = 36;
  static const double _edgeRatio = 0.25;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reader != null) return;
    final AppServices services = AppScope.of(context);
    final ReaderController reader = ReaderController(
      api: services.api,
      offline: services.offline,
      ref: widget.bookRef,
      info: widget.info,
      chapters: widget.chapters,
      position: widget.position,
      charOffset: widget.charOffset,
      onShelf: widget.onShelf,
    );
    final ReaderSettingsController settings = services.readerSettings;
    _reader = reader;
    _settings = settings;
    _repaint = Listenable.merge(<Listenable>[reader, settings]);
    reader.addListener(_onReaderChanged);
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    unawaited(reader.load());
  }

  @override
  void dispose() {
    _stopAutoRead();
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _reader?.removeListener(_onReaderChanged);
    if (_reader != null) {
      unawaited(_reader!.flushReadDuration());
    }
    _reader?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final ReaderController? reader = _reader;
    if (reader == null) return;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _stopAutoRead();
        unawaited(reader.flush());
        unawaited(reader.flushReadDuration());
      case AppLifecycleState.resumed:
        _askAboutProgress();
        unawaited(reader.checkRemoteProgress());
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _toggleAutoRead() {
    if (_autoReading) {
      _stopAutoRead();
      setState(() {});
      return;
    }
    setState(() {
      _autoReading = true;
      _menuVisible = false;
    });
    _autoReadTimer?.cancel();
    _autoReadTimer = Timer.periodic(
      const Duration(milliseconds: 50),
      (Timer timer) {
        if (!mounted || !_autoReading) {
          timer.cancel();
          return;
        }
        final ReaderSettings style = _settings!.value;
        if (style.pageMode != ReaderPageMode.scroll) {
          // 分页模式下每 ~6s 自动翻章（由速度调节）。
          return;
        }
        if (!_scroll.hasClients) return;
        final double step = style.autoScrollSpeed * 0.05;
        final double max = _scroll.position.maxScrollExtent;
        final double next = _scroll.position.pixels + step;
        if (next >= max) {
          if (_reader?.hasNext ?? false) {
            unawaited(_go(_reader!.next));
          } else {
            _stopAutoRead();
            if (mounted) setState(() {});
          }
        } else {
          _scroll.jumpTo(next);
        }
      },
    );
  }

  void _stopAutoRead() {
    _autoReading = false;
    _autoReadTimer?.cancel();
    _autoReadTimer = null;
  }

  void _onScroll() {
    final ReaderController? reader = _reader;
    final ChapterLayout? layout = _layout;
    if (reader == null || layout == null || !_scroll.hasClients) return;
    _lastCharOffset = layout.charOffsetAt(_scroll.position.pixels);
    reader.onOffsetChanged(_lastCharOffset);
  }

  void _onReaderChanged() {
    final ReaderController reader = _reader!;
    if (reader.conflict != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askAboutProgress());
    }
    if (reader.revision == _restoredRevision) return;
    _restoredRevision = reader.revision;
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreOffset());
  }

  void _askAboutProgress() {
    final ReaderController? reader = _reader;
    if (_asking || reader == null || !mounted) return;
    final ProgressConflict? conflict = reader.conflict;
    if (conflict == null) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _asking = true;
    unawaited(_showProgressDialog(reader, conflict));
  }

  Future<void> _showProgressDialog(
    ReaderController reader,
    ProgressConflict conflict,
  ) async {
    final bool? jump = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('别处读到了新进度'),
        content: Text(
          '另一台设备读到「${conflict.chapterName}」'
          '（第 ${conflict.position + 1} 章），'
          '这一页停在第 ${conflict.localPosition + 1} 章。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('留在这里'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('跳过去'),
          ),
        ],
      ),
    );
    _asking = false;
    if (!mounted) return;
    if (jump ?? false) {
      await _go(reader.acceptRemoteProgress);
      return;
    }
    reader.keepLocalProgress();
  }

  void _restoreOffset() {
    final ReaderController? reader = _reader;
    if (reader == null) return;
    _jumpToChar(reader.restoreOffset);
  }

  void _jumpToChar(int charOffset) {
    final ChapterLayout? layout = _layout;
    if (layout == null || !mounted || !_scroll.hasClients) return;
    final double max = _scroll.position.maxScrollExtent;
    _scroll.jumpTo(layout.pixelsFor(charOffset).clamp(0.0, max));
    _lastCharOffset = charOffset;
  }

  Future<void> _go(Future<void> Function() move) async {
    final ReaderController reader = _reader!;
    final int before = reader.position;
    await move();
    if (!mounted || !_scroll.hasClients || reader.position == before) return;
    _scroll.jumpTo(0);
  }

  void _openToc() {
    final ReaderController reader = _reader!;
    final ReaderPalette palette = ReaderPalette.of(_settings!.value.theme);
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: palette.background,
        builder: (BuildContext context) => _TocSheet(
          chapters: reader.chapters,
          current: reader.position,
          palette: palette,
          onPick: (int position) {
            Navigator.of(context).pop();
            unawaited(_go(() => reader.goTo(position)));
          },
        ),
      ),
    );
  }

  void _say(String message) {
    if (message.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _switchSource() async {
    final ReaderController reader = _reader!;
    final SourceSwitchOutcome? outcome = await showSourceSwitchSheet(
      context,
      api: AppScope.of(context).api,
      bookKey: reader.ref.bookKey,
      onShelf: reader.onShelf,
      saveProgressFirst: reader.flush,
      palette: ReaderPalette.of(_settings!.value.theme),
    );
    if (outcome == null || !mounted) return;
    await reader.adoptSource(
      urlId: outcome.candidate.urlId,
      bookUrl: outcome.candidate.bookUrl,
      chapterIndex: outcome.result.chapterIndex,
    );
    if (!mounted) return;
    await _announceSwitch(outcome);
  }

  Future<void> _announceSwitch(SourceSwitchOutcome outcome) async {
    final ReaderController reader = _reader!;
    final String text = outcome.result.describe(outcome.candidate.displayName);
    if (!outcome.result.needsConfirm || reader.chapters.isEmpty) {
      _say(text);
      return;
    }
    final bool? openToc = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('确认一下落点'),
        content: Text('$text\n\n如果这里不是你读到的地方，打开目录自己挑一章。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('就从这里读'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('打开目录'),
          ),
        ],
      ),
    );
    if ((openToc ?? false) && mounted) _openToc();
  }

  void _openSettings() {
    final ReaderSettingsController settings = _settings!;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        backgroundColor: ReaderPalette.of(settings.value.theme).background,
        builder: (BuildContext context) =>
            ReaderSettingsSheet(controller: settings),
      ),
    );
  }

  Future<void> _addBookmark({String? initialExcerpt}) async {
    final ReaderController reader = _reader!;
    final Chapter? chapter = reader.current;
    if (chapter == null) return;
    final String excerpt = (initialExcerpt != null && initialExcerpt.isNotEmpty)
        ? initialExcerpt
        : (reader.paragraphs.isNotEmpty ? reader.paragraphs.first.text : '');
    final TextEditingController noteCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('添加书签'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              chapter.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            if (excerpt.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                excerpt.length > 100 ? '${excerpt.substring(0, 100)}…' : excerpt,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '笔记（可选）',
                hintText: '记录阅读批注…',
              ),
            ),
          ],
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
    final String note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.features.createBookmark(
            bookKey: reader.ref.bookKey,
            bookName:
                reader.info.name.isEmpty ? reader.ref.name : reader.info.name,
            bookAuthor: reader.info.author.isEmpty
                ? reader.ref.author
                : reader.info.author,
            chapterIndex: chapter.index,
            chapterName: chapter.name,
            charOffset: _lastCharOffset,
            bookText: excerpt.length > 200 ? excerpt.substring(0, 200) : excerpt,
            content: note,
          );
      _say('已添加书签');
    } catch (error) {
      _say('添加书签失败：$error');
    }
  }

  Future<void> _quickReplaceRule(String pattern) async {
    final TextEditingController nameCtrl = TextEditingController(
      text: '净化：${pattern.length > 12 ? pattern.substring(0, 12) : pattern}',
    );
    final TextEditingController patCtrl = TextEditingController(text: pattern);
    final TextEditingController repCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('新建替换净化规则'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: '规则名称'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: patCtrl,
              decoration: const InputDecoration(labelText: '待净化文本'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: repCtrl,
              decoration: const InputDecoration(labelText: '替换为（留空即删除）'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('创建并刷新'),
          ),
        ],
      ),
    );
    final String name = nameCtrl.text.trim();
    final String pat = patCtrl.text;
    final String rep = repCtrl.text;
    nameCtrl.dispose();
    patCtrl.dispose();
    repCtrl.dispose();
    if (ok != true || name.isEmpty || pat.isEmpty || !mounted) return;
    try {
      await AppScope.of(context).api.features.createReplaceRule(
            ReplaceRule(
              name: name,
              pattern: pat,
              replacement: rep,
              isRegex: false,
            ),
          );
      _say('已创建净化规则');
    } catch (error) {
      _say('创建失败：$error');
    }
  }

  Future<void> _searchInChapter() async {
    final ReaderController reader = _reader!;
    final TextEditingController queryCtrl = TextEditingController();
    List<ChapterParagraph> matches = const <ChapterParagraph>[];
    final ChapterParagraph? picked = await showDialog<ChapterParagraph>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) {
            return AlertDialog(
              title: const Text('搜索本章正文'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextField(
                      controller: queryCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: '输入关键词',
                        prefixIcon: Icon(Icons.search, size: 18),
                      ),
                      onChanged: (String value) {
                        final String needle = value.trim().toLowerCase();
                        setLocal(() {
                          matches = needle.isEmpty
                              ? const <ChapterParagraph>[]
                              : <ChapterParagraph>[
                                  for (final ChapterParagraph p
                                      in reader.paragraphs)
                                    if (p.text.toLowerCase().contains(needle))
                                      p,
                                ];
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 200,
                      child: matches.isEmpty
                          ? const Center(child: Text('输入关键词查找匹配段落'))
                          : ListView.separated(
                              itemCount: matches.length,
                              separatorBuilder: (BuildContext _, int _) =>
                                  const Divider(),
                              itemBuilder: (BuildContext _, int index) {
                                final ChapterParagraph hit = matches[index];
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    hit.text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () => Navigator.of(dialogContext)
                                      .pop<ChapterParagraph>(hit),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('关闭'),
                ),
              ],
            );
          },
        );
      },
    );
    queryCtrl.dispose();
    if (picked != null && mounted) {
      _jumpToChar(picked.start);
    }
  }

  void _openFullTocAndBookmarks() {
    final ReaderController reader = _reader!;
    if (reader.chapters.isEmpty) return;
    unawaited(
      Navigator.of(context)
          .push<int>(
        MaterialPageRoute<int>(
          builder: (BuildContext context) => TocScreen(
            bookKey: reader.ref.bookKey,
            bookName:
                reader.info.name.isEmpty ? reader.ref.name : reader.info.name,
            chapters: reader.chapters,
            currentPosition: reader.position,
          ),
        ),
      )
          .then((int? picked) {
        if (picked != null && mounted) {
          unawaited(_go(() => reader.goTo(picked)));
        }
      }),
    );
  }

  void _cacheBookOffline() {
    final ReaderController reader = _reader!;
    if (reader.chapters.isEmpty || reader.ref.bookKey.isEmpty) return;
    unawaited(
      AppScope.of(context).offline.downloadChapters(
            ref: reader.ref,
            info: reader.info,
            allChapters: reader.chapters,
            startPosition: reader.position,
            endPosition: reader.position + 99,
          ),
    );
    _say('已开始在后台缓存后续 100 章到本地');
  }

  bool _edgeTapEnabled(BuildContext context) {
    switch (Theme.of(context).platform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.fuchsia:
        return true;
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return false;
    }
  }

  void _onTapUp(TapUpDetails details, double width) {
    final ReaderController reader = _reader!;
    final double x = details.localPosition.dx;
    if (x < width * _edgeRatio) {
      unawaited(_go(reader.prev));
      return;
    }
    if (x > width * (1 - _edgeRatio)) {
      unawaited(_go(reader.next));
      return;
    }
    // 9 宫格中区：切换沉浸式双层菜单（不翻章）。
    if (_autoReading) {
      _stopAutoRead();
    }
    setState(() => _menuVisible = !_menuVisible);
  }

  @override
  Widget build(BuildContext context) {
    final ReaderController reader = _reader!;
    final ReaderSettingsController settings = _settings!;
    return ListenableBuilder(
      listenable: _repaint!,
      builder: (BuildContext context, Widget? child) {
        final Chapter? chapter = reader.current;
        final ChapterContent? content = reader.content;
        final ReaderSettings style = settings.value;
        final ReaderPalette palette = ReaderPalette.of(style.theme);
        final String title = content != null && content.title.isNotEmpty
            ? content.title
            : (chapter?.name ?? reader.info.name);
        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                unawaited(_go(reader.prev)),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                unawaited(_go(reader.next)),
            const SingleActivator(LogicalKeyboardKey.pageUp): () =>
                unawaited(_go(reader.prev)),
            const SingleActivator(LogicalKeyboardKey.pageDown): () =>
                unawaited(_go(reader.next)),
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                setState(() => _menuVisible = !_menuVisible),
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: palette.background,
              appBar: _menuVisible
                  ? AppBar(
                      backgroundColor: palette.background,
                      foregroundColor: palette.text,
                      scrolledUnderElevation: 0,
                      title: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (reader.fromLocalCache)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                '离线',
                                style: TextStyle(
                                  color: palette.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                      actions: <Widget>[
                        IconButton(
                          tooltip: '加书签',
                          onPressed: reader.current == null
                              ? null
                              : () => unawaited(_addBookmark()),
                          icon: const Icon(Icons.bookmark_add_outlined),
                        ),
                        IconButton(
                          tooltip: '搜正文',
                          onPressed: reader.paragraphs.isEmpty
                              ? null
                              : () => unawaited(_searchInChapter()),
                          icon: const Icon(Icons.search),
                        ),
                        IconButton(
                          tooltip:
                              reader.onShelf ? '换源' : '换源需要先把这本书加入书架',
                          onPressed: reader.onShelf
                              ? () => unawaited(_switchSource())
                              : null,
                          icon: const Icon(Icons.swap_horiz),
                        ),
                        IconButton(
                          tooltip: '排版',
                          onPressed: _openSettings,
                          icon: const Icon(Icons.text_fields),
                        ),
                        IconButton(
                          tooltip: '目录',
                          onPressed: reader.chapters.isEmpty ? null : _openToc,
                          icon: const Icon(Icons.list),
                        ),
                      ],
                    )
                  : null,
              body: Column(
                children: <Widget>[
                  if (!_menuVisible && style.showHeaderFooter)
                    _ImmersiveHeader(
                      bookName: reader.info.name.isEmpty
                          ? reader.ref.name
                          : reader.info.name,
                      chapterTitle: title,
                      palette: palette,
                    ),
                  Expanded(
                    child: Stack(
                      children: <Widget>[
                        _body(context, reader, style, palette),
                        if (_autoReading)
                          Positioned(
                            right: 16,
                            bottom: 16,
                            child: FilledButton.tonalIcon(
                              onPressed: _toggleAutoRead,
                              icon: const Icon(Icons.pause, size: 16),
                              label: const Text('停止自动阅读'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: _menuVisible
                  ? _twoTierMenu(context, reader, style, palette)
                  : (style.showHeaderFooter
                      ? _ImmersiveFooter(
                          position: reader.position,
                          totalChapters: reader.chapters.length,
                          palette: palette,
                          onTapProgress: () =>
                              setState(() => _menuVisible = true),
                        )
                      : null),
            ),
          ),
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    ReaderController reader,
    ReaderSettings settings,
    ReaderPalette palette,
  ) {
    if (reader.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('正在抓取正文…', style: TextStyle(color: palette.muted)),
          ],
        ),
      );
    }
    final String? error = reader.error;
    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.error_outline, size: 36, color: palette.muted),
              const SizedBox(height: 12),
              Text('读不到这一章', style: TextStyle(color: palette.text)),
              const SizedBox(height: 8),
              Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: palette.text),
                onPressed: () => unawaited(reader.load()),
                child: const Text('重试'),
              ),
              const SizedBox(height: 8),
              _switchSourceAction(reader, palette),
            ],
          ),
        ),
      );
    }

    final List<ChapterParagraph> paragraphs = reader.paragraphs;
    if (paragraphs.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '这一章是空的。\n\n多半是这个源的正文规则没匹配上，'
                '而不是章节本身没有内容。换一个源通常就能读到。',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.muted),
              ),
              const SizedBox(height: 12),
              _switchSourceAction(reader, palette),
            ],
          ),
        ),
      );
    }

    return _chapterText(context, paragraphs, settings, palette);
  }

  Widget _switchSourceAction(ReaderController reader, ReaderPalette palette) {
    if (!reader.onShelf) {
      return Text(
        '换源需要先把这本书加入书架 —— 后端要靠书架里那条记录恢复书名'
        '才能跨源搜索。返回详情页加入书架之后再来。',
        textAlign: TextAlign.center,
        style: TextStyle(color: palette.muted, fontSize: 12),
      );
    }
    return FilledButton.tonal(
      onPressed: () => unawaited(_switchSource()),
      child: const Text('换个源试试'),
    );
  }

  Widget _chapterText(
    BuildContext context,
    List<ChapterParagraph> paragraphs,
    ReaderSettings settings,
    ReaderPalette palette,
  ) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextStyle style = _textStyle(settings, palette);
    final double spacing = settings.paragraphSpacing;
    final bool edgeTap = _edgeTapEnabled(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available = constraints.maxWidth;
        final double column = math.min(
          available - settings.pageMargin * 2,
          settings.fontSize * _maxLineChars,
        );
        final double side =
            math.max(settings.pageMargin, (available - column) / 2);
        final double width = math.max(1.0, available - side * 2);

        final List<ChapterParagraph> displayParagraphs = settings.paragraphIndent
            ? <ChapterParagraph>[
                for (final ChapterParagraph p in paragraphs)
                  ChapterParagraph(start: p.start, text: '　　${p.text}'),
              ]
            : paragraphs;

        final ChapterLayout layout = _layoutFor(
          paragraphs: displayParagraphs,
          style: style,
          width: width,
          spacing: spacing,
          scaler: scaler,
          indent: settings.paragraphIndent,
          letterSpacing: settings.letterSpacing,
        );

        Widget contentWidget;
        if (settings.pageMode != ReaderPageMode.scroll) {
          contentWidget = _ExactPagedChapterView(
            key: ValueKey<String>(
              'exact_${_reader!.revision}_${settings.pageMode.name}_${width.round()}_${constraints.maxHeight.round()}_${settings.fontSize}_${settings.paragraphIndent}',
            ),
            paragraphs: paragraphs,
            maxWidth: width,
            pageHeight: math.max(120, constraints.maxHeight - 52),
            sidePadding: side,
            spacing: spacing,
            style: style,
            scaler: scaler,
            palette: palette,
            pageMode: settings.pageMode,
            paragraphIndent: settings.paragraphIndent,
            onCharOffset: (int offset) {
              _lastCharOffset = offset;
              _reader?.onOffsetChanged(offset);
            },
            onCenterTap: () => setState(() => _menuVisible = !_menuVisible),
            onPrevChapter: () => unawaited(_go(_reader!.prev)),
            onNextChapter: () => unawaited(_go(_reader!.next)),
          );
        } else {
          contentWidget = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp:
                edgeTap ? (TapUpDetails d) => _onTapUp(d, available) : null,
            child: ListView.builder(
              controller: _scroll,
              padding:
                  EdgeInsets.fromLTRB(side, _topPadding, side, _bottomPadding),
              itemCount: layout.length,
              itemExtentBuilder: (int index, _) => layout.extentOf(index),
              itemBuilder: (BuildContext context, int index) => Padding(
                padding: EdgeInsets.only(bottom: spacing),
                child: Text(
                  layout.paragraphs[index].text,
                  textAlign: TextAlign.justify,
                  textScaler: scaler,
                  textHeightBehavior: const TextHeightBehavior(),
                  style: style,
                ),
              ),
            ),
          );
        }

        // 划词菜单：长按选词可复制、加高亮书签或直接创建替换净化规则。
        return SelectionArea(
          onSelectionChanged: (SelectedContent? content) {
            _selectedText = content?.plainText.trim() ?? '';
          },
          contextMenuBuilder: (
            BuildContext menuContext,
            SelectableRegionState selectableState,
          ) {
            final List<ContextMenuButtonItem> items =
                List<ContextMenuButtonItem>.of(
              selectableState.contextMenuButtonItems,
            );
            if (_selectedText.isNotEmpty) {
              final String picked = _selectedText;
              items.addAll(<ContextMenuButtonItem>[
                ContextMenuButtonItem(
                  label: '加书签',
                  onPressed: () {
                    selectableState.hideToolbar();
                    unawaited(_addBookmark(initialExcerpt: picked));
                  },
                ),
                ContextMenuButtonItem(
                  label: '建净化规则',
                  onPressed: () {
                    selectableState.hideToolbar();
                    unawaited(_quickReplaceRule(picked));
                  },
                ),
              ]);
            }
            return AdaptiveTextSelectionToolbar.buttonItems(
              anchors: selectableState.contextMenuAnchors,
              buttonItems: items,
            );
          },
          child: contentWidget,
        );
      },
    );
  }

  TextStyle _textStyle(ReaderSettings settings, ReaderPalette palette) {
    return TextStyle(
      inherit: false,
      color: palette.text,
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      letterSpacing: settings.letterSpacing == 0 ? null : settings.letterSpacing,
    );
  }

  ChapterLayout _layoutFor({
    required List<ChapterParagraph> paragraphs,
    required TextStyle style,
    required double width,
    required double spacing,
    required TextScaler scaler,
    required bool indent,
    required double letterSpacing,
  }) {
    final ReaderController reader = _reader!;
    final _LayoutKey key = _LayoutKey(
      revision: reader.revision,
      width: width,
      fontSize: style.fontSize ?? ReaderSettings.defaultFontSize,
      lineHeight: style.height ?? ReaderSettings.defaultLineHeight,
      spacing: spacing,
      scaler: scaler,
      indent: indent,
      letterSpacing: letterSpacing,
    );
    final ChapterLayout? cached = _layout;
    if (cached != null && _layoutKey == key) return cached;
    final ChapterLayout layout = ChapterLayout.measure(
      paragraphs: paragraphs,
      totalChars: reader.totalChars,
      style: style,
      maxWidth: width,
      textScaler: scaler,
      paragraphSpacing: spacing,
      topPadding: _topPadding,
      bottomPadding: _bottomPadding,
    );
    final bool reflow = cached != null && _layoutKey?.revision == key.revision;
    _layoutKey = key;
    _layout = layout;
    if (reflow) {
      final int anchor = _lastCharOffset;
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToChar(anchor));
    }
    return layout;
  }

  /// 1:1 复刻 funread-app 双层底部阅读菜单：
  /// 上层：上一章 / 章节进度 / 下一章；下层：目录 / 自动阅读 / 日夜间切换 / 界面排版 / 离线缓存。
  Widget _twoTierMenu(
    BuildContext context,
    ReaderController reader,
    ReaderSettings style,
    ReaderPalette palette,
  ) {
    final ButtonStyle buttonStyle = TextButton.styleFrom(
      foregroundColor: palette.text,
      disabledForegroundColor: palette.muted.withValues(alpha: 0.5),
    );
    final bool isNightTheme = style.theme == ReaderThemeId.night ||
        style.theme == ReaderThemeId.oled;
    return Material(
      color: palette.background,
      elevation: 4,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Divider(
              height: 0.5,
              thickness: 0.5,
              color: palette.muted.withValues(alpha: 0.25),
            ),
            SizedBox(
              height: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  TextButton(
                    style: buttonStyle,
                    onPressed: reader.hasPrev
                        ? () => unawaited(_go(reader.prev))
                        : null,
                    child: const Text('上一章'),
                  ),
                  TextButton(
                    style: buttonStyle,
                    onPressed: _openFullTocAndBookmarks,
                    child: Text(
                      '${reader.position + 1} / ${reader.chapters.length}',
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    style: buttonStyle,
                    onPressed: reader.hasNext
                        ? () => unawaited(_go(reader.next))
                        : null,
                    child: const Text('下一章'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  _ReaderMenuAction(
                    icon: 'ic_chapter_list',
                    label: '目录',
                    color: palette.text,
                    onTap: _openFullTocAndBookmarks,
                  ),
                  _ReaderMenuAction(
                    icon: _autoReading ? 'ic_auto_page_stop' : 'ic_auto_page',
                    label: _autoReading ? '停止' : '自动',
                    color: palette.text,
                    onTap: _toggleAutoRead,
                  ),
                  _ReaderMenuAction(
                    icon: 'ic_daytime',
                    label: isNightTheme ? '亮色' : '暗色',
                    color: palette.text,
                    onTap: () => unawaited(
                      _settings!.commit(
                        style.copyWith(
                          theme: isNightTheme
                              ? ReaderThemeId.day
                              : ReaderThemeId.night,
                        ),
                      ),
                    ),
                  ),
                  _ReaderMenuAction(
                    icon: 'ic_interface_setting',
                    label: '界面',
                    color: palette.text,
                    onTap: _openSettings,
                  ),
                  _ReaderMenuAction(
                    icon: 'ic_download',
                    label: '缓存',
                    color: palette.text,
                    onTap: _cacheBookOffline,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderMenuAction extends StatelessWidget {
  const _ReaderMenuAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FunReadIcon(icon, size: 20, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: color, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _ImmersiveHeader extends StatelessWidget {
  const _ImmersiveHeader({
    required this.bookName,
    required this.chapterTitle,
    required this.palette,
  });

  final String bookName;
  final String chapterTitle;
  final ReaderPalette palette;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                chapterTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.muted, fontSize: 11),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              bookName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImmersiveFooter extends StatelessWidget {
  const _ImmersiveFooter({
    required this.position,
    required this.totalChapters,
    required this.palette,
    required this.onTapProgress,
  });

  final int position;
  final int totalChapters;
  final ReaderPalette palette;
  final VoidCallback onTapProgress;

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final String clock =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return SafeArea(
      top: false,
      child: InkWell(
        onTap: onTapProgress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(clock, style: TextStyle(color: palette.muted, fontSize: 11)),
              Text(
                '${position + 1} / $totalChapters',
                style: TextStyle(color: palette.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

@immutable
class _LayoutKey {
  const _LayoutKey({
    required this.revision,
    required this.width,
    required this.fontSize,
    required this.lineHeight,
    required this.spacing,
    required this.scaler,
    required this.indent,
    required this.letterSpacing,
  });

  final int revision;
  final double width;
  final double fontSize;
  final double lineHeight;
  final double spacing;
  final TextScaler scaler;
  final bool indent;
  final double letterSpacing;

  @override
  bool operator ==(Object other) {
    return other is _LayoutKey &&
        other.revision == revision &&
        other.width == width &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.spacing == spacing &&
        other.scaler == scaler &&
        other.indent == indent &&
        other.letterSpacing == letterSpacing;
  }

  @override
  int get hashCode => Object.hash(
        revision,
        width,
        fontSize,
        lineHeight,
        spacing,
        scaler,
        indent,
        letterSpacing,
      );
}

class _TocSheet extends StatefulWidget {
  const _TocSheet({
    required this.chapters,
    required this.current,
    required this.palette,
    required this.onPick,
  });

  final List<Chapter> chapters;
  final int current;
  final ReaderPalette palette;
  final ValueChanged<int> onPick;

  @override
  State<_TocSheet> createState() => _TocSheetState();
}

class _TocSheetState extends State<_TocSheet> {
  static const double _itemExtent = 48;

  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: math.max(0.0, (widget.current - 2) * _itemExtent),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: ListView.builder(
        controller: _scroll,
        itemExtent: _itemExtent,
        itemCount: widget.chapters.length,
        itemBuilder: (BuildContext context, int index) {
          final bool reading = index == widget.current;
          final ReaderPalette palette = widget.palette;
          return ListTile(
            dense: true,
            leading: Text(
              '${index + 1}',
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
            title: Text(
              widget.chapters[index].name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: reading
                    ? Theme.of(context).colorScheme.primary
                    : palette.text,
              ),
            ),
            trailing: reading
                ? Icon(Icons.play_arrow,
                    size: 16, color: Theme.of(context).colorScheme.primary)
                : null,
            onTap: () => widget.onPick(index),
          );
        },
      ),
    );
  }
}

/// 逐行精确分页阅读视图（支持滑动 / 覆盖阴影 / 无动画三种模式 + 9 宫格轻点）。
class _ExactPagedChapterView extends StatefulWidget {
  const _ExactPagedChapterView({
    required this.paragraphs,
    required this.maxWidth,
    required this.pageHeight,
    required this.sidePadding,
    required this.spacing,
    required this.style,
    required this.scaler,
    required this.palette,
    required this.pageMode,
    required this.paragraphIndent,
    required this.onCharOffset,
    required this.onCenterTap,
    required this.onPrevChapter,
    required this.onNextChapter,
    super.key,
  });

  final List<ChapterParagraph> paragraphs;
  final double maxWidth;
  final double pageHeight;
  final double sidePadding;
  final double spacing;
  final TextStyle style;
  final TextScaler scaler;
  final ReaderPalette palette;
  final ReaderPageMode pageMode;
  final bool paragraphIndent;
  final ValueChanged<int> onCharOffset;
  final VoidCallback onCenterTap;
  final VoidCallback onPrevChapter;
  final VoidCallback onNextChapter;

  @override
  State<_ExactPagedChapterView> createState() => _ExactPagedChapterViewState();
}

class _ExactPagedChapterViewState extends State<_ExactPagedChapterView> {
  late final List<ReaderPageSlice> _pages = ExactChapterPaginator.paginate(
    paragraphs: widget.paragraphs,
    maxWidth: widget.maxWidth,
    maxHeight: widget.pageHeight,
    style: widget.style,
    textScaler: widget.scaler,
    paragraphSpacing: widget.spacing,
    paragraphIndent: widget.paragraphIndent,
  );
  late final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _turnPage(int delta) {
    final int next = _currentPage + delta;
    if (next < 0) {
      widget.onPrevChapter();
      return;
    }
    if (next >= _pages.length) {
      widget.onNextChapter();
      return;
    }
    if (widget.pageMode == ReaderPageMode.pagedNone) {
      _pageController.jumpToPage(next);
    } else {
      unawaited(
        _pageController.animateToPage(
          next,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (TapUpDetails details) {
            final double x = details.localPosition.dx;
            if (x < constraints.maxWidth * 0.25) {
              _turnPage(-1);
            } else if (x > constraints.maxWidth * 0.75) {
              _turnPage(1);
            } else {
              widget.onCenterTap();
            }
          },
          child: Column(
            children: <Widget>[
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: widget.pageMode == ReaderPageMode.pagedNone
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: _pages.length,
                  onPageChanged: (int page) {
                    setState(() => _currentPage = page);
                    widget.onCharOffset(_pages[page].startCharOffset);
                  },
                  itemBuilder: (BuildContext context, int pageIndex) {
                    final ReaderPageSlice slice = _pages[pageIndex];
                    final Widget pageCard = Container(
                      decoration: BoxDecoration(
                        color: widget.palette.background,
                        boxShadow: widget.pageMode == ReaderPageMode.pagedCover
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.16),
                                  blurRadius: 12,
                                  offset: const Offset(4, 0),
                                ),
                              ]
                            : null,
                      ),
                      padding: EdgeInsets.fromLTRB(
                        widget.sidePadding,
                        14,
                        widget.sidePadding,
                        10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          for (final PageSegment seg in slice.segments)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: seg.endsParagraph ? widget.spacing : 0,
                              ),
                              child: Text(
                                seg.text,
                                textAlign: TextAlign.justify,
                                textScaler: widget.scaler,
                                textHeightBehavior: const TextHeightBehavior(),
                                style: widget.style,
                              ),
                            ),
                        ],
                      ),
                    );
                    if (widget.pageMode != ReaderPageMode.pagedCover) {
                      return pageCard;
                    }
                    return AnimatedBuilder(
                      animation: _pageController,
                      child: pageCard,
                      builder: (BuildContext context, Widget? child) {
                        double offset = 0;
                        if (_pageController.hasClients &&
                            _pageController.position.haveDimensions) {
                          final double page = _pageController.page ?? 0;
                          if (pageIndex > page) {
                            offset = -(pageIndex - page) * constraints.maxWidth * 0.18;
                          }
                        }
                        return Transform.translate(
                          offset: Offset(offset, 0),
                          child: child,
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '第 ${_currentPage + 1} / ${_pages.length} 页',
                  style: TextStyle(color: widget.palette.muted, fontSize: 11),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
