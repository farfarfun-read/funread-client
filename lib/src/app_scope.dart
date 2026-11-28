import 'package:flutter/widgets.dart';

import 'api/funread_api.dart';
import 'offline/offline_download_controller.dart';
import 'offline/offline_store.dart';
import 'state/auth_controller.dart';
import 'state/reader_settings_controller.dart';
import 'state/theme_controller.dart';

/// 全应用共享的长生命周期对象。
class AppServices {
  AppServices({
    required this.api,
    required this.auth,
    ReaderSettingsController? readerSettings,
    ThemeController? theme,
    OfflineBookStore? offlineStore,
    OfflineDownloadController? offline,
  })  : readerSettings = readerSettings ?? ReaderSettingsController(),
        theme = theme ?? ThemeController(),
        offline = offline ??
            OfflineDownloadController(
              api: api,
              store: offlineStore ?? createOfflineBookStore(),
            );

  factory AppServices.create({String? baseUrl}) {
    final FunreadApi api = FunreadApi(baseUrl: baseUrl);
    return AppServices(api: api, auth: AuthController(api: api));
  }

  final FunreadApi api;
  final AuthController auth;

  /// 排版设置。
  final ReaderSettingsController readerSettings;

  /// 全局主题与导航栏偏好（4 档模式：跟随系统 / 浅色 / 深色 / E-Ink）。
  final ThemeController theme;

  /// 单本小说本地离线缓存管理器。
  final OfflineDownloadController offline;

  void dispose() {
    auth.dispose();
    readerSettings.dispose();
    theme.dispose();
    offline.dispose();
  }
}

/// 把 [AppServices] 挂到 widget 树上。
class AppScope extends InheritedWidget {
  const AppScope({required this.services, required super.child, super.key});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final AppScope? scope =
        context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 不在当前 context 之上，检查 runApp 的根 widget。');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}
