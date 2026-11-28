import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/funread_api.dart';
import '../../app_scope.dart';
import '../../models/models.dart';
import '../../state/theme_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/design_tokens.dart';

/// 1:1 复刻 funread-app `ThemeConfigScreen`：
/// 4 档主题模式、预设强调色、底栏高度/图标/标签模式定制 + 服务端偏好云同步。
class ThemeConfigScreen extends StatelessWidget {
  const ThemeConfigScreen({super.key});

  static const List<({String name, Color day, Color night})> _accentPresets =
      <({String name, Color day, Color night})>[
    (
      name: 'Arco 蓝',
      day: Color(0xFF165DFF),
      night: Color(0xFF3C7EFF),
    ),
    (
      name: '翠绿',
      day: Color(0xFF00B42A),
      night: Color(0xFF23C343),
    ),
    (
      name: '琥珀橙',
      day: Color(0xFFFF7D00),
      night: Color(0xFFFF9A2E),
    ),
    (
      name: '绛紫',
      day: Color(0xFF722ED1),
      night: Color(0xFF8D4EDA),
    ),
    (
      name: '绯红',
      day: Color(0xFFF53F3F),
      night: Color(0xFFF76560),
    ),
    (
      name: '石墨灰',
      day: Color(0xFF4E5969),
      night: Color(0xFF86909C),
    ),
  ];

  Future<void> _uploadCloud(BuildContext context) async {
    final AppServices services = AppScope.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await services.api.features.savePreferences(<String, dynamic>{
        'theme': services.theme.config.toJson(),
        'reader': services.readerSettings.value.toJson(),
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('已将主题与排版配置上传至服务端')),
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
      appBar: AppBar(title: const Text('主题与外观设置')),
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
