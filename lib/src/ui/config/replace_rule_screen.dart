import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';

/// 1:1 复刻 funread-android `ReplaceRuleScreen`：
/// 净化规则列表、启停开关、新增/编辑/删除，以及在线规则即时测试器。
class ReplaceRuleScreen extends StatefulWidget {
  const ReplaceRuleScreen({super.key});

  @override
  State<ReplaceRuleScreen> createState() => _ReplaceRuleScreenState();
}

class _ReplaceRuleScreenState extends State<ReplaceRuleScreen> {
  List<ReplaceRule> _rules = const <ReplaceRule>[];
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
      final List<ReplaceRule> list = await api.features.listReplaceRules();
      if (!mounted) return;
      setState(() {
        _rules = list;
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

  Future<void> _toggleEnabled(ReplaceRule rule, bool enabled) async {
    final ReplaceRule next = rule.copyWith(isEnabled: enabled);
    try {
      await AppScope.of(context).api.features.updateReplaceRule(rule.id, next);
      if (!mounted) return;
      setState(() {
        _rules = <ReplaceRule>[
          for (final ReplaceRule item in _rules)
            if (item.id == rule.id) next else item,
        ];
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _deleteRule(ReplaceRule rule) async {
    try {
      await AppScope.of(context).api.features.deleteReplaceRule(rule.id);
      if (!mounted) return;
      setState(() {
        _rules = _rules.where((ReplaceRule item) => item.id != rule.id).toList();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _openEditor({ReplaceRule? existing}) async {
    final TextEditingController nameCtrl =
        TextEditingController(text: existing?.name ?? '');
    final TextEditingController groupCtrl =
        TextEditingController(text: existing?.group ?? '');
    final TextEditingController patternCtrl =
        TextEditingController(text: existing?.pattern ?? '');
    final TextEditingController replaceCtrl =
        TextEditingController(text: existing?.replacement ?? '');
    final TextEditingController scopeCtrl =
        TextEditingController(text: existing?.scope ?? '');
    final TextEditingController sampleCtrl = TextEditingController();

    bool isRegex = existing?.isRegex ?? true;
    bool scopeTitle = existing?.scopeTitle ?? false;
    bool scopeContent = existing?.scopeContent ?? true;
    String testPreview = '';

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) {
            Future<void> runTest() async {
              if (patternCtrl.text.isEmpty || sampleCtrl.text.isEmpty) return;
              try {
                final ReplaceRuleTestResult res = await AppScope.of(context)
                    .api
                    .features
                    .testReplaceRule(
                      text: sampleCtrl.text,
                      pattern: patternCtrl.text,
                      replacement: replaceCtrl.text,
                      isRegex: isRegex,
                    );
                setLocal(() {
                  testPreview = res.error.isNotEmpty
                      ? '错误：${res.error}'
                      : (res.matched ? '匹配成功：${res.result}' : '未命中');
                });
              } on ApiException catch (error) {
                setLocal(() => testPreview = error.message);
              }
            }

            return AlertDialog(
              title: Text(existing == null ? '新建替换净化规则' : '编辑替换净化规则'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: '规则名称'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: groupCtrl,
                      decoration: const InputDecoration(labelText: '分组（可选）'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: patternCtrl,
                      decoration: const InputDecoration(labelText: '匹配规则'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: replaceCtrl,
                      decoration: const InputDecoration(labelText: '替换为（留空即删除）'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: scopeCtrl,
                      decoration: const InputDecoration(
                        labelText: '作用范围（逗号分隔书名，留空全局）',
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('使用正则表达式'),
                      value: isRegex,
                      onChanged: (bool v) => setLocal(() => isRegex = v),
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('作用于正文'),
                      value: scopeContent,
                      onChanged: (bool v) => setLocal(() => scopeContent = v),
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('作用于标题'),
                      value: scopeTitle,
                      onChanged: (bool v) => setLocal(() => scopeTitle = v),
                    ),
                    const Divider(),
                    TextField(
                      controller: sampleCtrl,
                      decoration: InputDecoration(
                        labelText: '测试样本文本',
                        suffixIcon: TextButton(
                          onPressed: () => unawaited(runTest()),
                          child: const Text('测试'),
                        ),
                      ),
                    ),
                    if (testPreview.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          testPreview,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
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
            );
          },
        );
      },
    );

    final String name = nameCtrl.text.trim();
    final String group = groupCtrl.text.trim();
    final String pattern = patternCtrl.text;
    final String replacement = replaceCtrl.text;
    final String scope = scopeCtrl.text.trim();
    nameCtrl.dispose();
    groupCtrl.dispose();
    patternCtrl.dispose();
    replaceCtrl.dispose();
    scopeCtrl.dispose();
    sampleCtrl.dispose();

    if (ok != true || name.isEmpty || pattern.isEmpty || !mounted) return;
    final ReplaceRule rule = ReplaceRule(
      id: existing?.id ?? 0,
      name: name,
      group: group,
      pattern: pattern,
      replacement: replacement,
      scope: scope,
      scopeTitle: scopeTitle,
      scopeContent: scopeContent,
      isEnabled: existing?.isEnabled ?? true,
      isRegex: isRegex,
    );
    try {
      if (existing == null) {
        await AppScope.of(context).api.features.createReplaceRule(rule);
      } else {
        await AppScope.of(context)
            .api
            .features
            .updateReplaceRule(existing.id, rule);
      }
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
        title: const Text('替换净化规则'),
        actions: <Widget>[
          IconButton(
            tooltip: '新建规则',
            onPressed: () => unawaited(_openEditor()),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _rules.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            '暂无替换净化规则',
                            style: TextStyle(color: colors.secondaryText),
                          ),
                          const SizedBox(height: DesignTokens.spacingMd),
                          FilledButton(
                            onPressed: () => unawaited(_openEditor()),
                            child: const Text('新建第一条规则'),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: _rules.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const Divider(),
                      itemBuilder: (BuildContext context, int index) {
                        final ReplaceRule rule = _rules[index];
                        return ListTile(
                          title: Text(rule.name),
                          subtitle: Text(
                            '${rule.isRegex ? '[正则] ' : ''}${rule.pattern}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Switch(
                                value: rule.isEnabled,
                                onChanged: (bool v) =>
                                    unawaited(_toggleEnabled(rule, v)),
                              ),
                              IconButton(
                                tooltip: '删除',
                                onPressed: () => unawaited(_deleteRule(rule)),
                                icon: const Icon(Icons.delete_outline, size: 18),
                              ),
                            ],
                          ),
                          onTap: () => unawaited(_openEditor(existing: rule)),
                        );
                      },
                    ),
    );
  }
}
