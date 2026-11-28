import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funread_client/src/api/funread_api.dart';
import 'package:funread_client/src/app_scope.dart';
import 'package:funread_client/src/models/models.dart';
import 'package:funread_client/src/offline/offline_store.dart';
import 'package:funread_client/src/state/auth_controller.dart';
import 'package:funread_client/src/state/reader_settings_controller.dart';
import 'package:funread_client/src/state/theme_controller.dart';
import 'package:funread_client/src/theme/app_colors.dart';
import 'package:funread_client/src/theme/app_theme.dart';
import 'package:funread_client/src/ui/book_cover.dart';
import 'package:funread_client/src/ui/bookshelf/bookshelf_screen.dart';
import 'package:funread_client/src/ui/config/read_record_screen.dart';
import 'package:funread_client/src/ui/config/theme_config_screen.dart';
import 'package:funread_client/src/ui/reader_paginator.dart';
import 'package:funread_client/src/ui/reader_screen.dart';
import 'package:funread_client/src/ui/search_screen.dart';
import 'package:funread_client/src/ui/source/book_source_screens.dart';

import 'support/fake_adapter.dart';
import 'support/memory_settings.dart';

void main() {
  AppServices makeServices(
    FakeResponse Function(RequestOptions options) respond, {
    MemorySettings? store,
  }) {
    final MemorySettings mem = store ?? MemorySettings();
    final FunreadApi api = FunreadApi(
      baseUrl: 'http://nas.test:18811',
      dio: Dio()..httpClientAdapter = FakeAdapter(respond),
    );
    return AppServices(
      api: api,
      auth: AuthController(api: api, settings: mem),
      readerSettings: ReaderSettingsController(store: mem),
      theme: ThemeController(store: mem),
      offlineStore: MemoryOfflineBookStore(),
    );
  }

  Widget wrap(
    AppServices services,
    Widget child, {
    TargetPlatform? platform,
  }) {
    final ThemeData base =
        AppThemeBuilder.build(const AppThemeConfig(), isNight: false);
    return AppScope(
      services: services,
      child: MaterialApp(
        theme: platform == null ? base : base.copyWith(platform: platform),
        home: child,
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  group('M4.1 逐行精确分页与排版设置', () {
    test('ReaderSettings 新增字段 JSON 往返与边界裁剪', () {
      const ReaderSettings raw = ReaderSettings(
        letterSpacing: 1.5,
        paragraphIndent: true,
        showHeaderFooter: false,
        autoScrollSpeed: 64,
      );
      final ReaderSettings restored = ReaderSettings.fromJson(raw.toJson());
      expect(restored.letterSpacing, 1.5);
      expect(restored.paragraphIndent, isTrue);
      expect(restored.showHeaderFooter, isFalse);
      expect(restored.autoScrollSpeed, 64);

      final ReaderSettings clamped = ReaderSettings.fromJson(
        const <String, dynamic>{
          'letter_spacing': 99,
          'auto_scroll_speed': 999,
        },
      );
      expect(clamped.letterSpacing, ReaderSettings.maxLetterSpacing);
      expect(clamped.autoScrollSpeed, ReaderSettings.maxAutoScrollSpeed);
    });

    testWidgets('ExactChapterPaginator 支持单长段跨页逐行切分与首行缩进',
        (WidgetTester tester) async {
      final String longPara = List<String>.filled(80, '天地玄黄宇宙洪荒').join();
      final List<ReaderPageSlice> pages = ExactChapterPaginator.paginate(
        paragraphs: <ChapterParagraph>[
          ChapterParagraph(start: 0, text: longPara),
        ],
        maxWidth: 260,
        maxHeight: 140,
        style: const TextStyle(fontSize: 18, height: 1.6),
        textScaler: TextScaler.noScaling,
        paragraphSpacing: 12,
        paragraphIndent: true,
      );

      expect(pages.length, greaterThan(2));
      expect(pages.first.segments.first.text.startsWith('　　'), isTrue);
      for (int i = 1; i < pages.length; i++) {
        expect(
          pages[i].startCharOffset,
          greaterThan(pages[i - 1].startCharOffset),
        );
      }
      final String merged = pages
          .expand((ReaderPageSlice p) => p.segments)
          .map((PageSegment s) => s.text)
          .join();
      expect(merged, '　　$longPara');
    });

    testWidgets('ReaderScreen 沉浸式 9 宫格菜单切换与章内搜正文',
        (WidgetTester tester) async {
      final AppServices services = makeServices((RequestOptions options) {
        if (options.path == '/reader/content') {
          return const FakeResponse(<String, dynamic>{
            'url': 'http://s.test/c1',
            'title': '第一章 雾夜',
            'text': '第一段普通内容。\n\n第二段包含关键线索秘偶大师。\n\n第三段收尾。',
          });
        }
        return const FakeResponse(<String, dynamic>{});
      });
      addTearDown(services.dispose);

      const BookRef ref = BookRef(
        bookKey: 'k1',
        urlId: 7,
        bookUrl: 'http://s.test/book',
        name: '诡秘之主',
        author: '乌贼',
      );
      const BookInfo info = BookInfo(
        name: '诡秘之主',
        author: '乌贼',
        bookUrl: 'http://s.test/book',
      );
      const List<Chapter> chapters = <Chapter>[
        Chapter(index: 0, name: '第一章 雾夜', url: 'http://s.test/c1'),
        Chapter(index: 1, name: '第二章 黎明', url: 'http://s.test/c2'),
      ];

      await tester.pumpWidget(
        wrap(
          services,
          const ReaderScreen(
            bookRef: ref,
            info: info,
            chapters: chapters,
            position: 0,
            onShelf: true,
          ),
          platform: TargetPlatform.android,
        ),
      );
      await settle(tester);

      // 默认展开双层菜单与 AppBar
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byTooltip('搜正文'), findsOneWidget);

      // 章内搜正文弹窗
      await tester.tap(find.byTooltip('搜正文'));
      await settle(tester);
      expect(find.text('搜索本章正文'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '秘偶大师');
      await settle(tester);
      expect(find.textContaining('第二段包含关键线索秘偶大师'), findsWidgets);
      await tester.tap(find.text('关闭'));
      await settle(tester);

      // 9 宫格中区点击切入沉浸模式（隐藏 AppBar，显示页眉页脚）
      await tester.tapAt(const Offset(400, 300));
      await settle(tester);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('1 / 2'), findsOneWidget);

      // 再次点中区唤回菜单
      await tester.tapAt(const Offset(400, 300));
      await settle(tester);
      expect(find.byType(AppBar), findsOneWidget);
    });
  });

  group('M4.2 书架样式 2 文件夹、封面文字叠层与搜索历史/精准匹配', () {
    testWidgets('BookshelfScreen 样式 2 文件夹下钻与封面文字叠层',
        (WidgetTester tester) async {
      final AppServices services = makeServices((RequestOptions options) {
        if (options.path == '/shelf') {
          return const FakeResponse(<dynamic>[
            <String, dynamic>{
              'book_key': 'k1',
              'name': '诡秘之主',
              'author': '乌贼',
              'url_id': 7,
              'book_url': 'http://s.test/1',
              'group': '玄幻',
              'chapter_count': 100,
              'chapter_index': 20,
            },
            <String, dynamic>{
              'book_key': 'k2',
              'name': '明朝那些事儿',
              'author': '当年明月',
              'url_id': 8,
              'book_url': 'http://s.test/2',
              'group': '历史',
              'chapter_count': 50,
              'chapter_index': 5,
            },
          ]);
        }
        return const FakeResponse(<dynamic>[]);
      });
      addTearDown(services.dispose);

      await tester.pumpWidget(
        wrap(services, BookshelfScreen(onOpenSearch: () {})),
      );
      await settle(tester);

      // 无封面 URL 时渲染默认封面文字叠层
      final Finder overlays =
          find.byKey(const ValueKey<String>('book_cover_overlay'));
      expect(overlays, findsNWidgets(2));
      final CustomPaint firstPaint = tester.widget<CustomPaint>(overlays.first);
      final BookCoverOverlayPainter painter =
          firstPaint.painter! as BookCoverOverlayPainter;
      expect(painter.title, '诡秘之主');

      // 切换到样式 2：分组文件夹
      await tester.tap(find.byTooltip('书架菜单'));
      await settle(tester);
      await tester.tap(find.text('样式 2：分组文件夹'));
      await settle(tester);

      expect(find.text('玄幻'), findsOneWidget);
      expect(find.text('历史'), findsOneWidget);

      // 下钻进入「玄幻」文件夹
      await tester.tap(find.text('玄幻'));
      await settle(tester);
      expect(find.text('分组：玄幻'), findsOneWidget);
      expect(find.text('诡秘之主'), findsOneWidget);
      expect(find.text('明朝那些事儿'), findsNothing);

      // 返回根目录
      await tester.tap(find.byTooltip('返回全部书架'));
      await settle(tester);
      expect(find.text('历史'), findsOneWidget);
    });

    testWidgets('SearchScreen 记录搜索历史并支持精准匹配过滤',
        (WidgetTester tester) async {
      final MemorySettings mem = MemorySettings();
      final AppServices services = makeServices(
        (RequestOptions options) {
          if (options.path == '/reader/search') {
            return const FakeResponse(<String, dynamic>{
              'keyword': '诡秘',
              'sources_tried': 2,
              'sources_succeeded': 2,
              'items': <dynamic>[
                <String, dynamic>{
                  'url_id': 1,
                  'source_name': '源A',
                  'name': '诡秘',
                  'author': '乌贼',
                  'book_url': 'http://s.test/exact',
                  'intro': '精准匹配书籍',
                },
                <String, dynamic>{
                  'url_id': 2,
                  'source_name': '源B',
                  'name': '斗破苍穹',
                  'author': '天蚕土豆',
                  'book_url': 'http://s.test/fuzzy',
                  'intro': '模糊推荐书籍',
                },
              ],
            });
          }
          return const FakeResponse(<String, dynamic>{});
        },
        store: mem,
      );
      addTearDown(services.dispose);

      await tester.pumpWidget(
        wrap(services, SearchScreen(settingsStore: mem)),
      );
      await settle(tester);

      await tester.enterText(find.byType(TextField), '诡秘');
      await tester.tap(find.byTooltip('搜索'));
      await settle(tester);

      expect(await mem.loadSearchHistory(), <String>['诡秘']);
      expect(find.text('诡秘'), findsWidgets);
      expect(find.text('斗破苍穹'), findsOneWidget);

      // 开启精准匹配，过滤掉书名/作者不含「诡秘」的「斗破苍穹」
      await tester.tap(find.text('精准匹配'));
      await settle(tester);
      expect(find.text('斗破苍穹'), findsNothing);
    });
  });

  group('M4.3 可视化书源编辑器', () {
    testWidgets('BookSourceEditScreen 加载规则并分 Tab 保存 PUT /pool/book/101/rules',
        (WidgetTester tester) async {
      Map<String, dynamic>? savedPayload;
      final AppServices services = makeServices((RequestOptions options) {
        if (options.path == '/pool/book/101/rules' && options.method == 'GET') {
          return const FakeResponse(<String, dynamic>{
            'rules': <String, dynamic>{
              'bookSourceName': '原始笔趣阁',
              'bookSourceUrl': 'https://biquge.test',
              'searchUrl': '/search?q={{key}}',
              'ruleContent': <String, dynamic>{
                'content': 'div#content@text',
              },
            },
            'updated_at': '2026-11-28T00:00:00Z',
          });
        }
        if (options.path == '/pool/book/101/rules' && options.method == 'PUT') {
          savedPayload = Map<String, dynamic>.from(options.data as Map);
          return FakeResponse(<String, dynamic>{
            'rules': savedPayload!['rules'],
            'updated_at': '2026-11-28T00:01:00Z',
          });
        }
        return const FakeResponse(<String, dynamic>{});
      });
      addTearDown(services.dispose);

      const PoolSource source = PoolSource(
        sourceType: 'book',
        urlId: 101,
        name: '原始笔趣阁',
        enabled: true,
        weight: 0,
      );
      await tester.pumpWidget(
        wrap(services, const BookSourceEditScreen(source: source)),
      );
      await settle(tester);

      expect(find.text('原始笔趣阁'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '新版笔趣阁');
      await tester.tap(find.byTooltip('保存规则'));
      await settle(tester);

      expect(savedPayload, isNotNull);
      expect(
        (savedPayload!['rules'] as Map<String, dynamic>)['bookSourceName'],
        '新版笔趣阁',
      );
      expect(savedPayload!['updated_at'], '2026-11-28T00:00:00Z');
      expect(find.text('书源规则已保存'), findsOneWidget);
    });
  });

  group('M4.4 主题 RGB 取色与预设库 + 阅读记录筛选排序', () {
    testWidgets('ThemeConfigScreen RGB/HEX 取色与保存命名主题预设',
        (WidgetTester tester) async {
      final MemorySettings mem = MemorySettings();
      final AppServices services = makeServices(
        (_) => const FakeResponse(<String, dynamic>{}),
        store: mem,
      );
      addTearDown(services.dispose);

      await tester.pumpWidget(
        wrap(services, ThemeConfigScreen(settingsStore: mem)),
      );
      await settle(tester);

      // 打开日间强调色 RGB/HEX 取色器并输入 #11AA22
      await tester.tap(find.text('日间强调色'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '#11AA22');
      await settle(tester);
      await tester.tap(find.text('应用'));
      await settle(tester);

      expect(services.theme.config.dayAccent, const Color(0xFF11AA22));

      // 保存当前配色为命名主题预设
      await tester.scrollUntilVisible(find.text('保存当前配色'), 200);
      await tester.tap(find.text('保存当前配色'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '翠竹绿');
      await tester.tap(find.text('保存'));
      await settle(tester);

      expect(find.text('翠竹绿'), findsOneWidget);
      final List<JsonMap> savedPresets = await mem.loadThemePresets();
      expect(savedPresets.length, 1);
      expect(savedPresets.first['name'], '翠竹绿');
    });

    testWidgets('ReadRecordScreen 支持按书名筛选与三档排序',
        (WidgetTester tester) async {
      final AppServices services = makeServices((RequestOptions options) {
        if (options.path == '/read-records') {
          return const FakeResponse(<String, dynamic>{
            'total_ms': 7200000,
            'books': <dynamic>[
              <String, dynamic>{
                'book_key': 'k1',
                'book_name': '凡人修仙传',
                'duration_ms': 1800000,
                'last_read_at': '2026-11-28T10:00:00Z',
              },
              <String, dynamic>{
                'book_key': 'k2',
                'book_name': '诡秘之主',
                'duration_ms': 5400000,
                'last_read_at': '2026-11-27T10:00:00Z',
              },
            ],
            'daily_heatmap': <dynamic>[],
          });
        }
        return const FakeResponse(<String, dynamic>{});
      });
      addTearDown(services.dispose);

      await tester.pumpWidget(wrap(services, const ReadRecordScreen()));
      await settle(tester);

      await tester.drag(find.byType(ListView), const Offset(0, -260));
      await settle(tester);

      expect(find.text('凡人修仙传'), findsOneWidget);
      expect(find.text('诡秘之主'), findsOneWidget);

      // 筛选书名
      await tester.enterText(find.byType(TextField), '诡秘');
      await settle(tester);
      expect(find.text('诡秘之主'), findsOneWidget);
      expect(find.text('凡人修仙传'), findsNothing);

      // 清空筛选并切换按阅读时长排序
      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      await tester.tap(find.byTooltip('排序方式'));
      await settle(tester);
      await tester.tap(find.text('按阅读时长排序'));
      await settle(tester);
      expect(find.text('凡人修仙传'), findsOneWidget);
      expect(find.text('诡秘之主'), findsOneWidget);
    });
  });
}
