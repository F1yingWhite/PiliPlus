import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_list.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('1. RcmdVideoItemAppModel.fromJson (lib/models/home/rcmd/result.dart)', () {
    test('handles non-av card with null/malformed nested fields safely', () {
      final model = RcmdVideoItemAppModel.fromJson(<String, dynamic>{
        'card_goto': 'bangumi',
        'bvid': null,
        'player_args': <dynamic>[],
        'param': 'not-a-num',
        'title': null,
        'args': <dynamic>[],
        'desc_button': <dynamic>[],
        'rcmd_reason': <dynamic>['not-a-string'],
        'three_point_v2': <dynamic>[
          null,
          123,
          <String, dynamic>{
            'title': 'x',
            'reasons': <dynamic>[null],
          },
          <String, dynamic>{
            'type': 'dislike',
            'reasons': <dynamic>[
              null,
              'bad',
              <String, dynamic>{'id': '7', 'name': '不感兴趣', 'toast': '已屏蔽'},
            ],
          },
          <String, dynamic>{
            'type': 'feedback',
            'reasons': 'not-a-list',
          },
        ],
      });

      expect(model.goto, 'bangumi');
      expect(model.param, isNull);
      expect(model.aid, isNull);
      expect(model.bvid, isNull);
      expect(model.cid, isNull);
      expect(model.duration, 0);
      expect(model.title, '');
      expect(model.owner.name, '');
      expect(model.owner.mid, 0);
      expect(model.rcmdReason, isNull);
      expect(model.threePoint, isNotNull);
      expect(model.threePoint!.feedbacks, isNull);
      expect(model.threePoint!.dislikeReasons, hasLength(1));
      expect(model.threePoint!.dislikeReasons!.first.id, 7);
      expect(model.threePoint!.dislikeReasons!.first.name, '不感兴趣');
      expect(model.threePoint!.dislikeReasons!.first.toast, '已屏蔽');
    });

    test('ignores non-List three_point_v2', () {
      final model = RcmdVideoItemAppModel.fromJson(<String, dynamic>{
        'card_goto': 'ad_web_s',
        'three_point_v2': 'not-a-list',
      });

      expect(model.threePoint, isNull);
    });

    test('auto-derives bvid from valid int or string aid / param', () {
      const testAid = 170001;
      final expectedBvid = IdUtils.av2bv(testAid);

      final fromIntAid = RcmdVideoItemAppModel.fromJson(<String, dynamic>{
        'card_goto': 'av',
        'bvid': null,
        'player_args': <String, dynamic>{
          'aid': testAid,
          'cid': '999',
          'duration': '180',
        },
        'param': '170001',
        'title': 'Int Aid Video',
        'args': <String, dynamic>{
          'up_name': 'TestUP',
          'up_id': '42',
        },
      });
      expect(fromIntAid.aid, testAid);
      expect(fromIntAid.param, testAid);
      expect(fromIntAid.bvid, expectedBvid);
      expect(fromIntAid.cid, 999);
      expect(fromIntAid.duration, 180);
      expect(fromIntAid.owner.name, 'TestUP');
      expect(fromIntAid.owner.mid, 42);

      final fromStringAid = RcmdVideoItemAppModel.fromJson(<String, dynamic>{
        'card_goto': 'av',
        'bvid': null,
        'player_args': <String, dynamic>{
          'aid': '$testAid',
        },
        'param': 'invalid',
      });
      expect(fromStringAid.aid, testAid);
      expect(fromStringAid.param, isNull);
      expect(fromStringAid.bvid, expectedBvid);

      final fromParamFallback = RcmdVideoItemAppModel.fromJson(<String, dynamic>{
        'card_goto': 'av',
        'bvid': null,
        'player_args': null,
        'param': '$testAid',
      });
      expect(fromParamFallback.aid, testAid);
      expect(fromParamFallback.bvid, expectedBvid);
    });
  });

  group('2. PlayUrlModel / Dash / VideoItem / AudioItem (lib/models/video/play/url.dart)', () {
    test('parses integral minBufferTime cleanly as double', () {
      final dash = Dash.fromJson(<String, dynamic>{
        'duration': '300',
        'minBufferTime': 2,
      }, null);

      expect(dash.duration, 300);
      expect(dash.minBufferTime, isA<double>());
      expect(dash.minBufferTime, 2.0);
    });

    test('handles malformed top-level PlayUrlModel fields safely', () {
      final playUrl = PlayUrlModel.fromJson(<String, dynamic>{
        'dash': <dynamic>[],
        'volume': <dynamic>[],
        'language': <dynamic>[],
        'durl': 'not-a-list',
        'accept_description': 'not-a-list',
        'clip_info_list': 'not-a-list',
        'accept_quality': <dynamic>[80, 64.0, null, 'bad'],
        'support_formats': <dynamic>[
          null,
          'bad',
          <String, dynamic>{
            'quality': 80,
            'new_description': '1080P 高清',
            'display_desc': '1080P',
          },
        ],
        'last_play_time': '12345',
        'last_play_cid': '67890',
      });

      expect(playUrl.dash, isNull);
      expect(playUrl.volume, isNull);
      expect(playUrl.language, isNull);
      expect(playUrl.durl, isNull);
      expect(playUrl.acceptDesc, isNull);
      expect(playUrl.clipInfoList, isNull);
      expect(playUrl.acceptQuality, <int>[80, 64]);
      expect(playUrl.supportFormats, hasLength(1));
      expect(playUrl.supportFormats!.single.quality, 80);
      expect(playUrl.lastPlayTime, 12345);
      expect(playUrl.lastPlayCid, 67890);
    });

    test('handles malformed Dash flac/dolby/video/audio fields safely', () {
      final playUrl = PlayUrlModel.fromJson(<String, dynamic>{
        'support_formats': <dynamic>[null, 'bad'],
        'dash': <String, dynamic>{
          'minBufferTime': 2,
          'flac': <dynamic>[],
          'dolby': <dynamic>[],
          'video': <dynamic>[
            null,
            'bad',
            <String, dynamic>{
              'id': '80',
              'segmentBase': <dynamic>[],
            },
          ],
          'audio': <dynamic>[
            null,
            123,
            <String, dynamic>{'id': null},
          ],
        },
      });

      expect(playUrl.supportFormats, isEmpty);
      expect(playUrl.dash, isNotNull);
      expect(playUrl.dash!.minBufferTime, 2.0);
      expect(playUrl.dash!.video, hasLength(1));
      expect(playUrl.dash!.video!.single.id, 80);
      expect(playUrl.dash!.video!.single.quality, VideoQuality.high1080);
      expect(playUrl.dash!.video!.single.segmentBase, isNull);
      expect(playUrl.dash!.audio, hasLength(1));
      expect(playUrl.dash!.audio!.single.id, 0);
      expect(playUrl.dash!.audio!.single.quality, '0');
    });

    test('parses valid flac/dolby/audio streams and returns null audio when empty', () {
      final withAudio = Dash.fromJson(<String, dynamic>{
        'flac': <String, dynamic>{
          'audio': <String, dynamic>{'id': 30251},
        },
        'dolby': <String, dynamic>{
          'audio': <dynamic>[
            null,
            <String, dynamic>{'id': '30250'},
          ],
        },
        'audio': <dynamic>[
          <String, dynamic>{'id': 30280},
        ],
      }, null);

      expect(withAudio.audio, hasLength(3));
      expect(withAudio.audio!.map((e) => e.id).toList(), <int>[
        30251,
        30250,
        30280,
      ]);

      final emptyAudio = Dash.fromJson(<String, dynamic>{
        'flac': <dynamic>[],
        'dolby': <dynamic>[],
        'audio': <dynamic>[],
      }, null);
      expect(emptyAudio.audio, isNull);
    });

    test('VideoItem.fromJson and AudioItem.fromJson handle string/null ids directly', () {
      final video = VideoItem.fromJson(<String, dynamic>{'id': '80'}, null);
      expect(video.id, 80);
      expect(video.quality, VideoQuality.high1080);

      final audio = AudioItem.fromJson(<String, dynamic>{'id': null});
      expect(audio.id, 0);
      expect(audio.quality, '0');

      expect(Volume.fromCache(<dynamic>[]), isNull);
      final lang = Language.fromJson(<String, dynamic>{
        'support': true,
        'items': <dynamic>[
          null,
          'bad',
          <String, dynamic>{'lang': 'zh-CN', 'title': '中文'},
        ],
      });
      expect(lang.items, hasLength(1));
      expect(lang.items!.single.lang, 'zh-CN');
    });
  });

  group('3. RcmdVideoItemModel.fromJson (lib/models/model_rec_video_item.dart)', () {
    test('handles null title, string/null duration, and non-Map nested fields', () {
      final withStringDuration = RcmdVideoItemModel.fromJson(<String, dynamic>{
        'id': '12345',
        'cid': '678',
        'title': null,
        'duration': '120',
        'pubdate': '1700000000',
        'owner': <dynamic>[],
        'stat': null,
        'rcmd_reason': <dynamic>[],
      });

      expect(withStringDuration.aid, 12345);
      expect(withStringDuration.cid, 678);
      expect(withStringDuration.title, '');
      expect(withStringDuration.duration, 120);
      expect(withStringDuration.pubdate, 1700000000);
      expect(withStringDuration.owner, isA<Owner>());
      expect(withStringDuration.owner.mid, isNull);
      expect(withStringDuration.owner.name, isNull);
      expect(withStringDuration.stat, isA<Stat>());
      expect(withStringDuration.stat.view, isNull);
      expect(withStringDuration.rcmdReason, isNull);

      final withNullDuration = RcmdVideoItemModel.fromJson(<String, dynamic>{
        'title': null,
        'duration': null,
        'owner': <dynamic>[],
        'stat': null,
        'rcmd_reason': <dynamic>[],
      });
      expect(withNullDuration.title, '');
      expect(withNullDuration.duration, 0);
      expect(withNullDuration.rcmdReason, isNull);
    });

    test('parses valid rcmd_reason map and is_followed flag', () {
      final model = RcmdVideoItemModel.fromJson(<String, dynamic>{
        'title': 'Valid',
        'duration': 95,
        'owner': <String, dynamic>{'mid': '100', 'name': 'Author'},
        'stat': <String, dynamic>{'view': 1000, 'like': 50, 'danmaku': 12},
        'is_followed': 1,
        'rcmd_reason': <String, dynamic>{'content': '10万点赞'},
      });

      expect(model.title, 'Valid');
      expect(model.duration, 95);
      expect(model.owner.mid, 100);
      expect(model.owner.name, 'Author');
      expect(model.stat.view, 1000);
      expect(model.isFollowed, isTrue);
      expect(model.rcmdReason, '10万点赞');
    });
  });

  group('4. HotVideoItemModel.fromJson (lib/models/model_hot_video_item.dart)', () {
    test('handles null/non-Map nested fields safely', () {
      final model = HotVideoItemModel.fromJson(<String, dynamic>{
        'aid': '9001',
        'cid': '9002',
        'title': null,
        'duration': null,
        'owner': null,
        'stat': <dynamic>[],
        'dimension': <dynamic>[],
        'charging_pay': <dynamic>[],
        'rights': <dynamic>[],
        'pgc_label': '纪录片',
      });

      expect(model.aid, 9001);
      expect(model.cid, 9002);
      expect(model.title, '');
      expect(model.duration, 0);
      expect(model.owner, isA<Owner>());
      expect(model.owner.mid, isNull);
      expect(model.stat, isA<HotStat>());
      expect(model.stat.view, isNull);
      expect(model.dimension, isNull);
      expect(model.badge, '纪录片');
    });

    test('sets charging_pay and rights cooperation badges accurately', () {
      final charging = HotVideoItemModel.fromJson(<String, dynamic>{
        'title': 'Charging',
        'duration': '60',
        'charging_pay': <String, dynamic>{'level': 1},
        'rights': <String, dynamic>{'is_cooperation': 1},
      });
      expect(charging.duration, 60);
      expect(charging.badge, '充电专属');

      final coop = HotVideoItemModel.fromJson(<String, dynamic>{
        'title': 'Coop',
        'charging_pay': <dynamic>[],
        'rights': <String, dynamic>{'is_cooperation': 1},
      });
      expect(coop.badge, '合作');
    });
  });

  group('5. Subtitle & LocalSubtitle (lib/models_new/video/video_play_info/subtitle.dart)', () {
    test('Subtitle.fromJson defaults missing, null, or non-String lan to empty string', () {
      final missingLan = Subtitle.fromJson(<String, dynamic>{
        'id': 1,
        'lan_doc': '未知',
      });
      expect(missingLan.lan, '');

      final nullLan = Subtitle.fromJson(<String, dynamic>{
        'id': 2,
        'lan': null,
        'lan_doc': '未知',
      });
      expect(nullLan.lan, '');

      final intLan = Subtitle.fromJson(<String, dynamic>{
        'id': 3,
        'lan': 123,
        'type': 1,
        'lan_doc': 'AI字幕',
      });
      expect(intLan.lan, '');
      expect(intLan.isAi, isTrue);
      expect(intLan.lanDoc, 'AI字幕（AI）');
    });

    test('LocalSubtitle.fromCache handles non-List inputs and filters non-Map elements', () {
      expect(LocalSubtitle.fromCache(null, '/entry'), isNull);
      expect(LocalSubtitle.fromCache('not-a-list', '/entry'), isNull);
      expect(LocalSubtitle.fromCache(123, '/entry'), isNull);
      expect(LocalSubtitle.fromCache(<String, dynamic>{}, '/entry'), isNull);

      final result = LocalSubtitle.fromCache(<dynamic>[
        null,
        123,
        'bad',
        <dynamic>[],
        <String, dynamic>{'id': 1, 'lan': null, 'lan_doc': 'MissingLan'},
        <String, dynamic>{'id': 2, 'lan': 'en-US', 'type': 1, 'lan_doc': 'EN'},
        <String, dynamic>{'id': 3, 'lan': 'zh-CN', 'type': 0, 'lan_doc': '中文'},
      ], '/entry');

      expect(result, isNotNull);
      expect(result, hasLength(3));
      // zh-CN is sorted first by Subtitle.compareTo
      expect(result!.first.lan, 'zh-CN');
      expect(result.first.isAi, isFalse);
      expect(result.any((e) => e.id == 1 && e.lan == ''), isTrue);
      expect(result.any((e) => e.id == 2 && e.lan == 'en-US' && e.isAi), isTrue);
    });
  });

  group('6. PgcInfoModel.fromJson & findEpisode (lib/models_new/pgc/pgc_info_model/result.dart)', () {
    test('findEpisode does not throw when a section has episodes: null', () {
      final model = PgcInfoModel.fromJson(<String, dynamic>{
        'episodes': <dynamic>[],
        'section': <dynamic>[
          <String, dynamic>{'title': 'Empty PV Section', 'episodes': null},
          <String, dynamic>{
            'title': 'Extras',
            'episodes': <dynamic>[
              <String, dynamic>{'ep_id': 1001, 'title': 'SP1'},
            ],
          },
        ],
      });

      final found = model.findEpisode(1001);
      expect(found.$1?.epId, 1001);
      expect(found.$2, 1);

      final fallbackMissing = model.findEpisode(9999);
      expect(fallbackMissing, const (null, null));

      final fallbackNullEpId = model.findEpisode();
      expect(fallbackNullEpId, const (null, 0));
    });

    test('handles non-Map nested fields and malformed list entries safely', () {
      final model = PgcInfoModel.fromJson(<String, dynamic>{
        'media_id': '100',
        'season_id': '200',
        'type': '1',
        'new_ep': <dynamic>[],
        'stat': <dynamic>[],
        'up_info': <dynamic>[],
        'publish': <dynamic>[],
        'rating': <dynamic>[],
        'user_status': <dynamic>[],
        'brief': <dynamic>[],
        'areas': <dynamic>[null, 123],
        'episodes': <dynamic>[null, 'bad'],
        'cooperators': <dynamic>[null, 456],
        'section': <dynamic>[
          null,
          'bad',
          <String, dynamic>{'title': 'Null Episodes', 'episodes': null},
        ],
        'seasons': <dynamic>[
          null,
          'bad',
          <String, dynamic>{'season_id': 200, 'season_title': 'Season 1'},
        ],
      });

      expect(model.mediaId, 100);
      expect(model.seasonId, 200);
      expect(model.type, 1);
      expect(model.newEp, isNull);
      expect(model.stat, isNull);
      expect(model.upInfo, isNull);
      expect(model.publish, isNull);
      expect(model.rating, isNull);
      expect(model.userStatus, isNull);
      expect(model.brief, isNull);
      expect(model.areas, isEmpty);
      expect(model.episodes, isEmpty);
      expect(model.cooperators, isEmpty);
      expect(model.sections, hasLength(1));
      expect(model.sections!.single.episodes, isNull);
      expect(model.seasons, hasLength(1));
      expect(model.seasons!.single.seasonId, 200);
      expect(model.seasons!.single.seasonTitle, 'Season 1');
    });
  });

  group('7. LiveIndexData.fromJson (lib/models_new/live/live_feed_index/data.dart)', () {
    setUp(() {
      GlobalData().blackMids = <int>{};
    });

    test('handles malformed card_list entries safely without throwing', () {
      final data = LiveIndexData.fromJson(<String, dynamic>{
        'has_more': '1',
        'card_list': <dynamic>[
          null,
          123,
          <String, dynamic>{'card_data': <dynamic>[]},
          <String, dynamic>{
            'card_data': <String, dynamic>{'small_card_v1': <dynamic>[]},
          },
        ],
      });

      expect(data.cardList, isNull);
      expect(data.followItem, isNull);
      expect(data.areaItem, same(LiveCardList.kAreaEntrance));
      expect(data.hasMore, 1);
    });

    test('parses valid small_card_v1 entries, handles null nested data, and filters blackMids', () {
      GlobalData().blackMids = <int>{777};

      final data = LiveIndexData.fromJson(<String, dynamic>{
        'has_more': 0,
        'card_list': <dynamic>[
          null,
          123,
          <String, dynamic>{
            'card_type': 'small_card_v1',
            'card_data': null,
          },
          <String, dynamic>{
            'card_type': 'small_card_v1',
            'card_data': <String, dynamic>{'small_card_v1': null},
          },
          <String, dynamic>{
            'card_type': 'small_card_v1',
            'card_data': <String, dynamic>{
              'small_card_v1': <String, dynamic>{'uid': 777, 'title': 'Blocked'},
            },
          },
          <String, dynamic>{
            'card_type': 'small_card_v1',
            'card_data': <String, dynamic>{
              'small_card_v1': <String, dynamic>{'uid': 888, 'title': 'Allowed'},
            },
          },
        ],
      });

      expect(data.hasMore, 0);
      expect(data.cardList, hasLength(3));
      expect(data.cardList![0].cardData, isNull);
      expect(data.cardList![1].cardData?.smallCardV1, isNull);
      expect(data.cardList![2].cardData?.smallCardV1?.uid, 888);
      expect(data.cardList![2].cardData?.smallCardV1?.title, 'Allowed');
    });
  });
}
