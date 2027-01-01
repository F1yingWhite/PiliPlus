import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/models_new/live/live_room_play_info/data.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/playurl_info.dart';
import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/models_new/music/bgm_detail.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/rating.dart';
import 'package:PiliPlus/models_new/reply/cursor.dart';
import 'package:PiliPlus/models_new/reply/member.dart';
import 'package:PiliPlus/models_new/reply/picture.dart';
import 'package:PiliPlus/models_new/reply/upper.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/arc.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/section.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat.dart';
import 'package:PiliPlus/models_new/video/video_detail/ugc_season.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/setting/setting_layout.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:archive/archive.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

int? _sessionIdOf(Player player) => (player as dynamic).sessionId as int?;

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

Uint8List _encodeArchive(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile.string(entry.key, entry.value));
  }
  final encoded = ZipEncoder().encode(archive);
  return encoded is Uint8List ? encoded : Uint8List.fromList(encoded);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const playerChannel = MethodChannel('com.piliplus.harmony/player');
  const eventChannelName = 'com.piliplus.harmony/player/events';
  const eventMethodChannel = MethodChannel(eventChannelName);

  var nextSessionId = 900;
  var nextTextureId = 9000;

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
      'piliplus-wave-an-regression-test-',
    );
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-an-test-buvid',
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

  group('1. AN1 & AN2 Hardened Model Fuzzing', () {
    test(
      'VideoDetail VideoStat and Part tolerate null, missing, mistyped, PHP [], and non-finite fields',
      () {
        final emptyStat = VideoStat.fromJson(const <String, dynamic>{});
        expect(emptyStat.view, isNull);
        expect(emptyStat.favorite, 0);
        expect(emptyStat.coin, 0);
        expect(emptyStat.like, 0);

        final badStat = VideoStat.fromJson(<String, dynamic>{
          'view': double.nan,
          'danmaku': double.infinity,
          'reply': 'not-an-int',
          'favorite': const <Object>[],
          'coin': double.nan,
          'share': true,
          'like': <String, dynamic>{},
        });
        expect(badStat.view, isNull);
        expect(badStat.danmaku, isNull);
        expect(badStat.reply, isNull);
        expect(badStat.favorite, 0);
        expect(badStat.coin, 0);
        expect(badStat.share, isNull);
        expect(badStat.like, 0);

        final infStrCoin = VideoStat.fromJson(const <String, dynamic>{
          'coin': 'Infinity',
          'favorite': '42',
          'like': 7,
        });
        expect(infStrCoin.coin, 0);
        expect(infStrCoin.favorite, 42);
        expect(infStrCoin.like, 7);

        final validStat = VideoStat.fromJson(const <String, dynamic>{
          'view': '1234',
          'coin': '88.5',
          'favorite': 9,
          'like': 15,
        });
        expect(validStat.view, 1234);
        expect(validStat.coin, 88.5);
        expect(validStat.favorite, 9);
        expect(validStat.like, 15);

        final badPart = Part.fromJson(<String, dynamic>{
          'cid': double.infinity,
          'page': 'bad',
          'from': 123,
          'part': false,
          'duration': double.nan,
          'vid': const <Object>[],
          'dimension': const <Object>[],
          'ctime': const <String, dynamic>{},
          'first_frame': 999,
          'badge': true,
        });
        expect(badPart.cid, isNull);
        expect(badPart.page, isNull);
        expect(badPart.from, isNull);
        expect(badPart.part, isNull);
        expect(badPart.duration, isNull);
        expect(badPart.dimension, isNull);
        expect(badPart.firstFrame, isNull);
        expect(badPart.badge, isNull);
      },
    );

    test(
      'VideoDetail Arc, UgcSeason, and SectionItem guard PHP [] maps and malformed list items',
      () {
        final badArc = Arc.fromJson(<String, dynamic>{
          'aid': double.nan,
          'pic': 42,
          'title': const <Object>[],
          'pubdate': 'bad',
          'duration': double.negativeInfinity,
          'author': const <Object>[],
          'stat': const <Object>[],
          'dimension': 'bad',
        });
        expect(badArc.aid, isNull);
        expect(badArc.pic, isNull);
        expect(badArc.title, isNull);
        expect(badArc.author, isNull);
        expect(badArc.stat, isNull);
        expect(badArc.dimension, isNull);

        final season = UgcSeason.fromJson(<String, dynamic>{
          'id': '77',
          'title': 123,
          'cover': const <Object>[],
          'mid': double.infinity,
          'sections': <dynamic>[
            null,
            'bad',
            const <Object>[],
            <String, dynamic>{
              'season_id': '77',
              'id': 1,
              'title': 'Part 1',
              'type': double.nan,
              'episodes': <dynamic>[
                null,
                123,
                <String, dynamic>{'id': 501, 'title': 'Ep 1'},
              ],
            },
          ],
        });
        expect(season.id, 77);
        expect(season.title, isNull);
        expect(season.cover, isNull);
        expect(season.mid, isNull);
        expect(season.sections, isNotNull);
        expect(season.sections, hasLength(1));
        expect(season.sections!.first.title, 'Part 1');
        expect(season.sections!.first.type, isNull);
        expect(season.sections!.first.episodes, hasLength(1));

        final badSection = SectionItem.fromJson(<String, dynamic>{
          'season_id': double.nan,
          'id': const <Object>[],
          'title': false,
          'type': 'x',
          'episodes': 'not-a-list',
        });
        expect(badSection.seasonId, isNull);
        expect(badSection.id, isNull);
        expect(badSection.title, isNull);
        expect(badSection.episodes, isNull);
      },
    );

    test(
      'Reply ReplyMember and Upper tolerate PHP [] nested maps, string bools, and non-finite numbers',
      () {
        final badMember = ReplyMember.fromJson(<String, dynamic>{
          'mid': 12345,
          'uname': false,
          'face_nft_new': double.nan,
          'is_senior_member': double.infinity,
          'senior': const <Object>[],
          'level_info': const <Object>[],
          'pendant': 'bad',
          'nameplate': const <Object>[],
          'official_verify': const <Object>[],
          'vip': const <Object>[],
          'is_contractor': 'true',
          'contract_desc': 42,
        });
        expect(badMember.mid, isNull);
        expect(badMember.uname, isNull);
        expect(badMember.faceNftNew, isNull);
        expect(badMember.isSeniorMember, isNull);
        expect(badMember.senior, isNull);
        expect(badMember.levelInfo, isNull);
        expect(badMember.pendant, isNull);
        expect(badMember.nameplate, isNull);
        expect(badMember.officialVerify, isNull);
        expect(badMember.vip, isNull);
        expect(badMember.isContractor, isNull);
        expect(badMember.contractDesc, isNull);

        final badUpper = Upper.fromJson(<String, dynamic>{
          'rpid': double.nan,
          'oid': 'bad',
          'mid': double.infinity,
          'mid_str': 100,
          'member': const <Object>[],
          'content': const <Object>[],
          'replies': <dynamic>[null, 'bad', 123],
          'up_action': const <Object>[],
          'invisible': '1',
          'reply_control': const <Object>[],
          'folder': 'bad',
          'track_info': false,
        });
        expect(badUpper.rpid, isNull);
        expect(badUpper.midStr, isNull);
        expect(badUpper.member, isNull);
        expect(badUpper.content, isNull);
        expect(badUpper.replies, isEmpty);
        expect(badUpper.upAction, isNull);
        expect(badUpper.invisible, isNull);
        expect(badUpper.replyControl, isNull);
        expect(badUpper.folder, isNull);
        expect(badUpper.trackInfo, isNull);
      },
    );

    test(
      'Reply ReplyCursor and ReplyPicture guard string bools, bad lists, and NaN/Infinity img_size',
      () {
        final badCursor = ReplyCursor.fromJson(<String, dynamic>{
          'is_begin': 'true',
          'prev': double.nan,
          'next': double.infinity,
          'is_end': 'false',
          'pagination_reply': const <Object>[],
          'session_id': 99,
          'mode': 'bad',
          'all_count': '120',
          'support_mode': <dynamic>[1, 'bad', null, 3],
          'name': false,
        });
        expect(badCursor.isBegin, isNull);
        expect(badCursor.prev, isNull);
        expect(badCursor.next, isNull);
        expect(badCursor.isEnd, isNull);
        expect(badCursor.paginationReply, isNull);
        expect(badCursor.sessionId, isNull);
        expect(badCursor.allCount, 120);
        expect(badCursor.supportMode, const <int>[1, 3]);
        expect(badCursor.name, isNull);

        for (final badSize in const <Object?>[
          null,
          double.nan,
          double.infinity,
          double.negativeInfinity,
          'NaN',
          'Infinity',
          'bad',
          <Object>[],
        ]) {
          final pic = ReplyPicture.fromJson(<String, dynamic>{
            'img_src': 123,
            'img_width': double.nan,
            'img_height': 'bad',
            'img_size': badSize,
            'top_right_icon': false,
            'play_gif_thumbnail': 'yes',
          });
          expect(pic.imgSrc, isNull);
          expect(pic.imgWidth, isNull);
          expect(pic.imgHeight, isNull);
          expect(
            pic.imgSize,
            isNull,
            reason: 'Expected null imgSize for badSize=$badSize',
          );
          expect(pic.playGifThumbnail, isNull);
        }

        final validPic = ReplyPicture.fromJson(const <String, dynamic>{
          'img_src': 'https://i0.hdslb.com/a.jpg',
          'img_width': '1920',
          'img_height': 1080,
          'img_size': '256.5',
          'play_gif_thumbnail': true,
        });
        expect(validPic.imgSrc, 'https://i0.hdslb.com/a.jpg');
        expect(validPic.imgWidth, 1920);
        expect(validPic.imgHeight, 1080);
        expect(validPic.imgSize, 256.5);
        expect(validPic.playGifThumbnail, isTrue);
      },
    );

    test(
      'LiveRoomPlayInfo RoomPlayInfoData and PlayurlInfo guard PHP [] maps and non-finite ints',
      () {
        final badData = RoomPlayInfoData.fromJson(<String, dynamic>{
          'room_id': double.nan,
          'short_id': 'bad',
          'uid': double.infinity,
          'is_portrait': 'true',
          'live_status': const <Object>[],
          'live_time': false,
          'playurl_info': const <Object>[],
        });
        expect(badData.roomId, isNull);
        expect(badData.shortId, isNull);
        expect(badData.uid, isNull);
        expect(badData.isPortrait, isNull);
        expect(badData.liveStatus, isNull);
        expect(badData.playurlInfo, isNull);

        final badPlayurlInfo = PlayurlInfo.fromJson(const <String, dynamic>{
          'playurl': <Object>[],
        });
        expect(badPlayurlInfo.playurl, isNull);

        final nestedBadStreams = RoomPlayInfoData.fromJson(<String, dynamic>{
          'room_id': '21452505',
          'is_portrait': 1,
          'live_status': 1,
          'playurl_info': <String, dynamic>{
            'playurl': <String, dynamic>{
              'g_qn_desc': 'bad',
              'stream': <dynamic>[
                null,
                'bad',
                <String, dynamic>{
                  'protocol_name': 'http_hls',
                  'format': <dynamic>[null, 123],
                },
              ],
            },
          },
        });
        expect(nestedBadStreams.roomId, 21452505);
        expect(nestedBadStreams.isPortrait, isTrue);
        expect(nestedBadStreams.playurlInfo?.playurl?.stream, hasLength(1));
        expect(
          nestedBadStreams.playurlInfo!.playurl!.stream.first.protocolName,
          'http_hls',
        );
        expect(
          nestedBadStreams.playurlInfo!.playurl!.stream.first.format,
          isEmpty,
        );
      },
    );

    test(
      'AN2 models Rating and SegmentItemModel guard NaN/Infinity, overflow, and malformed payloads',
      () {
        for (final badScore in const <Object?>[
          null,
          double.nan,
          double.infinity,
          double.negativeInfinity,
          'NaN',
          'Infinity',
          '-Infinity',
          'bad',
          <Object>[],
        ]) {
          expect(
            Rating.fromJson(<String, dynamic>{'score': badScore}).score,
            isNull,
            reason: 'Expected null Rating.score for $badScore',
          );
        }
        expect(Rating.fromJson(const <String, dynamic>{'score': '9.8'}).score, 9.8);
        expect(Rating.fromJson(const <String, dynamic>{'score': 9}).score, 9.0);

        final badSeg = SegmentItemModel.fromJson(<String, dynamic>{
          'cid': 123,
          'category': false,
          'actionType': const <Object>[],
          'segment': <dynamic>[double.nan, double.infinity, 'bad', 1.5, 4.25],
          'UUID': 999,
          'videoDuration': double.maxFinite,
          'votes': double.nan,
        });
        expect(badSeg.cid, isNull);
        expect(badSeg.category, '');
        expect(badSeg.actionType, isNull);
        expect(badSeg.segment, const <int>[1500, 4250]);
        expect(badSeg.uuid, '');
        expect(badSeg.videoDuration, isNull);
        expect(badSeg.votes, isNull);

        final pgcBad = SegmentItemModel.fromPgcJson(<String, dynamic>{
          'clipType': 'CLIP_TYPE_OP',
          'start': double.nan,
          'end': 90,
        }, 120000);
        expect(pgcBad.category, 'intro');
        expect(pgcBad.segment, isEmpty);

        final normalized = SegmentItemModel.fromNormalizedJson(<String, dynamic>{
          'segment': <dynamic>[double.nan, 1000, double.infinity, 2000],
          'videoDuration': double.infinity,
          'votes': double.negativeInfinity,
        });
        expect(normalized.segment, const <int>[1000, 2000]);
        expect(normalized.videoDuration, isNull);
        expect(normalized.votes, isNull);

        expect(SegmentItemModel.fromCache('not-a-list'), isNull);
        final cached = SegmentItemModel.fromCache(<dynamic>[
          null,
          'bad',
          <String, dynamic>{'category': 'sponsor', 'segment': <num>[10, 20]},
        ]);
        expect(cached, hasLength(1));
        expect(cached!.first.category, 'sponsor');
      },
    );

    test(
      'AN2 models SuperChatItem, VideoShotData, and MusicDetail guard PHP [] and non-finite inputs',
      () {
        final sc = SuperChatItem.fromJson(<String, dynamic>{
          'id': double.infinity,
          'uid': double.nan,
          'price': 'bad',
          'background_image': 123,
          'background_color': false,
          'start_time': double.nan,
          'end_time': double.negativeInfinity,
          'message': const <Object>[],
          'token': 42,
          'ts': double.infinity,
          'user_info': const <Object>[],
          'uinfo': const <Object>[],
        }, 1001);
        expect(sc.roomid, 1001);
        expect(sc.uid, 0);
        expect(sc.price, 0);
        expect(sc.message, '');
        expect(sc.medalInfo, isNull);

        final shot = VideoShotData.fromJson(<String, dynamic>{
          'pvdata': 123,
          'img_x_len': double.nan,
          'img_y_len': double.infinity,
          'img_x_size': double.nan,
          'img_y_size': 'bad',
          'image': <dynamic>[null, 42, 'http://i0.hdslb.com/shot.jpg'],
          'index': <dynamic>[double.nan, 'bad', 0, double.infinity, 15],
        });
        expect(shot.pvdata, isNull);
        expect(shot.imgXLen, 0);
        expect(shot.imgYLen, 0);
        expect(shot.imgXSize, 0.0);
        expect(shot.imgYSize, 0.0);
        expect(shot.image, const <String>['https://i0.hdslb.com/shot.jpg']);
        expect(shot.index, const <int>[0, 15]);

        final music = MusicDetail.fromJson(<String, dynamic>{
          'music_title': 123,
          'mv_aid': double.nan,
          'mv_cid': double.infinity,
          'wish_listen': 'true',
          'wish_count': double.negativeInfinity,
          'artists_list': <dynamic>[
            null,
            'bad',
            <String, dynamic>{'name': 'Singer', 'identity': 99},
          ],
          'achievement': <dynamic>[null, 123, 'Top 1'],
          'music_rank': 'Hot #1',
          'recreation_rank': false,
          'hot_song_heat': const <Object>[],
          'music_comment': const <Object>[],
          'music_relation': double.nan,
        });
        expect(music.musicTitle, isNull);
        expect(music.mvAid, isNull);
        expect(music.mvCid, 0);
        expect(music.wishListen, isNull);
        expect(music.artistsList, hasLength(1));
        expect(music.artistsList!.first.identity, isNull);
        expect(music.achievement, const <String>['Top 1', 'Hot #1']);
        expect(music.hotSongHeat, isNull);
        expect(music.musicComment, isNull);
      },
    );
  });

  group('2. AN3 Foldable SettingLayout Clamp & iconButton Default Size', () {
    testWidgets(
      'SettingLayout clamps left and right pane widths cleanly on ultra-narrow widths (180 and 0) without negative constraints',
      (tester) async {
        const leftKey = ValueKey<String>('setting-left');
        const rightKey = ValueKey<String>('setting-right');

        for (final (width, expectedLeft, expectedRight) in const <(double, double, double)>[
          (180.0, 179.0, 0.0),
          (0.0, 0.0, 0.0),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    height: 600,
                    child: const SettingLayout(
                      left: ColoredBox(key: leftKey, color: Colors.blue),
                      right: ColoredBox(key: rightKey, color: Colors.green),
                      dividerColor: Colors.grey,
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'SettingLayout must not throw at width=$width',
          );
          final leftSize = tester.getSize(find.byKey(leftKey));
          final rightSize = tester.getSize(find.byKey(rightKey));
          expect(leftSize.width, closeTo(expectedLeft, 1e-6));
          expect(rightSize.width, closeTo(expectedRight, 1e-6));
          expect(leftSize.width, greaterThanOrEqualTo(0.0));
          expect(rightSize.width, greaterThanOrEqualTo(0.0));
        }
      },
    );

    testWidgets(
      'SettingLayout computes clamped dual-pane widths across 400/800/1200 and full width when right is null',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const leftKey = ValueKey<String>('setting-left-wide');
        const rightKey = ValueKey<String>('setting-right-wide');

        for (final (width, expectedLeft, expectedRight) in const <(double, double, double)>[
          (400.0, 240.0, 159.0),
          (800.0, 320.0, 479.0),
          (1200.0, 360.0, 839.0),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    height: 600,
                    child: const SettingLayout(
                      left: ColoredBox(key: leftKey, color: Colors.blue),
                      right: ColoredBox(key: rightKey, color: Colors.green),
                      dividerColor: Colors.grey,
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byKey(leftKey)).width, closeTo(expectedLeft, 1e-6));
          expect(tester.getSize(find.byKey(rightKey)).width, closeTo(expectedRight, 1e-6));
        }

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 360,
                  height: 600,
                  child: SettingLayout(
                    left: ColoredBox(key: leftKey, color: Colors.blue),
                    right: null,
                    dividerColor: Colors.grey,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(leftKey)).width, closeTo(360.0, 1e-6));
      },
    );

    testWidgets(
      'iconButton defaults to 40x40 touch target with 20px iconSize and supports explicit size override',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  KeyedSubtree(
                    key: const ValueKey<String>('default-icon-btn'),
                    child: iconButton(
                      icon: const Icon(Icons.favorite),
                      onPressed: () {},
                    ),
                  ),
                  KeyedSubtree(
                    key: const ValueKey<String>('custom-icon-btn'),
                    child: iconButton(
                      icon: const Icon(Icons.star),
                      size: 48,
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final defaultSize = tester.getSize(
          find.byKey(const ValueKey<String>('default-icon-btn')),
        );
        expect(defaultSize, const Size(40.0, 40.0));

        final defaultBtn = tester.widget<IconButton>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('default-icon-btn')),
            matching: find.byType(IconButton),
          ),
        );
        expect(defaultBtn.style?.iconSize?.resolve(<WidgetState>{}), 20.0);

        final customSize = tester.getSize(
          find.byKey(const ValueKey<String>('custom-icon-btn')),
        );
        expect(customSize, const Size(48.0, 48.0));
      },
    );
  });

  group('3. AN7 Storage, ConfigArchive, PathUtils & LoginUtils', () {
    test(
      'GStorage.isHistoryWordReady reflects lazy open state and storage.dart guards lazy opens with _storageGen',
      () async {
        expect(GStorage.isHistoryWordReady, isFalse);

        final box = await GStorage.ensureHistoryWordBox();
        expect(box, isNotNull);
        expect(box!.isOpen, isTrue);
        expect(GStorage.isHistoryWordReady, isTrue);

        final storageSrc = _resolveRepoFile('lib/utils/storage.dart')
            .readAsStringSync();
        expect(storageSrc, contains('static int _storageGen = 0;'));
        expect(storageSrc, contains('static bool get isHistoryWordReady'));
        expect(
          RegExp(r'gen != _storageGen').allMatches(storageSrc).length,
          greaterThanOrEqualTo(7),
        );
      },
    );

    test(
      'ConfigArchive.import opens reply box asynchronously when imported settings enable saveReply',
      () async {
        await GStorage.setting.put(SettingBoxKey.saveReply, false);
        expect(Pref.saveReply, isFalse);
        expect(GStorage.reply, isNull);

        final sampleReply = ReplyInfo()
          ..id = Int64(987654321)
          ..oid = Int64(112233)
          ..ctime = Int64(1700000000);

        final meta = jsonEncode(<String, Object?>{
          'type': 'data_archive',
          'formatVersion': const VersionCode.fromMajorMinor(0x0001, 0x0000),
          'appName': Constants.appName,
          'versionCode': BuildConfig.versionCode,
          'versionName': BuildConfig.versionName,
        });
        final settings = jsonEncode(<String, Object?>{
          GStorage.setting.name: <String, Object?>{
            SettingBoxKey.buvid: 'wave-an-imported-buvid',
            SettingBoxKey.saveReply: true,
          },
          GStorage.video.name: <String, Object?>{
            'waveAnVideoKey': 99,
          },
        });
        final replies = jsonEncode(<Object?>[sampleReply.toProto3Json()]);
        final search = jsonEncode(const <String>['harmonyos', 'piliplus']);

        final zipBytes = _encodeArchive(<String, String>{
          ConfigArchive.metaFileName: meta,
          ConfigArchive.settingFileName: settings,
          ConfigArchive.replyFileName: replies,
          ConfigArchive.searchFileName: search,
        });

        var warningCalls = 0;
        final errLog = await ConfigArchive.import(
          zipBytes,
          onWarning: (_) async {
            warningCalls++;
            return true;
          },
        );

        expect(warningCalls, 0);
        expect(errLog, isEmpty);
        expect(Pref.saveReply, isTrue);
        expect(GStorage.reply, isNotNull);
        expect(GStorage.reply!.containsKey('987654321'), isTrue);
        final restored = ReplyInfo.fromBuffer(GStorage.reply!.get('987654321')!);
        expect(restored.id, Int64(987654321));
        expect(restored.oid, Int64(112233));
        expect(
          GStorage.historyWord.get('cacheList'),
          const <String>['harmonyos', 'piliplus'],
        );
      },
    );

    test(
      'ConfigArchive _importReply and _importSearch are async and awaited in import pipeline',
      () {
        final archiveSrc = _resolveRepoFile('lib/utils/config_archive.dart')
            .readAsStringSync();
        expect(
          archiveSrc,
          contains('static Future<void> _importReply(List<dynamic> list) async'),
        );
        expect(
          archiveSrc,
          contains('final box = await GStorage.ensureReplyBox(force: true);'),
        );
        expect(
          archiveSrc,
          contains('static Future<void> _importSearch(List<dynamic> list) async'),
        );
        expect(
          archiveSrc,
          contains('await GStorage.historyWord.put(_searchCacheKey, history);'),
        );
      },
    );

    test(
      'PathUtils.ensureDownloadPath respects _downloadPathGen when downloadPath is overridden mid-flight',
      () async {
        final customPath = '${tempDir.path}${Platform.pathSeparator}custom_dl';
        final inFlight = PathUtils.ensureDownloadPath();
        downloadPath = customPath;
        final resolved = await inFlight;
        expect(downloadPath, customPath);
        expect(resolved, customPath);

        final second = await PathUtils.ensureDownloadPath();
        expect(second, customPath);
      },
    );

    test(
      'LoginUtils lazy WebView sync guards concurrent/dirty state cleanly',
      () async {
        expect(LoginUtils.needsOhosWebCookieSync, isFalse);
        await expectLater(LoginUtils.ensureOhosWebCookieSynced(), completes);

        final loginSrc = _resolveRepoFile('lib/utils/login_utils.dart')
            .readAsStringSync();
        expect(loginSrc, contains('_webViewReadyInFlight'));
        expect(loginSrc, contains('_webCookieDirty'));
        expect(loginSrc, contains('for (var pass = 0; pass < 3; pass++)'));
      },
    );
  });

  group('4. AN8 Playback, CDN Failover, Stale Seek Suppression & Native Source Contracts', () {
    test(
      'CdnAccelerator.selectUrl returns empty string when allowCooldownFallback is false and all candidates are blocked/excluded',
      () {
        final accel = CdnAccelerator(enableBackgroundProbe: false);
        addTearDown(accel.dispose);

        const blockedUrls = <String>[
          'https://xy111x222x333x444xy.mcdn.bilivideo.cn/v1/resource/abc.m4s?os=mcdn',
          'https://node1.pcdn.bilivideo.cn/chunk/abc.m4s?os=pcdn',
          'https://192.168.1.50:8443/media/abc.m4s',
        ];
        final excludedAll = <String>{
          ...CdnAccelerator.candidatePool,
          CdnAccelerator.defaultProxyHost,
        };

        final strict = accel.selectUrl(
          blockedUrls,
          excludeHosts: excludedAll,
          allowCooldownFallback: false,
          triggerProbe: false,
        );
        expect(strict, isEmpty);

        // When allowCooldownFallback is explicitly true, falls back to urls.first.
        final relaxed = accel.selectUrl(
          blockedUrls,
          excludeHosts: excludedAll,
          allowCooldownFallback: true,
          triggerProbe: false,
        );
        expect(relaxed, blockedUrls.first);
      },
    );

    test(
      'CdnAccelerator.nextFailoverUrl returns null instead of looping back to blocked MCDN/PCDN/IP candidates',
      () {
        final accel = CdnAccelerator(enableBackgroundProbe: false);
        addTearDown(accel.dispose);

        // Put every UPOS pool mirror and defaultProxyHost into cooldown.
        for (final host in CdnAccelerator.candidatePool) {
          accel.recordHostFailure(host);
        }
        accel.recordHostFailure(CdnAccelerator.defaultProxyHost);

        const initialHealthy =
            'https://cn-sh-cm-01-01.bilivideo.com/custom/stream_a.m4s';
        const blockedBackup =
            'https://xy10x20x30x40xy.mcdn.bilivideo.cn/v1/resource/stream_a.m4s?os=mcdn';
        const ipBackup = 'https://10.0.0.8/custom/stream_a.m4s';

        final selected = accel.selectUrl(
          const <String>[initialHealthy, blockedBackup, ipBackup],
          allowCooldownFallback: false,
          triggerProbe: false,
        );
        expect(selected, initialHealthy);

        final next = accel.nextFailoverUrl(selected);
        expect(next, isNull);
        expect(accel.isHostInCooldown('cn-sh-cm-01-01.bilivideo.com'), isTrue);
      },
    );

    test(
      'CdnAccelerator.selectUrl rewrites UPOS paths to healthy mirrors and returns empty when all UPOS mirrors are excluded',
      () {
        final accel = CdnAccelerator(enableBackgroundProbe: false);
        addTearDown(accel.dispose);

        const mcdnUpos =
            'https://xy1x2x3x4xy.mcdn.bilivideo.cn/upgcxcode/00/11/22/test.m4s?os=mcdn';
        final rewritten = accel.selectUrl(
          const <String>[mcdnUpos],
          allowCooldownFallback: false,
          triggerProbe: false,
        );
        expect(rewritten, isNotEmpty);
        final rewrittenHost = Uri.parse(rewritten).host;
        expect(CdnAccelerator.candidatePool, contains(rewrittenHost));

        final exhausted = accel.selectUrl(
          const <String>[mcdnUpos],
          excludeHosts: CdnAccelerator.candidatePool.toSet(),
          allowCooldownFallback: false,
          triggerProbe: false,
        );
        expect(exhausted, isEmpty);
      },
    );

    test(
      'NativePlayer suppresses stale seekDone (reqId < _pendingSeekRequestId) until latest seek lands',
      () async {
        final recordedSeeks = <Map<String, Object?>>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              if (call.method == 'create') {
                return <String, Object>{
                  'sessionId': nextSessionId++,
                  'textureId': nextTextureId++,
                };
              }
              if (call.method == 'seek') {
                final args = Map<String, Object?>.from(call.arguments as Map);
                recordedSeeks.add(args);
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
          const Media('https://upos-sz-mirrorali.bilivideo.com/upgcxcode/a.m4s'),
          play: true,
        );
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'ready',
          'duration': 300.0,
        });

        final emittedPositions = <Duration>[];
        final posSub = player.stream.position.listen(emittedPositions.add);
        addTearDown(posSub.cancel);

        // Two rapid overlapping seeks: requestId 1 -> 30s, requestId 2 -> 90s.
        await player.seek(const Duration(seconds: 30));
        await player.seek(const Duration(seconds: 90));
        expect(recordedSeeks, hasLength(2));
        expect(recordedSeeks[0]['requestId'], 1);
        expect(recordedSeeks[1]['requestId'], 2);
        expect(player.state.position, const Duration(seconds: 90));

        // Stale seekDone for requestId 1 must be ignored AND must not clear pendingSeekRequestId=2.
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'seekDone',
          'requestId': 1,
          'position': 30.0,
        });
        expect(player.state.position, const Duration(seconds: 90));

        // Because requestId 2 is still in flight, a stale pre-seek state update must stay suppressed.
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'state',
          'position': 12.0,
          'duration': 300.0,
          'bufferedSeconds': 40.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });
        expect(player.state.position, const Duration(seconds: 90));

        // Matching seekDone for requestId 2 lands cleanly and unlocks subsequent state updates.
        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'seekDone',
          'requestId': 2,
          'position': 90.5,
        });
        expect(player.state.position, const Duration(milliseconds: 90500));

        await emitNativeEvent(<String, Object?>{
          'sessionId': sid,
          'sourceVersion': 1,
          'type': 'state',
          'position': 91.5,
          'duration': 300.0,
          'bufferedSeconds': 120.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });
        expect(player.state.position, const Duration(milliseconds: 91500));
        expect(emittedPositions, isNot(contains(const Duration(seconds: 12))));
      },
    );

    test(
      'Source contract: stale seekDone suppression exists in both Dart NativePlayer and ArkTS BiliPlayerPlugin',
      () {
        final realSrc = _resolveRepoFile(
          'ohos_plugins/media_kit/lib/src/player/native/player/real.dart',
        ).readAsStringSync();
        expect(
          realSrc,
          contains('reqId < _pendingSeekRequestId'),
        );

        final pluginSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();
        expect(
          RegExp(r'reqId < session\.pendingSeekRequestId')
              .allMatches(pluginSrc)
              .length,
          greaterThanOrEqualTo(2),
          reason:
              'Both playback-restart and seek-rejected in BiliPlayerPlugin.ets must suppress stale reqId',
        );
      },
    );

    test(
      'Source contract: mpv_session.cpp computes useExactStart with requiresExternalAudio in both ReloadSource and OpenNative',
      () {
        final mpvSrc = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        final reloadStart = mpvSrc.indexOf('void ReloadSource(');
        final openStart = mpvSrc.indexOf('void OpenNative(');
        expect(reloadStart, greaterThan(0));
        expect(openStart, greaterThan(reloadStart));

        final reloadBody = mpvSrc.substring(
          reloadStart,
          mpvSrc.indexOf('void CloseNative(', reloadStart),
        );
        final openBody = mpvSrc.substring(
          openStart,
          mpvSrc.indexOf('bool EnqueueControl(', openStart),
        );

        expect(
          reloadBody,
          contains(
            'const bool useExactStart = control.exactStart || s.requiresExternalAudio.load();',
          ),
        );
        expect(reloadBody, contains('useExactStart ? "yes" : "no"'));

        expect(
          openBody,
          contains(
            'const bool useExactStart = config.exactStart || session->requiresExternalAudio.load();',
          ),
        );
        expect(openBody, contains('useExactStart ? "yes" : "no"'));
      },
    );

    test(
      'Source contract: mpv_session.cpp gates EventLoop polling on needAudioPoll (active && hasAudio) and keeps exact 20 mpv_* C API symbols',
      () {
        final mpvSrc = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        expect(mpvSrc, contains('const bool needAudioPoll = active && hasAudio;'));
        expect(
          mpvSrc,
          contains('mpv_wait_event(s.handle, needAudioPoll ? 0.5 : -1)'),
        );
        expect(
          mpvSrc,
          contains('if (needAudioPoll && s.activeSeek < 0 && !s.closing.load())'),
        );
        expect(mpvSrc, contains('RefreshAudioState(s);'));

        const allowedMpvSymbols = <String>{
          'mpv_command',
          'mpv_command_async',
          'mpv_command_node',
          'mpv_create',
          'mpv_free',
          'mpv_free_node_contents',
          'mpv_get_property',
          'mpv_hook_add',
          'mpv_hook_continue',
          'mpv_initialize',
          'mpv_observe_property',
          'mpv_request_log_messages',
          'mpv_set_option',
          'mpv_set_option_string',
          'mpv_set_property',
          'mpv_set_property_async',
          'mpv_set_property_string',
          'mpv_terminate_destroy',
          'mpv_wait_event',
          'mpv_wakeup',
        };
        expect(allowedMpvSymbols, hasLength(20));

        final usedSymbols = RegExp(r'\b(mpv_[a-z0-9_]+)\s*\(')
            .allMatches(mpvSrc)
            .map((m) => m.group(1)!)
            .toSet();
        expect(
          usedSymbols.difference(allowedMpvSymbols),
          isEmpty,
          reason:
              'Unexpected new mpv_* C API symbols introduced: ${usedSymbols.difference(allowedMpvSymbols)}',
        );
        expect(usedSymbols.length, lessThanOrEqualTo(20));
      },
    );

    test(
      'Source contract: BiliPlayerPlugin.ets derives cachedDisplayLandscape from d.width >= d.height instead of Orientation.PORTRAIT',
      () {
        final pluginSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        final fnStart = pluginSrc.indexOf(
          'private refreshCachedDisplayDimensions(): boolean',
        );
        expect(fnStart, greaterThan(0));
        final fnEnd = pluginSrc.indexOf(
          'private initDisplayDimensions(): void',
          fnStart,
        );
        expect(fnEnd, greaterThan(fnStart));

        final fnBody = pluginSrc.substring(fnStart, fnEnd);
        expect(fnBody, contains('this.cachedDisplayLandscape = d.width >= d.height;'));
        expect(
          RegExp(r'cachedDisplayLandscape\s*=[^\n]*Orientation\.(PORTRAIT|LANDSCAPE)')
              .hasMatch(pluginSrc),
          isFalse,
        );
      },
    );

    test(
      'Source contract: PlPlayerController exposes isBackgroundAudioOnly & syncWakeLock and has no 10s controllerStream.error.listen throttle',
      () {
        final ctrlSrc = _resolveRepoFile(
          'lib/plugin/pl_player/controller.dart',
        ).readAsStringSync();

        expect(ctrlSrc, contains('bool isBackgroundAudioOnly = false;'));
        expect(ctrlSrc, contains('void syncWakeLock()'));
        expect(ctrlSrc, contains('!isBackgroundAudioOnly'));
        expect(
          ctrlSrc,
          isNot(
            contains("EasyThrottle.throttle('controllerStream.error.listen'"),
          ),
        );
      },
    );

    test(
      'GStorage.close resets isHistoryWordReady and blocks lazy reopening after shutdown',
      () async {
        expect(GStorage.isHistoryWordReady, isTrue);

        await GStorage.close();

        expect(GStorage.isHistoryWordReady, isFalse);
        expect(await GStorage.ensureHistoryWordBox(), isNull);
        expect(await GStorage.ensureVideoBox(), isNull);
        expect(await GStorage.ensureWatchProgressBox(), isNull);
        expect(await GStorage.ensureReplyBox(), isNull);
      },
    );
  });
}
