# funread-client

[FunRead](https://github.com/farfarfun-read) 自托管生态的 **C 端统一全平台阅读客户端**（Flutter），覆盖 **Web 浏览器阅读端、Android、iOS、Windows、macOS、Linux**。

> **架构分工（B/C 分离）**：
> - **`funread-client`（本仓库）**：统一的 **C 端阅读端**（含 **Web 浏览器阅读器** + 移动端 + 桌面端），对接 [`funread-server`](https://github.com/farfarfun-read/funread-server) 的 `/api/v1` REST API，支持跨端书架/进度同步与本地单本离线缓存。
> - **[`funread-admin`](https://github.com/farfarfun-read/funread-admin)**：纯粹的 **B 端管理台**（`/admin`：采集源、候选源池、人员管理），不再内置 Web 阅读器。
> - **[`funread-android`](https://github.com/farfarfun-read/funread-android)**：纯本地**单机离线 Android 阅读器**（无需部署后端服务器）。

## 核心特性

- **一码全端覆盖**：同一套 Flutter 代码同时交付 **Web 浏览器端**、Android、iOS、Windows、macOS、Linux，统一阅读排版与交互体验。
- **完整阅读链路**：登录鉴权（Bearer 设备 Token）→ 跨源聚合搜索 → 详情/目录/换源 → 正文滚动与分页阅读 → 进度防抖回写与多设备冲突提示 → 书架分组管理 → RSS 订阅阅读。
- **本地离线缓存**：原生 5 端走应用支持目录文件存储，**Web 端走 IndexedDB**，支持单本小说按章缓存与断网阅读。
- **精细排版与主题**：日间 / 护眼 / 夜间配色、字号/行距/页边距独立本地存储、长章节 `TextPainter` 预测量与懒构建。

## 目录结构

```text
lib/
  main.dart                       应用入口
  src/
    app.dart                      MaterialApp + AuthGate
    app_scope.dart                全局服务注入
    config/
      app_config.dart             编译期常量与默认 API 基址（Web 默认同源 ""）
      settings_store.dart         服务器地址与设备 Token 本地持久化
    api/
      funread_api.dart            后端 REST API 聚合入口
      api_client.dart             Dio 封装（Bearer 注入、超时、统一错误翻译）
      auth_api.dart               /auth/* 认证与设备 Token
      shelf_api.dart              /shelf/* 书架、分组、进度、换源
      reader_api.dart             /reader/* 搜索、详情、目录、正文
      rss_api.dart                /rss/* 订阅与文章
      pool_api.dart               源池状态查询
      client_features_api.dart    客户端扩展配置
    offline/
      offline_store_io.dart       原生端文件缓存实现
      offline_store_web.dart      Web 端 IndexedDB 缓存实现
      offline_download_controller.dart
    models/                       手写零异常容错数据模型
    state/                        会话、搜索、详情、阅读、换源、排版、主题控制器
    theme/                        FunRead 视觉设计令牌与明暗主题
    ui/                           登录、搜索、书架、详情、正文阅读与设置界面
web/ android/ ios/ linux/ macos/ windows/
test/                             模型、API 契约、阅读排版、离线缓存与状态机测试
```

## 快速开发

本地需要 Flutter **3.47.7**（CI 固定版本，见 `.github/workflows/ci.yml`）：

```bash
flutter pub get

# 默认连接 http://127.0.0.1:18811（Web 模式默认同源 ""）
flutter run

# 启动 Web 阅读器（开发调试可指定后端地址）
flutter run -d chrome --dart-define=FUNREAD_API_BASE=http://127.0.0.1:18811

# 静态检查与单元测试
flutter analyze
flutter test

# 构建各平台产物
flutter build web --release
flutter build apk --release --split-per-abi
flutter build linux --release
```

## Web 浏览器阅读器部署

`flutter build web --release` 会将 C 端 Web 阅读器构建到 `build/web/`（也可直接从 GitHub Releases 下载 `funread-client-web.tar.gz`）。

Web 端默认使用**同源 `/api/v1`**（`AppConfig.defaultApiBase` 在 `kIsWeb` 时返回空字符串 `""`），推荐通过以下任一方式部署：

1. **使用 `funread-admin` 单端口挂载（最省事，零 Nginx / 零 CORS）**：在 `~/.farfarfun/funread/web/config.toml` 设置 `[server] client_dir = "/path/to/build/web"`（或启动时传入 `--client-dir`），单一端口 `:8811` 即可同时提供 `/`（C 端 Web 阅读器）、`/admin`（B 端管理台）与 `/api` 反代。
2. **反向代理（Nginx / Caddy）**：将 `/` 指向 `build/web/` 静态目录（SPA fallback 到 `index.html`），将 `/api/` 与 `/healthz` 反代至 `funread-server`（`http://127.0.0.1:18811`），将 `/admin/` 反代至 `funread-admin`（`http://127.0.0.1:8811`）。
3. **独立静态托管 + 跨源访问**：若将 `build/web/` 托管在独立域名，在 `funread-server` 的 `config.toml` 中配置 `[auth] cors_origins = ["https://read.example.com"]`，并在登录页填写后端 API 地址。
4. **子路径部署**：若部署在非根路径（例如 `/read/`），构建时传入 `flutter build web --release --base-href /read/`。

## CI 与发版

- **`.github/workflows/ci.yml`**：每次推送 `master` 或 PR 自动运行 `flutter analyze`、`flutter test`，并验证 `web`、`android`、`linux` 构建。
- **`.github/workflows/release.yml`**：发布 GitHub Release 时自动构建 **Web 静态包**（`funread-client-web.tar.gz`）、**Android 分架构 APK**（`arm64-v8a` / `armeabi-v7a` / `x86_64`）、**Linux**（`.tar.gz`）和 **Windows**（`.zip`），生成 `SHA256SUMS` 并自动上传到 Release 附件。

> 说明：Android 客户端包名为 `com.farfarfun.funread_client`，与单机离线版 `funread-android`（`com.farfarfun.funread`）互不冲突，可同时安装在同一台设备上。

---

## 关于 farfarfun

- 🏠 组织主页：<https://github.com/farfarfun>
- 📚 阅读生态：<https://github.com/farfarfun-read>
- 📧 联系：farfarfun@qq.com

本项目基于 [MIT](LICENSE) 协议开源。
