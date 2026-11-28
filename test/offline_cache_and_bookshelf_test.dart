import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funread_client/src/api/funread_api.dart';
import 'package:funread_client/src/app_scope.dart';
import 'package:funread_client/src/models/models.dart';
import 'package:funread_client/src/offline/offline_download_controller.dart';
import 'package:funread_client/src/offline/offline_store.dart';
import 'package:funread_client/src/offline/offline_store_io.dart';
import 'package:funread_client/src/state/auth_controller.dart';
import 'package:funread_client/src/state/reader_controller.dart';
import 'package:funread_client/src/state/reader_settings_controller.dart';
import 'package:funread_client/src/state/theme_controller.dart';
import 'package:funread_client/src/theme/app_colors.dart';
import 'package:funread_client/src/theme/app_theme.dart';
import 'package:funread_client/src/ui/bookshelf/bookshelf_screen.dart';
import 'package:funread_client/src/ui/toc/toc_screen.dart';

import 'support/fake_adapter.dart';
import 'support/memory_settings.dart';

void main() {
  group('单本小说本地离线缓存引擎', () {
    test('IoOfflineBookStore 读写元信息、目录、章节、统计体积与单本清理', () async {
      final Directory temp =
          await Directory.systemTemp.createTemp('funread_offline_test_');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });

      final IoOfflineBookStore store =
          IoOfflineBookStore(rootProvider: () async => temp);

      await store.saveBookMeta(
        const OfflineBookMeta(
          bookKey: 'bk_1',
          name: '测试小说',
          author: '作者甲',
          totalChapters: 2,
          updatedAtMs: 1000,
        ),
      );
      await store.saveToc(
        'bk_1',
        const <Chapter>[
          Chapter(index: 0, name: '第一章', url: 'http://s.test/c/0'),
          Chapter(index: 1, name: '第二章', url: 'http://s.test/c/1'),
        ],
      );
      await store.saveChapters(
        'bk_1',
        const <OfflineChapter>[
          OfflineChapter(index: 0, title: '第一章', text: '正文一'),
          OfflineChapter(index: 1, title: '第二章', text: '正文二'),
        ],
      );

      expect((await store.loadBookMeta('bk_1'))?.name, '测试小说');
      expect((await store.loadToc('bk_1'))?.length, 2);
      expect((await store.loadChapter('bk_1', 1))?.text, '正文二');
      expect(await store.cachedChapterIndexes('bk_1'), <int>{0, 1});

      final List<OfflineBookSummary> books = await store.listBooks();
      expect(books, hasLength(1));
      expect(books.first.cachedCount, 2);
      expect(books.first.bytes, greaterThan(0));

      await store.clearBook('bk_1');
      expect(await store.cachedChapterIndexes('bk_1'), isEmpty);
      expect(await store.listBooks(), isEmpty);
    });

    test('OfflineDownloadController 分批拉取、断点跳过已缓存章节，阅读器离线优先零请求', () async {
      int batchCalls = 0;
      int contentCalls = 0;
      final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
        if (options.path == '/reader/chapters/batch') {
          batchCalls++;
          final Map<String, dynamic> body =
              options.data as Map<String, dynamic>;
          final List<dynamic> reqChapters = body['chapters'] as List<dynamic>;
          return FakeResponse(<String, dynamic>{
            'items': <dynamic>[
              for (final dynamic raw in reqChapters)
                <String, dynamic>{
                  'index': (raw as Map<String, dynamic>)['index'],
                  'name': raw['name'],
                  'url': raw['url'],
                  'title': raw['name'],
                  'text': '离线正文 #${raw['index']}',
                  'error': '',
                },
            ],
            'ok': reqChapters.length,
            'failed': 0,
          });
        }
        if (options.path == '/reader/content') {
          contentCalls++;
          return const FakeResponse(<String, dynamic>{
            'title': '在线章',
            'text': '在线正文',
            'url': 'http://s.test/c/0',
            'next_url': '',
          });
        }
        return const FakeResponse(null, statusCode: 204);
      });

      final FunreadApi api = FunreadApi(
        baseUrl: 'http://nas.test:18811',
        dio: Dio()..httpClientAdapter = adapter,
      );
      final MemoryOfflineBookStore store = MemoryOfflineBookStore();
      final OfflineDownloadController offline = OfflineDownloadController(
        api: api,
        store: store,
        batchSize: 2,
      );
      addTearDown(offline.dispose);

      const BookRef ref = BookRef(
        bookKey: 'bk_offline',
        urlId: 7,
        bookUrl: 'http://s.test/b/1',
        name: '诡秘之主',
        author: '乌贼',
      );
      const BookInfo info = BookInfo(
        name: '诡秘之主',
        author: '乌贼',
        bookUrl: 'http://s.test/b/1',
      );
      const List<Chapter> chapters = <Chapter>[
        Chapter(index: 0, name: '第一章', url: 'http://s.test/c/0'),
        Chapter(index: 1, name: '第二章', url: 'http://s.test/c/1'),
        Chapter(index: 2, name: '第三章', url: 'http://s.test/c/2'),
      ];

      final OfflineDownloadJob first = await offline.downloadChapters(
        ref: ref,
        info: info,
        allChapters: chapters,
      );
      expect(first.done, 3);
      expect(first.failed, 0);
      expect(batchCalls, 2); // 3 chapters / batchSize 2 => 2 batches

      // 再次触发整本缓存应全部跳过，不发网络请求。
      final OfflineDownloadJob second = await offline.downloadChapters(
        ref: ref,
        info: info,
        allChapters: chapters,
      );
      expect(second.done, 3);
      expect(batchCalls, 2);

      // ReaderController 命中本地缓存，零网络请求即可渲染。
      final ReaderController reader = ReaderController(
        api: api,
        offline: offline,
        ref: ref,
        info: info,
        chapters: chapters,
        position: 1,
      );
      addTearDown(reader.dispose);
      await reader.load();

      expect(contentCalls, 0);
      expect(reader.fromLocalCache, isTrue);
      expect(reader.content?.text, '离线正文 #1');
    });
  });

  group('BookshelfScreen & TocScreen 交互', () {
    testWidgets('书架支持分组过滤、置顶展示、离线章数与列表/网格视图切换',
        (WidgetTester tester) async {
      final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
        if (options.path == '/shelf') {
          return const FakeResponse(<dynamic>[
            <String, dynamic>{
              'book_key': 'k_pin',
              'name': '置顶玄幻',
              'author': '甲',
              'url_id': 7,
              'book_url': 'http://s.test/1',
              'group': '玄幻',
              'unread': 5,
              'pinned': true,
              'last_chapter': '第100章',
            },
            <String, dynamic>{
              'book_key': 'k_other',
              'name': '历史小说',
              'author': '乙',
              'url_id': 8,
              'book_url': 'http://s.test/2',
              'group': '历史',
              'unread': 0,
              'pinned': false,
              'last_chapter': '第50章',
            },
          ]);
        }
        return const FakeResponse(<dynamic>[]);
      });

      final MemorySettings settings = MemorySettings();
      final MemoryOfflineBookStore offlineStore = MemoryOfflineBookStore();
      await offlineStore.saveChapter(
        'k_pin',
        const OfflineChapter(index: 0, title: '第一章', text: '正文'),
      );

      final FunreadApi api = FunreadApi(
        baseUrl: 'http://nas.test:18811',
        dio: Dio()..httpClientAdapter = adapter,
      );
      final AppServices services = AppServices(
        api: api,
        auth: AuthController(api: api, settings: settings),
        readerSettings: ReaderSettingsController(store: settings),
        theme: ThemeController(store: settings),
        offlineStore: offlineStore,
      );
      addTearDown(services.dispose);

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: AppThemeBuilder.build(const AppThemeConfig(), isNight: false),
            home: BookshelfScreen(onOpenSearch: () {}),
          ),
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(find.text('置顶玄幻'), findsOneWidget);
      expect(find.text('历史小说'), findsOneWidget);
      expect(find.text('离线 1 章'), findsOneWidget);

      // 切换分组过滤到「玄幻」
      await tester.tap(find.text('玄幻'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('置顶玄幻'), findsOneWidget);
      expect(find.text('历史小说'), findsNothing);

      // 切换到网格视图
      await tester.tap(find.byTooltip('切换网格视图'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(GridView), findsOneWidget);
    });

    testWidgets('TocScreen 支持搜章、倒序、已缓存标签与书签 Tab',
        (WidgetTester tester) async {
      final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
        if (options.path == '/bookmarks') {
          return const FakeResponse(<dynamic>[
            <String, dynamic>{
              'id': 1,
              'book_key': 'k1',
              'book_name': '测试书',
              'chapter_index': 1,
              'chapter_name': '第二章 伏笔',
              'book_text': '重要句子',
              'content': '我的笔记',
            },
          ]);
        }
        return const FakeResponse(<dynamic>[]);
      });

      final MemorySettings settings = MemorySettings();
      final MemoryOfflineBookStore offlineStore = MemoryOfflineBookStore();
      await offlineStore.saveChapter(
        'k1',
        const OfflineChapter(index: 0, title: '第一章 开篇', text: '内容'),
      );

      final FunreadApi api = FunreadApi(
        baseUrl: 'http://nas.test:18811',
        dio: Dio()..httpClientAdapter = adapter,
      );
      final AppServices services = AppServices(
        api: api,
        auth: AuthController(api: api, settings: settings),
        readerSettings: ReaderSettingsController(store: settings),
        theme: ThemeController(store: settings),
        offlineStore: offlineStore,
      );
      addTearDown(services.dispose);

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: AppThemeBuilder.build(const AppThemeConfig(), isNight: false),
            home: const TocScreen(
              bookKey: 'k1',
              bookName: '测试书',
              currentPosition: 0,
              chapters: <Chapter>[
                Chapter(index: 0, name: '第一章 开篇', url: 'http://s.test/0'),
                Chapter(index: 1, name: '第二章 伏笔', url: 'http://s.test/1'),
              ],
            ),
          ),
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(find.text('已缓存'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '伏笔');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('第一章 开篇'), findsNothing);
      expect(find.text('第二章 伏笔'), findsOneWidget);

      // 切换到书签 Tab
      await tester.tap(find.text('书签 (1)'));
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(find.text('笔记：我的笔记'), findsOneWidget);
    });
  });
}
