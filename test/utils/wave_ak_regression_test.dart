import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/download_info.dart';
import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/later/bangumi.dart';
import 'package:PiliPlus/models_new/later/data.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/models_new/later/season.dart' as later_season;
import 'package:PiliPlus/models_new/later/stat.dart' as later_stat;
import 'package:PiliPlus/models_new/member/coin_like_arc/item.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/new_ep.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/pgc_rank_item_model.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/stat.dart' as pgc_rank_stat;
import 'package:PiliPlus/models_new/space/space_shop/below_label.dart';
import 'package:PiliPlus/models_new/space/space_shop/benefit_info.dart';
import 'package:PiliPlus/models_new/space/space_shop/item.dart';
import 'package:PiliPlus/models_new/space/space_shop/net_price.dart';
import 'package:PiliPlus/pages/article/widgets/opus_content.dart';
import 'package:PiliPlus/pages/audio/audio_layout.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/common/multi_select/multi_select_controller.dart';
import 'package:PiliPlus/pages/download/download/widgets/page.dart';
import 'package:PiliPlus/pages/download/download/widgets/season.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart';
import 'package:PiliPlus/pages/later/controller.dart';
import 'package:PiliPlus/pages/later/widgets/video_card_h_later.dart';
import 'package:PiliPlus/pages/member/widget/profile_layout.dart';
import 'package:PiliPlus/pages/member_coin_arc/widgets/item.dart';
import 'package:PiliPlus/pages/member_shop/widgets/item.dart';
import 'package:PiliPlus/pages/rank/zone/widget/pgc_rank_item.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/theme_utils.dart' show ThemeExt;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

// Directly import the HarmonyOS FilePicker implementation under ohos_plugins/
// so both root `flutter analyze` and `.ohos_ephemeral` `flutter test` target
// the OHOS implementation rather than the upstream pub-cache package.
// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/file_picker/lib/src/file_picker_ohos.dart';

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

Widget _wrapTestApp(
  Widget child, {
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) {
  return MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.pink,
        brightness: brightness,
      ),
      extensions: const <ThemeExtension<dynamic>>[ThemeExt()],
    ),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

class _ScriptedRcmdController extends RcmdController {
  _ScriptedRcmdController(this._nextResult);

  LoadingState _nextResult;

  set nextResult(LoadingState value) => _nextResult = value;

  @override
  Future<LoadingState> customGetData() async => _nextResult;
}

class _FakeLaterController
    extends MultiSelectController<LaterData, LaterItemModel>
    with BaseLaterController {
  @override
  Future<LoadingState<LaterData>> customGetData() async =>
      const Error('unused');
}

class _FakeHistoryMultiSelect implements MultiSelectBase<HistoryItemModel> {
  @override
  final RxBool enableMultiSelect = false.obs;

  @override
  int get checkedCount => 0;

  @override
  void onSelect(HistoryItemModel item) {}

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {}

  @override
  void onRemove() {}
}

class _FakeDownloadMultiSelect<T extends MultiSelectData>
    with BaseMultiSelectMixin<T> {
  _FakeDownloadMultiSelect(this.list);

  @override
  final RxInt state = 0.obs;

  @override
  final List<T> list;

  @override
  void onRemove() {}
}

BiliDownloadEntryInfo _makeDownloadEntry({
  required String title,
  required String ownerName,
  int totalBytes = 512 * 1024 * 1024,
}) {
  return BiliDownloadEntryInfo(
      isCompleted: true,
      totalBytes: totalBytes,
      downloadedBytes: totalBytes,
      title: title,
      cover: '',
      preferedVideoQuality: 80,
      guessedTotalBytes: totalBytes,
      totalTimeMilli: 60000,
      danmakuCount: 100,
      avid: 10001,
      bvid: 'BV1xx411c7mD',
      ownerId: 42,
      ownerName: ownerName,
      pageData: PageInfo(
        cid: 20001,
        page: 1,
        hasAlias: false,
        tid: 1,
      ),
    )
    ..pageDirPath = '/tmp/piliplus_test/page'
    ..entryDirPath = '/tmp/piliplus_test/page/entry';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mediaExportChannel = MethodChannel('com.piliplus.harmony/media_export');
  const nativeChannel = MethodChannel('com.piliplus.harmony/native');

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-ak-regression-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
  });

  tearDown(() {
    _messenger
      ..setMockMethodCallHandler(mediaExportChannel, null)
      ..setMockMethodCallHandler(nativeChannel, null);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('1. AudioLayout portrait/landscape clamping (Wave AK)', () {
    testWidgets(
      'portrait layout in SizedBox(width: 360, height: 40) with tall right child clamps leftHeight to 0 without negative BoxConstraints',
      (tester) async {
        const leftKey = Key('audio_left');
        const rightKey = Key('audio_right');

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 360,
                height: 40,
                child: AudioLayout(
                  left: SizedBox.expand(key: leftKey),
                  right: SizedBox(key: rightKey, width: 360, height: 80),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final leftSize = tester.getSize(find.byKey(leftKey));
        final rightSize = tester.getSize(find.byKey(rightKey));
        expect(leftSize.width, 360);
        expect(leftSize.height, 0);
        expect(rightSize.height, 40);
      },
    );

    testWidgets(
      'normal portrait and landscape layouts compute expected child geometry',
      (tester) async {
        const leftKey = Key('audio_left_geom');
        const rightKey = Key('audio_right_geom');

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 360,
                height: 200,
                child: AudioLayout(
                  left: SizedBox.expand(key: leftKey),
                  right: SizedBox(key: rightKey, width: 360, height: 60),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(leftKey)), const Size(360, 130));
        expect(tester.getSize(find.byKey(rightKey)), const Size(360, 60));

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 800,
                height: 400,
                child: AudioLayout(
                  left: SizedBox.expand(key: leftKey),
                  right: SizedBox(key: rightKey, width: 200, height: 100),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(leftKey)), const Size(400, 400));
        expect(tester.getSize(find.byKey(rightKey)), const Size(200, 100));
      },
    );
  });

  group('2. FilePicker OHOS URI authority stripping & path normalization', () {
    test(
      'saveFile strips HarmonyOS file://docs authority and preserves decoded path',
      () async {
        MethodCall? capturedCall;
        _messenger.setMockMethodCallHandler(mediaExportChannel, (call) async {
          capturedCall = call;
          if (call.method == 'saveBytesWithPicker') {
            final args = call.arguments as Map<Object?, Object?>;
            final fileName = args['fileName'] as String;
            return 'file://docs/storage/Users/currentUser/Download/${Uri.encodeComponent(fileName)}';
          }
          return null;
        });

        final plainUri = await FilePicker.saveFile(
          fileName: 'demo.mp4',
          bytes: Uint8List.fromList(const <int>[1, 2, 3, 4]),
        );

        expect(capturedCall?.method, 'saveBytesWithPicker');
        expect(plainUri, isNotNull);
        expect(plainUri!.scheme, 'file');
        expect(plainUri.authority, isEmpty);
        expect(plainUri.host, isEmpty);
        expect(plainUri.path, '/storage/Users/currentUser/Download/demo.mp4');
        expect(plainUri.toString().contains('docs'), isFalse);

        final encodedUri = await FilePicker.saveFile(
          fileName: 'my clip.mp4',
          bytes: Uint8List.fromList(const <int>[5, 6]),
        );

        expect(encodedUri, isNotNull);
        expect(encodedUri!.scheme, 'file');
        expect(encodedUri.authority, isEmpty);
        expect(
          Uri.decodeComponent(encodedUri.path),
          '/storage/Users/currentUser/Download/my clip.mp4',
        );
      },
    );

    test(
      'pickFiles normalizes HarmonyOS file://docs string and map paths while firing status callbacks',
      () async {
        final statuses = <FilePickerStatus>[];
        _messenger.setMockMethodCallHandler(mediaExportChannel, (call) async {
          if (call.method == 'pickFiles') {
            return <Object?>[
              'file://docs/storage/Users/currentUser/Download/demo%20sub.srt',
              <String, Object?>{
                'path':
                    'file://docs/storage/Users/currentUser/Download/video_01.mp4',
                'size': 4096,
              },
            ];
          }
          return null;
        });

        final files = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const <String>['srt', 'mp4'],
          onFileLoading: statuses.add,
        );

        expect(statuses, const <FilePickerStatus>[
          FilePickerStatus.picking,
          FilePickerStatus.done,
        ]);
        expect(files, hasLength(2));

        final first = files[0];
        expect(first.name, 'demo sub.srt');
        expect(first.extension, 'srt');
        expect(
          first.identifier,
          'file://docs/storage/Users/currentUser/Download/demo%20sub.srt',
        );
        expect(first.path, isNotNull);
        expect(first.path!.startsWith('file://'), isFalse);
        expect(first.path!.contains('docs'), isFalse);
        expect(
          first.path!.replaceAll('\\', '/'),
          '/storage/Users/currentUser/Download/demo sub.srt',
        );

        final second = files[1];
        expect(second.name, 'video_01.mp4');
        expect(second.size, 4096);
        expect(second.path, isNotNull);
        expect(second.path!.startsWith('file://'), isFalse);
        expect(second.path!.contains('docs'), isFalse);
        expect(
          second.path!.replaceAll('\\', '/'),
          '/storage/Users/currentUser/Download/video_01.mp4',
        );
      },
    );

    test(
      'pickDirectory strips HarmonyOS file://docs authority and returns null on cancel',
      () async {
        Object? mockResponse =
            'file://docs/storage/Users/currentUser/Download/Exports';
        _messenger.setMockMethodCallHandler(mediaExportChannel, (call) async {
          if (call.method == 'pickDirectory') {
            return mockResponse;
          }
          return null;
        });

        final picked = await FilePicker.pickDirectory();
        expect(picked, isNotNull);
        expect(picked!.scheme, 'file');
        expect(picked.authority, isEmpty);
        expect(picked.path, '/storage/Users/currentUser/Download/Exports');

        mockResponse = null;
        final cancelled = await FilePicker.pickDirectory();
        expect(cancelled, isNull);
      },
    );
  });

  group('3. RcmdController.handleError & last-data preservation', () {
    test(
      'handleError returns false for Loading/Error/empty Success and true only for non-empty Success with enableSaveLastData',
      () {
        final controller = RcmdController();
        addTearDown(controller.onClose);

        controller.enableSaveLastData = true;

        controller.loadingState.value = LoadingState.loading();
        expect(controller.handleError('network error'), isFalse);

        controller.loadingState.value = const Error('previous error');
        expect(controller.handleError('network error'), isFalse);

        controller.loadingState.value = const Success(null);
        expect(controller.handleError('network error'), isFalse);

        controller.loadingState.value = const Success(<Object>[]);
        expect(controller.handleError('network error'), isFalse);

        controller.loadingState.value = const Success(<Object>['video-1']);
        expect(controller.handleError('network error'), isTrue);

        controller.enableSaveLastData = false;
        expect(controller.handleError('network error'), isFalse);
      },
    );

    test(
      'queryData transitions Loading to Error on failure even when enableSaveLastData is true, but preserves non-empty Success data',
      () async {
        final controller = _ScriptedRcmdController(const Error('timeout'));
        addTearDown(controller.onClose);
        controller.enableSaveLastData = true;

        expect(controller.loadingState.value, isA<Loading>());
        await controller.queryData(true);
        expect(controller.loadingState.value, isA<Error>());
        expect((controller.loadingState.value as Error).errMsg, 'timeout');

        controller.loadingState.value = const Success(<Object>['cached-item']);
        controller.nextResult = const Error('refresh failed');
        await controller.queryData(true);
        expect(controller.loadingState.value, isA<Success>());
        expect(
          controller.loadingState.value.dataOrNull,
          const <Object>['cached-item'],
        );
      },
    );
  });

  group('4. OpusContent highlight cache & link cards at 1.3x text scale', () {
    testWidgets(
      'code blocks render cleanly across rebuilds and light/dark theme switches',
      (tester) async {
        final blocks = <ArticleContentModel>[
          ArticleContentModel.fromJson(const <String, dynamic>{
            'para_type': 7,
            'code': <String, dynamic>{
              'lang': 'language-dart',
              'content': 'void main() {\n  print("wave ak");\n}',
            },
          }),
          ArticleContentModel.fromJson(const <String, dynamic>{
            'para_type': 7,
            'code': <String, dynamic>{
              'lang': 'language-clike',
              'content': 'int add(int a, int b) { return a + b; }',
            },
          }),
          ArticleContentModel.fromJson(const <String, dynamic>{
            'para_type': 7,
            'code': <String, dynamic>{
              'content': 'plain_untyped_code_line();',
            },
          }),
        ];

        Widget buildOpus(Brightness brightness) => _wrapTestApp(
          SizedBox(
            width: 320,
            height: 400,
            child: CustomScrollView(
              slivers: <Widget>[
                OpusContent(
                  opus: blocks,
                  images: () => const <SourceModel>[],
                  opusId: '123456',
                  reverse: false,
                ),
              ],
            ),
          ),
          brightness: brightness,
        );

        await tester.pumpWidget(buildOpus(Brightness.light));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('wave ak', findRichText: true), findsOneWidget);
        expect(
          find.textContaining('plain_untyped_code_line', findRichText: true),
          findsOneWidget,
        );

        // Rebuild in light mode (cache hit) and switch to dark mode (dark cache entry).
        await tester.pumpWidget(buildOpus(Brightness.light));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(buildOpus(Brightness.dark));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('add(', findRichText: true), findsOneWidget);
      },
    );

    testWidgets(
      'LINK_CARD_TYPE_GOODS and LINK_CARD_TYPE_COMMON render with zero RenderFlex overflow at 1.3x text scale and narrow width',
      (tester) async {
        final cards = <ArticleContentModel>[
          ArticleContentModel.fromJson(const <String, dynamic>{
            'para_type': 6,
            'link_card': <String, dynamic>{
              'card': <String, dynamic>{
                'type': 'LINK_CARD_TYPE_GOODS',
                'goods': <String, dynamic>{
                  'items': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': '超长商品名称用于验证文章内商品卡片在大字体和窄宽度下不发生纵向溢出',
                      'brief': '超长商品简介文案测试自动省略截断显示效果正常',
                      'price': '299.00',
                      'cover': '',
                    },
                  ],
                },
              },
            },
          }),
          ArticleContentModel.fromJson(const <String, dynamic>{
            'para_type': 6,
            'link_card': <String, dynamic>{
              'card': <String, dynamic>{
                'type': 'LINK_CARD_TYPE_COMMON',
                'common': <String, dynamic>{
                  'title': '超长通用链接卡片标题测试在1.3倍字体缩放下正常显示',
                  'desc1': '第一行超长副标题说明文案测试截断',
                  'desc2': '第二行超长补充信息文案测试截断',
                  'cover': '',
                },
              },
            },
          }),
          ArticleContentModel.fromJson(const <String, dynamic>{
            'para_type': 6,
            'link_card': <String, dynamic>{
              'card': <String, dynamic>{
                'type': 'LINK_CARD_TYPE_UGC',
                'ugc': <String, dynamic>{
                  'title': '超长视频引用卡片标题测试两行截断且在放大字体时不溢出',
                  'desc_second': '999.9万播放 · 12.3万弹幕',
                  'cover': '',
                },
              },
            },
          }),
        ];

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 240,
              height: 500,
              child: CustomScrollView(
                slivers: <Widget>[
                  OpusContent(
                    opus: cards,
                    images: () => const <SourceModel>[],
                    opusId: '654321',
                    reverse: false,
                  ),
                ],
              ),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.textContaining('299.00起'), findsOneWidget);
      },
    );
  });

  group('5. PgcRankItem narrow width & 1.3x text scale', () {
    testWidgets(
      'renders long title, episode text, and huge play/follow counts at width 220 and 1.3x text scale without RenderFlex overflow',
      (tester) async {
        final item = PgcRankItemModel(
          cover: '',
          title: '超级无敌长番剧排行榜标题用于回归验证窄屏宽度和放大字体下绝不发生溢出第二季完结特别篇',
          newEp: NewEp(indexShow: '更新至第128话 特别篇完整版'),
          stat: pgc_rank_stat.Stat(view: 123456789, follow: 8765432),
          url: 'https://www.bilibili.com/bangumi/play/ss12345',
        );

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 220,
              height: 110,
              child: PgcRankItem(item: item),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(PgcRankItem), findsOneWidget);
      },
    );
  });

  group('6. VideoCardHLater & HistoryItem PGC cards at height 110 & 1.3x scale', () {
    testWidgets(
      'VideoCardHLater PGC item renders 2-line title and long subtitle inside height 110 at 1.3x scale without RenderFlex overflow',
      (tester) async {
        final ctr = _FakeLaterController();
        addTearDown(ctr.onClose);

        final item = LaterItemModel(
          aid: 1001,
          pic: '',
          isPgc: true,
          title: 'Fallback Title',
          bangumi: Bangumi(
            epId: 5001,
            season: later_season.Season(
              title: '超长番剧主标题测试在稍后再看110固定高度卡片和1.3倍字号下两行截断无纵向溢出',
            ),
          ),
          subtitle: '第12话 超长副标题内容用于验证单行省略且在放大字体下绝不触发RenderFlex溢出',
          stat: later_stat.Stat(view: 9876543),
        );

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 320,
              height: 110,
              child: VideoCardHLater(
                ctr: ctr,
                index: 0,
                videoItem: item,
                onViewLater: (_) {},
              ),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(VideoCardHLater), findsOneWidget);
      },
    );

    testWidgets(
      'HistoryItem PGC item renders 2-line title, long showTitle, author, and timestamp inside height 110 at 1.3x scale without RenderFlex overflow',
      (tester) async {
        final ctr = _FakeHistoryMultiSelect();

        final item = HistoryItemModel(
          title: '超长历史记录番剧主标题测试两行截断在110固定高度卡片与1.3倍字号缩放下无纵向溢出',
          showTitle: '第24话 最终话超长副标题用于回归验证Flexible约束下不会发生RenderFlex溢出',
          authorName: '超长历史记录番剧官方出品账号名称测试省略号截断',
          cover: '',
          viewAt: 1700000000,
          kid: 2001,
          history: History(business: 'pgc', epid: 999),
        );

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 320,
              height: 110,
              child: HistoryItem(
                item: item,
                ctr: ctr,
                onDelete: (_, _) {},
              ),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(HistoryItem), findsOneWidget);
      },
    );
  });

  group('7. Download PageInfoItem & SeasonInfoItem at width 240 & 1.3x scale', () {
    testWidgets(
      'PageInfoItem renders long title and long UP name at width 240 and 1.3x text scale without RenderFlex overflow',
      (tester) async {
        final entry = _makeDownloadEntry(
          title: '超长离线缓存分P标题测试在240窄屏宽度和1.3倍字体缩放下正常截断显示',
          ownerName: '超级无敌长UP主名称测试离线下载页窄屏单行省略号截断绝不发生溢出',
        );
        final pageInfo = DownloadPageInfo(
          pageId: '10001',
          dirPath: '/tmp/piliplus_test/page',
          title: entry.title,
          cover: '',
          sortKey: 1,
          entries: <BiliDownloadEntryInfo>[entry],
        );
        final multiSelect = _FakeDownloadMultiSelect<DownloadPageInfo>(
          <DownloadPageInfo>[pageInfo],
        );
        final downloadService = DownloadService();
        final progress = ChangeNotifier();
        addTearDown(progress.dispose);

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 240,
              height: 110,
              child: PageInfoItem<DownloadPageInfo>(
                controller: multiSelect,
                downloadService: downloadService,
                seasonInfo: pageInfo,
                pageInfo: pageInfo,
                enableMultiSelect: false,
                progress: progress,
                updatePageDm: (_) {},
                updatePageSeg: (_) {},
                updatePageVolume: (_) {},
                updatePagePlayInfo: (_) {},
                updatePageSeasonInfo: (_) {},
              ),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(PageInfoItem<DownloadPageInfo>), findsOneWidget);
      },
    );

    testWidgets(
      'SeasonInfoItem renders long title and long UP name at width 240 and 1.3x text scale without RenderFlex overflow',
      (tester) async {
        final entry = _makeDownloadEntry(
          title: '离线合集内第一集视频标题',
          ownerName: '超长UP主名称',
        );
        final pageInfo = DownloadPageInfo(
          pageId: '10002',
          dirPath: '/tmp/piliplus_test/season/page1',
          title: entry.title,
          cover: '',
          sortKey: 1,
          entries: <BiliDownloadEntryInfo>[entry],
        );
        final seasonInfo = SeasonInfo(
          index: 0,
          id: 888,
          title: '超长离线下载合集主标题测试两行省略截断且不发生纵向或横向溢出',
          cover: '',
          mid: 42,
          uname: '超级无敌长合集作者名称测试在240窄屏宽度和1.3倍字号缩放下截断不溢出',
        );
        final season = DownloadSeasonInfo(
          seasonInfo: seasonInfo,
          pageId: '888',
          pages: <DownloadPageInfo>[pageInfo],
        );
        final multiSelect = _FakeDownloadMultiSelect<DownloadSeasonInfo>(
          <DownloadSeasonInfo>[season],
        );
        final downloadService = DownloadService();
        final progress = ChangeNotifier();
        addTearDown(progress.dispose);

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 240,
              height: 110,
              child: SeasonInfoItem(
                controller: multiSelect,
                downloadService: downloadService,
                season: season,
                seasonInfo: seasonInfo,
                enableMultiSelect: false,
                progress: progress,
                updateSeasonDm: (_) {},
                updateSeasonSeg: (_) {},
                updateSeasonVolume: (_) {},
                updateSeasonPlayInfo: (_) {},
                updateSeasonSeasonInfo: (_) {},
              ),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(SeasonInfoItem), findsOneWidget);
      },
    );
  });

  group('8. MemberShopItem, MemberCoinLikeItem & ProfileLayout narrow/1.3x', () {
    testWidgets(
      'MemberShopItem renders long price, benefit info, and source name at narrow width 150 and 1.3x text scale without RenderFlex overflow',
      (tester) async {
        final item = SpaceShopItem(
          title: '超长会员购商品卡片标题测试窄屏两行省略截断不溢出',
          belowLabels: <BelowLabel>[
            BelowLabel(title: '限时满减'),
            BelowLabel(title: '包邮'),
          ],
          netPrice: NetPrice(
            pricePrefix: '券后预估到手价',
            priceSymbol: '¥',
            netPrice: '12999.00',
          ),
          benefitInfos: <BenefitInfo>[
            BenefitInfo(prefix: '已售', amount: '99999+', suffix: '件立减'),
          ],
          itemSourceName: '哔哩哔哩会员购官方旗舰店自营仓库',
        );

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 150,
              child: MemberShopItem(item: item),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(MemberShopItem), findsOneWidget);
      },
    );

    testWidgets(
      'MemberCoinLikeItem and ProfileLayout render at narrow widths and 1.3x text scale without RenderFlex overflow or negative BoxConstraints',
      (tester) async {
        final arcItem = CoinLikeArcItem(
          title: '超长投币点赞投稿标题测试窄屏宽度150和1.3倍缩放下无溢出',
          cover: '',
          param: 'not-a-number',
          duration: 3661,
          isCooperation: true,
          play: 987654321,
          danmaku: 12345678,
          ctime: 1600000000,
        );

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 150,
              child: MemberCoinLikeItem(item: arcItem),
            ),
            textScale: 1.3,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(MemberCoinLikeItem), findsOneWidget);

        // ProfileLayout vertical mode (width < 175) and horizontal mode (width < 120)
        // must clamp remaining action/content widths to >= 0.0.
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 100,
                      child: ProfileLayout(
                        header: SizedBox.expand(),
                        avatar: SizedBox.expand(),
                        actions: SizedBox(height: 36),
                        userInfo: SizedBox(height: 40),
                        prInfo: SizedBox(height: 20),
                      ),
                    ),
                    SizedBox(
                      width: 80,
                      child: ProfileLayout(
                        header: null,
                        avatar: SizedBox.expand(),
                        actions: SizedBox(height: 36),
                        userInfo: SizedBox(height: 40),
                        prInfo: SizedBox(height: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(ProfileLayout), findsNWidgets(2));
      },
    );
  });
}
