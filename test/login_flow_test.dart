import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funread_client/src/api/funread_api.dart';
import 'package:funread_client/src/app.dart';
import 'package:funread_client/src/app_scope.dart';
import 'package:funread_client/src/state/auth_controller.dart';
import 'package:funread_client/src/state/reader_settings_controller.dart';
import 'package:funread_client/src/state/theme_controller.dart';
import 'package:funread_client/src/ui/main/main_screen.dart';

import 'support/fake_adapter.dart';
import 'support/memory_settings.dart';

/// 启动闸门这条路的回归：冷启动探会话 → 落在登录页 → 签发设备 Bearer Token → 换到主界面。
Future<void> drain(WidgetTester tester) async {
  for (int i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('未登录时停在登录页，带着服务器地址输入框', (WidgetTester tester) async {
    final FakeAdapter adapter = FakeAdapter(
      (RequestOptions options) => const FakeResponse(<String, dynamic>{
        'auth_required': true,
        'authenticated': false,
        'reader_public': false,
      }),
    );
    final AppServices services = _services(adapter);
    addTearDown(services.dispose);

    await tester.pumpWidget(FunreadApp(services: services));
    await drain(tester);

    expect(find.text('服务器地址'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
  });

  testWidgets('登录成功签发设备 Token，AuthGate 换到 4-Tab 主界面并显示当前账号',
      (WidgetTester tester) async {
    String? seenAuthHeader;
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      if (options.path == '/auth/tokens/issue') {
        return const FakeResponse(
          <String, dynamic>{
            'id': 7,
            'device_name': 'FunRead test',
            'token': 'tok_alice_123',
          },
          statusCode: 201,
        );
      }
      if (options.path == '/auth/me') {
        final Object? header = options.headers['Authorization'];
        if (header == 'Bearer tok_alice_123') {
          seenAuthHeader = header as String;
          return const FakeResponse(<String, dynamic>{
            'authenticated': true,
            'username': 'alice',
            'role': 'user',
          });
        }
        return const FakeResponse(<String, dynamic>{
          'authenticated': false,
          'auth_required': true,
        });
      }
      if (options.path == '/shelf') {
        return const FakeResponse(<dynamic>[]);
      }
      return const FakeResponse(<String, dynamic>{}, statusCode: 404);
    });
    final MemorySettings memory = MemorySettings();
    final AppServices services = _services(adapter, settings: memory);
    addTearDown(services.dispose);

    await tester.pumpWidget(FunreadApp(services: services));
    await drain(tester);

    await tester.enterText(find.byType(TextFormField).at(1), 'alice');
    await tester.enterText(find.byType(TextFormField).at(2), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await drain(tester);

    expect(seenAuthHeader, 'Bearer tok_alice_123');
    expect(memory.authToken, 'tok_alice_123');
    expect(memory.authTokenId, 7);
    expect(find.byType(MainScreen), findsOneWidget);
    // 默认落在书架页。
    expect(find.text('书架还是空的'), findsOneWidget);

    // 切到「我的」页，确认登录态展示当前用户名。
    await tester.tap(find.text('我的'));
    await drain(tester);
    expect(find.text('alice'), findsOneWidget);
  });

  testWidgets('连不上后端时给的是「重试连接」，不是让人反复输密码', (WidgetTester tester) async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'connection refused',
      );
    });
    final AppServices services = _services(adapter);
    addTearDown(services.dispose);

    await tester.pumpWidget(FunreadApp(services: services));
    await drain(tester);

    expect(find.text('重试连接'), findsOneWidget);
  });
}

AppServices _services(FakeAdapter adapter, {MemorySettings? settings}) {
  final MemorySettings store = settings ?? MemorySettings();
  final Dio dio = Dio()..httpClientAdapter = adapter;
  final FunreadApi api = FunreadApi(
    baseUrl: 'http://nas.test:18811',
    dio: dio,
  );
  return AppServices(
    api: api,
    auth: AuthController(api: api, settings: store),
    readerSettings: ReaderSettingsController(store: store),
    theme: ThemeController(store: store),
  );
}
