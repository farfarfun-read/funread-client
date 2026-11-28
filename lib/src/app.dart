import 'dart:async';

import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'config/app_config.dart';
import 'state/auth_controller.dart';
import 'theme/app_theme.dart';
import 'ui/login_screen.dart';
import 'ui/main/main_screen.dart';

/// 应用根。
///
/// [services] 只为测试存在：传进来就用，不传就自己建一套。这样 widget 测试
/// 不用去 mock 全局单例，也不会在测试之间串状态。
class FunreadApp extends StatefulWidget {
  const FunreadApp({super.key, this.services});

  final AppServices? services;

  @override
  State<FunreadApp> createState() => _FunreadAppState();
}

class _FunreadAppState extends State<FunreadApp> {
  late final AppServices _services = widget.services ?? AppServices.create();

  /// 自己建的才自己销毁。测试传进来的那份由测试管，这里 dispose 掉会让
  /// 同一份 services 在第二个 testWidgets 里炸。
  late final bool _ownsServices = widget.services == null;

  @override
  void initState() {
    super.initState();
    unawaited(_services.auth.bootstrap());
    unawaited(_services.readerSettings.load());
    unawaited(_services.theme.load());
  }

  @override
  void dispose() {
    if (_ownsServices) _services.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: _services,
      child: ListenableBuilder(
        listenable: _services.theme,
        builder: (BuildContext context, Widget? child) {
          return MaterialApp(
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            themeMode: _services.theme.flutterThemeMode,
            theme: AppThemeBuilder.build(_services.theme.config, isNight: false),
            darkTheme:
                AppThemeBuilder.build(_services.theme.config, isNight: true),
            home: const AuthGate(),
          );
        },
      ),
    );
  }
}

/// 根据会话状态决定渲染哪一屏。
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final AuthController auth = AppScope.of(context).auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (BuildContext context, Widget? child) {
        switch (auth.stage) {
          case AuthStage.checking:
            return const _Splash();
          case AuthStage.loggedOut:
          case AuthStage.unreachable:
            return const LoginScreen();
          case AuthStage.loggedIn:
            return const MainScreen();
        }
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在连接服务器…'),
          ],
        ),
      ),
    );
  }
}
