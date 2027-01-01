import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';
import '../widgets/funread_icon.dart';

/// 1:1 复刻 funread-android `BookSourceManageScreen`（后端 `/api/v1/pool` 驱动）：
/// 书源搜索、启停开关、导入 Legado 书源 JSON、可视化规则编辑与单源四阶段调试。
class BookSourceManageScreen extends StatefulWidget {
  const BookSourceManageScreen({super.key});

  @override
  State<BookSourceManageScreen> createState() => _BookSourceManageScreenState();
}

class _BookSourceManageScreenState extends State<BookSourceManageScreen> {
  final TextEditingController _query = TextEditingController();
  List<PoolSource> _items = const <PoolSource>[];
  int _total = 0;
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
      final ({List<PoolSource> items, int total}) page =
          await api.pool.listSources(q: _query.text.trim());
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _total = page.total;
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

  Future<void> _toggleSource(PoolSource source, bool enabled) async {
    try {
      await AppScope.of(context)
          .api
          .pool
          .patchSource(source.sourceType, source.urlId, enabled: enabled);
      if (!mounted) return;
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _importDialog() async {
    final TextEditingController jsonCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('导入 Legado 书源 JSON'),
        content: TextField(
          controller: jsonCtrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: '粘贴单个书源 JSON 对象或书源数组 [...] ',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    final String raw = jsonCtrl.text.trim();
    jsonCtrl.dispose();
    if (ok != true || raw.isEmpty || !mounted) return;
    try {
      final Object? decoded = jsonDecode(raw);
      final List<Map<String, dynamic>> payloads = decoded is List
          ? <Map<String, dynamic>>[
              for (final Object? item in decoded)
                if (item is Map) item.cast<String, dynamic>(),
            ]
          : decoded is Map
              ? <Map<String, dynamic>>[decoded.cast<String, dynamic>()]
              : const <Map<String, dynamic>>[];
      if (payloads.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未解析到有效书源 JSON')),
        );
        return;
      }
      final int count =
          await AppScope.of(context).api.pool.importSources(payloads);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导入 $count 条书源并完成扫描')),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：$error')));
    }
  }

  void _openEditor(PoolSource source) {
    unawaited(
      Navigator.of(context)
          .push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              BookSourceEditScreen(source: source),
        ),
      )
          .then((_) {
        if (mounted) unawaited(_load());
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('书源管理（$_total）'),
        actions: <Widget>[
          IconButton(
            tooltip: '导入书源 JSON',
            onPressed: () => unawaited(_importDialog()),
            icon: const FunReadIcon('ic_import', size: 22),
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
                hintText: '搜索书源名称或域名',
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
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const Divider(),
                        itemBuilder: (BuildContext context, int index) {
                          final PoolSource source = _items[index];
                          return ListTile(
                            onTap: () => _openEditor(source),
                            title: Text(
                              source.name.isEmpty
                                  ? '源 #${source.urlId}'
                                  : source.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              <String>[
                                if (source.domain.isNotEmpty) source.domain,
                                if (source.hasExplore) '含发现',
                                if (source.failCount > 0)
                                  '失败 ${source.failCount} 次',
                              ].join(' · '),
                              style: TextStyle(
                                color: colors.secondaryText,
                                fontSize: 12,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  tooltip: '编辑规则',
                                  onPressed: () => _openEditor(source),
                                  icon: const FunReadIcon('ic_edit', size: 18),
                                ),
                                IconButton(
                                  tooltip: '调试书源',
                                  onPressed: () {
                                    unawaited(
                                      Navigator.of(context).push<void>(
                                        MaterialPageRoute<void>(
                                          builder: (BuildContext context) =>
                                              BookSourceDebugScreen(
                                            source: source,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const FunReadIcon('ic_bug_report',
                                      size: 20),
                                ),
                                Switch(
                                  value: source.enabled,
                                  onChanged: (bool v) =>
                                      unawaited(_toggleSource(source, v)),
                                ),
                              ],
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

/// 1:1 复刻 funread-android `BookSourceEditScreen`：
/// 可视化分区（基本 / 搜索 / 发现 / 详情 / 目录 / 正文 / JSON）编辑并保存回服务端。
class BookSourceEditScreen extends StatefulWidget {
  const BookSourceEditScreen({required this.source, super.key});

  final PoolSource source;

  @override
  State<BookSourceEditScreen> createState() => _BookSourceEditScreenState();
}

class _BookSourceEditScreenState extends State<BookSourceEditScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 6, vsync: this);
  JsonMap _rules = <String, dynamic>{};
  String _updatedAt = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _initialized = false;

  final Map<String, TextEditingController> _fields =
      <String, TextEditingController>{};
  final TextEditingController _rawJsonCtrl = TextEditingController();

  static const List<({String tab, List<({String key, String label})> fields})>
      _sections = <({String tab, List<({String key, String label})> fields})>[
    (
      tab: '基本',
      fields: <({String key, String label})>[
        (key: 'bookSourceName', label: '书源名称'),
        (key: 'bookSourceUrl', label: '书源地址 (URL)'),
        (key: 'bookSourceGroup', label: '书源分组'),
        (key: 'bookSourceComment', label: '书源注释'),
        (key: 'header', label: '请求头 (Header JSON)'),
      ],
    ),
    (
      tab: '搜索',
      fields: <({String key, String label})>[
        (key: 'searchUrl', label: '搜索地址 (searchUrl)'),
        (key: 'ruleSearch.bookList', label: '书籍列表规则'),
        (key: 'ruleSearch.name', label: '书名规则'),
        (key: 'ruleSearch.author', label: '作者规则'),
        (key: 'ruleSearch.bookUrl', label: '详情页 URL 规则'),
        (key: 'ruleSearch.coverUrl', label: '封面 URL 规则'),
        (key: 'ruleSearch.lastChapter', label: '最新章节规则'),
      ],
    ),
    (
      tab: '发现',
      fields: <({String key, String label})>[
        (key: 'exploreUrl', label: '发现地址 (exploreUrl)'),
        (key: 'ruleExplore.bookList', label: '发现列表规则'),
        (key: 'ruleExplore.name', label: '书名规则'),
        (key: 'ruleExplore.author', label: '作者规则'),
        (key: 'ruleExplore.bookUrl', label: '详情页 URL 规则'),
      ],
    ),
    (
      tab: '详情目录',
      fields: <({String key, String label})>[
        (key: 'ruleBookInfo.name', label: '详情-书名'),
        (key: 'ruleBookInfo.author', label: '详情-作者'),
        (key: 'ruleBookInfo.intro', label: '详情-简介'),
        (key: 'ruleBookInfo.coverUrl', label: '详情-封面'),
        (key: 'ruleBookInfo.tocUrl', label: '详情-目录地址'),
        (key: 'ruleToc.chapterList', label: '目录-章节列表'),
        (key: 'ruleToc.chapterName', label: '目录-章节名'),
        (key: 'ruleToc.chapterUrl', label: '目录-章节地址'),
      ],
    ),
    (
      tab: '正文',
      fields: <({String key, String label})>[
        (key: 'ruleContent.content', label: '正文内容规则'),
        (key: 'ruleContent.nextContentUrl', label: '正文下一页规则'),
        (key: 'ruleContent.replaceRegex', label: '正文替换净化正则'),
      ],
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_load());
  }

  @override
  void dispose() {
    _tabs.dispose();
    _rawJsonCtrl.dispose();
    for (final TextEditingController ctrl in _fields.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  String _readField(JsonMap rules, String dottedKey) {
    final List<String> parts = dottedKey.split('.');
    Object? cur = rules;
    for (final String p in parts) {
      if (cur is Map) {
        cur = cur[p];
      } else {
        return '';
      }
    }
    return cur == null ? '' : '$cur';
  }

  void _writeField(JsonMap rules, String dottedKey, String value) {
    final List<String> parts = dottedKey.split('.');
    if (parts.length == 1) {
      rules[parts[0]] = value;
      return;
    }
    final Map<String, dynamic> nested = rules[parts[0]] is Map
        ? Map<String, dynamic>.from(rules[parts[0]] as Map)
        : <String, dynamic>{};
    nested[parts[1]] = value;
    rules[parts[0]] = nested;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ({JsonMap rules, String updatedAt}) res = await AppScope.of(context)
          .api
          .pool
          .getRules(widget.source.sourceType, widget.source.urlId);
      if (!mounted) return;
      _rules = Map<String, dynamic>.from(res.rules);
      _updatedAt = res.updatedAt;
      for (final section in _sections) {
        for (final field in section.fields) {
          (_fields[field.key] ??= TextEditingController()).text =
              _readField(_rules, field.key);
        }
      }
      _rawJsonCtrl.text = const JsonEncoder.withIndent('  ').convert(_rules);
      setState(() => _loading = false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    JsonMap payload;
    if (_tabs.index == 5) {
      try {
        final Object? decoded = jsonDecode(_rawJsonCtrl.text);
        if (decoded is! Map) throw const FormatException('根节点必须是 JSON 对象');
        payload = decoded.cast<String, dynamic>();
      } catch (error) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('JSON 格式错误：$error')));
        return;
      }
    } else {
      payload = Map<String, dynamic>.from(_rules);
      for (final MapEntry<String, TextEditingController> entry
          in _fields.entries) {
        _writeField(payload, entry.key, entry.value.text);
      }
    }

    setState(() => _saving = true);
    try {
      final ({JsonMap rules, String updatedAt}) saved =
          await AppScope.of(context).api.pool.saveRules(
                widget.source.sourceType,
                widget.source.urlId,
                rules: payload,
                updatedAt: _updatedAt,
              );
      if (!mounted) return;
      _rules = Map<String, dynamic>.from(saved.rules);
      _updatedAt = saved.updatedAt;
      _rawJsonCtrl.text = const JsonEncoder.withIndent('  ').convert(_rules);
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('书源规则已保存')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('编辑书源：${widget.source.name}'),
        actions: <Widget>[
          IconButton(
            tooltip: '调试该书源',
            onPressed: () {
              unawaited(
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        BookSourceDebugScreen(source: widget.source),
                  ),
                ),
              );
            },
            icon: const FunReadIcon('ic_bug_report', size: 20),
          ),
          IconButton(
            tooltip: '保存规则',
            onPressed: _loading || _saving ? null : () => unawaited(_save()),
            icon: const FunReadIcon('ic_save', size: 20),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: colors.accent,
          unselectedLabelColor: colors.secondaryText,
          indicatorColor: colors.accent,
          tabs: <Widget>[
            for (final section in _sections) Tab(text: section.tab),
            const Tab(text: '原始 JSON'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : TabBarView(
                  controller: _tabs,
                  children: <Widget>[
                    for (final section in _sections)
                      ListView(
                        padding: const EdgeInsets.all(DesignTokens.spacingLg),
                        children: <Widget>[
                          for (final field in section.fields) ...<Widget>[
                            TextField(
                              controller: _fields[field.key],
                              maxLines: field.key == 'exploreUrl' ||
                                      field.key == 'header'
                                  ? 4
                                  : 2,
                              minLines: 1,
                              decoration:
                                  InputDecoration(labelText: field.label),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    Padding(
                      padding: const EdgeInsets.all(DesignTokens.spacingLg),
                      child: TextField(
                        controller: _rawJsonCtrl,
                        expands: true,
                        maxLines: null,
                        minLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                        decoration: const InputDecoration(
                          labelText: '完整书源 JSON',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

/// 1:1 复刻 funread-android `BookSourceDebugScreen`：
/// 服务端四阶段单源追踪（搜索 → 详情 → 目录 → 首章正文），输出耗时与解析摘要。
class BookSourceDebugScreen extends StatefulWidget {
  const BookSourceDebugScreen({required this.source, super.key});

  final PoolSource source;

  @override
  State<BookSourceDebugScreen> createState() => _BookSourceDebugScreenState();
}

class _BookSourceDebugScreenState extends State<BookSourceDebugScreen> {
  final TextEditingController _keyword = TextEditingController(text: '诡秘');
  PoolDebugResult? _result;
  bool _running = false;
  String? _error;

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _runDebug() async {
    final String kw = _keyword.text.trim();
    if (kw.isEmpty) return;
    setState(() {
      _running = true;
      _error = null;
      _result = null;
    });
    try {
      final PoolDebugResult res = await AppScope.of(context)
          .api
          .pool
          .debugSource(urlId: widget.source.urlId, keyword: kw);
      if (!mounted) return;
      setState(() {
        _result = res;
        _running = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('调试：${widget.source.name}')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(DesignTokens.spacingLg),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _keyword,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => unawaited(_runDebug()),
                    decoration: const InputDecoration(
                      labelText: '调试关键词',
                      hintText: '输入书名测试搜索→详情→目录→正文',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _running ? null : () => unawaited(_runDebug()),
                  child: const Text('开始调试'),
                ),
              ],
            ),
          ),
          if (_running) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingLg),
              child: Text(
                _error!,
                style: const TextStyle(color: DesignTokens.arcoDanger),
              ),
            ),
          if (_result != null)
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(DesignTokens.spacingLg),
                itemCount: _result!.steps.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 8),
                itemBuilder: (BuildContext context, int index) {
                  final PoolDebugStep step = _result!.steps[index];
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        step.ok ? Icons.check_circle : Icons.error,
                        color: step.ok
                            ? const Color(0xFF00B42A)
                            : DesignTokens.arcoDanger,
                      ),
                      title: Text('${step.stage}（${step.elapsedMs} ms）'),
                      subtitle: Text(
                        step.error.isNotEmpty ? step.error : step.summary,
                        style: TextStyle(
                          color: step.error.isNotEmpty
                              ? DesignTokens.arcoDanger
                              : colors.secondaryText,
                          fontSize: 12,
                        ),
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
