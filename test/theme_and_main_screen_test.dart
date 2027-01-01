import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funread_client/src/api/funread_api.dart';
import 'package:funread_client/src/app_scope.dart';
import 'package:funread_client/src/state/auth_controller.dart';
import 'package:funread_client/src/state/reader_settings_controller.dart';
import 'package:funread_client/src/state/theme_controller.dart';
import 'package:funread_client/src/theme/app_colors.dart';
import 'package:funread_client/src/theme/app_theme.dart';
import 'package:funread_client/src/ui/main/main_nav.dart';
import 'package:funread_client/src/ui/main/main_screen.dart';

import 'support/fake_adapter.dart';
import 'support/memory_settings.dart';

void main() {
  group('AppColors & AppThemeConfig', () {
    test('日间、夜间与 E-Ink 颜色令牌与亮度反推对齐 funread-android', () {
      const AppThemeConfig config = AppThemeConfig();

      final AppColors day = AppColors.resolve(config, isNight: false);
      expect(day.accent, const Color(0xFF165DFF));
      expect(day.background, const Color(0xFFF8F8F8));
      expect(day.bottomBackground, const Color(0xFFF3F3F3));
      expect(day.primaryText, const Color(0xFF212121));
      expect(day.isDark, isFalse);
      expect(day.isEInk, isFalse);

      final AppColors night = AppColors.resolve(config, isNight: true);
      expect(night.accent, const Color(0xFF3C7EFF));
      expect(night.background, const Color(0xFF171717));
      expect(night.bottomBackground, const Color(0xFF232323));
      expect(night.primaryText, const Color(0xFFF8F8F8));
      expect(night.isDark, isTrue);
      expect(night.isEInk, isFalse);

      final AppColors eInk = AppColors.resolve(
        config.copyWith(mode: AppThemeMode.eInk),
        isNight: true,
      );
      expect(eInk.accent, Colors.black);
      expect(eInk.background, Colors.white);
      expect(eInk.bottomBackground, Colors.white);
      expect(eInk.isDark, isFalse);
      expect(eInk.isEInk, isTrue);
    });

    test('AppThemeConfig JSON 往返保持全部字段', () {
      const AppThemeConfig original = AppThemeConfig(
        mode: AppThemeMode.dark,
        bottomBarLabelMode: NavLabelMode.selectedOnly,
        bottomBarHeight: 60,
        bottomBarIconSize: 26,
      );
      final AppThemeConfig decoded =
          AppThemeConfig.fromJson(original.toJson());
      expect(decoded.mode, AppThemeMode.dark);
      expect(decoded.bottomBarLabelMode, NavLabelMode.selectedOnly);
      expect(decoded.bottomBarHeight, 60);
      expect(decoded.bottomBarIconSize, 26);
    });

    test('ThemeController 切换模式并持久化', () async {
      final MemorySettings store = MemorySettings();
      final ThemeController controller = ThemeController(store: store);
      addTearDown(controller.dispose);

      expect(controller.flutterThemeMode, ThemeMode.system);
      await controller.setMode(AppThemeMode.eInk);
      expect(controller.mode, AppThemeMode.eInk);
      expect(controller.flutterThemeMode, ThemeMode.light);
      expect(store.theme.mode, AppThemeMode.eInk);

      await controller.setMode(AppThemeMode.dark);
      expect(controller.flutterThemeMode, ThemeMode.dark);
      expect(store.theme.mode, AppThemeMode.dark);
    });

    test('showNavLabel 四档规则与 funread-android 一致', () {
      expect(
        showNavLabel(NavLabelMode.none, selected: true, itemCount: 4),
        isFalse,
      );
      expect(
        showNavLabel(NavLabelMode.always, selected: false, itemCount: 4),
        isTrue,
      );
      expect(
        showNavLabel(NavLabelMode.selectedOnly, selected: false, itemCount: 4),
        isFalse,
      );
      expect(
        showNavLabel(NavLabelMode.selectedOnly, selected: true, itemCount: 4),
        isTrue,
      );
      expect(
        showNavLabel(NavLabelMode.auto, selected: false, itemCount: 3),
        isTrue,
      );
      expect(
        showNavLabel(NavLabelMode.auto, selected: false, itemCount: 4),
        isFalse,
      );
      expect(
        showNavLabel(NavLabelMode.auto, selected: true, itemCount: 4),
        isTrue,
      );
    });
  });

  group('MainScreen 响应式导航', () {
    AppServices buildServices() {
      final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
        if (options.path == '/shelf') {
          return const FakeResponse(<dynamic>[]);
        }
        return const FakeResponse(<String, dynamic>{});
      });
      final MemorySettings store = MemorySettings();
      final FunreadApi api = FunreadApi(
        baseUrl: 'http://nas.test:18811',
        dio: Dio()..httpClientAdapter = adapter,
      );
      return AppServices(
        api: api,
        auth: AuthController(api: api, settings: store),
        readerSettings: ReaderSettingsController(store: store),
        theme: ThemeController(store: store),
      );
    }

    Widget wrap(AppServices services) {
      return AppScope(
        services: services,
        child: ListenableBuilder(
          listenable: services.theme,
          builder: (BuildContext context, Widget? child) {
            return MaterialApp(
              theme:
                  AppThemeBuilder.build(services.theme.config, isNight: false),
              home: const MainScreen(),
            );
          },
        ),
      );
    }

    testWidgets('窄屏 (<600dp) 显示底部导航栏 MainBottomBar',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final AppServices services = buildServices();
      addTearDown(services.dispose);

      await tester.pumpWidget(wrap(services));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(MainBottomBar), findsOneWidget);
      expect(find.byType(MainNavRail), findsNothing);
    });

    testWidgets('宽屏 (>=600dp) 显示左侧导航栏 MainNavRail 并可切主题模式',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final AppServices services = buildServices();
      addTearDown(services.dispose);

      await tester.pumpWidget(wrap(services));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(MainNavRail), findsOneWidget);
      expect(find.byType(MainBottomBar), findsNothing);

      // 切到「我的」并切换主题模式到墨水屏模式。
      await tester.tap(find.text('我的'));
      for (int i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.tap(find.text('主题模式'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('墨水屏模式'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(services.theme.mode, AppThemeMode.eInk);
    });
  });
}
