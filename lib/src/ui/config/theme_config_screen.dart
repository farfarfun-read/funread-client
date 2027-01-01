import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../config/settings_store.dart';
import '../../models/models.dart';
import '../../state/theme_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';

/// 1:1 复刻 funread-android `ThemeConfigScreen`：
/// 4 档主题模式、预设强调色、RGB/HEX 自由取色器（日/夜强调色/背景色/底栏色）、
/// 自定义命名主题库（保存/切换/导出/导入）、底栏定制与跨端云同步。
class ThemeConfigScreen extends StatefulWidget {
  const ThemeConfigScreen({this.settingsStore, super.key});

  final SettingsStore? settingsStore;

  @override
  State<ThemeConfigScreen> createState() => _ThemeConfigScreenState();
}

class _ThemeConfigScreenState extends State<ThemeConfigScreen> {
  static const List<({String name, Color day, Color night})> _accentPresets =
      <({String name, Color day, Color night})>[
    (name: 'Arco 蓝', day: Color(0xFF165DFF), night: Color(0xFF3C7EFF)),
    (name: '翠绿', day: Color(0xFF00B42A), night: Color(0xFF23C343)),
    (name: '琥珀橙', day: Color(0xFFFF7D00), night: Color(0xFFFF9A2E)),
    (name: '绛紫', day: Color(0xFF722ED1), night: Color(0xFF8D4EDA)),
    (name: '绯红', day: Color(0xFFF53F3F), night: Color(0xFFF76560)),
    (name: '石墨灰', day: Color(0xFF4E5969), night: Color(0xFF86909C)),
  ];

  late final SettingsStore _store = widget.settingsStore ?? SettingsStore();
  List<({String name, AppThemeConfig config})> _presets =
      const <({String name, AppThemeConfig config})>[];
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    unawaited(_loadPresets());
  }

  Future<void> _loadPresets() async {
    final List<JsonMap> raw = await _store.loadThemePresets();
    if (!mounted) return;
    setState(() {
      _presets = <({String name, AppThemeConfig config})>[
        for (final JsonMap item in raw)
          (
            name: item['name'] is String ? item['name'] as String : '未命名主题',
            config: AppThemeConfig.fromJson(asMap(item['config'])),
          ),
      ];
    });
  }

  Future<void> _persistPresets() async {
    await _store.saveThemePresets(<JsonMap>[
      for (final item in _presets)
        <String, dynamic>{
          'name': item.name,
          'config': item.config.toJson(),
        },
    ]);
  }

  Future<void> _pickColor({
    required String title,
    required Color initial,
    required ValueChanged<Color> onPicked,
  }) async {
    final Color? picked = await showDialog<Color>(
      context: context,
      builder: (BuildContext dialogContext) => _RgbHexColorPickerDialog(
        title: title,
        initial: initial,
      ),
    );
    if (picked != null) onPicked(picked);
  }

  Future<void> _saveCurrentAsPreset(AppThemeConfig config) async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => const _SingleTextDialog(
        title: '保存为自定义主题',
        labelText: '主题名称',
        hintText: '例如：护眼米白 / 深海蓝',
        confirmLabel: '保存',
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    setState(() {
      _presets = <({String name, AppThemeConfig config})>[
        ..._presets,
        (name: name, config: config),
      ];
    });
    await _persistPresets();
  }

  Future<void> _importThemeJson(ThemeController theme) async {
    final String? raw = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => const _SingleTextDialog(
        title: '导入主题 JSON',
        hintText: '粘贴导出的主题 JSON',
        confirmLabel: '应用',
        maxLines: 5,
      ),
    );
    if (raw == null || raw.isEmpty || !mounted) return;
    try {
      final AppThemeConfig parsed = AppThemeConfig.fromJson(asMap(jsonDecode(raw)));
      await theme.update(parsed);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已导入并应用主题')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('主题 JSON 无效：$error')));
    }
  }

  Future<void> _uploadCloud(BuildContext context) async {
    final AppServices services = AppScope.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await services.api.features.savePreferences(<String, dynamic>{
        'theme': services.theme.config.toJson(),
        'reader': services.readerSettings.value.toJson(),
        'presets': <JsonMap>[
          for (final item in _presets)
            <String, dynamic>{
              'name': item.name,
              'config': item.config.toJson(),
            },
        ],
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('已将主题、预设库与排版配置上传至服务端')),
      );
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _restoreCloud(BuildContext context) async {
    final AppServices services = AppScope.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final JsonMap data = await services.api.features.getPreferences();
      if (data['theme'] is Map) {
        await services.theme.update(
          AppThemeConfig.fromJson(asMap(data['theme'])),
        );
      }
      if (data['reader'] is Map) {
        await services.readerSettings.commit(
          ReaderSettings.fromJson(asMap(data['reader'])),
        );
      }
      if (data['presets'] is List) {
        final List<JsonMap> restored = <JsonMap>[
          for (final Object? item in data['presets'] as List<dynamic>)
            if (item is Map) item.cast<String, dynamic>(),
        ];
        await _store.saveThemePresets(restored);
        if (mounted) await _loadPresets();
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('已从服务端恢复主题与排版配置')),
      );
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeController theme = AppScope.of(context).theme;
    final AppColors colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('主题与外观设置'),
        actions: <Widget>[
          IconButton(
            tooltip: '导出当前主题 JSON',
            onPressed: () {
              unawaited(
                Clipboard.setData(
                  ClipboardData(text: jsonEncode(theme.config.toJson())),
                ),
              );
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已复制当前主题 JSON')),
              );
            },
            icon: const Icon(Icons.copy, size: 20),
          ),
          IconButton(
            tooltip: '导入主题 JSON',
            onPressed: () => unawaited(_importThemeJson(theme)),
            icon: const Icon(Icons.file_download_outlined, size: 22),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: theme,
        builder: (BuildContext context, Widget? child) {
          final AppThemeConfig config = theme.config;
          return ListView(
            padding: const EdgeInsets.all(DesignTokens.spacingLg),
            children: <Widget>[
              Text(
                '主题模式',
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final AppThemeMode mode in AppThemeMode.values)
                    ChoiceChip(
                      label: Text(mode.label),
                      selected: config.mode == mode,
                      onSelected: (_) => unawaited(theme.setMode(mode)),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                '强调色预设',
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (final ({String name, Color day, Color night}) preset
                      in _accentPresets)
                    ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: preset.day),
                      label: Text(preset.name),
                      selected: config.dayAccent.toARGB32() ==
                          preset.day.toARGB32(),
                      onSelected: (_) => unawaited(
                        theme.update(
                          config.copyWith(
                            dayAccent: preset.day,
                            nightAccent: preset.night,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'RGB / HEX 自由取色',
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _ColorSwatchChip(
                    label: '日间强调色',
                    color: config.dayAccent,
                    onTap: () => unawaited(
                      _pickColor(
                        title: '日间强调色',
                        initial: config.dayAccent,
                        onPicked: (Color c) => unawaited(
                          theme.update(config.copyWith(dayAccent: c)),
                        ),
                      ),
                    ),
                  ),
                  _ColorSwatchChip(
                    label: '日间背景',
                    color: config.dayBackground,
                    onTap: () => unawaited(
                      _pickColor(
                        title: '日间背景色',
                        initial: config.dayBackground,
                        onPicked: (Color c) => unawaited(
                          theme.update(config.copyWith(dayBackground: c)),
                        ),
                      ),
                    ),
                  ),
                  _ColorSwatchChip(
                    label: '日间底栏',
                    color: config.dayBottomBackground,
                    onTap: () => unawaited(
                      _pickColor(
                        title: '日间底栏色',
                        initial: config.dayBottomBackground,
                        onPicked: (Color c) => unawaited(
                          theme.update(config.copyWith(dayBottomBackground: c)),
                        ),
                      ),
                    ),
                  ),
                  _ColorSwatchChip(
                    label: '夜间强调色',
                    color: config.nightAccent,
                    onTap: () => unawaited(
                      _pickColor(
                        title: '夜间强调色',
                        initial: config.nightAccent,
                        onPicked: (Color c) => unawaited(
                          theme.update(config.copyWith(nightAccent: c)),
                        ),
                      ),
                    ),
                  ),
                  _ColorSwatchChip(
                    label: '夜间背景',
                    color: config.nightBackground,
                    onTap: () => unawaited(
                      _pickColor(
                        title: '夜间背景色',
                        initial: config.nightBackground,
                        onPicked: (Color c) => unawaited(
                          theme.update(config.copyWith(nightBackground: c)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '我的主题库（${_presets.length}）',
                      style: TextStyle(
                        color: colors.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => unawaited(_saveCurrentAsPreset(config)),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('保存当前配色'),
                  ),
                ],
              ),
              if (_presets.isEmpty)
                Text(
                  '可调整 RGB 配色后点击「保存当前配色」建立自己的主题库。',
                  style: TextStyle(color: colors.summaryText, fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (int i = 0; i < _presets.length; i++)
                      InputChip(
                        avatar: CircleAvatar(
                          backgroundColor: _presets[i].config.dayAccent,
                        ),
                        label: Text(_presets[i].name),
                        onPressed: () =>
                            unawaited(theme.update(_presets[i].config)),
                        onDeleted: () {
                          setState(() {
                            _presets = <({String name, AppThemeConfig config})>[
                              for (int j = 0; j < _presets.length; j++)
                                if (j != i) _presets[j],
                            ];
                          });
                          unawaited(_persistPresets());
                        },
                      ),
                  ],
                ),
              const SizedBox(height: 20),
              Text(
                '导航栏样式',
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final NavLabelMode mode in NavLabelMode.values)
                    ChoiceChip(
                      label: Text('标签：${mode.label}'),
                      selected: config.bottomBarLabelMode == mode,
                      onSelected: (_) => unawaited(
                        theme.update(config.copyWith(bottomBarLabelMode: mode)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  const SizedBox(width: 72, child: Text('底栏高度')),
                  Expanded(
                    child: Slider(
                      value: config.bottomBarHeight.toDouble(),
                      min: 44,
                      max: 72,
                      divisions: 14,
                      label: '${config.bottomBarHeight}dp',
                      onChanged: (double v) => unawaited(
                        theme.update(
                          config.copyWith(bottomBarHeight: v.round()),
                        ),
                      ),
                    ),
                  ),
                  Text('${config.bottomBarHeight}'),
                ],
              ),
              Row(
                children: <Widget>[
                  const SizedBox(width: 72, child: Text('图标尺寸')),
                  Expanded(
                    child: Slider(
                      value: config.bottomBarIconSize.toDouble(),
                      min: 18,
                      max: 32,
                      divisions: 7,
                      label: '${config.bottomBarIconSize}dp',
                      onChanged: (double v) => unawaited(
                        theme.update(
                          config.copyWith(bottomBarIconSize: v.round()),
                        ),
                      ),
                    ),
                  ),
                  Text('${config.bottomBarIconSize}'),
                ],
              ),
              const Divider(height: 28),
              Text(
                '跨端云同步',
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton(
                      onPressed: () => unawaited(_uploadCloud(context)),
                      child: const Text('上传到云端'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => unawaited(_restoreCloud(context)),
                      child: const Text('从云端恢复'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  const _ColorSwatchChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.grey.shade400),
        ),
      ),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _RgbHexColorPickerDialog extends StatefulWidget {
  const _RgbHexColorPickerDialog({
    required this.title,
    required this.initial,
  });

  final String title;
  final Color initial;

  @override
  State<_RgbHexColorPickerDialog> createState() =>
      _RgbHexColorPickerDialogState();
}

class _RgbHexColorPickerDialogState extends State<_RgbHexColorPickerDialog> {
  late int _r;
  late int _g;
  late int _b;
  late final TextEditingController _hexCtrl;

  static String _hexOf(int rv, int gv, int bv) =>
      '#${rv.toRadixString(16).padLeft(2, '0')}'
              '${gv.toRadixString(16).padLeft(2, '0')}'
              '${bv.toRadixString(16).padLeft(2, '0')}'
          .toUpperCase();

  @override
  void initState() {
    super.initState();
    _r = (widget.initial.r * 255).round().clamp(0, 255);
    _g = (widget.initial.g * 255).round().clamp(0, 255);
    _b = (widget.initial.b * 255).round().clamp(0, 255);
    _hexCtrl = TextEditingController(text: _hexOf(_r, _g, _b));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  void _applyHexInput(String val) {
    final String clean = val.trim().replaceFirst('#', '');
    if (clean.length != 6) return;
    final int? parsed = int.tryParse(clean, radix: 16);
    if (parsed == null) return;
    setState(() {
      _r = (parsed >> 16) & 0xFF;
      _g = (parsed >> 8) & 0xFF;
      _b = parsed & 0xFF;
    });
  }

  Widget _rgbSlider(
    String label,
    int value,
    Color color,
    ValueChanged<int> onChanged,
  ) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 20,
          child: Text(label, style: TextStyle(color: color)),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            activeColor: color,
            onChanged: (double v) => onChanged(v.round()),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text('$value', textAlign: TextAlign.end),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color preview = Color.fromARGB(255, _r, _g, _b);
    final bool light = preview.computeLuminance() >= 0.5;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              height: 52,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: preview,
                borderRadius: DesignTokens.borderRadiusDefault,
                border: Border.all(color: Colors.grey.shade400),
              ),
              child: Text(
                _hexOf(_r, _g, _b),
                style: TextStyle(
                  color: light ? Colors.black : Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _hexCtrl,
              decoration: const InputDecoration(
                labelText: 'HEX 颜色（如 #165DFF）',
              ),
              onChanged: _applyHexInput,
              onSubmitted: _applyHexInput,
            ),
            _rgbSlider('R', _r, Colors.red, (int v) {
              setState(() {
                _r = v;
                _hexCtrl.text = _hexOf(_r, _g, _b);
              });
            }),
            _rgbSlider('G', _g, Colors.green, (int v) {
              setState(() {
                _g = v;
                _hexCtrl.text = _hexOf(_r, _g, _b);
              });
            }),
            _rgbSlider('B', _b, Colors.blue, (int v) {
              setState(() {
                _b = v;
                _hexCtrl.text = _hexOf(_r, _g, _b);
              });
            }),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop<Color>(Color.fromARGB(255, _r, _g, _b)),
          child: const Text('应用'),
        ),
      ],
    );
  }
}

class _SingleTextDialog extends StatefulWidget {
  const _SingleTextDialog({
    required this.title,
    required this.confirmLabel,
    this.labelText,
    this.hintText,
    this.maxLines = 1,
  });

  final String title;
  final String confirmLabel;
  final String? labelText;
  final String? hintText;
  final int maxLines;

  @override
  State<_SingleTextDialog> createState() => _SingleTextDialogState();
}

class _SingleTextDialogState extends State<_SingleTextDialog> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLines: widget.maxLines,
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop<String>(_ctrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
