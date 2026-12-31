import 'dart:io';

import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/widgets/svg/level_icon.dart';
import 'package:PiliPlus/models_new/coin_log/list.dart';
import 'package:PiliPlus/models_new/followee_votes/vote.dart';
import 'package:PiliPlus/models_new/live/live_config_plugs/data.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliPlus/models_new/live/live_dm_info/data.dart';
import 'package:PiliPlus/models_new/live/live_fans_medal/item.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/playurl.dart';
import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/models_new/live/live_superchat/user_info.dart'
    as superchat_user;
import 'package:PiliPlus/models_new/live/live_trace/data.dart';
import 'package:PiliPlus/models_new/match/match_info/contest.dart';
import 'package:PiliPlus/models_new/music/bgm_detail.dart';
import 'package:PiliPlus/models_new/pagelist/page_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart'
    as sponsor_block;
import 'package:PiliPlus/models_new/video/video_pbp/data.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/live_room/superchat/superchat_card.dart';
import 'package:PiliPlus/pages/match_info/widgets/team_info_layout.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/theme_utils.dart' show ThemeExt;
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

// Directly import the repository's lib/common/widgets/flutter/refresh_indicator.dart
// so `.ohos_ephemeral` test runs always exercise the current repo source even
// before `tool/ohos_build.ps1 -EphemeralWorkspace` refreshes its copied subtree.
// ignore_for_file: avoid_relative_lib_imports
import '../../lib/common/widgets/flutter/refresh_indicator.dart'
    as custom_refresh;

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

Widget _wrapTestApp(
  Widget child, {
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
    home: Scaffold(body: Center(child: child)),
  );
}

SliverConstraints _makeSliverConstraints({
  double crossAxisExtent = 400.0,
  double viewportMainAxisExtent = 800.0,
}) {
  return SliverConstraints(
    axisDirection: AxisDirection.down,
    growthDirection: GrowthDirection.forward,
    userScrollDirection: ScrollDirection.idle,
    scrollOffset: 0.0,
    precedingScrollExtent: 0.0,
    overlap: 0.0,
    remainingPaintExtent: viewportMainAxisExtent,
    crossAxisExtent: crossAxisExtent,
    crossAxisDirection: AxisDirection.right,
    viewportMainAxisExtent: viewportMainAxisExtent,
    remainingCacheExtent: viewportMainAxisExtent,
    cacheOrigin: 0.0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deviceChannel = MethodChannel('com.piliplus.harmony/device');

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-al-regression-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    // Use in-memory boxes (`bytes: Uint8List(0)`) so `GStorage.setting.put`
    // inside `testWidgets` FakeAsync zones never blocks on disk I/O or `Hive.close()`.
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
  });

  tearDown(() {
    _messenger
      ..setMockMethodCallHandler(deviceChannel, null)
      ..setMockMethodCallHandler(SystemChannels.platform, null);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('1. Core Utils hardening (Wave AL)', () {
    test('safeToInt rejects NaN/Infinity and truncates finite doubles', () {
      expect(safeToInt(double.nan), isNull);
      expect(safeToInt(double.infinity), isNull);
      expect(safeToInt(double.negativeInfinity), isNull);
      expect(safeToInt(42.9), 42);
      expect(safeToInt(-3.7), -3);
      expect(safeToInt(7), 7);
      expect(safeToInt('123'), 123);
      expect(safeToInt('bad'), isNull);
      expect(safeToInt(null), isNull);
      expect(safeToInt(true), isNull);
      expect(safeToInt(const {'a': 1}), isNull);
    });

    test('NumUtils.numFormat guards non-finite and non-numeric inputs', () {
      expect(NumUtils.numFormat(double.infinity), '0');
      expect(NumUtils.numFormat(double.negativeInfinity), '0');
      expect(NumUtils.numFormat(double.nan), '0');
      expect(NumUtils.numFormat({'bad': 1}), '0');
      expect(NumUtils.numFormat(true), '0');
      expect(NumUtils.numFormat(null), '0');
      expect(NumUtils.numFormat(12345), '1.2万');
      expect(NumUtils.numFormat('12345'), '1.2万');
      expect(NumUtils.numFormat(100000000), '1亿');
      expect(NumUtils.numFormat(999), '999');
    });

    test(
      'DurationUtils.formatDuration and parseDuration guard NaN/Infinity',
      () {
        expect(DurationUtils.formatDuration(double.nan), '00:00');
        expect(DurationUtils.formatDuration(double.infinity), '00:00');
        expect(DurationUtils.formatDuration(double.negativeInfinity), '00:00');
        expect(DurationUtils.formatDuration(null), '00:00');
        expect(DurationUtils.formatDuration(0), '00:00');
        expect(DurationUtils.formatDuration(125), '02:05');

        expect(DurationUtils.parseDuration(double.nan), 0);
        expect(DurationUtils.parseDuration(double.infinity), 0);
        expect(DurationUtils.parseDuration(double.negativeInfinity), 0);
        expect(DurationUtils.parseDuration(125.9), 125);
        expect(DurationUtils.parseDuration('02:05'), 125);
        expect(DurationUtils.parseDuration('bad'), 0);
      },
    );

    test(
      'SliverGridDelegateWithExtentAndRatio guards non-finite and extreme inputs without UnsupportedError',
      () {
        // Non-finite maxCrossAxisExtent / childAspectRatio
        final infiniteDelegate = SliverGridDelegateWithExtentAndRatio(
          maxCrossAxisExtent: double.infinity,
          childAspectRatio: double.infinity,
        );
        final infiniteLayout =
            infiniteDelegate.getLayout(
                  _makeSliverConstraints(crossAxisExtent: 400.0),
                )
                as SliverGridRegularTileLayout;
        expect(infiniteLayout.crossAxisCount, 1);
        expect(infiniteLayout.childCrossAxisExtent, 400.0);
        expect(infiniteLayout.childMainAxisExtent, 400.0);

        // Non-finite constraints.crossAxisExtent (previously threw UnsupportedError on .ceil())
        final normalDelegate = SliverGridDelegateWithExtentAndRatio(
          maxCrossAxisExtent: 150.0,
          childAspectRatio: 1.5,
        );
        final infiniteViewportLayout =
            normalDelegate.getLayout(
                  _makeSliverConstraints(crossAxisExtent: double.infinity),
                )
                as SliverGridRegularTileLayout;
        expect(infiniteViewportLayout.crossAxisCount, 1);

        // Ratio overflow to double.infinity (1e308 / 1e-308 -> Infinity)
        final overflowDelegate = SliverGridDelegateWithExtentAndRatio(
          maxCrossAxisExtent: 1e-308,
          childAspectRatio: 1.0,
        );
        final overflowLayout =
            overflowDelegate.getLayout(
                  _makeSliverConstraints(crossAxisExtent: 1e308),
                )
                as SliverGridRegularTileLayout;
        expect(overflowLayout.crossAxisCount, 1);

        // Standard layout math remains accurate
        final standardLayout =
            SliverGridDelegateWithExtentAndRatio(
                  maxCrossAxisExtent: 150.0,
                  childAspectRatio: 2.0,
                  mainAxisExtent: 20.0,
                ).getLayout(_makeSliverConstraints(crossAxisExtent: 500.0))
                as SliverGridRegularTileLayout;
        expect(standardLayout.crossAxisCount, 4);
        expect(standardLayout.childCrossAxisExtent, 125.0);
        expect(standardLayout.childMainAxisExtent, 82.5);

        // Non-positive constructor arguments fail debug assertions cleanly (never UnsupportedError)
        expect(
          () => SliverGridDelegateWithExtentAndRatio(
            maxCrossAxisExtent: 0,
            childAspectRatio: 0,
          ),
          throwsAssertionError,
        );
      },
    );

    test('ListExt.fromCast filters safely instead of throwing TypeError', () {
      expect(<dynamic>[1, null, 'bad', 2].fromCast<int>(), <int>[1, 2]);
      expect(
        <dynamic>[null, 1, 'ok', true, 'yes'].fromCast<String>(),
        <String>['ok', 'yes'],
      );
      expect(<dynamic>[].fromCast<int>(), isEmpty);
    });

    test('Utils.getFileName handles plain names, empty strings, and URIs', () {
      expect(Utils.getFileName('plain.jpg'), 'plain.jpg');
      expect(Utils.getFileName('plain.jpg', fileExt: false), 'plain');
      expect(Utils.getFileName(''), '');
      expect(Utils.getFileName('', fileExt: false), '');
      expect(
        Utils.getFileName('https://example.com/a/b/photo.png?w=100#frag'),
        'photo.png',
      );
      expect(
        Utils.getFileName(
          'https://example.com/a/b/photo.png?w=100#frag',
          fileExt: false,
        ),
        'photo',
      );
      expect(
        Utils.getFileName('https://example.com/dir.v1/noext', fileExt: false),
        'noext',
      );
    });
  });

  group('2. Hot-Path Hardened Models (Wave AL)', () {
    test('VideoShotData.fromJson handles empty, null, and malformed lists', () {
      final empty = VideoShotData.fromJson(const <String, dynamic>{});
      expect(empty.pvdata, isNull);
      expect(empty.imgXLen, 0);
      expect(empty.imgYLen, 0);
      expect(empty.imgXSize, 0.0);
      expect(empty.imgYSize, 0.0);
      expect(empty.totalPerImage, 0);
      expect(empty.image, isEmpty);
      expect(empty.index, isEmpty);

      final partial = VideoShotData.fromJson(<String, dynamic>{
        'img_x_len': null,
        'img_y_len': double.nan,
        'img_x_size': double.infinity,
        'img_y_size': 'bad',
        'image': <dynamic>[null, 'a.jpg', 123, 'http://example.com/b.jpg'],
        'index': <dynamic>[null, double.nan, double.infinity, 10, 20.8],
      });
      expect(partial.imgXLen, 0);
      expect(partial.imgYLen, 0);
      expect(partial.imgXSize, 0.0);
      expect(partial.imgYSize, 0.0);
      expect(partial.image, <String>['a.jpg', 'https://example.com/b.jpg']);
      expect(partial.index, <int>[10, 20]);
    });

    test('SuperChatItem.fromJson handles empty and malformed payloads', () {
      final empty = SuperChatItem.fromJson(const <String, dynamic>{}, 1001);
      expect(empty.roomid, 1001);
      expect(empty.uid, 0);
      expect(empty.price, 0);
      expect(empty.message, '');
      expect(empty.userInfo.uname, '');
      expect(empty.medalInfo, isNull);

      final malformed = SuperChatItem.fromJson(<String, dynamic>{
        'id': double.infinity,
        'uid': null,
        'price': double.nan,
        'start_time': 'bad',
        'end_time': double.negativeInfinity,
        'user_info': const <dynamic>[],
        'uinfo': const <dynamic>[],
      }, 1002);
      expect(malformed.roomid, 1002);
      expect(malformed.uid, 0);
      expect(malformed.price, 0);
      expect(malformed.startSime, 0);
      expect(malformed.endTime, 0);
      expect(malformed.userInfo.uname, '');
      expect(malformed.medalInfo, isNull);
    });

    test(
      'DanmakuMsg.fromPrefetch and BaseEmote.fromJson handle empty/malformed maps',
      () {
        final emptyMsg = DanmakuMsg.fromPrefetch(const <String, dynamic>{});
        expect(emptyMsg.name, '');
        expect(emptyMsg.text, '');
        expect(emptyMsg.emots, isNull);
        expect(emptyMsg.uemote, isNull);
        expect(emptyMsg.reply, isNull);
        expect(emptyMsg.extra.mid, 0);
        expect(emptyMsg.extra.dmType, 0);

        final malformedMsg = DanmakuMsg.fromPrefetch(<String, dynamic>{
          'user': const <dynamic>[],
          'emoticon': const <dynamic>[],
          'check_info': const <dynamic>[],
          'reply': <String, dynamic>{'reply_mid': double.nan},
          'emots': <String, dynamic>{
            'valid': <String, dynamic>{
              'url': 'https://example.com/e.png',
              'emoticon_unique': 'official_1',
              'width': double.nan,
              'height': double.infinity,
            },
            'invalid': 42,
          },
        });
        expect(malformedMsg.reply, isNull);
        expect(malformedMsg.emots?.length, 1);
        expect(malformedMsg.emots?['valid']?.width, 0.0);
        expect(malformedMsg.emots?['valid']?.height, 0.0);

        final emptyEmote = BaseEmote.fromJson(const <String, dynamic>{});
        expect(emptyEmote.url, '');
        expect(emptyEmote.emoticonUnique, '');
        expect(emptyEmote.width, 0.0);
        expect(emptyEmote.height, 0.0);
      },
    );

    test(
      'Live PlayURL chain parses empty/null payloads and VideoUtils.getLiveCdnUrl returns empty string',
      () {
        final playurl = Playurl.fromJson(const <String, dynamic>{
          'stream': null,
        });
        expect(playurl.stream, isEmpty);

        final malformedPlayurl = Playurl.fromJson(const <String, dynamic>{
          'g_qn_desc': 'bad',
          'stream': <dynamic>[null, 'bad', 123],
        });
        expect(malformedPlayurl.stream, isEmpty);

        final emptyCodec = CodecItem.fromJson(const <String, dynamic>{}, null);
        expect(emptyCodec.baseUrl, '');
        expect(emptyCodec.urlInfo, isEmpty);
        expect(emptyCodec.acceptQn, isEmpty);
        expect(VideoUtils.getLiveCdnUrl(emptyCodec), '');

        final malformedCodec = CodecItem.fromJson(<String, dynamic>{
          'current_qn': double.nan,
          'accept_qn': <dynamic>[null, double.infinity, 10000],
          'url_info': <dynamic>[null, 'bad'],
        }, null);
        expect(malformedCodec.acceptQn, hasLength(1));
        expect(VideoUtils.getLiveCdnUrl(malformedCodec), '');
      },
    );

    test(
      'SponsorBlock SegmentItemModel and UserInfo guard NaN/Infinity/malformed fields',
      () {
        final badSegment = SegmentItemModel.fromJson(<String, dynamic>{
          'segment': <dynamic>[double.nan, 'bad'],
          'videoDuration': double.infinity,
          'votes': double.nan,
        });
        expect(badSegment.segment, isEmpty);
        expect(badSegment.videoDuration, isNull);
        expect(badSegment.votes, isNull);
        expect(badSegment.category, '');
        expect(badSegment.uuid, '');

        final mixedSegment = SegmentItemModel.fromJson(<String, dynamic>{
          'segment': <dynamic>[1.5, double.nan, 'bad', 3.25],
          'category': 'sponsor',
          'UUID': 'u-1',
        });
        expect(mixedSegment.segment, <int>[1500, 3250]);

        final emptyUser = sponsor_block.UserInfo.fromJson(
          const <String, dynamic>{},
        );
        expect(emptyUser.viewCount, 0);
        expect(emptyUser.minutesSaved, 0.0);
        expect(emptyUser.segmentCount, 0);
        expect(emptyUser.toString(), contains('0分钟'));

        final malformedUser = sponsor_block.UserInfo.fromJson(<String, dynamic>{
          'viewCount': double.nan,
          'minutesSaved': double.infinity,
          'segmentCount': 'bad',
        });
        expect(malformedUser.viewCount, 0);
        expect(malformedUser.minutesSaved, 0.0);
        expect(malformedUser.segmentCount, 0);
      },
    );

    test(
      'Remaining Wave AL hardened models parse empty and malformed JSON cleanly',
      () {
        final configPlus = ConfigPlusData.fromJson(const <String, dynamic>{});
        expect(configPlus.closeSpaceMedal, isFalse);
        expect(configPlus.onlyShowWearing, isFalse);

        final dmInfo = LiveDmInfoData.fromJson(const <String, dynamic>{});
        expect(dmInfo.token, '');
        expect(dmInfo.hostList, isEmpty);

        final traceResp = LiveTraceResp.fromJson(const <String, dynamic>{});
        expect(traceResp.timestamp, 0);
        expect(traceResp.interval, LiveTraceResp.kInterval);
        expect(traceResp.secretKey, '');
        expect(traceResp.secretRule, isEmpty);

        final fansMedal = FansMedalItem.fromJson(const <String, dynamic>{});
        expect(fansMedal.medal.intimacy, 0);

        final matchContest = MatchContest.fromSearch(const <String, dynamic>{
          'ID': '123',
          'homeTeam': null,
          'awayTeam': <dynamic>[],
        });
        expect(matchContest.id, 123);
        expect(matchContest.homeTeam, isNull);
        expect(matchContest.awayTeam, isNull);

        final pbp = PbpData.fromJson(const <String, dynamic>{
          'events': <dynamic>[],
        });
        expect(pbp.stepSec, isNull);
        expect(pbp.events, isNull);

        final vote = FolloweeVote.fromJson(const <String, dynamic>{});
        expect(vote.mid, isNull);
        expect(vote.name, '');
        expect(vote.face, '');
        expect(vote.votes, isEmpty);
        expect(vote.ctime, 0);

        final pageItem = PageItem.fromJson(const <String, dynamic>{});
        expect(pageItem.cid, 0);
        expect(pageItem.dimension, isNull);

        final musicDetail = MusicDetail.fromJson(const <String, dynamic>{
          'achievement': <dynamic>[null, 'top'],
        });
        expect(musicDetail.achievement, <String>['top']);
        expect(musicDetail.mvCid, 0);

        final coinLog = CoinLogItem.fromJson(const <String, dynamic>{});
        expect(coinLog.time, '');
        expect(coinLog.delta, '0');
        expect(coinLog.reason, '');
      },
    );
  });

  group('3. 120Hz RenderObjects, Skeleton, SuperChatCard & Haptics (Wave AL)', () {
    testWidgets(
      'Skeleton uses RepaintBoundary + FadeTransition with zero ShaderMask, shares one pulse across siblings, and disposes cleanly',
      (tester) async {
        await tester.pumpWidget(
          _wrapTestApp(
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Skeleton(
                  key: Key('skeleton_1'),
                  child: SizedBox(width: 100, height: 20),
                ),
                Skeleton(
                  key: Key('skeleton_2'),
                  child: SizedBox(width: 100, height: 20),
                ),
              ],
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(ShaderMask), findsNothing);

        final skeleton1 = find.byKey(const Key('skeleton_1'));
        final skeleton2 = find.byKey(const Key('skeleton_2'));

        expect(
          find.descendant(
            of: skeleton1,
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: skeleton2,
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );

        final fade1 = tester.widget<FadeTransition>(
          find.descendant(of: skeleton1, matching: find.byType(FadeTransition)),
        );
        final fade2 = tester.widget<FadeTransition>(
          find.descendant(of: skeleton2, matching: find.byType(FadeTransition)),
        );

        // Both siblings share the exact same Animation<double> pulse instance
        expect(identical(fade1.opacity, fade2.opacity), isTrue);

        // Advance pulse deterministically and confirm opacity animates within [0.45, 1.0]
        await tester.pump(const Duration(milliseconds: 350));
        expect(fade1.opacity.value, inInclusiveRange(0.45, 1.0));
        expect(fade1.opacity.value, lessThan(1.0));

        // Disposing all skeletons stops and disposes the shared ticker with zero leaks
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'UserLevel renders levels 0..6 with flash=false and flash=true via cached ui.Picture cleanly',
      (tester) async {
        await tester.pumpWidget(
          _wrapTestApp(
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: <Widget>[
                for (int level = 0; level <= 6; level++) ...<Widget>[
                  UserLevel(
                    level,
                    key: ValueKey<String>('lv_${level}_false'),
                    height: 14,
                    flash: false,
                  ),
                  UserLevel(
                    level,
                    key: ValueKey<String>('lv_${level}_true'),
                    height: 14,
                    flash: true,
                  ),
                ],
                // Out-of-range fallback path
                const UserLevel(
                  7,
                  key: ValueKey<String>('lv_7_fallback'),
                  height: 14,
                ),
              ],
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(UserLevel), findsNWidgets(15));

        for (int level = 0; level <= 6; level++) {
          final normalSize = tester.getSize(
            find.byKey(ValueKey<String>('lv_${level}_false')),
          );
          final flashSize = tester.getSize(
            find.byKey(ValueKey<String>('lv_${level}_true')),
          );
          expect(normalSize.height, 14.0);
          expect(flashSize.height, 14.0);
          expect(flashSize.width, greaterThan(normalSize.width));
        }

        // Re-pump to ensure cached Picture reuse and updateRenderObject work cleanly
        await tester.pumpWidget(
          _wrapTestApp(const UserLevel(6, height: 18, flash: true)),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(UserLevel)).height, 18.0);
      },
    );

    testWidgets(
      'SuperChatCard with opacity 0.7 renders cleanly without an Opacity widget',
      (tester) async {
        final item = SuperChatItem(
          id: 1,
          uid: 42,
          price: 50,
          backgroundColor: '#EDF5FF',
          backgroundBottomColor: '#2A60B2',
          backgroundPriceColor: '#7497CD',
          messageFontColor: '#FFFFFF',
          startSime: 1700000000,
          endTime: 1700000060,
          message: 'Wave AL translucent SuperChat test',
          token: 'tok',
          ts: 1700000000,
          userInfo: superchat_user.UserInfo(
            face: '',
            faceFrame: null,
            uname: 'TestUser',
            nameColor: '#666666',
          ),
          medalInfo: UinfoMedal(
            name: 'Fans',
            level: 12,
            id: 1,
            ruid: 2,
            v2MedalColorStart: '#4C7DFF99',
            v2MedalColorText: '#FFFFFF',
          ),
          roomid: 999,
        );

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 320,
              child: SuperChatCard(
                item: item,
                persistentSC: true,
                opacity: 0.7,
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(Opacity), findsNothing);
        expect(find.text('TestUser'), findsOneWidget);
        expect(find.text('￥50'), findsOneWidget);
        expect(find.text('Wave AL translucent SuperChat test'), findsOneWidget);
      },
    );

    testWidgets(
      'TeamInfoLayout clamps narrow width constraints without overflow or negative BoxConstraints',
      (tester) async {
        for (final width in const <double>[120.0, 40.0]) {
          await tester.pumpWidget(
            _wrapTestApp(
              SizedBox(
                width: width,
                child: const TeamInfoLayout(
                  homeTeam: Text(
                    'Extremely Long Home Esports Team Name That Exceeds Narrow Width',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  status: Text('VS'),
                  awayTeam: Text(
                    'Extremely Long Away Esports Team Name That Exceeds Narrow Width',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'TeamInfoLayout failed at width=$width',
          );
          expect(tester.getSize(find.byType(TeamInfoLayout)).width, width);
        }
      },
    );

    testWidgets(
      'SetSwitchItem tap toggles setting and invokes zero HapticFeedback or Harmony device haptic calls',
      (tester) async {
        final platformCalls = <MethodCall>[];
        final deviceCalls = <MethodCall>[];

        _messenger.setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          platformCalls.add(call);
          return null;
        });
        _messenger.setMockMethodCallHandler(deviceChannel, (
          MethodCall call,
        ) async {
          deviceCalls.add(call);
          return null;
        });

        const testKey = 'wave_al_test_switch_key';
        await GStorage.setting.delete(testKey);

        bool? latestValue;
        int changeCount = 0;

        await tester.pumpWidget(
          _wrapTestApp(
            SetSwitchItem(
              title: 'Wave AL Switch',
              setKey: testKey,
              defaultVal: false,
              onChanged: (v) {
                latestValue = v;
                changeCount++;
              },
            ),
          ),
        );

        await tester.tap(find.text('Wave AL Switch'));
        await tester.pumpAndSettle();

        expect(changeCount, 1);
        expect(latestValue, isTrue);
        expect(GStorage.setting.get(testKey), isTrue);

        // Also tap the Switch directly
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();

        expect(changeCount, 2);
        expect(latestValue, isFalse);
        expect(GStorage.setting.get(testKey), isFalse);

        final hapticPlatformCalls = platformCalls
            .where((c) => c.method.toLowerCase().contains('haptic'))
            .toList();
        final hapticDeviceCalls = deviceCalls
            .where((c) => c.method == 'haptic')
            .toList();

        expect(
          hapticPlatformCalls,
          isEmpty,
          reason:
              'Expected zero HapticFeedback platform calls, got: $hapticPlatformCalls',
        );
        expect(
          hapticDeviceCalls,
          isEmpty,
          reason:
              'Expected zero Harmony device haptic calls, got: $hapticDeviceCalls',
        );
      },
    );

    testWidgets(
      'RefreshIndicator drag triggers onRefresh and invokes zero HapticFeedback or Harmony device haptic calls',
      (tester) async {
        final platformCalls = <MethodCall>[];
        final deviceCalls = <MethodCall>[];

        _messenger.setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          platformCalls.add(call);
          return null;
        });
        _messenger.setMockMethodCallHandler(deviceChannel, (
          MethodCall call,
        ) async {
          deviceCalls.add(call);
          return null;
        });

        int refreshCount = 0;
        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 360,
              height: 400,
              child: custom_refresh.RefreshIndicator(
                onRefresh: () async {
                  refreshCount++;
                },
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: 20,
                  itemBuilder: (_, index) => SizedBox(
                    height: 48,
                    child: Text('Item $index'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.drag(find.byType(ListView), const Offset(0, 300));
        await tester.pumpAndSettle();

        expect(refreshCount, 1);

        final hapticPlatformCalls = platformCalls
            .where((c) => c.method.toLowerCase().contains('haptic'))
            .toList();
        final hapticDeviceCalls = deviceCalls
            .where((c) => c.method == 'haptic')
            .toList();

        expect(
          hapticPlatformCalls,
          isEmpty,
          reason:
              'Expected zero HapticFeedback platform calls, got: $hapticPlatformCalls',
        );
        expect(
          hapticDeviceCalls,
          isEmpty,
          reason:
              'Expected zero Harmony device haptic calls, got: $hapticDeviceCalls',
        );
      },
    );
  });
}
