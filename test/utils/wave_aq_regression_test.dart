import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/gesture/player_gesture_recognizer.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart' as article;
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/models/user/stat.dart';
import 'package:PiliPlus/models_new/account_myinfo/data.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/models_new/space/space/item.dart' as space;
import 'package:PiliPlus/models_new/space/space/setting.dart';
import 'package:PiliPlus/models_new/space/space/tab.dart';
import 'package:PiliPlus/models_new/triple/pgc_triple.dart';
import 'package:PiliPlus/models_new/triple/ugc_triple.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/models_new/video/video_relation/data.dart';
import 'package:PiliPlus/tcp/live.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:chat_bottom_container/chat_bottom_container.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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

Uint8List _encodeLiveFrame({
  required int protocolVer,
  required int operationCode,
  required List<int> body,
  int seq = 1,
}) {
  final header = PackageHeader(
    protocolVer: protocolVer,
    operationCode: operationCode,
    seq: seq,
  ).toBytes(body.length);
  return (BytesBuilder(copy: false)
        ..add(header)
        ..add(body))
      .toBytes();
}

Uint8List _encodeLiveJsonFrame(
  Map<String, Object?> payload, {
  int protocolVer = 0,
  int operationCode = 5,
  int seq = 1,
}) {
  return _encodeLiveFrame(
    protocolVer: protocolVer,
    operationCode: operationCode,
    body: utf8.encode(jsonEncode(payload)),
    seq: seq,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Wave AQ1: Live WS Multi-Packet & Download Model Fuzzing', () {
    test(
      'LiveMessageStream.onData decodes multiple concatenated Bilibili packets in a single Uint8List',
      () {
        final stream = LiveMessageStream(
          streamToken: 'tok',
          roomId: 1001,
          uid: 42,
          servers: const <String>[],
        );
        addTearDown(stream.close);

        final received = <dynamic>[];
        stream.addEventListener(received.add);

        final combined = (BytesBuilder(copy: false)
              ..add(
                _encodeLiveJsonFrame(
                  const <String, Object?>{'cmd': 'DANMU_MSG', 'seq': 1},
                  protocolVer: 0,
                ),
              )
              ..add(
                _encodeLiveJsonFrame(
                  const <String, Object?>{'cmd': 'SEND_GIFT', 'seq': 2},
                  protocolVer: 1,
                ),
              ))
            .toBytes();

        stream.onData(combined);

        expect(received, hasLength(2));
        expect((received[0] as Map)['cmd'], 'DANMU_MSG');
        expect((received[0] as Map)['seq'], 1);
        expect((received[1] as Map)['cmd'], 'SEND_GIFT');
        expect((received[1] as Map)['seq'], 2);
      },
    );

    test(
      'LiveMessageStream.onData handles op=8 auth ack concatenated with trailing data frames and stops on op=8 error',
      () {
        var okDisconnects = 0;
        final okStream = LiveMessageStream(
          streamToken: 'tok',
          roomId: 1002,
          uid: 42,
          servers: const <String>[],
          onDisconnect: () => okDisconnects++,
        );
        addTearDown(okStream.close);

        final okReceived = <dynamic>[];
        okStream.addEventListener(okReceived.add);

        final authThenDanmu = (BytesBuilder(copy: false)
              ..add(
                _encodeLiveJsonFrame(
                  const <String, Object?>{'code': 0},
                  protocolVer: 1,
                  operationCode: 8,
                ),
              )
              ..add(
                _encodeLiveFrame(
                  protocolVer: 1,
                  operationCode: 3,
                  body: const <int>[0, 0, 0, 7],
                ),
              )
              ..add(
                _encodeLiveJsonFrame(
                  const <String, Object?>{'cmd': 'LIVE_OK'},
                ),
              ))
            .toBytes();

        okStream.onData(authThenDanmu);
        expect(okDisconnects, 0);
        expect(okReceived, hasLength(1));
        expect((okReceived.single as Map)['cmd'], 'LIVE_OK');

        var failDisconnects = 0;
        final failStream = LiveMessageStream(
          streamToken: 'tok',
          roomId: 1003,
          uid: 42,
          servers: const <String>[],
          onDisconnect: () => failDisconnects++,
        );
        addTearDown(failStream.close);

        final failReceived = <dynamic>[];
        failStream.addEventListener(failReceived.add);

        final badAuthThenDanmu = (BytesBuilder(copy: false)
              ..add(
                _encodeLiveJsonFrame(
                  const <String, Object?>{'code': -101},
                  protocolVer: 1,
                  operationCode: 8,
                ),
              )
              ..add(
                _encodeLiveJsonFrame(
                  const <String, Object?>{'cmd': 'MUST_DROP'},
                ),
              ))
            .toBytes();

        failStream.onData(badAuthThenDanmu);
        expect(failDisconnects, 1);
        expect(failReceived, isEmpty);
      },
    );

    test(
      'BiliDownloadEntryInfo.fromJson tolerates empty maps, mistyped scalars, and PHP [] nested fields',
      () {
        final empty = BiliDownloadEntryInfo.fromJson(
          const <String, dynamic>{},
          '/tmp/entry',
        );
        expect(empty.mediaType, 1);
        expect(empty.isCompleted, isFalse);
        expect(empty.title, '');
        expect(empty.bvid, '');
        expect(empty.pageData, isNull);
        expect(empty.ep, isNull);
        expect(empty.source, isNull);

        final fuzzed = BiliDownloadEntryInfo.fromJson(
          <String, dynamic>{
            'media_type': '2',
            'has_dash_audio': 1,
            'audio_only': 'true',
            'is_completed': 'bad-bool',
            'total_bytes': double.nan,
            'downloaded_bytes': '1024',
            'title': 12345,
            'type_tag': <Object?>[],
            'cover': <String, dynamic>{},
            'video_quality': '80',
            'audio_quality': 'bad',
            'prefered_video_quality': double.infinity,
            'prefered_audio_quality': <Object?>[],
            'quality_pithy_description': 999,
            'guessed_total_bytes': '2048',
            'total_time_milli': '60000',
            'danmaku_count': 'bad',
            'can_play_in_advance': 1,
            'interrupt_transform_temp_file': 'false',
            'avid': '123456',
            'bvid': 999,
            'owner_id': '77',
            'owner_name': <Object?>[],
            'page_data': <Object?>[],
            'season_id': 9001,
            'source': <Object?>[],
            'ep': 'not-a-map',
            'segments': 'not-a-list',
            'season_info': <Object?>[],
            'subtitles': 'not-a-list',
            'view_points': <String, dynamic>{},
            'volume': <Object?>[],
          },
          '/tmp/entry',
        );
        expect(fuzzed.mediaType, 2);
        expect(fuzzed.hasDashAudio, isTrue);
        expect(fuzzed.audioOnly, isFalse);
        expect(fuzzed.isCompleted, isFalse);
        expect(fuzzed.totalBytes, 0);
        expect(fuzzed.downloadedBytes, 1024);
        expect(fuzzed.title, '');
        expect(fuzzed.avid, 123456);
        expect(fuzzed.seasonId, '9001');
        expect(fuzzed.pageData, isNull);
        expect(fuzzed.source, isNull);
        expect(fuzzed.ep, isNull);
        expect(fuzzed.seasonInfo, isNull);

        // Nested sub-models also survive mistyped fields.
        final nested = BiliDownloadEntryInfo.fromJson(
          <String, dynamic>{
            'page_data': <String, dynamic>{
              'cid': '55',
              'page': '1',
              'part': 999,
              'has_alias': 1,
              'width': double.nan,
              'height': '1080',
            },
            'source': <String, dynamic>{'av_id': '11', 'cid': '22'},
            'ep': <String, dynamic>{
              'av_id': '11',
              'episode_id': '33',
              'cover': 123,
              'index': <Object?>[],
              'index_title': false,
              'show_title': 'EP1',
              'sort_index': '5',
            },
            'season_info': <String, dynamic>{
              'index': '1',
              'id': '99',
              'title': 123,
              'cover': <Object?>[],
              'mid': '88',
              'uname': 'uploader',
            },
          },
          '/tmp/entry',
        );
        expect(nested.pageData?.cid, 55);
        expect(nested.pageData?.hasAlias, isTrue);
        expect(nested.pageData?.width, 0);
        expect(nested.pageData?.height, 1080);
        expect(nested.source?.avId, 11);
        expect(nested.ep?.episodeId, 33);
        expect(nested.ep?.showTitle, 'EP1');
        expect(nested.seasonInfo?.id, 99);
        expect(nested.seasonInfo?.uname, 'uploader');
      },
    );

    test(
      'Type1 and Type2 download media models tolerate null, mistyped scalars, and PHP [] lists',
      () {
        final t1Empty = Type1.fromJson(const <String, dynamic>{});
        expect(t1Empty.segmentList, isEmpty);
        expect(t1Empty.playerCodecConfigList, isEmpty);
        expect(t1Empty.httpHeader, isEmpty);

        final t1Fuzzed = Type1.fromJson(<String, dynamic>{
          'available_period_milli': 'bad',
          'description': 123,
          'format': <Object?>[],
          'from': 99,
          'intact': 1,
          'is_downloaded': 'true',
          'is_resolved': 'bad',
          'marlin_token': <String, dynamic>{},
          'need_login': '0',
          'need_vip': true,
          'parse_timestamp_milli': double.nan,
          'player_codec_config_list': <Object?>[
            null,
            'bad',
            <String, dynamic>{'player': 123, 'use_ijk_media_codec': '1'},
          ],
          'player_error': 'bad',
          'quality': '64',
          'segment_list': <Object?>[
            null,
            42,
            <String, dynamic>{
              'backup_urls': <Object?>[1, 'https://b.example/1', null],
              'bytes': '4096',
              'duration': double.infinity,
              'md5': 123,
              'meta_url': <Object?>[],
              'order': '1',
              'url': 'https://a.example/1',
            },
          ],
          'time_length': '1000',
          'user_agent': 'TestUA',
          'referer': 'https://www.bilibili.com',
          'video_codec_id': '7',
          'video_project': 'false',
        });
        expect(t1Fuzzed.intact, isTrue);
        expect(t1Fuzzed.isDownloaded, isFalse);
        expect(t1Fuzzed.needLogin, isFalse);
        expect(t1Fuzzed.needVip, isTrue);
        expect(t1Fuzzed.quality, 64);
        expect(t1Fuzzed.playerCodecConfigList, hasLength(1));
        expect(t1Fuzzed.playerCodecConfigList.single.useIjkMediaCodec, isFalse);
        expect(t1Fuzzed.segmentList, hasLength(1));
        expect(
          t1Fuzzed.segmentList.single.backupUrls,
          <String>['https://b.example/1'],
        );
        expect(t1Fuzzed.httpHeader, <String, String>{
          'referer': 'https://www.bilibili.com',
          'user-agent': 'TestUA',
        });

        final t2Fuzzed = Type2.fromJson(<String, dynamic>{
          'duration': '120',
          'video': <Object?>[
            null,
            'bad',
            <String, dynamic>{
              'id': '80',
              'base_url': 'https://v.example/1.m4s',
              'backup_url': <Object?>[1, 'https://v.example/2.m4s', null],
              'bandwidth': double.nan,
              'codecid': '7',
              'size': '9999',
              'md5': 123,
              'no_rexcode': '1',
              'frame_rate': 60,
              'width': '1920',
              'height': '1080',
              'dash_drm_type': 'bad',
            },
          ],
          'audio': 'not-a-list',
          'user_agent': 123,
          'referer': <Object?>[],
        });
        expect(t2Fuzzed.duration, 120);
        expect(t2Fuzzed.video, hasLength(1));
        expect(t2Fuzzed.video.single.id, 80);
        expect(t2Fuzzed.video.single.noRexcode, isFalse);
        expect(
          t2Fuzzed.video.single.backupUrl,
          <String>['https://v.example/2.m4s'],
        );
        expect(t2Fuzzed.audio, isNull);
        expect(t2Fuzzed.httpHeader, isEmpty);
      },
    );
  });

  group('Wave AQ2: Scalar Parse Helpers & High-Traffic Models Fuzzing', () {
    test(
      'safeToString, nonNullOrEmptyString, parseIntOrNull, safeToInt, safeToNum, and parseDimension handle edge types safely',
      () {
        expect(safeToString('hello'), 'hello');
        expect(safeToString(''), '');
        expect(safeToString(123), isNull);
        expect(safeToString(null), isNull);
        expect(safeToString(const <Object?>[]), isNull);

        expect(nonNullOrEmptyString('ok'), 'ok');
        expect(nonNullOrEmptyString(''), isNull);
        expect(nonNullOrEmptyString(null), isNull);
        expect(nonNullOrEmptyString(123), isNull);
        expect(nonNullOrEmptyString(true), isNull);

        expect(parseIntOrNull('42'), 42);
        expect(parseIntOrNull('not-int'), isNull);
        expect(parseIntOrNull(null), isNull);

        expect(safeToInt(42), 42);
        expect(safeToInt('42'), 42);
        expect(safeToInt(42.9), 42);
        expect(safeToInt(double.nan), isNull);
        expect(safeToInt(double.infinity), isNull);
        expect(safeToInt(double.negativeInfinity), isNull);
        expect(safeToInt(true), isNull);

        expect(safeToNum(double.nan), isNull);
        expect(safeToNum(double.infinity), isNull);
        expect(safeToNum(double.negativeInfinity), isNull);
        expect(safeToNum('NaN'), isNull);
        expect(safeToNum('Infinity'), isNull);
        expect(safeToNum('42.5'), 42.5);
        expect(safeToNum(10), 10);
        expect(safeToNum(const <Object?>[]), isNull);

        expect(parseDimension(0), isNull);
        expect(parseDimension(-12), isNull);
        expect(parseDimension(double.nan), isNull);
        expect(parseDimension(double.infinity), isNull);
        expect(parseDimension('100'), isNull);
        expect(parseDimension(120), 120.0);
      },
    );

    test(
      'HotVideoItemModel, HotStat, RcmdVideoItemModel, and RcmdVideoItemAppModel tolerate malformed payloads',
      () {
        final hotEmpty = HotVideoItemModel.fromJson(const <String, dynamic>{});
        expect(hotEmpty.title, '');
        expect(hotEmpty.duration, 0);

        final hotFuzzed = HotVideoItemModel.fromJson(<String, dynamic>{
          'aid': '100',
          'cid': double.nan,
          'bvid': 123,
          'title': <Object?>[],
          'pic': 999,
          'duration': '300',
          'owner': <Object?>[],
          'stat': <String, dynamic>{
            'view': 'bad',
            'reply': '12',
            'coin': double.nan,
            'favorite': '34',
            'share': 'bad',
          },
          'dimension': <Object?>[],
          'progress': double.infinity,
          'charging_pay': <Object?>[],
          'rights': <Object?>[],
          'pgc_label': 42,
        });
        expect(hotFuzzed.aid, 100);
        expect(hotFuzzed.cid, isNull);
        expect(hotFuzzed.duration, 300);
        expect(hotFuzzed.progress, isNull);
        expect((hotFuzzed.stat as HotStat).reply, 12);
        expect((hotFuzzed.stat as HotStat).coin, isNull);

        final rcmdFuzzed = RcmdVideoItemModel.fromJson(<String, dynamic>{
          'id': '777',
          'bvid': 123,
          'cid': 'bad',
          'pic': <Object?>[],
          'title': 99,
          'duration': 'bad',
          'owner': 'not-a-map',
          'stat': <Object?>[],
          'rcmd_reason': <Object?>[],
          'is_followed': '1',
        });
        expect(rcmdFuzzed.aid, 777);
        expect(rcmdFuzzed.title, '');
        expect(rcmdFuzzed.rcmdReason, isNull);

        final rcmdAppFuzzed = RcmdVideoItemAppModel.fromJson(<String, dynamic>{
          'param': '888',
          'bvid': 123,
          'cover': <Object?>[],
          'title': false,
          'card_goto': 'av',
          'player_args': <Object?>[],
          'args': <Object?>[],
          'desc_button': <Object?>[],
          'rcmd_reason': 123,
          'three_point_v2': <Object?>[
            null,
            'bad',
            <String, dynamic>{
              'type': 'dislike',
              'reasons': <Object?>[
                null,
                'bad',
                <String, dynamic>{'id': '5', 'name': 123, 'toast': <Object?>[]},
              ],
            },
          ],
        });
        expect(rcmdAppFuzzed.aid, 888);
        expect(rcmdAppFuzzed.threePoint?.dislikeReasons, hasLength(1));
        expect(rcmdAppFuzzed.threePoint?.dislikeReasons?.single.id, 5);
      },
    );

    test(
      'UserInfoData, UserStat, AccountMyInfoData, and VideoRelation tolerate malformed scalars and PHP []',
      () {
        final userInfo = UserInfoData.fromJson(<String, dynamic>{
          'isLogin': 1,
          'mid': '12345',
          'uname': 999,
          'face': <Object?>[],
          'money': double.nan,
          'level_info': <String, dynamic>{
            'current_level': '6',
            'current_exp': '28800',
            'next_exp': '--',
          },
          'official': <Object?>[],
          'officialVerify': 'bad',
          'pendant': <Object?>[],
          'vip_label': <Object?>[],
          'wallet': <Object?>[],
          'has_shop': 'true',
          'shop_url': 123,
        });
        expect(userInfo.isLogin, isTrue);
        expect(userInfo.mid, 12345);
        expect(userInfo.uname, isNull);
        expect(userInfo.money, isNull);
        expect(userInfo.levelInfo?.currentLevel, 6);
        expect(userInfo.levelInfo?.nextExp, 28800);
        expect(userInfo.official, isNull);
        expect(userInfo.hasShop, isFalse);

        final stat = UserStat.fromJson(<String, dynamic>{
          'following': '10',
          'follower': double.nan,
          'dynamic_count': <Object?>[],
        });
        expect(stat.following, 10);
        expect(stat.follower, isNull);
        expect(stat.dynamicCount, isNull);

        final myInfo = AccountMyInfoData.fromJson(<String, dynamic>{
          'mid': '42',
          'name': 123,
          'sign': <Object?>[],
          'coins': '12.5',
          'birthday': 19900101,
          'face': <String, dynamic>{},
          'sex': 'bad',
        });
        expect(myInfo.mid, 42);
        expect(myInfo.name, isNull);
        expect(myInfo.coins, 12.5);
        expect(myInfo.sex, isNull);

        final rel = VideoRelation.fromJson(<String, dynamic>{
          'attention': 1,
          'favorite': 'true',
          'season_fav': 'bad',
          'like': 0,
          'dislike': <Object?>[],
          'coin': double.nan,
        });
        expect(rel.attention, isTrue);
        expect(rel.favorite, isFalse);
        expect(rel.seasonFav, isFalse);
        expect(rel.like, isFalse);
        expect(rel.dislike, isNull);
        expect(rel.coin, isNull);
      },
    );

    test(
      'Subtitle (null lan_doc != "null"), UgcTriple, and PgcTriple tolerate malformed payloads',
      () {
        final subNull = Subtitle.fromJson(<String, dynamic>{
          'id': '1',
          'lan': 'ai-zh',
          'type': 1,
          'lan_doc': null,
          'subtitle_url': 123,
        });
        expect(subNull.id, 1);
        expect(subNull.isAi, isTrue);
        expect(subNull.lanDoc, isNull);
        expect(subNull.lanDoc, isNot('null'));
        expect(subNull.subtitleUrl, isNull);

        final subAi = Subtitle.fromJson(<String, dynamic>{
          'id': 2,
          'lan': 'ai-zh',
          'type': 1,
          'lan_doc': '中文',
        });
        expect(subAi.lanDoc, '中文（AI）');

        final subBad = Subtitle.fromJson(<String, dynamic>{
          'id': <Object?>[],
          'lan': 42,
          'type': 'bad',
          'lan_doc': 999,
        });
        expect(subBad.id, isNull);
        expect(subBad.lan, '');
        expect(subBad.lanDoc, isNull);

        final localBad = LocalSubtitle.fromCache('not-a-list', '/tmp');
        expect(localBad, isNull);

        final ugc = UgcTriple.fromJson(<String, dynamic>{
          'like': 1,
          'coin': 'true',
          'fav': <Object?>[],
          'multiply': '2',
        });
        expect(ugc.like, isTrue);
        expect(ugc.coin, isFalse);
        expect(ugc.fav, isNull);
        expect(ugc.multiply, 2);

        final pgc = PgcTriple.fromJson(<String, dynamic>{
          'coin': double.nan,
          'coin_number': '2',
          'favorite': '1',
          'fmid': 'bad',
          'follow': <Object?>[],
          'like': 1,
          'relation': 'false',
        });
        expect(pgc.coin, isNull);
        expect(pgc.coinNumber, 2);
        expect(pgc.favorite, 1);
        expect(pgc.fmid, isNull);
        expect(pgc.relation, isFalse);
      },
    );

    test(
      'LaterItemModel, History, SpaceItem (Item), SpaceTab, and SpaceSetting tolerate malformed payloads',
      () {
        final later = LaterItemModel.fromJson(<String, dynamic>{
          'aid': '501',
          'pic': 123,
          'title': 'Episode 1',
          'pubdate': 'bad',
          'duration': '600',
          'redirect_url': <Object?>[],
          'rights': <Object?>[],
          'owner': 'not-a-map',
          'stat': <Object?>[],
          'bangumi': <Object?>[],
          'cid': '601',
          'progress': double.nan,
          'bvid': 999,
          'is_pgc': 1,
          'pgc_label': 123,
          'is_pugv': 'bad',
          'charging_pay': <Object?>[],
          'dimension': <Object?>[],
        });
        expect(later.aid, 501);
        expect(later.duration, 600);
        expect(later.progress, isNull);
        expect(later.isPgc, isTrue);
        expect(later.pgcLabel, isNull);
        expect(later.isCharging, isFalse);

        final histZeroCid = History.fromJson(<String, dynamic>{
          'oid': '100',
          'epid': 'bad',
          'bvid': 123,
          'page': '2',
          'cid': 0,
          'business': <Object?>[],
        });
        expect(histZeroCid.oid, 100);
        expect(histZeroCid.cid, isNull);
        expect(histZeroCid.bvid, isNull);

        final spaceItem = space.Item.fromJson(<String, dynamic>{
          'title': 123,
          'duration': '90',
          'is_popular': 1,
          'is_pgc': 'bad',
          'play': '1000',
          'danmaku': double.nan,
          'state': 'true',
          'bvid': <Object?>[],
          'first_cid': '321',
        });
        expect(spaceItem.title, isNull);
        expect(spaceItem.duration, 90);
        expect(spaceItem.isPopular, isTrue);
        expect(spaceItem.isPgc, isFalse);
        expect(spaceItem.play, 1000);
        expect(spaceItem.danmaku, isNull);
        expect(spaceItem.state, isFalse);
        expect(spaceItem.firstCid, 321);

        final spaceTab = SpaceTab.fromJson(<String, dynamic>{
          'archive': 1,
          'article': 'false',
          'dynamic': 'bad',
          'opus': <Object?>[],
          'shop': true,
        });
        expect(spaceTab.archive, isTrue);
        expect(spaceTab.article, isFalse);
        expect(spaceTab.dynam1c, isFalse);
        expect(spaceTab.opus, isNull);
        expect(spaceTab.shop, isTrue);

        final spaceSetting = SpaceSetting.fromJson(<String, dynamic>{
          'channel': '1',
          'fav_video': double.nan,
          'coins_video': <Object?>[],
          'likes_video': 1,
          'lesson_video': 'bad',
        });
        expect(spaceSetting.channel, 1);
        expect(spaceSetting.favVideo, isNull);
        expect(spaceSetting.coinsVideo, isNull);
        expect(spaceSetting.likesVideo, 1);
        expect(spaceSetting.lessonVideo, isNull);
      },
    );

    test(
      'ArticleContentModel (Pic, Word, Style, Common) tolerates malformed types, NaN/Inf, and invalid colors',
      () {
        final content = article.ArticleContentModel.fromJson(<String, dynamic>{
          'align': '1',
          'para_type': 'bad',
          'text': <String, dynamic>{
            'nodes': <Object?>[
              null,
              'bad',
              <String, dynamic>{
                'node_type': '1',
                'word': <String, dynamic>{
                  'words': 'Hello',
                  'font_size': double.nan,
                  'color': 12345,
                  'dark_color': '#GGGGGG',
                  'font_level': 'small',
                  'style': <String, dynamic>{
                    'bold': 1,
                    'italic': 'bad',
                    'strikethrough': <Object?>[],
                    'font_level': 99,
                  },
                },
                'link': <Object?>[],
                'rich': <Object?>[],
                'formula': <Object?>[],
              },
            ],
          },
          'pic': <String, dynamic>{
            'url': 'https://img.example/a.png',
            'width': 0,
            'height': double.nan,
            'size': double.infinity,
            'pics': <Object?>[null, 'bad'],
            'style': '2',
            'live_url': 123,
            'comment': 456,
          },
          'link_card': <String, dynamic>{
            'card': <String, dynamic>{
              'oid': 123,
              'common': <String, dynamic>{
                'cover': 123,
                'desc': <Object?>[],
                'title': 'Card Title',
                'style': '3',
                'title_prefix': false,
              },
            },
          },
          'blockquote': <Object?>[],
          'list': <Object?>[],
          'code': <Object?>[],
        });

        expect(content.align, 1);
        expect(content.paraType, isNull);
        final word = content.text?.nodes?.single.word;
        expect(word?.words, 'Hello');
        expect(word?.fontSize, isNull);
        expect(word?.color, isNull);
        expect(word?.darkColor, isNull);
        expect(word?.style?.bold, isTrue);
        expect(word?.style?.italic, isFalse);
        expect(word?.style?.strikethrough, isNull);
        expect(word?.effectiveFontSize, 13.0);

        expect(content.pic?.url, 'https://img.example/a.png');
        expect(content.pic?.width, isNull);
        expect(content.pic?.height, isNull);
        expect(content.pic?.size, isNull);
        expect(content.pic?.comment, isNull);
        expect(content.pic?.pics, isEmpty);

        expect(content.linkCard?.card?.common?.title, 'Card Title');
        expect(content.linkCard?.card?.common?.style, 3);
        expect(content.linkCard?.card?.common?.cover, isNull);
      },
    );
  });

  group('Wave AQ3 & AQ5: Real-User Interaction, Widget & UX Contracts', () {
    test(
      'PlayerGestureMixin blocks onUpdate when isPosAllowed is false but still executes onEnd',
      () {
        final recognizer = PlayerScaleGestureRecognizer();
        addTearDown(recognizer.dispose);

        recognizer.isPosAllowed = false;
        var updateCalled = false;
        var endCalled = false;

        final updateResult = recognizer.invokeCallback<int>('onUpdate', () {
          updateCalled = true;
          return 1;
        });
        final endResult = recognizer.invokeCallback<int>('onEnd', () {
          endCalled = true;
          return 2;
        });

        expect(updateResult, isNull);
        expect(updateCalled, isFalse);
        expect(endResult, 2);
        expect(endCalled, isTrue);

        // When allowed, onUpdate executes normally.
        recognizer.isPosAllowed = true;
        final allowedResult = recognizer.invokeCallback<int>('onUpdate', () {
          updateCalled = true;
          return 3;
        });
        expect(allowedResult, 3);
        expect(updateCalled, isTrue);
      },
    );

    testWidgets(
      'ChatBottomPanelContainer keeps height >= viewPadding.bottom (34) in keyboard mode when viewInsets.bottom is 0',
      (tester) async {
        final controller = ChatBottomPanelContainerController<String>(
          currentPanelType: ChatBottomPanelType.keyboard,
        );
        final focusNode = FocusNode();
        addTearDown(focusNode.dispose);

        const panelKey = ValueKey<String>('chat-bottom-panel');

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                viewInsets: EdgeInsets.zero,
                viewPadding: EdgeInsets.only(bottom: 34),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ChatBottomPanelContainer<String>(
                  key: panelKey,
                  controller: controller,
                  inputFocusNode: focusNode,
                ),
              ),
            ),
          ),
        );

        final size = tester.getSize(find.byKey(panelKey));
        expect(size.height, greaterThanOrEqualTo(34.0));
        expect(size.height, closeTo(34.0, 1e-6));

        // When the soft keyboard expands above viewPadding.bottom, use the keyboard inset height.
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                viewInsets: EdgeInsets.only(bottom: 280),
                viewPadding: EdgeInsets.only(bottom: 34),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ChatBottomPanelContainer<String>(
                  key: panelKey,
                  controller: controller,
                  inputFocusNode: focusNode,
                ),
              ),
            ),
          ),
        );

        final expandedSize = tester.getSize(find.byKey(panelKey));
        expect(expandedSize.height, closeTo(280.0, 1e-6));
      },
    );

    test(
      'MaxScreenSize enforces Android +-2 dp paired tolerance and stays safe on host test platform',
      () {
        final src = _resolveRepoFile(
          'lib/utils/max_screen_size.dart',
        ).readAsStringSync();
        expect(
          src,
          contains(
            '(w - _maxWidth!).abs() <= 2 && (h - _maxHeight!).abs() <= 2',
          ),
        );
        expect(
          src,
          contains(
            '(w - _maxHeight!).abs() <= 2 && (h - _maxWidth!).abs() <= 2',
          ),
        );
        expect(src, contains('return !(matchesNormal || matchesRotated);'));

        // Calling on non-Android/non-OHOS test host must return false cleanly.
        expect(MaxScreenSize.isWindowMode(width: 412, height: 915), isFalse);
      },
    );

    test(
      'main.dart wires _tmpPaddingVersion, checks mediaQuery.padding != EdgeInsets.zero, and delegates DisplayMode to try/catch helper',
      () {
        final src = _resolveRepoFile('lib/main.dart').readAsStringSync();

        expect(src, contains('final ValueNotifier<int> _tmpPaddingVersion'));
        expect(src, contains('_tmpPaddingVersion.value++;'));
        expect(src, contains('mediaQuery.padding != EdgeInsets.zero'));
        expect(src, contains('ValueListenableBuilder<int>('));
        expect(src, contains('valueListenable: _tmpPaddingVersion'));
        expect(src, contains('DisplayModeHelper.applySavedMode()'));

        final dmSrc = _resolveRepoFile(
          'lib/pages/setting/pages/display_mode.dart',
        ).readAsStringSync();
        final dmIdx = dmSrc.indexOf('FlutterDisplayMode.supported');
        expect(dmIdx, isNonNegative);
        final dmWindow = dmSrc.substring(dmIdx - 180, dmIdx + 540);
        expect(dmWindow, contains('try {'));
        expect(dmWindow, contains('catch (e)'));
      },
    );

    test(
      'gallery_viewer.dart guards double-close with _isClosing, applies landscape indicator padding, and loops live photos via PlaylistMode.single',
      () {
        final src = _resolveRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        ).readAsStringSync();

        expect(src, contains('bool _isClosing = false;'));
        expect(src, contains('if (!_isClosing)'));
        expect(src, contains('if (_isClosing) return;'));
        expect(src, contains('_padding!.left + 12'));
        expect(src, contains('_padding!.right + 12'));
        expect(src, contains('PlaylistMode.single'));
      },
    );

    test(
      'video_layout_v.dart, live_room_layout.dart, reply_new/view.dart, and style_settings.dart preserve AQ3/AQ5 layout and theme contracts',
      () {
        final videoLayout = _resolveRepoFile(
          'lib/pages/video/widgets/video_layout_v.dart',
        ).readAsStringSync();
        expect(videoLayout, contains('isFullScreen ? 0.0 : padding.top'));

        final liveLayout = _resolveRepoFile(
          'lib/pages/live_room/widgets/live_room_layout.dart',
        ).readAsStringSync();
        expect(
          liveLayout,
          contains('isFullScreen ? 0.0 : padding.top + kToolbarHeight'),
        );

        final replyView = _resolveRepoFile(
          'lib/pages/video/reply_new/view.dart',
        ).readAsStringSync();
        expect(replyView, contains('SingleChildScrollView('));
        expect(replyView, contains('scrollDirection: Axis.horizontal'));

        final styleSettings = _resolveRepoFile(
          'lib/pages/setting/models/style_settings.dart',
        ).readAsStringSync();
        final pureBlackIdx = styleSettings.indexOf(
          'SettingBoxKey.isPureBlackTheme',
        );
        expect(pureBlackIdx, isNonNegative);
        final pureBlackWindow = styleSettings.substring(
          pureBlackIdx,
          pureBlackIdx + 160,
        );
        expect(
          pureBlackWindow,
          contains('onChanged: (_) => Get.updateMyAppTheme(),'),
        );
      },
    );

    test(
      'pl_player/view/view.dart removes AndroidHelper.isPipMode build early return and enforces controlsLock & _gestureType == null guards',
      () {
        final src = _resolveRepoFile(
          'lib/plugin/pl_player/view/view.dart',
        ).readAsStringSync();

        final buildIdx = src.indexOf('Widget build(BuildContext context)');
        expect(buildIdx, isNonNegative);
        final buildHead = src.substring(buildIdx, buildIdx + 600);
        expect(buildHead, isNot(contains('AndroidHelper.isPipMode')));

        expect(src, contains('!plPlayerController.controlsLock.value'));
        expect(
          src,
          contains('scaleEnabled: !plPlayerController.controlsLock.value'),
        );
        expect(src, contains('if (plPlayerController.controlsLock.value) return;'));
        expect(src, contains('_gestureType == null'));
        expect(
          src,
          contains('if (_gestureType == null && _initialFocalPoint == null)'),
        );
      },
    );

    test(
      'service_locator.dart, audio_session.dart, audio_handler.dart, and cache_manager.dart preserve media and cache lifecycle contracts',
      () {
        final locator = _resolveRepoFile(
          'lib/services/service_locator.dart',
        ).readAsStringSync();
        expect(locator, contains('void notifyVideoDetailChange('));
        expect(locator, contains('void notifyVideoDetailDispose('));
        expect(locator, contains('_pendingVideoDetail'));

        final audioSession = _resolveRepoFile(
          'lib/services/audio_session.dart',
        ).readAsStringSync();
        expect(audioSession, contains('player.setVolumeCapped('));
        final setActiveIdx = audioSession.indexOf('Future<bool> setActive(');
        expect(setActiveIdx, isNonNegative);
        expect(
          audioSession.substring(setActiveIdx, setActiveIdx + 160),
          contains('_shouldResume = false;'),
        );
        final noisyIdx = audioSession.indexOf('becomingNoisyEventStream.listen');
        expect(noisyIdx, isNonNegative);
        expect(
          audioSession.substring(noisyIdx, noisyIdx + 160),
          contains('_shouldResume = false;'),
        );

        final audioHandler = _resolveRepoFile(
          'lib/services/audio_handler.dart',
        ).readAsStringSync();
        expect(
          audioHandler,
          contains('systemActions: isLive ? const {} : const {.seek},'),
        );

        final cacheMgr = _resolveRepoFile(
          'lib/utils/cache_manager.dart',
        ).readAsStringSync();
        expect(cacheMgr, contains('static Future<void>? _initFuture;'));
        expect(cacheMgr, contains('final existing = _initFuture;'));
        expect(cacheMgr, contains('return _initFuture = future;'));
      },
    );
  });

  group('Wave AQ4: Android Native Lifecycle, PiP, Foldable & Manifest Contracts', () {
    test(
      'AndroidHelper.java enforces getLiveActivity, !isPipAvailable, SecurityException catch, volatile callback, shortcut package, HostActivity, and safe static ctx',
      () {
        final src = _resolveRepoFile(
          'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
        ).readAsStringSync();

        expect(src, contains('private static Activity getLiveActivity('));
        expect(src, contains('if (!isPipAvailable'));
        expect(
          src,
          contains(
            'catch (IllegalArgumentException | IllegalStateException | SecurityException | UnsupportedOperationException ignored)',
          ),
        );
        expect(
          src,
          contains('public static volatile Runnable onConfigurationChanged;'),
        );
        expect(src, contains('.setPackage(finalContext.getPackageName())'));
        expect(src, contains('static final class HostActivity'));
        expect(src, contains('Activity activity = HostActivity.get();'));
        expect(src, contains('resolveSystemFeatures(getContext());'));
      },
    );

    test(
      'MainActivity.kt invokes AndroidHelper.ToDart.onConfigurationChanged directly without AndroidHelper.isFoldable gate',
      () {
        final src = _resolveRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/MainActivity.kt',
        ).readAsStringSync();

        final onConfigIdx = src.indexOf('override fun onConfigurationChanged(');
        expect(onConfigIdx, isNonNegative);
        final onConfigEnd = src.indexOf('}', onConfigIdx);
        expect(onConfigEnd, greaterThan(onConfigIdx));
        final onConfigBody = src.substring(onConfigIdx, onConfigEnd + 1);

        expect(
          onConfigBody,
          contains('AndroidHelper.ToDart.onConfigurationChanged?.run()'),
        );
        expect(onConfigBody, isNot(contains('AndroidHelper.isFoldable')));
      },
    );

    test(
      'AndroidManifest.xml declares MEDIA_SEARCH and MEDIA_PLAY_FROM_SEARCH inside a single <queries> block',
      () {
        final src = _resolveRepoFile(
          'android/app/src/main/AndroidManifest.xml',
        ).readAsStringSync();

        expect(src, contains('android.intent.action.MEDIA_SEARCH'));
        expect(src, contains('android.media.action.MEDIA_PLAY_FROM_SEARCH'));
        expect(RegExp(r'<queries\b').allMatches(src).length, 1);
        expect(RegExp(r'</queries>').allMatches(src).length, 1);
      },
    );
  });

  group('Wave AQ7: Real-Device HarmonyOS Native Player & Device Contracts', () {
    test(
      'mpv_session.cpp guards seek with activeSeek < 0, clears eof on ControlKind::Seek, caps VOD at 48MiB/16MiB, and keeps exact 20 mpv_* symbols',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        expect(
          src,
          contains(
            'if (s.requiresExternalAudio.load() && s.seekable && s.activeSeek < 0 && !atEof)',
          ),
        );

        final seekIdx = src.indexOf('case ControlKind::Seek:');
        expect(seekIdx, isNonNegative);
        final rateIdx = src.indexOf('case ControlKind::Rate:', seekIdx);
        expect(rateIdx, greaterThan(seekIdx));
        final seekBlock = src.substring(seekIdx, rateIdx);
        expect(seekBlock, contains('s.state.eof = false;'));

        expect(src, contains('"demuxer-max-bytes", "48MiB"'));
        expect(src, contains('"demuxer-max-back-bytes", "16MiB"'));
        expect(src, contains('preload ? "8MiB" : "48MiB"'));
        expect(src, contains('preload ? "0" : "16MiB"'));

        final symbols = RegExp(r'\b(mpv_[a-z0-9_]+)\s*\(')
            .allMatches(src)
            .map((m) => m.group(1)!)
            .toSet();
        expect(symbols.length, 20);
      },
    );

    test(
      'BiliPlayerPlugin.ets sets avAudioPendingSeek on drift seek and avoids pausing videoPlayer during pending audio seek',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        final timeUpdateIdx = src.indexOf("vp.on('timeUpdate'");
        expect(timeUpdateIdx, isNonNegative);
        final videoSizeIdx = src.indexOf("vp.on('videoSizeChange'", timeUpdateIdx);
        expect(videoSizeIdx, greaterThan(timeUpdateIdx));
        final timeUpdateBody = src.substring(timeUpdateIdx, videoSizeIdx);
        expect(timeUpdateBody, contains('session.avAudioPendingSeek = true;'));

        final audioBufIdx = src.indexOf("ap.on('bufferingUpdate'");
        expect(audioBufIdx, isNonNegative);
        final audioErrIdx = src.indexOf("ap.on('error'", audioBufIdx);
        expect(audioErrIdx, greaterThan(audioBufIdx));
        final audioBufBody = src.substring(audioBufIdx, audioErrIdx);
        expect(audioBufBody, contains('if (session.avAudioPendingSeek) return;'));
        expect(
          audioBufBody,
          contains('this.pausePlayerSafe(session, session.videoPlayer);'),
        );
      },
    );

    test(
      'BiliPlayerPlugin.ets guards onAppForeground with mpvFailedOutput, detects nativeEofRising, and tracks wasMpvAudioOnly transitions',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        final fgIdx = src.indexOf('public onAppForeground(): void');
        expect(fgIdx, isNonNegative);
        final fgBlock = src.substring(fgIdx, fgIdx + 1200);
        expect(fgBlock, contains('session.mpvFailedOutput ||'));

        expect(
          src,
          contains(
            'const nativeEofRising: boolean = state.eof && !session.mpvNativeEof;',
          ),
        );
        expect(src, contains('&& nativeEofRising)'));

        final audioModeIdx = src.indexOf("ev.kind === 'audio-mode'");
        expect(audioModeIdx, isNonNegative);
        final audioModeBlock = src.substring(audioModeIdx, audioModeIdx + 700);
        expect(audioModeBlock, contains('wasMpvAudioOnly &&'));
        expect(audioModeBlock, contains('!session.mpvAudioOnlyActive'));
      },
    );

    test(
      'BiliDevicePlugin.ets maps LANDSCAPE/LANDSCAPE_INVERTED accurately and avoids AV_VOLUME_PANEL_LEVEL_KEY echo in VolumeStreamHandler',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();

        final readOriIdx = src.indexOf('private readInitialDisplayOrientation(');
        expect(readOriIdx, isNonNegative);
        final readOriBlock = src
            .substring(readOriIdx, readOriIdx + 600)
            .replaceAll('\r\n', '\n');
        expect(
          readOriBlock,
          contains(
            "if (ori === display.Orientation.LANDSCAPE) {\n        return 'landscapeLeft';",
          ),
        );
        expect(
          readOriBlock,
          contains(
            "if (ori === display.Orientation.LANDSCAPE_INVERTED) {\n        return 'landscapeRight';",
          ),
        );

        final volClassIdx = src.indexOf('class VolumeStreamHandler');
        expect(volClassIdx, isNonNegative);
        final pluginClassIdx = src.indexOf(
          'export class BiliDevicePlugin',
          volClassIdx,
        );
        expect(pluginClassIdx, greaterThan(volClassIdx));
        final volClassBody = src.substring(volClassIdx, pluginClassIdx);
        expect(volClassBody, isNot(contains('AV_VOLUME_PANEL_LEVEL_KEY')));
      },
    );
  });
}
