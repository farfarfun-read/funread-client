import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../widgets/funread_icon.dart';

/// 1:1 复刻 funread-android RSS 订阅列表页。
class RssListScreen extends StatefulWidget {
  const RssListScreen({super.key});

  @override
  State<RssListScreen> createState() => _RssListScreenState();
}

class _RssListScreenState extends State<RssListScreen> {
  List<RssSubscription> _subs = const <RssSubscription>[];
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

  Future<void> _load() async {
    final FunreadApi api = AppScope.of(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<RssSubscription> items = await api.rss.listSubscriptions();
      if (!mounted) return;
      setState(() {
        _subs = items;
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

  Future<void> _addFeedDialog() async {
    final TextEditingController urlCtrl = TextEditingController();
    final TextEditingController titleCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('添加 RSS / Atom 订阅'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Feed 地址',
                hintText: 'https://example.com/rss.xml',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: '标题（可选）'),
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
            child: const Text('订阅'),
          ),
        ],
      ),
    );
    final String url = urlCtrl.text.trim();
    final String title = titleCtrl.text.trim();
    urlCtrl.dispose();
    titleCtrl.dispose();
    if (ok != true || url.isEmpty || !mounted) return;
    try {
      await AppScope.of(context).api.rss.subscribeFeed(url, title: title);
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _unsubscribe(RssSubscription sub) async {
    try {
      await AppScope.of(context).api.rss.unsubscribe(sub.subId);
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('RSS 订阅'),
        actions: <Widget>[
          IconButton(
            tooltip: '添加订阅',
            onPressed: () => unawaited(_addFeedDialog()),
            icon: const FunReadIcon('ic_add', size: 22),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!))
                : _subs.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            FunReadIcon(
                              'ic_web_outline',
                              size: 48,
                              color: colors.textDisabled,
                            ),
                            const SizedBox(height: DesignTokens.spacingMd),
                            Text(
                              '还没有订阅源',
                              style: TextStyle(color: colors.secondaryText),
                            ),
                            const SizedBox(height: DesignTokens.spacingMd),
                            FilledButton(
                              onPressed: () => unawaited(_addFeedDialog()),
                              child: const Text('添加 Feed 订阅'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: _subs.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const Divider(),
                        itemBuilder: (BuildContext context, int index) {
                          final RssSubscription sub = _subs[index];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  colors.accent.withValues(alpha: 0.12),
                              child: FunReadIcon(
                                'ic_web_outline',
                                size: 20,
                                color: colors.accent,
                              ),
                            ),
                            title: Text(
                              sub.title.isEmpty ? sub.feedUrl : sub.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              sub.lastError.isNotEmpty
                                  ? '上次刷新失败：${sub.lastError}'
                                  : '已读 ${sub.readCount} 篇',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: IconButton(
                              tooltip: '退订',
                              onPressed: () => unawaited(_unsubscribe(sub)),
                              icon: const Icon(Icons.delete_outline, size: 18),
                            ),
                            onTap: () {
                              unawaited(
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute<void>(
                                    builder: (BuildContext context) =>
                                        RssArticlesScreen(subscription: sub),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
      ),
    );
  }
}

/// RSS 订阅文章列表页（支持分类切换与已读/收藏状态）。
class RssArticlesScreen extends StatefulWidget {
  const RssArticlesScreen({required this.subscription, super.key});

  final RssSubscription subscription;

  @override
  State<RssArticlesScreen> createState() => _RssArticlesScreenState();
}

class _RssArticlesScreenState extends State<RssArticlesScreen> {
  List<RssCategory> _categories = const <RssCategory>[];
  String _selectedCategory = '';
  List<RssArticle> _articles = const <RssArticle>[];
  bool _loading = true;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_init());
  }

  Future<void> _init() async {
    final FunreadApi api = AppScope.of(context).api;
    try {
      final List<RssCategory> cats =
          await api.rss.categories(widget.subscription.subId);
      if (mounted && cats.isNotEmpty) {
        setState(() {
          _categories = cats;
          _selectedCategory = cats.first.name;
        });
      }
    } catch (_) {}
    if (mounted) await _loadArticles();
  }

  Future<void> _loadArticles() async {
    final FunreadApi api = AppScope.of(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final RssArticlePage page = await api.rss.articles(
        widget.subscription.subId,
        category: _selectedCategory,
      );
      if (!mounted) return;
      setState(() {
        _articles = page.items;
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

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.subscription.title)),
      body: Column(
        children: <Widget>[
          if (_categories.length > 1)
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                itemCount: _categories.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int index) {
                  final RssCategory cat = _categories[index];
                  return ChoiceChip(
                    label: Text(cat.name),
                    selected: cat.name == _selectedCategory,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() => _selectedCategory = cat.name);
                      unawaited(_loadArticles());
                    },
                  );
                },
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : ListView.separated(
                        itemCount: _articles.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const Divider(),
                        itemBuilder: (BuildContext context, int index) {
                          final RssArticle item = _articles[index];
                          return ListTile(
                            title: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: item.read
                                    ? colors.summaryText
                                    : colors.primaryText,
                              ),
                            ),
                            subtitle: item.pubDate.isEmpty
                                ? null
                                : Text(
                                    item.pubDate,
                                    style: TextStyle(
                                      color: colors.summaryText,
                                      fontSize: 11,
                                    ),
                                  ),
                            trailing: item.favorited
                                ? Icon(Icons.star, size: 18, color: colors.accent)
                                : null,
                            onTap: () {
                              unawaited(
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute<void>(
                                    builder: (BuildContext context) =>
                                        RssArticleReaderScreen(
                                      subId: widget.subscription.subId,
                                      article: item,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

/// 纯跨端 RSS 文章正文阅读器（HTML 自动清洗为可读段落，全 6 端零 WebView 依赖）。
class RssArticleReaderScreen extends StatefulWidget {
  const RssArticleReaderScreen({
    required this.subId,
    required this.article,
    super.key,
  });

  final String subId;
  final RssArticle article;

  @override
  State<RssArticleReaderScreen> createState() => _RssArticleReaderScreenState();
}

class _RssArticleReaderScreenState extends State<RssArticleReaderScreen> {
  RssArticleDetail? _detail;
  bool _loading = true;
  bool _favorited = false;
  String? _error;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _favorited = widget.article.favorited;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final FunreadApi api = AppScope.of(context).api;
    unawaited(
      api.rss
          .markRead(
            widget.subId,
            widget.article.articleKey,
            title: widget.article.title,
            link: widget.article.link,
          )
          .catchError((_) {}),
    );
    try {
      final RssArticleDetail detail = await api.rss.articleDetail(
        widget.subId,
        link: widget.article.link,
        title: widget.article.title,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _favorited = detail.favorited;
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

  Future<void> _toggleFav() async {
    final bool next = !_favorited;
    setState(() => _favorited = next);
    try {
      await AppScope.of(context).api.rss.setFavorite(
            widget.subId,
            widget.article.articleKey,
            favorited: next,
            title: widget.article.title,
            link: widget.article.link,
          );
    } on ApiException {
      if (mounted) setState(() => _favorited = !next);
    }
  }

  static String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    final String bodyText = _stripHtml(
      _detail?.contentHtml.isNotEmpty == true
          ? _detail!.contentHtml
          : (_detail?.description ?? widget.article.description),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.article.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            tooltip: _favorited ? '取消收藏' : '收藏',
            onPressed: () => unawaited(_toggleFav()),
            icon: Icon(_favorited ? Icons.star : Icons.star_border),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && bodyText.isEmpty
              ? Center(child: Text(_error!))
              : ListView(
                  padding: const EdgeInsets.all(DesignTokens.spacingLg),
                  children: <Widget>[
                    Text(
                      widget.article.title,
                      style: TextStyle(
                        color: colors.primaryText,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (widget.article.pubDate.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        widget.article.pubDate,
                        style: TextStyle(
                          color: colors.summaryText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const Divider(height: 24),
                    SelectableText(
                      bodyText.isEmpty ? '（该文章仅包含外链摘要）' : bodyText,
                      style: TextStyle(
                        color: colors.primaryText,
                        fontSize: 15,
                        height: 1.75,
                      ),
                    ),
                  ],
                ),
    );
  }
}
