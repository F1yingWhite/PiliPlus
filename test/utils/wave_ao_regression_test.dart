import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/refresh.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models_new/bubble/data.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/data.dart';
import 'package:PiliPlus/models_new/fav/fav_pgc/list.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/anchor_info.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/msg/im_user_infos/datum.dart';
import 'package:PiliPlus/models_new/space/space/data.dart';
import 'package:PiliPlus/models_new/space/space_fav/data.dart';
import 'package:PiliPlus/models_new/space/space_shop/item.dart';
import 'package:PiliPlus/models_new/upower_rank/data.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/data.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

int? _sessionIdOf(Player player) => (player as dynamic).sessionId as int?;

Future<void> _firstFrameFutureOf(Player player) =>
    (player as dynamic).firstFrameFuture as Future<void>;

Directory _resolveRepoRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    final gitPath = '${dir.path}${Platform.pathSeparator}.git';
    if (Directory(gitPath).existsSync() || File(gitPath).existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      return Directory.current.absolute;
    }
    dir = parent;
  }
}

File _resolveRepoFile(String relativePath) {
  final root = _resolveRepoRoot();
  final normalized = relativePath.replaceAll('/', Platform.pathSeparator);
  final file = File('${root.path}${Platform.pathSeparator}$normalized');
  if (file.existsSync()) {
    return file;
  }
  fail(
    'Could not locate repo file "$relativePath" under repo root ${root.path}',
  );
}

Uint8List _makeGrpcFrame(int flag, List<int> payload) {
  final out = Uint8List(5 + payload.length);
  out[0] = flag;
  ByteData.sublistView(out, 1, 5).setUint32(0, payload.length, Endian.big);
  out.setAll(5, payload);
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const playerChannel = MethodChannel('com.piliplus.harmony/player');
  const eventChannelName = 'com.piliplus.harmony/player/events';
  const eventMethodChannel = MethodChannel(eventChannelName);

  var nextSessionId = 1200;
  var nextTextureId = 12000;

  late Directory tempDir;

  Future<void> emitNativeEvent(Map<String, Object?> payload) async {
    final encoded = const StandardMethodCodec().encodeSuccessEnvelope(payload);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(eventChannelName, encoded, (_) {});
    await Future<void>.delayed(Duration.zero);
  }

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          eventMethodChannel,
          (MethodCall call) async => null,
        );

    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-ao-regression-test-',
    );
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-ao-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
      SettingBoxKey.saveReply: false,
    });
  });

  tearDownAll(() async {
    Get.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(playerChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(eventMethodChannel, null);
    if (GStorage.setting.isOpen) {
      await GStorage.close();
    }
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('1. AO1 gRPC & HTTP Safety', () {
    test(
      'GrpcReq.decompressProtobuf decodes flag 0 cleanly and rejects unknown compression flags with FormatException',
      () {
        final payload = <int>[0x08, 0x96, 0x01, 0x12, 0x02, 0x41, 0x42];
        final frame0 = _makeGrpcFrame(0, payload);
        expect(GrpcReq.decompressProtobuf(frame0), orderedEquals(payload));
        expect(GrpcReq.decompressProtobuf(Uint8List(0)), isEmpty);

        for (final badFlag in const <int>[2, 7, 0x7F, 0xFF]) {
          final badFrame = _makeGrpcFrame(badFlag, payload);
          expect(
            () => GrpcReq.decompressProtobuf(badFrame),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                contains('Unsupported gRPC compression flag: $badFlag'),
              ),
            ),
          );
        }
      },
    );

    test(
      'RefreshHttp oauthInfo, refreshToken, and confirmRefresh return Error cleanly when accessKey or refresh is null/empty',
      () async {
        final nullBoth = LoginAccount(
          cookieJar: DefaultCookieJar(),
          accessKey: null,
          refresh: null,
          buvid: 'wave-ao-buvid',
        );
        final emptyBoth = LoginAccount(
          cookieJar: DefaultCookieJar(),
          accessKey: '',
          refresh: '',
          buvid: 'wave-ao-buvid',
        );
        final missingRefresh = LoginAccount(
          cookieJar: DefaultCookieJar(),
          accessKey: 'valid-access-key',
          refresh: '',
          buvid: 'wave-ao-buvid',
        );
        final nullRefresh = LoginAccount(
          cookieJar: DefaultCookieJar(),
          accessKey: 'valid-access-key',
          refresh: null,
          buvid: 'wave-ao-buvid',
        );

        final oauthNull = await RefreshHttp.oauthInfo(nullBoth);
        expect(oauthNull, isA<Error>());
        expect((oauthNull as Error).errMsg, contains('access_key'));

        final oauthEmpty = await RefreshHttp.oauthInfo(emptyBoth);
        expect(oauthEmpty, isA<Error>());
        expect((oauthEmpty as Error).errMsg, contains('access_key'));

        for (final acct in <LoginAccount>[
          nullBoth,
          emptyBoth,
          missingRefresh,
          nullRefresh,
        ]) {
          final refreshRes = await RefreshHttp.refreshToken(acct);
          expect(refreshRes, isA<Error>());

          final confirmRes = await RefreshHttp.confirmRefresh(
            acct,
            session: 'test-session',
          );
          expect(confirmRes, isA<Error>());
        }
      },
    );

    test(
      'VideoHttp videoRelation, likeVideo, coinVideo, and ugcTriple return Error("无效的 BV 号") for empty/invalid bvid without throwing',
      () async {
        for (final badBvid in const <String>['', 'invalid', 'BV123', 'AV12345']) {
          final rel = await VideoHttp.videoRelation(bvid: badBvid);
          expect(rel, isA<Error>());
          expect((rel as Error).errMsg, '无效的 BV 号');

          final like = await VideoHttp.likeVideo(bvid: badBvid, type: true);
          expect(like, isA<Error>());
          expect((like as Error).errMsg, '无效的 BV 号');

          final coin = await VideoHttp.coinVideo(bvid: badBvid, multiply: 1);
          expect(coin, isA<Error>());
          expect((coin as Error).errMsg, '无效的 BV 号');

          final triple = await VideoHttp.ugcTriple(bvid: badBvid);
          expect(triple, isA<Error>());
          expect((triple as Error).errMsg, '无效的 BV 号');
        }
      },
    );

    test(
      'VideoHttp.dislikeVideo returns Error cleanly for both missing login and invalid/empty bvid',
      () async {
        final loggedOut = await VideoHttp.dislikeVideo(bvid: '', type: true);
        expect(loggedOut, isA<Error>());
        expect((loggedOut as Error).errMsg, isNotEmpty);

        final prevMain = Accounts.accountMode[AccountType.main.index];
        Accounts.accountMode[AccountType.main.index] = LoginAccount(
          cookieJar: DefaultCookieJar(),
          accessKey: 'wave-ao-access-key',
          buvid: 'wave-ao-buvid',
        );
        addTearDown(() {
          Accounts.accountMode[AccountType.main.index] = prevMain;
        });

        for (final badBvid in const <String>['', 'not-a-bvid', 'BVshort']) {
          final res = await VideoHttp.dislikeVideo(bvid: badBvid, type: false);
          expect(res, isA<Error>());
          expect((res as Error).errMsg, '无效的 BV 号');
        }
      },
    );

    test(
      'VideoHttp.getSubtitles returns null without throwing FormatException for empty or malformed URLs',
      () async {
        for (final badUrl in const <String>[
          '',
          'http://[::1',
          'https://[::1:bad',
          'http://example.com:notaport/sub.json',
        ]) {
          await expectLater(
            VideoHttp.getSubtitles(badUrl),
            completion(isNull),
          );
        }
      },
    );
  });

  group('2. AO3 120Hz GPU, Hero Deduplication & Pure Black OLED', () {
    test(
      'ThemeUtils.darkenTheme sets progressIndicatorTheme.refreshBackgroundColor to elevated OLED surface (not Colors.black)',
      () {
        final darkScheme = ColorScheme.fromSeed(
          seedColor: const Color(0xFFFB7299),
          brightness: Brightness.dark,
        );
        final baseDark = ThemeData(
          useMaterial3: true,
          colorScheme: darkScheme,
          progressIndicatorTheme: ProgressIndicatorThemeData(
            refreshBackgroundColor: darkScheme.onInverseSurface,
          ),
        );

        final expectedElevated = darkScheme.surfaceContainerHigh.darken(0.55);
        final oledTheme = ThemeUtils.darkenTheme(baseDark);

        expect(oledTheme.scaffoldBackgroundColor, Colors.black);
        expect(oledTheme.colorScheme.surface, Colors.black);
        expect(
          oledTheme.progressIndicatorTheme.refreshBackgroundColor,
          expectedElevated,
        );
        expect(
          oledTheme.progressIndicatorTheme.refreshBackgroundColor,
          isNot(Colors.black),
        );
      },
    );

    testWidgets(
      'ImageGridView deduplicates Hero widgets for duplicate URLs in picArr without throwing on route transition',
      (WidgetTester tester) async {
        final navKey = GlobalKey<NavigatorState>();
        const dupUrl = 'https://i0.hdslb.com/bfs/archive/duplicate_a.jpg';
        const uniqueUrl = 'https://i0.hdslb.com/bfs/archive/unique_b.jpg';

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navKey,
            home: Scaffold(
              body: SizedBox(
                width: 400,
                child: ImageGridView(
                  picArr: <ImageModel>[
                    ImageModel(width: 200, height: 200, url: dupUrl),
                    ImageModel(width: 200, height: 200, url: dupUrl),
                    ImageModel(width: 200, height: 200, url: uniqueUrl),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final heroes = tester
            .widgetList<Hero>(find.byType(Hero))
            .toList(growable: false);
        final dupHeroes = heroes
            .where((h) => h.tag.toString().startsWith(dupUrl))
            .toList(growable: false);
        final uniqueHeroes = heroes
            .where((h) => h.tag.toString().startsWith(uniqueUrl))
            .toList(growable: false);

        expect(dupHeroes, hasLength(1));
        expect(uniqueHeroes, hasLength(1));
        expect(heroes.map((h) => h.tag).toSet().length, heroes.length);

        // Push a second route to exercise Navigator's HeroController flight scan.
        navKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Next')),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Next'), findsOneWidget);
      },
    );

    test(
      'Source contract: danmaku/view.dart and live_room/view.dart use aspect-scoped MediaQueryData(devicePixelRatio: 2.0) without MediaQuery.of(context).copyWith',
      () {
        for (final path in const <String>[
          'lib/pages/danmaku/view.dart',
          'lib/pages/live_room/view.dart',
        ]) {
          final src = _resolveRepoFile(path).readAsStringSync();
          expect(
            src,
            isNot(contains('MediaQuery.of(context).copyWith')),
            reason: '$path must not subscribe to all MediaQuery aspects',
          );
          expect(src, contains('devicePixelRatio: 2.0'));
          expect(
            src,
            contains('textScaler: MediaQuery.textScalerOf(context)'),
          );
          expect(
            src,
            contains('boldText: MediaQuery.boldTextOf(context)'),
          );
        }
      },
    );
  });

  group('3. AO4 & AO5 Hardened Nested Model Fuzzing', () {
    test(
      'VideoDetailData tolerates {}, PHP [] maps, non-List lists, non-Map list elements, and mistyped primitives',
      () {
        final empty = VideoDetailData.fromJson(const <String, dynamic>{});
        expect(empty.bvid, isNull);
        expect(empty.pages, isNull);
        expect(empty.ugcSeason, isNull);

        final fuzzed = VideoDetailData.fromJson(<String, dynamic>{
          'bvid': 123,
          'aid': double.nan,
          'videos': 'bad',
          'copyright': true,
          'pic': const <Object>[],
          'title': <String, dynamic>{},
          'pubdate': double.infinity,
          'ctime': false,
          'desc': 99,
          'desc_v2': <dynamic>[null, 'bad', 42, const <Object>[]],
          'duration': 'not-a-number',
          'rights': const <Object>[],
          'owner': const <Object>[],
          'stat': const <Object>[],
          'argue_info': 'php-empty',
          'cid': double.negativeInfinity,
          'dimension': const <Object>[],
          'season_id': <String, dynamic>{},
          'is_upower_exclusive': 'not-bool',
          'pages': <dynamic>[null, 1, 'bad', const <Object>[]],
          'ugc_season': const <Object>[],
          'staff': 'not-a-list',
          'redirect_url': 404,
        });
        expect(fuzzed.bvid, isNull);
        expect(fuzzed.aid, isNull);
        expect(fuzzed.descV2, isEmpty);
        expect(fuzzed.rights, isNull);
        expect(fuzzed.owner, isNull);
        expect(fuzzed.stat, isNull);
        expect(fuzzed.argueInfo, isNull);
        expect(fuzzed.dimension, isNull);
        expect(fuzzed.pages, isEmpty);
        expect(fuzzed.ugcSeason, isNull);
        expect(fuzzed.staff, isNull);
        expect(fuzzed.redirectUrl, isNull);

        final badLists = VideoDetailData.fromJson(const <String, dynamic>{
          'desc_v2': <String, dynamic>{},
          'pages': '',
          'staff': <String, dynamic>{},
        });
        expect(badLists.descV2, isNull);
        expect(badLists.pages, isNull);
        expect(badLists.staff, isNull);
      },
    );

    test(
      'SpaceData tolerates {}, PHP [] across all nested sections, malformed tab2/reservation_card_list, and mistyped ints',
      () {
        final empty = SpaceData.fromJson(const <String, dynamic>{});
        expect(empty.card, isNull);
        expect(empty.hasItem, isFalse);

        final fuzzed = SpaceData.fromJson(<String, dynamic>{
          'relation': 'bad',
          'guest_relation': double.nan,
          'medal': true,
          'default_tab': 123,
          'setting': const <Object>[],
          'tab': const <Object>[],
          'card': const <Object>[],
          'images': 'bad',
          'live': const <Object>[],
          'elec': const <Object>[],
          'archive': const <Object>[],
          'series': const <Object>[],
          'article': const <Object>[],
          'season': const <Object>[],
          'coin_archive': const <Object>[],
          'like_archive': const <Object>[],
          'audios': const <Object>[],
          'favourite2': const <Object>[],
          'comic': const <Object>[],
          'ugc_season': const <Object>[],
          'cheese': const <Object>[],
          'guard': const <Object>[],
          'tab2': <dynamic>[null, 'bad', 123, const <Object>[]],
          'rel_special': double.infinity,
          'reservation_card_list': <String, dynamic>{},
        });
        expect(fuzzed.relation, isNull);
        expect(fuzzed.defaultTab, isNull);
        expect(fuzzed.setting, isNull);
        expect(fuzzed.card, isNull);
        expect(fuzzed.archive, isNull);
        expect(fuzzed.tab2, isEmpty);
        expect(fuzzed.reservationCardList, isNull);
        expect(fuzzed.hasItem, isFalse);
      },
    );

    test(
      'SearchVideoData.fromJson and fromSearchAll tolerate {}, PHP [], non-List data, and non-Map elements',
      () {
        final empty = SearchVideoData.fromJson(const <String, dynamic>{});
        expect(empty.numResults, isNull);
        expect(empty.list, isNull);

        final fuzzedList = SearchVideoData.fromJson(<String, dynamic>{
          'numResults': 'not-int',
          'result': <dynamic>[null, 'bad', 123, const <Object>[]],
        });
        expect(fuzzedList.numResults, isNull);
        expect(fuzzedList.list, isEmpty);

        final fuzzedMapResult = SearchVideoData.fromJson(const <String, dynamic>{
          'numResults': 10,
          'result': <String, dynamic>{},
        });
        expect(fuzzedMapResult.numResults, 10);
        expect(fuzzedMapResult.list, isNull);

        final fuzzedAll = SearchVideoData.fromSearchAll(<String, dynamic>{
          'numResults': double.nan,
          'result': <dynamic>[
            null,
            'bad',
            123,
            <String, dynamic>{'result_type': 'video', 'data': ''},
            <String, dynamic>{
              'result_type': 'bili_user',
              'data': <dynamic>[null, 99, 'bad'],
            },
            <String, dynamic>{
              'result_type': 'media_bangumi',
              'data': <String, dynamic>{},
            },
            <String, dynamic>{
              'result_type': 'activity',
              'data': <dynamic>[null, const <Object>[]],
            },
            <String, dynamic>{
              'result_type': 'esports',
              'data': <dynamic>[null, 'bad'],
            },
          ],
        });
        expect(fuzzedAll.numResults, isNull);
        expect(fuzzedAll.list, isNull);
        expect(fuzzedAll.searchUser, isNull);
        expect(fuzzedAll.searchMedia, isNull);
        expect(fuzzedAll.searchActivity, isNull);
        expect(fuzzedAll.searchEsports, isNull);
      },
    );

    test(
      'FavFolderData, FavPgcItemModel, and ImUserInfosData tolerate {}, PHP [], and mistyped fields',
      () {
        final emptyFolder = FavFolderData.fromJson(const <String, dynamic>{});
        expect(emptyFolder.count, isNull);
        expect(emptyFolder.list, isNull);

        final badFolder = FavFolderData.fromJson(<String, dynamic>{
          'count': double.infinity,
          'has_more': 'invalid-bool',
          'list': <dynamic>[null, 'bad', 7, const <Object>[]],
        });
        expect(badFolder.count, isNull);
        expect(badFolder.hasMore, isFalse);
        expect(badFolder.list, isEmpty);

        final badFolderListType = FavFolderData.fromJson(const <String, dynamic>{
          'has_more': <Object>[],
          'list': <String, dynamic>{},
        });
        expect(badFolderListType.hasMore, isNull);
        expect(badFolderListType.list, isNull);

        final emptyPgc = FavPgcItemModel.fromJson(const <String, dynamic>{});
        expect(emptyPgc.seasonId, isNull);
        expect(emptyPgc.newEp, isNull);

        final badPgc = FavPgcItemModel.fromJson(<String, dynamic>{
          'season_id': 'bad',
          'title': 123,
          'cover': false,
          'is_finish': double.nan,
          'badge': const <Object>[],
          'new_ep': const <Object>[],
          'renewal_time': <String, dynamic>{},
          'progress': '',
        });
        expect(badPgc.seasonId, isNull);
        expect(badPgc.title, isNull);
        expect(badPgc.newEp, isNull);
        expect(badPgc.progress, isNull);

        final emptyIm = ImUserInfosData.fromJson(const <String, dynamic>{});
        expect(emptyIm.mid, isNull);
        expect(emptyIm.vip, isNull);

        final badIm = ImUserInfosData.fromJson(<String, dynamic>{
          'mid': double.nan,
          'name': 42,
          'face': true,
          'sign': const <Object>[],
          'vip': const <Object>[],
          'pendant': '',
          'official': const <Object>[],
        });
        expect(badIm.mid, isNull);
        expect(badIm.name, isNull);
        expect(badIm.vip, isNull);
        expect(badIm.pendant, isNull);
        expect(badIm.official, isNull);
      },
    );

    test(
      'RoomInfoH5Data, AnchorInfo, SpaceFavData, and SpaceShopItem tolerate {}, PHP [], and malformed lists',
      () {
        final emptyH5 = RoomInfoH5Data.fromJson(const <String, dynamic>{});
        expect(emptyH5.roomInfo, isNull);
        expect(emptyH5.anchorInfo, isNull);

        final badH5 = RoomInfoH5Data.fromJson(<String, dynamic>{
          'room_info': const <Object>[],
          'anchor_info': const <Object>[],
          'watched_show': 'bad',
        });
        expect(badH5.roomInfo, isNull);
        expect(badH5.anchorInfo, isNull);
        expect(badH5.watchedShow, isNull);

        final badAnchor = AnchorInfo.fromJson(<String, dynamic>{
          'base_info': const <Object>[],
        });
        expect(badAnchor.baseInfo, isNull);

        final emptyFav = SpaceFavData.fromJson(const <String, dynamic>{});
        expect(emptyFav.id, isNull);
        expect(emptyFav.mediaListResponse, isNull);

        final badFav = SpaceFavData.fromJson(<String, dynamic>{
          'id': 'bad',
          'name': 100,
          'mediaListResponse': const <Object>[],
        });
        expect(badFav.id, isNull);
        expect(badFav.name, isNull);
        expect(badFav.mediaListResponse, isNull);

        final emptyShop = SpaceShopItem.fromJson(const <String, dynamic>{});
        expect(emptyShop.cover, isNull);
        expect(emptyShop.belowLabels, isNull);

        final badShop = SpaceShopItem.fromJson(<String, dynamic>{
          'cover': const <Object>[],
          'title': 123,
          'cardUrl': false,
          'belowLabels': <dynamic>[null, 'bad', 1, const <Object>[]],
          'netPrice': const <Object>[],
          'benefitInfos': <String, dynamic>{},
          'itemSourceName': const <Object>[],
        });
        expect(badShop.cover, isNull);
        expect(badShop.title, isNull);
        expect(badShop.belowLabels, isEmpty);
        expect(badShop.netPrice, isNull);
        expect(badShop.benefitInfos, isNull);
        expect(badShop.itemSourceName, isNull);
      },
    );

    test(
      'AiConclusionResult/Data, UpowerRankData, and BubbleData tolerate {}, PHP [], mixed lists, and mistyped fields',
      () {
        final emptyAi = AiConclusionData.fromJson(const <String, dynamic>{});
        expect(emptyAi.modelResult, isNull);

        final badAiData = AiConclusionData.fromJson(<String, dynamic>{
          'model_result': const <Object>[],
        });
        expect(badAiData.modelResult, isNull);

        final badAiResult = AiConclusionResult.fromJson(<String, dynamic>{
          'summary': 123,
          'outline': <dynamic>[null, 'bad', 99, const <Object>[]],
        });
        expect(badAiResult.summary, isNull);
        expect(badAiResult.outline, isEmpty);

        final badAiOutlineType = AiConclusionResult.fromJson(
          const <String, dynamic>{'outline': ''},
        );
        expect(badAiOutlineType.outline, isNull);

        final emptyUpower = UpowerRankData.fromJson(const <String, dynamic>{});
        expect(emptyUpower.rankInfo, isNull);
        expect(emptyUpower.tabs, isNull);

        final badUpower = UpowerRankData.fromJson(<String, dynamic>{
          'rank_info': <dynamic>[null, 'bad', 5, const <Object>[]],
          'privilege_type': double.nan,
          'tabs': <dynamic>[1, '2', 'bad', null, double.infinity, 3],
          'level_info': <String, dynamic>{},
        });
        expect(badUpower.rankInfo, isEmpty);
        expect(badUpower.privilegeType, isNull);
        expect(badUpower.tabs, const <int>[1, 2, 3]);
        expect(badUpower.levelInfo, isNull);

        final emptyBubble = BubbleData.fromJson(const <String, dynamic>{});
        expect(emptyBubble.baseInfo, isNull);

        final badBubble = BubbleData.fromJson(<String, dynamic>{
          'base_info': const <Object>[],
          'content': '',
          'category': 42,
          'sort_info': const <Object>[],
        });
        expect(badBubble.baseInfo, isNull);
        expect(badBubble.content, isNull);
        expect(badBubble.category, isNull);
        expect(badBubble.sortInfo, isNull);
      },
    );
  });

  group('4. AO6 media_kit Live Behavior & Native HarmonyOS Contracts', () {
    test(
      'NativePlayer open() fails gracefully when OhosPlayerChannel.create() returns null (no hang, playing/buffering false, emits error)',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              if (call.method == 'create') {
                return null;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(playerChannel, null);
        });

        final player = await Player.create();
        addTearDown(player.dispose);
        final controller = await VideoController.create(player);

        final errors = <String>[];
        final errSub = player.stream.error.listen(errors.add);
        addTearDown(errSub.cancel);

        await player.open(
          const Media('https://upos-sz-mirrorali.bilivideo.com/upgcxcode/null_session.m4s'),
          play: true,
        );

        expect(_sessionIdOf(player), isNull);
        expect(player.state.playing, isFalse);
        expect(player.state.buffering, isFalse);
        await expectLater(
          _firstFrameFutureOf(player).timeout(const Duration(seconds: 1)),
          completes,
        );
        await expectLater(
          controller.waitUntilFirstFrameRendered.timeout(
            const Duration(seconds: 1),
          ),
          completes,
        );
        expect(errors, isNotEmpty);
        expect(errors.first, contains('Failed to initialize'));
      },
    );

    test(
      'NativePlayer rapid play() -> pause() race prevents slow play() reply from clobbering playing back to true',
      () async {
        final slowPlayCompleter = Completer<void>();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              if (call.method == 'create') {
                return <String, Object>{
                  'sessionId': nextSessionId++,
                  'textureId': nextTextureId++,
                };
              }
              if (call.method == 'play') {
                await slowPlayCompleter.future;
                return null;
              }
              return null;
            });
        addTearDown(() {
          if (!slowPlayCompleter.isCompleted) {
            slowPlayCompleter.complete();
          }
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(playerChannel, null);
        });

        final player = await Player.create();
        addTearDown(player.dispose);

        await player.open(
          const Media('https://upos-sz-mirrorali.bilivideo.com/upgcxcode/race.m4s'),
          play: false,
        );
        expect(player.state.playing, isFalse);

        final playingEvents = <bool>[];
        final playSub = player.stream.playing.listen(playingEvents.add);
        addTearDown(playSub.cancel);

        // Fire slow play(), then immediately pause() before play() returns.
        final playFuture = player.play();
        await Future<void>.delayed(Duration.zero);
        await player.pause();
        expect(player.state.playing, isFalse);

        // Now complete the stale play() channel call; _playStateGen must drop it.
        slowPlayCompleter.complete();
        await playFuture;
        await Future<void>.delayed(Duration.zero);

        expect(player.state.playing, isFalse);
        expect(playingEvents, isNot(contains(true)));
      },
    );

    test(
      'NativePlayer suppresses un-numbered seekDone(requestId: 0) while _pendingSeekRequestId > 0',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              if (call.method == 'create') {
                return <String, Object>{
                  'sessionId': nextSessionId++,
                  'textureId': nextTextureId++,
                };
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(playerChannel, null);
        });

        final player = await Player.create();
        addTearDown(player.dispose);
        final sid = _sessionIdOf(player)!;

        await player.open(
          const Media('https://upos-sz-mirrorali.bilivideo.com/upgcxcode/seek0.m4s'),
          play: true,
        );
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'ready',
          'duration': 200.0,
        });

        await player.seek(const Duration(seconds: 75));
        expect(player.state.position, const Duration(seconds: 75));

        // Un-numbered seekDone(requestId: 0) must be ignored while seek #1 is pending.
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'seekDone',
          'requestId': 0,
          'position': 5.0,
        });
        expect(player.state.position, const Duration(seconds: 75));

        // Pre-seek state update must ALSO stay suppressed because seek #1 was not cleared.
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'state',
          'position': 6.0,
          'duration': 200.0,
          'bufferedSeconds': 20.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });
        expect(player.state.position, const Duration(seconds: 75));

        // Numbered seekDone(requestId: 1) lands cleanly.
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'seekDone',
          'requestId': 1,
          'position': 75.25,
        });
        expect(player.state.position, const Duration(milliseconds: 75250));
      },
    );

    test(
      'Source contract: BiliPlayerPlugin.ets maintains pendingPauseTarget and checks session.stopped after session.mpvOpened = true',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        expect(src, contains('pendingPauseTarget: boolean | null = null;'));
        expect(src, contains('session.pendingPauseTarget ='));

        final openedIdx = src.indexOf('session.mpvOpened = true;');
        expect(openedIdx, greaterThan(0));
        final postOpenSnippet = src.substring(openedIdx, openedIdx + 350);
        expect(postOpenSnippet, contains('session.stopped'));
        expect(postOpenSnippet, contains('bilimpv.stop(handle)'));
      },
    );

    test(
      'Source contract: BiliPlayerPlugin.ets audio disconnect detection includes USB_DEVICE (25), HEARING_AID (30), and NEARLINK (31)',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        expect(src, contains('dt === 25'));
        expect(src, contains('dt === 30'));
        expect(src, contains('dt === 31'));
      },
    );

    test(
      'Source contract: BiliPlayerPlugin.ets and EntryAbility.ets wire setMainWindow, windowSizeChange, and foldDisplayModeChange',
      () {
        final playerPluginSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();
        expect(playerPluginSrc, contains('public setMainWindow('));
        expect(playerPluginSrc, contains("win.on('windowSizeChange'"));
        expect(playerPluginSrc, contains("display.on('foldDisplayModeChange'"));
        expect(playerPluginSrc, contains("display.off('foldDisplayModeChange'"));

        final abilitySrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/entryability/EntryAbility.ets',
        ).readAsStringSync();
        expect(abilitySrc, contains('playerPlugin.setMainWindow('));
      },
    );

    test(
      'Source contract: BiliPlayerPlugin.ets guards replySuccess/replyError with this.detached and checks reqId < session.pendingSeekRequestId without reqId > 0',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        final replySuccessIdx = src.indexOf('private replySuccess(');
        expect(replySuccessIdx, greaterThan(0));
        expect(
          src.substring(replySuccessIdx, replySuccessIdx + 140),
          contains('if (this.detached) return;'),
        );

        final replyErrorIdx = src.indexOf('private replyError(');
        expect(replyErrorIdx, greaterThan(0));
        expect(
          src.substring(replyErrorIdx, replyErrorIdx + 140),
          contains('if (this.detached) return;'),
        );

        expect(
          RegExp(r'session\.pendingSeekRequestId > 0 && reqId < session\.pendingSeekRequestId')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
        expect(
          src,
          isNot(contains('reqId > 0 && reqId < session.pendingSeekRequestId')),
        );
      },
    );

    test(
      'Source contract: BiliAvSessionPlugin.ets awaits backgroundTaskManager.stopBackgroundRunning and guards replies with this.detached',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
        ).readAsStringSync();

        expect(src, contains('await backgroundTaskManager.stopBackgroundRunning('));
        expect(src, contains('private replySuccess('));
        expect(src, contains('if (this.detached) return;'));
      },
    );

    test(
      'Source contract: BiliDevicePlugin, BiliVaultPlugin, and BiliHarmonyNativePlugin enforce replySuccess/detached, showAssetsCreationDialog fallback, and Number.isFinite',
      () {
        final deviceSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();
        expect(deviceSrc, contains('private replySuccess('));
        expect(deviceSrc, contains('if (this.detached) return;'));
        expect(deviceSrc, contains('Number.isFinite('));

        final vaultSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliVaultPlugin.ets',
        ).readAsStringSync();
        expect(vaultSrc, contains('private replySuccess('));
        expect(vaultSrc, contains('if (this.detached) return;'));

        final nativeSrc = _resolveRepoFile(
          'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets',
        ).readAsStringSync();
        expect(nativeSrc, contains('replySuccess('));
        expect(nativeSrc, contains('this.detached'));
        expect(nativeSrc, contains('showAssetsCreationDialog('));
        expect(nativeSrc, contains('Number.isFinite('));
      },
    );

    test(
      'Source contract: player_codec_capability.cpp registers napi_add_env_cleanup_hook and checks envAlive in CompleteAsyncCap',
      () {
        final cppSrc = _resolveRepoFile(
          'ohos/entry/src/main/cpp/player_codec_capability.cpp',
        ).readAsStringSync();

        expect(cppSrc, contains('napi_add_env_cleanup_hook('));

        final completeIdx = cppSrc.indexOf('void CompleteAsyncCap(');
        expect(completeIdx, greaterThan(0));
        final completeBody = cppSrc.substring(completeIdx, completeIdx + 400);
        expect(completeBody, contains('envAlive'));
        expect(completeBody, contains('if (!envAlive)'));
      },
    );

    test(
      'Source contract: PlPlayerController preserves hadPendingPauseNotify and tracks _errorRetryIsExternalAudio',
      () {
        final ctrlSrc = _resolveRepoFile(
          'lib/plugin/pl_player/controller.dart',
        ).readAsStringSync();

        expect(ctrlSrc, contains('hadPendingPauseNotify'));
        expect(ctrlSrc, contains('bool _errorRetryIsExternalAudio = false;'));
        expect(
          ctrlSrc,
          contains('if (isExternalAudioFailure && !_errorRetryIsExternalAudio)'),
        );
      },
    );

    test(
      'Source contract: pl_player/view/view.dart tracks _bgLifecycleEntered across background/resume transitions',
      () {
        final viewSrc = _resolveRepoFile(
          'lib/plugin/pl_player/view/view.dart',
        ).readAsStringSync();

        expect(viewSrc, contains('bool _bgLifecycleEntered = false;'));
        expect(viewSrc, contains('_bgLifecycleEntered = true;'));
        expect(
          viewSrc,
          contains('if (_bgLifecycleEntered || _bgAudioOnlyEntered)'),
        );
      },
    );
  });
}
