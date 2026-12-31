import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/color_palette.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/new_ep.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/pgc_rank_item_model.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/stat.dart';
import 'package:PiliPlus/models_new/pgc/pgc_timeline/episode.dart';
import 'package:PiliPlus/pages/msg_feed_top/like_me/controller.dart';
import 'package:PiliPlus/pages/pgc/widgets/pgc_card_v_timeline.dart';
import 'package:PiliPlus/pages/rank/zone/widget/pgc_rank_item.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/pages/color_select.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart' show ThemeExt;
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _CaptureHttpClientAdapter implements HttpClientAdapter {
  _CaptureHttpClientAdapter(this.handler);

  Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> captured = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    captured.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

Map<String, dynamic> _msgLikePayload({
  required bool isEnd,
  required int cursorId,
  required int cursorTime,
  required List<int> totalItemIds,
}) {
  return <String, dynamic>{
    'code': 0,
    'data': <String, dynamic>{
      'latest': <String, dynamic>{'items': <Object?>[]},
      'total': <String, dynamic>{
        'cursor': <String, dynamic>{
          'is_end': isEnd,
          'id': cursorId,
          'time': cursorTime,
        },
        'items': totalItemIds
            .map(
              (id) => <String, dynamic>{
                'id': id,
                'counts': 1,
                'like_time': cursorTime,
                'notice_state': 0,
              },
            )
            .toList(),
      },
    },
  };
}

Widget _materialApp(Widget child) {
  return GetMaterialApp(
    builder: FlutterSmartDialog.init(),
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
      extensions: const [ThemeExt()],
    ),
    home: Scaffold(body: child),
  );
}

class _InMemoryBox extends Fake implements Box<dynamic> {
  final Map<dynamic, dynamic> _data = <dynamic, dynamic>{};

  @override
  bool get isOpen => true;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) {
    return _data.containsKey(key) ? _data[key] : defaultValue;
  }

  @override
  bool containsKey(dynamic key) => _data.containsKey(key);

  @override
  Future<void> put(dynamic key, dynamic value) {
    _data[key] = value;
    return Future<void>.value();
  }

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) {
    _data.addAll(entries);
    return Future<void>.value();
  }

  @override
  Future<void> delete(dynamic key) {
    _data.remove(key);
    return Future<void>.value();
  }

  @override
  Future<int> clear() {
    final removed = _data.length;
    _data.clear();
    return Future<int>.value(removed);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpClientAdapter originalAdapter;
  late Transformer originalTransformer;

  void resetSettings() {
    GStorage.setting
      ..clear()
      ..putAll(const <String, Object>{
        SettingBoxKey.buvid: 'wave-s5-settings-buvid',
        SettingBoxKey.enableHttp2: false,
        SettingBoxKey.enableSystemProxy: false,
        SettingBoxKey.retryCount: 0,
      });
  }

  setUpAll(() {
    GStorage.setting = _InMemoryBox();
    resetSettings();
    Request();
    originalAdapter = Request.dio.httpClientAdapter;
    originalTransformer = Request.dio.transformer;
  });

  tearDownAll(() {
    Request.dio.httpClientAdapter = originalAdapter;
    Request.dio.transformer = originalTransformer;
  });

  tearDown(() {
    Request.dio.httpClientAdapter = originalAdapter;
    Request.dio.transformer = originalTransformer;
    resetSettings();
    Get.reset();
  });

  group('Wave S LikeMeController.onRefresh() pagination reset', () {
    test(
      'onRefresh resets isEnd from true to false and clears cursor so loadMore resumes fetching',
      () async {
        Request.dio.transformer = SyncTransformer();
        var callIndex = 0;
        final adapter = _CaptureHttpClientAdapter((options) async {
          callIndex++;
          expect(options.path, Api.msgFeedLike);
          if (callIndex == 1) {
            // Initial page marks pagination as ended.
            return _jsonResponse(
              _msgLikePayload(
                isEnd: true,
                cursorId: 100,
                cursorTime: 1700000000,
                totalItemIds: const <int>[101],
              ),
            );
          }
          if (callIndex == 2) {
            // Refresh page returns has-more data.
            return _jsonResponse(
              _msgLikePayload(
                isEnd: false,
                cursorId: 200,
                cursorTime: 1700000500,
                totalItemIds: const <int>[201],
              ),
            );
          }
          // Load-more page after refresh.
          return _jsonResponse(
            _msgLikePayload(
              isEnd: true,
              cursorId: 300,
              cursorTime: 1700000900,
              totalItemIds: const <int>[301],
            ),
          );
        });
        Request.dio.httpClientAdapter = adapter;

        // Avoid Get.put firing unawaited onInit queryData; drive lifecycle explicitly.
        final controller = LikeMeController();
        await controller.queryData(true);

        expect(adapter.captured, hasLength(1));
        expect(controller.isEnd, isTrue);
        expect(controller.cursor, 100);
        expect(controller.cursorTime, 1700000000);

        // While isEnd == true, loadMore must short-circuit with zero HTTP calls.
        await controller.queryData(false);
        expect(adapter.captured, hasLength(1));

        // onRefresh() MUST reset isEnd -> false and clear cursor/cursorTime.
        await controller.onRefresh();
        expect(adapter.captured, hasLength(2));
        expect(adapter.captured[1].queryParameters.containsKey('id'), isFalse);
        expect(
          adapter.captured[1].queryParameters.containsKey('like_time'),
          isFalse,
        );
        expect(controller.isEnd, isFalse);
        expect(controller.cursor, 200);
        expect(controller.cursorTime, 1700000500);

        // Now loadMore succeeds using the refreshed cursor.
        await controller.queryData(false);
        expect(adapter.captured, hasLength(3));
        expect(adapter.captured[2].queryParameters['id'], 200);
        expect(adapter.captured[2].queryParameters['like_time'], 1700000500);
        expect(controller.isEnd, isTrue);
        final state = controller.loadingState.value;
        expect(state, isA<Success<dynamic>>());
        final items = (state as Success).response.second;
        expect(items.map((e) => e.id).toList(), <int>[201, 301]);
      },
    );

    test(
      'onRefresh resets isEnd, cursor, and cursorTime immediately even if refresh returns Error',
      () async {
        Request.dio.transformer = SyncTransformer();
        final adapter = _CaptureHttpClientAdapter((options) async {
          return _jsonResponse(const <String, dynamic>{
            'code': -500,
            'message': 'mock server failure',
          });
        });
        Request.dio.httpClientAdapter = adapter;

        final controller = LikeMeController()
          ..isEnd = true
          ..cursor = 999
          ..cursorTime = 1700000123;

        await controller.onRefresh();

        expect(controller.isEnd, isFalse);
        expect(controller.cursor, isNull);
        expect(controller.cursorTime, isNull);
        expect(controller.loadingState.value, isA<Error>());
      },
    );
  });

  group('Wave S getVideoFilterSelectModel immutability', () {
    testWidgets(
      'accepts unmodifiable const List<int> with non-member defaultValue without UnsupportedError',
      (tester) async {
        const key = 'test_video_filter_const';
        const unmodifiableValues = <int>[10, 30, 60];
        int? selectedValue;

        final model = getVideoFilterSelectModel(
          title: '时长',
          suffix: '秒',
          key: key,
          values: unmodifiableValues,
          defaultValue: 5, // not present in const [10, 30, 60]
          onChanged: (v) => selectedValue = v,
        );

        await tester.pumpWidget(_materialApp(model.widget));
        expect(find.text('时长过滤'), findsOneWidget);
        expect(find.text('过滤掉时长小于「5秒」的视频'), findsOneWidget);

        // Tapping used to throw UnsupportedError when mutating `values` in-place.
        await tester.tap(find.text('时长过滤'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(SelectDialog<int>), findsOneWidget);
        expect(find.text('5 秒'), findsOneWidget);
        expect(find.text('10 秒'), findsOneWidget);
        expect(find.text('30 秒'), findsOneWidget);
        expect(find.text('60 秒'), findsOneWidget);
        expect(find.text('自定义'), findsOneWidget);

        // Selecting an option updates callback, storage, and subtitle.
        await tester.tap(find.text('30 秒'));
        await tester.pumpAndSettle();

        expect(selectedValue, 30);
        expect(GStorage.setting.get(key), 30);
        expect(find.text('过滤掉时长小于「30秒」的视频'), findsOneWidget);
      },
    );

    testWidgets(
      'does not mutate or sort caller-owned mutable List<int> in place',
      (tester) async {
        const key = 'test_video_filter_mutable';
        final callerValues = <int>[30, 10];

        final model = getVideoFilterSelectModel(
          title: '点赞数',
          key: key,
          values: callerValues,
          defaultValue: 20,
          onChanged: (_) {},
        );

        await tester.pumpWidget(_materialApp(model.widget));
        await tester.tap(find.text('点赞数过滤'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // Caller's list must remain completely untouched.
        expect(callerValues, <int>[30, 10]);
        expect(find.text('10'), findsOneWidget);
        expect(find.text('20'), findsOneWidget);
        expect(find.text('30'), findsOneWidget);
      },
    );
  });

  group('Wave S getBanWordModel RegExp validation', () {
    testWidgets(
      'rejects invalid RegExp safely without invoking onChanged and saves valid RegExp',
      (tester) async {
        const key = 'test_ban_word_key';
        final emitted = <RegExp>[];

        final model = getBanWordModel(
          title: '标题关键词屏蔽',
          key: key,
          banScope: '推荐',
          onChanged: emitted.add,
        );

        await tester.pumpWidget(_materialApp(model.widget));
        expect(find.text('标题关键词屏蔽'), findsOneWidget);
        expect(find.text('作用域: 推荐\n点击添加'), findsOneWidget);

        await tester.tap(find.text('标题关键词屏蔽'));
        await tester.pumpAndSettle();

        // Enter malformed RegExp -> FormatException is caught cleanly.
        await tester.enterText(find.byType(TextFormField), '[invalid(');
        await tester.tap(find.text('保存'));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(emitted, isEmpty);
        expect(GStorage.setting.get(key), isNull);
        // Dialog remains open so the user can fix the invalid pattern.
        expect(find.byType(AlertDialog), findsOneWidget);

        // Enter valid RegExp -> closes dialog, emits case-insensitive RegExp, persists.
        await tester.enterText(find.byType(TextFormField), '尝试|测试');
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsNothing);
        expect(emitted, hasLength(1));
        expect(emitted.single.pattern, '尝试|测试');
        expect(emitted.single.isCaseSensitive, isFalse);
        expect(GStorage.setting.get(key), '尝试|测试');
        expect(find.text('作用域: 推荐\n尝试|测试'), findsOneWidget);

        unawaited(SmartDialog.dismiss<void>(status: SmartStatus.allToast));
        await tester.pump(const Duration(seconds: 3));
      },
    );
  });

  group('Wave S ColorSelectPage boundary behavior', () {
    testWidgets(
      'clamps negative customColor cleanly without RangeError',
      (tester) async {
        await GStorage.setting.putAll(const <String, Object>{
          SettingBoxKey.dynamicColor: false,
          SettingBoxKey.customColor: -5,
        });

        await tester.pumpWidget(
          GetMaterialApp(
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
              extensions: const [ThemeExt()],
            ),
            home: const ColorSelectPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('选择应用主题'), findsOneWidget);
        expect(find.text('自定义'), findsOneWidget);
        expect(find.text(colorThemeTypes.first.label), findsOneWidget);

        final palettes = tester
            .widgetList<ColorPalette>(find.byType(ColorPalette))
            .toList();
        expect(palettes, hasLength(colorThemeTypes.length + 1));
        // Negative customColor is neither >= length nor equal to any preset index.
        expect(palettes.every((p) => !p.selected), isTrue);
      },
    );

    testWidgets(
      'treats customColor >= colorThemeTypes.length as custom ARGB color and selects 自定义',
      (tester) async {
        await GStorage.setting.putAll(const <String, Object>{
          SettingBoxKey.dynamicColor: false,
          SettingBoxKey.customColor: 0xFF123456,
        });

        await tester.pumpWidget(
          GetMaterialApp(
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
              extensions: const [ThemeExt()],
            ),
            home: const ColorSelectPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final palettes = tester
            .widgetList<ColorPalette>(find.byType(ColorPalette))
            .toList();
        expect(palettes, hasLength(colorThemeTypes.length + 1));
        expect(palettes.first.selected, isTrue);
        expect(palettes.skip(1).every((p) => !p.selected), isTrue);
      },
    );
  });

  group('Wave S PgcRankItem & PgcCardVTimeline null-field safety', () {
    testWidgets(
      'PgcRankItem renders safely when title, stat, newEp, cover, and url are all null',
      (tester) async {
        await tester.pumpWidget(
          _materialApp(
            SizedBox(
              width: 400,
              height: 120,
              child: PgcRankItem(item: PgcRankItemModel()),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(StatWidget), findsNothing);
        expect(find.text(''), findsOneWidget);

        // Tapping item with null url must be a safe no-op.
        await tester.tap(find.byType(PgcRankItem));
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PgcRankItem renders title, newEp.indexShow, and StatWidgets when populated',
      (tester) async {
        await tester.pumpWidget(
          _materialApp(
            SizedBox(
              width: 400,
              height: 120,
              child: PgcRankItem(
                item: PgcRankItemModel(
                  cover: '',
                  title: '测试番剧排行',
                  newEp: NewEp(indexShow: '更新至第12话'),
                  stat: Stat(view: 12000, follow: 3400),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('测试番剧排行'), findsOneWidget);
        expect(find.text('更新至第12话'), findsOneWidget);
        expect(find.byType(StatWidget), findsNWidgets(2));
      },
    );

    testWidgets(
      'PgcCardVTimeline renders safely when pubTime, title, pubIndex, and cover are all null',
      (tester) async {
        await tester.pumpWidget(
          _materialApp(
            SizedBox(
              width: 160,
              height: 260,
              child: PgcCardVTimeline(item: Episode()),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(PBadge), findsNothing);
      },
    );

    testWidgets(
      'PgcCardVTimeline renders pubTime, 已追番 badge, title, and pubIndex when populated',
      (tester) async {
        await tester.pumpWidget(
          _materialApp(
            SizedBox(
              width: 160,
              height: 260,
              child: PgcCardVTimeline(
                item: Episode(
                  cover: '',
                  title: '十月新番',
                  pubIndex: '第1话',
                  pubTime: '20:00',
                  follow: 1,
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('十月新番'), findsOneWidget);
        expect(find.text('第1话'), findsOneWidget);
        expect(find.text('20:00'), findsOneWidget);
        expect(find.text('已追番'), findsOneWidget);
        expect(find.byType(PBadge), findsNWidgets(2));
      },
    );
  });
}
