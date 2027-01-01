import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';

/// 1:1 复刻 funread-android `AllBookmarkScreen`：
/// 搜索书签、按书籍分组展示、编辑笔记、删除与 Markdown 导出。
class AllBookmarkScreen extends StatefulWidget {
  const AllBookmarkScreen({super.key});

  @override
  State<AllBookmarkScreen> createState() => _AllBookmarkScreenState();
}

class _AllBookmarkScreenState extends State<AllBookmarkScreen> {
  final TextEditingController _query = TextEditingController();
  List<BookmarkItem> _items = const <BookmarkItem>[];
  bool _loading = true;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_load());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final FunreadApi api = AppScope.of(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<BookmarkItem> list =
          await api.features.listBookmarks(q: _query.text.trim());
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _editNote(BookmarkItem item) async {
    final TextEditingController ctrl = TextEditingController(text: item.content);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('编辑书签笔记'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: const InputDecoration(labelText: '笔记内容'),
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
    final String text = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context)
          .api
          .features
          .updateBookmark(item.id, content: text);
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _delete(BookmarkItem item) async {
    try {
      await AppScope.of(context).api.features.deleteBookmark(item.id);
      if (!mounted) return;
      setState(() {
        _items = _items.where((BookmarkItem b) => b.id != item.id).toList();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _exportMarkdown() {
    final StringBuffer buffer = StringBuffer('# FunRead 书签导出\n\n');
    for (final BookmarkItem item in _items) {
      buffer.writeln('## ${item.bookName} — ${item.chapterName}');
      if (item.bookText.isNotEmpty) buffer.writeln('> ${item.bookText}');
      if (item.content.isNotEmpty) buffer.writeln('\n${item.content}');
      buffer.writeln();
    }
    final String md = buffer.toString();
    unawaited(Clipboard.setData(ClipboardData(text: md)));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已将全部书签 Markdown 复制到剪贴板')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('所有书签'),
        actions: <Widget>[
          if (_items.isNotEmpty)
            IconButton(
              tooltip: '导出 Markdown',
              onPressed: _exportMarkdown,
              icon: const Icon(Icons.copy_all_outlined, size: 22),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => unawaited(_load()),
              decoration: InputDecoration(
                hintText: '搜索书名、章节、摘录或笔记',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: IconButton(
                  onPressed: () => unawaited(_load()),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : _items.isEmpty
                        ? Center(
                            child: Text(
                              '暂无书签',
                              style: TextStyle(color: colors.secondaryText),
                            ),
                          )
                        : ListView.separated(
                            padding:
                                const EdgeInsets.all(DesignTokens.spacingMd),
                            itemCount: _items.length,
                            separatorBuilder:
                                (BuildContext context, int index) =>
                                    const SizedBox(height: 8),
                            itemBuilder: (BuildContext context, int index) {
                              final BookmarkItem item = _items[index];
                              return Card(
                                child: ListTile(
                                  title: Text(
                                    '${item.bookName} · ${item.chapterName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      if (item.bookText.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(
                                            item.bookText,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colors.secondaryText,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      if (item.content.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(
                                            '笔记：${item.content}',
                                            style: TextStyle(
                                              color: colors.accent,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      IconButton(
                                        tooltip: '编辑笔记',
                                        onPressed: () =>
                                            unawaited(_editNote(item)),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 18),
                                      ),
                                      IconButton(
                                        tooltip: '删除',
                                        onPressed: () =>
                                            unawaited(_delete(item)),
                                        icon: const Icon(Icons.delete_outline,
                                            size: 18),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
