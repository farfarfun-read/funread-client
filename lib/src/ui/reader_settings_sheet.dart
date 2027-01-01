import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/reader_settings_controller.dart';
import 'reader_palette.dart';

/// 排版设置面板（1:1 对齐 funread-android 阅读界面设置：主题预设 + 翻页模式 + 字号/行距/边距/字距/缩进/页眉页脚/自动阅读速度）。
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({required this.controller, super.key});

  final ReaderSettingsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) {
        final ReaderSettings value = controller.value;
        final ReaderPalette palette = ReaderPalette.of(value.theme);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _themeRow(context, value, palette),
                const SizedBox(height: 10),
                _pageModeRow(context, value, palette),
                const SizedBox(height: 8),
                // 前三个滑块顺序固定（字号 / 行距 / 页边距），保证与既有测试契约一致。
                _slider(
                  palette: palette,
                  label: '字号',
                  value: value.fontSize,
                  min: ReaderSettings.minFontSize,
                  max: ReaderSettings.maxFontSize,
                  divisions:
                      (ReaderSettings.maxFontSize - ReaderSettings.minFontSize)
                          .round(),
                  display: value.fontSize.round().toString(),
                  onChanged: (double next) =>
                      controller.update(value.copyWith(fontSize: next)),
                ),
                _slider(
                  palette: palette,
                  label: '行距',
                  value: value.lineHeight,
                  min: ReaderSettings.minLineHeight,
                  max: ReaderSettings.maxLineHeight,
                  divisions: 12,
                  display: value.lineHeight.toStringAsFixed(1),
                  onChanged: (double next) =>
                      controller.update(value.copyWith(lineHeight: next)),
                ),
                _slider(
                  palette: palette,
                  label: '页边距',
                  value: value.pageMargin,
                  min: ReaderSettings.minPageMargin,
                  max: ReaderSettings.maxPageMargin,
                  divisions: 10,
                  display: value.pageMargin.round().toString(),
                  onChanged: (double next) =>
                      controller.update(value.copyWith(pageMargin: next)),
                ),
                _slider(
                  palette: palette,
                  label: '字距',
                  value: value.letterSpacing,
                  min: ReaderSettings.minLetterSpacing,
                  max: ReaderSettings.maxLetterSpacing,
                  divisions: 10,
                  display: value.letterSpacing.toStringAsFixed(1),
                  onChanged: (double next) =>
                      controller.update(value.copyWith(letterSpacing: next)),
                ),
                _slider(
                  palette: palette,
                  label: '自动速度',
                  value: value.autoScrollSpeed,
                  min: ReaderSettings.minAutoScrollSpeed,
                  max: ReaderSettings.maxAutoScrollSpeed,
                  divisions: 25,
                  display: value.autoScrollSpeed.round().toString(),
                  onChanged: (double next) =>
                      controller.update(value.copyWith(autoScrollSpeed: next)),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: <Widget>[
                    FilterChip(
                      label: const Text('首行缩进'),
                      selected: value.paragraphIndent,
                      visualDensity: VisualDensity.compact,
                      onSelected: (bool next) => unawaited(
                        controller.commit(value.copyWith(paragraphIndent: next)),
                      ),
                    ),
                    FilterChip(
                      label: const Text('页眉页脚'),
                      selected: value.showHeaderFooter,
                      visualDensity: VisualDensity.compact,
                      onSelected: (bool next) => unawaited(
                        controller
                            .commit(value.copyWith(showHeaderFooter: next)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '排版默认保存在本机，不会自动覆盖其他设备；如需同步可在「我的 → 主题与外观设置」手动上传。',
                  style: TextStyle(color: palette.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _themeRow(
    BuildContext context,
    ReaderSettings value,
    ReaderPalette palette,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: 56,
            child: Text('主题', style: TextStyle(color: palette.text)),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final ReaderThemeId id in ReaderThemeId.values)
                ChoiceChip(
                  label: Text(id.label),
                  selected: value.theme == id,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => unawaited(
                    controller.commit(value.copyWith(theme: id)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pageModeRow(
    BuildContext context,
    ReaderSettings value,
    ReaderPalette palette,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: 56,
            child: Text('翻页', style: TextStyle(color: palette.text)),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final ReaderPageMode mode in ReaderPageMode.values)
                ChoiceChip(
                  label: Text(mode.label),
                  selected: value.pageMode == mode,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => unawaited(
                    controller.commit(value.copyWith(pageMode: mode)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _slider({
    required ReaderPalette palette,
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String display,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 56,
          child: Text(label, style: TextStyle(color: palette.text)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: display,
            onChanged: onChanged,
            onChangeEnd: (double _) => unawaited(controller.persist()),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            display,
            textAlign: TextAlign.end,
            style: TextStyle(color: palette.muted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
