import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../offline/offline_download_controller.dart';
import '../../offline/offline_models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../book_cover.dart';
import '../widgets/funread_icon.dart';

/// 本地单本小说离线缓存管理页：展示每本书本地缓存章数与占用空间，支持单本清理与全部清理。
class OfflineStorageScreen extends StatefulWidget {
  const OfflineStorageScreen({super.key});

  @override
  State<OfflineStorageScreen> createState() => _OfflineStorageScreenState();
}

class _OfflineStorageScreenState extends State<OfflineStorageScreen> {
  List<OfflineBookSummary> _items = const <OfflineBookSummary>[];
  bool _loading = true;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final OfflineDownloadController offline = AppScope.of(context).offline;
    final List<OfflineBookSummary> list = await offline.store.listBooks();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  Future<void> _clearBook(OfflineBookSummary item) async {
    await AppScope.of(context).offline.clearBook(item.meta.bookKey);
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _clearAll() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清理全部离线缓存'),
        content: const Text('仅清理本机离线章节正文，不影响服务端书架与阅读进度。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppScope.of(context).offline.clearAll();
    if (!mounted) return;
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    int totalBytes = 0;
    int totalChapters = 0;
    for (final OfflineBookSummary item in _items) {
      totalBytes += item.bytes;
      totalChapters += item.cachedCount;
    }
    final String totalSizeLabel = totalBytes < 1024 * 1024
        ? '${(totalBytes / 1024).toStringAsFixed(1)} KB'
        : '${(totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB';

    return Scaffold(
      appBar: AppBar(
        title: const Text('本地离线缓存'),
        actions: <Widget>[
          if (_items.isNotEmpty)
            TextButton(
              onPressed: () => unawaited(_clearAll()),
              child: const Text('全部清理'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      FunReadIcon(
                        'ic_download_line',
                        size: 48,
                        color: colors.textDisabled,
                      ),
                      const SizedBox(height: DesignTokens.spacingMd),
                      Text(
                        '暂无本地离线缓存',
                        style: TextStyle(color: colors.secondaryText),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: <Widget>[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: DesignTokens.spacingLg,
                        vertical: DesignTokens.spacingMd,
                      ),
                      color: colors.bottomBackground,
                      child: Text(
                        '共 ${_items.length} 本书 · $totalChapters 章 · 占用 $totalSizeLabel',
                        style:
                            TextStyle(color: colors.secondaryText, fontSize: 13),
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const Divider(),
                        itemBuilder: (BuildContext context, int index) {
                          final OfflineBookSummary item = _items[index];
                          return ListTile(
                            leading: ClipRRect(
                              borderRadius: DesignTokens.borderRadiusSm,
                              child: BookCover(
                                url: item.meta.coverUrl,
                                width: 42,
                                height: 58,
                              ),
                            ),
                            title: Text(
                              item.meta.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '已缓存 ${item.cachedCount} 章 · ${item.formattedSize}',
                              style: TextStyle(
                                color: colors.secondaryText,
                                fontSize: 12,
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: '清理本书缓存',
                              onPressed: () => unawaited(_clearBook(item)),
                              icon: const Icon(Icons.delete_outline, size: 20),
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
