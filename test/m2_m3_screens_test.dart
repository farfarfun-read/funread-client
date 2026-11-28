import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funread_client/src/api/funread_api.dart';
import 'package:funread_client/src/app_scope.dart';
import 'package:funread_client/src/offline/offline_store.dart';
import 'package:funread_client/src/state/auth_controller.dart';
import 'package:funread_client/src/state/reader_settings_controller.dart';
import 'package:funread_client/src/state/theme_controller.dart';
import 'package:funread_client/src/theme/app_colors.dart';
import 'package:funread_client/src/theme/app_theme.dart';
import 'package:funread_client/src/ui/config/all_bookmark_screen.dart';
import 'package:funread_client/src/ui/config/read_record_screen.dart';
import 'package:funread_client/src/ui/config/replace_rule_screen.dart';
import 'package:funread_client/src/ui/config/theme_config_screen.dart';
import 'package:funread_client/src/ui/explore/explore_screen.dart';
import 'package:funread_client/src/ui/home/home_screen.dart';
import 'package:funread_client/src/ui/rss/rss_screens.dart';
import 'package:funread_client/src/ui/source/book_source_screens.dart';

import 'support/fake_adapter.dart';
import 'support/memory_settings.dart';

void main() {
  AppServices makeServices(
    FakeResponse Function(RequestOptions options) respond,
  ) {
    final MemorySettings store = MemorySettings();
    final FunreadApi api = FunreadApi(
      baseUrl: 'http://nas.test:18811',
      dio: Dio()..httpClientAdapter = FakeAdapter(respond),
    );
    return AppServices(
      api: api,
      auth: AuthController(api: api, settings: store),
      readerSettings: ReaderSettingsController(store: store),
      theme: ThemeController(store: store),
      offlineStore: MemoryOfflineBookStore(),
    );
  }

  Widget wrap(AppServices services, Widget child) {
    return AppScope(
      services: services,
      child: MaterialApp(
        theme: AppThemeBuilder.build(const AppThemeConfig(), isNight: false),
        home: child,
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  testWidgets('HomeScreen 展示最近阅读与置顶发现', (WidgetTester tester) async {
    final AppServices services = makeServices((RequestOptions options) {
      if (options.path == '/shelf') {
        return const FakeResponse(<dynamic>[
          <String, dynamic>{
            'book_key': 'k1',
            'name': '诡秘之主',
            'author': '乌贼',
            'url_id': 7,
            'book_url': 'http://s.test/1',
          },
        ]);
      }
      if (options.path == '/explore/pins') {
        return const FakeResponse(<dynamic>[
          <String, dynamic>{
            'id': 1,
            'url_id': 7,
            'source_name': '起点源',
            'kind_name': '玄幻榜',
            'kind_url': '/xh',
          },
        ]);
      }
      if (options.path == '/home/layout') {
        return const FakeResponse(<String, dynamic>{'data': <String, dynamic>{}});
      }
      return const FakeResponse(<dynamic>[]);
    });
    addTearDown(services.dispose);

    await tester.pumpWidget(
      wrap(
        services,
        HomeScreen(onOpenSearch: () {}, onSwitchTab: (_) {}),
      ),
    );
    await settle(tester);

    expect(find.text('诡秘之主'), findsOneWidget);
    expect(find.text('起点源 · 玄幻榜'), findsOneWidget);
  });

  testWidgets('ExploreScreen 展开书源分类并打开分类榜单', (WidgetTester tester) async {
    final AppServices services = makeServices((RequestOptions options) {
      if (options.path == '/reader/explore/sources') {
        return const FakeResponse(<String, dynamic>{
          'items': <dynamic>[
            <String, dynamic>{
              'url_id': 9,
              'name': '发现测试源',
              'kinds': <String>['科幻'],
            },
          ],
          'total': 1,
          'limit': 40,
          'offset': 0,
        });
      }
      if (options.path == '/reader/explore/kinds') {
        return const FakeResponse(<dynamic>[
          <String, dynamic>{'name': '科幻榜', 'url': '/scifi'},
        ]);
      }
      if (options.path == '/reader/explore') {
        return const FakeResponse(<String, dynamic>{
          'items': <dynamic>[
            <String, dynamic>{
              'book_key': 'k_sf',
              'name': '三体',
              'author': '刘慈欣',
              'sources': <dynamic>[
                <String, dynamic>{
                  'url_id': 9,
                  'source_name': '发现测试源',
                  'book_url': 'http://s.test/sf',
                },
              ],
            },
          ],
          'total': 1,
          'page': 1,
        });
      }
      return const FakeResponse(<dynamic>[]);
    });
    addTearDown(services.dispose);

    await tester.pumpWidget(
      wrap(services, ExploreScreen(onOpenSearch: () {})),
    );
    await settle(tester);

    expect(find.text('发现测试源'), findsOneWidget);
    await tester.tap(find.text('发现测试源'));
    await settle(tester);
    expect(find.text('科幻榜'), findsOneWidget);

    await tester.tap(find.text('科幻榜'));
    await settle(tester);
    expect(find.text('三体'), findsOneWidget);
  });

  testWidgets('RssListScreen → RssArticlesScreen → RssArticleReaderScreen 全链路',
      (WidgetTester tester) async {
    final AppServices services = makeServices((RequestOptions options) {
      if (options.path == '/rss/subscriptions') {
        return const FakeResponse(<dynamic>[
          <String, dynamic>{
            'sub_id': 'sub_1',
            'kind': 'feed',
            'url_id': 0,
            'feed_url': 'https://blog.test/rss.xml',
            'title': '技术周刊',
            'read_count': 2,
          },
        ]);
      }
      if (options.path == '/rss/subscriptions/sub_1/categories') {
        return const FakeResponse(<dynamic>[]);
      }
      if (options.path == '/rss/subscriptions/sub_1/articles') {
        return const FakeResponse(<String, dynamic>{
          'items': <dynamic>[
            <String, dynamic>{
              'article_key': 'art_1',
              'title': 'Flutter 跨平台架构实践',
              'link': 'https://blog.test/1',
              'pub_date': '2026-11-28',
              'read': false,
              'favorited': false,
            },
          ],
          'next_url': '',
          'category': '',
          'has_content': true,
        });
      }
      if (options.path == '/rss/subscriptions/sub_1/article') {
        return const FakeResponse(<String, dynamic>{
          'article_key': 'art_1',
          'title': 'Flutter 跨平台架构实践',
          'link': 'https://blog.test/1',
          'content_html': '<p>正文第一段</p><p>正文第二段</p>',
          'favorited': false,
        });
      }
      return const FakeResponse(null, statusCode: 204);
    });
    addTearDown(services.dispose);

    await tester.pumpWidget(wrap(services, const RssListScreen()));
    await settle(tester);
    expect(find.text('技术周刊'), findsOneWidget);

    await tester.tap(find.text('技术周刊'));
    await settle(tester);
    expect(find.text('Flutter 跨平台架构实践'), findsOneWidget);

    await tester.tap(find.text('Flutter 跨平台架构实践'));
    await settle(tester);
    expect(find.textContaining('正文第一段'), findsOneWidget);
  });

  testWidgets('ReadRecordScreen 渲染月度热力图与书籍时长', (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    final String today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
    final AppServices services = makeServices((RequestOptions options) {
      if (options.path == '/read-records') {
        return FakeResponse(<String, dynamic>{
          'total_ms': 5400000,
          'books': <dynamic>[
            <String, dynamic>{
              'book_key': 'k1',
              'book_name': '凡人修仙传',
              'duration_ms': 5400000,
            },
          ],
          'daily_heatmap': <dynamic>[
            <String, dynamic>{'date': today, 'duration_ms': 5400000},
          ],
        });
      }
      return const FakeResponse(<String, dynamic>{});
    });
    addTearDown(services.dispose);

    await tester.pumpWidget(wrap(services, const ReadRecordScreen()));
    await settle(tester);

    expect(find.byType(MonthHeatMap), findsOneWidget);
    expect(find.text('凡人修仙传'), findsOneWidget);
    expect(find.text('1 小时 30 分'), findsOneWidget);
  });

  testWidgets('AllBookmarkScreen、ReplaceRuleScreen 与 ThemeConfigScreen 正常渲染',
      (WidgetTester tester) async {
    final AppServices services = makeServices((RequestOptions options) {
      if (options.path == '/bookmarks') {
        return const FakeResponse(<dynamic>[
          <String, dynamic>{
            'id': 1,
            'book_key': 'k1',
            'book_name': '剑来',
            'chapter_name': '第一章 惊蛰',
            'book_text': '二月二，龙抬头。',
            'content': '开篇点题',
          },
        ]);
      }
      if (options.path == '/replace-rules') {
        return const FakeResponse(<dynamic>[
          <String, dynamic>{
            'id': 2,
            'name': '去广告水印',
            'pattern': r'求月票',
            'replacement': '',
            'is_enabled': true,
            'is_regex': true,
          },
        ]);
      }
      if (options.path == '/user/preferences') {
        return const FakeResponse(<String, dynamic>{'data': <String, dynamic>{}});
      }
      return const FakeResponse(<String, dynamic>{});
    });
    addTearDown(services.dispose);

    await tester.pumpWidget(wrap(services, const AllBookmarkScreen()));
    await settle(tester);
    expect(find.text('笔记：开篇点题'), findsOneWidget);

    await tester.pumpWidget(wrap(services, const ReplaceRuleScreen()));
    await settle(tester);
    expect(find.text('去广告水印'), findsOneWidget);

    await tester.pumpWidget(wrap(services, const ThemeConfigScreen()));
    await settle(tester);
    await tester.tap(find.text('墨水屏模式'));
    await settle(tester);
    expect(services.theme.mode, AppThemeMode.eInk);
  });

  testWidgets('BookSourceManageScreen 与 BookSourceDebugScreen 四阶段追踪',
      (WidgetTester tester) async {
    final AppServices services = makeServices((RequestOptions options) {
      if (options.path == '/pool') {
        return const FakeResponse(<String, dynamic>{
          'items': <dynamic>[
            <String, dynamic>{
              'source_type': 'book',
              'url_id': 101,
              'name': '笔趣阁测试源',
              'enabled': true,
              'weight': 5,
              'domain': 'biquge.test',
            },
          ],
          'total': 1,
        });
      }
      if (options.path == '/pool/debug') {
        return const FakeResponse(<String, dynamic>{
          'url_id': 101,
          'keyword': '诡秘',
          'ok': true,
          'steps': <dynamic>[
            <String, dynamic>{
              'stage': 'search',
              'ok': true,
              'elapsed_ms': 120,
              'summary': '命中 3 本',
            },
            <String, dynamic>{
              'stage': 'content',
              'ok': true,
              'elapsed_ms': 80,
              'summary': '正文 3000 字',
            },
          ],
        });
      }
      return const FakeResponse(<String, dynamic>{});
    });
    addTearDown(services.dispose);

    await tester.pumpWidget(wrap(services, const BookSourceManageScreen()));
    await settle(tester);
    expect(find.text('笔趣阁测试源'), findsOneWidget);

    await tester.tap(find.byTooltip('调试书源'));
    await settle(tester);
    await tester.tap(find.text('开始调试'));
    await settle(tester);
    expect(find.text('search（120 ms）'), findsOneWidget);
    expect(find.text('正文 3000 字'), findsOneWidget);
  });
}
