import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models/search/search_esports.dart';
import 'package:PiliPlus/models/search/suggest.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:PiliPlus/models_new/search/search_trending/list.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/em.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus_wave_y2_dynamics_search_test_',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Em.regCate & Em.regTitle', () {
    test('regCate handles null, empty, plain text, and HTML tags', () {
      expect(Em.regCate(null), '');
      expect(Em.regCate(''), '');
      expect(Em.regCate('plain category'), 'plain category');
      expect(Em.regCate('<em class="keyword">foo</em> bar'), 'foo');
      expect(
        Em.regCate('prefix <em class="keyword">Game &amp; Fun</em> suffix'),
        'Game &amp; Fun',
      );
    });

    test('regTitle handles null, empty, normal HTML, and mixed entities/tags', () {
      expect(Em.regTitle(null), isEmpty);
      expect(Em.regTitle(''), isEmpty);

      expect(
        Em.regTitle('<em class="keyword">foo</em> bar'),
        const [
          (isEm: true, text: 'foo'),
          (isEm: false, text: ' bar'),
        ],
      );

      expect(
        Em.regTitle(
          'A &lt;b&gt; <em class="keyword">foo &amp; &quot;bar&quot;</em> '
          '&#x4e2d;&apos;&nbsp;<span class="kw">baz</span>!',
        ),
        const [
          (isEm: false, text: 'A <b> '),
          (isEm: true, text: 'foo & "bar"'),
          (isEm: false, text: " 中' "),
          (isEm: true, text: 'baz'),
          (isEm: false, text: '!'),
        ],
      );

      expect(
        Em.regTitle('plain &amp; simple'),
        const [(isEm: false, text: 'plain & simple')],
      );
    });
  });

  group('DurationUtils.parseDuration', () {
    test('handles null, empty, numeric int and double inputs', () {
      expect(DurationUtils.parseDuration(null), 0);
      expect(DurationUtils.parseDuration(''), 0);
      expect(DurationUtils.parseDuration(0), 0);
      expect(DurationUtils.parseDuration(125), 125);
      expect(DurationUtils.parseDuration(90.5), 90);
      expect(DurationUtils.parseDuration(const <String>[]), 0);
    });

    test('parses valid duration strings including whitespace and full-width colon', () {
      expect(DurationUtils.parseDuration('3:45'), 225);
      expect(DurationUtils.parseDuration('1:02:03'), 3723);
      expect(DurationUtils.parseDuration(' 05 : 10 '), 310);
      expect(DurationUtils.parseDuration('02：30'), 150);
      expect(DurationUtils.parseDuration('42'), 42);
    });

    test('returns 0 for malformed duration strings without throwing', () {
      expect(DurationUtils.parseDuration('--:--'), 0);
      expect(DurationUtils.parseDuration('直播中'), 0);
      expect(DurationUtils.parseDuration('abc'), 0);
      expect(DurationUtils.parseDuration('1:abc'), 0);
      expect(DurationUtils.parseDuration(':30'), 0);
    });
  });

  group('Dynamics models fromJson hardening', () {
    group('DynamicLiveModel.fromJson', () {
      test('handles empty, null, non-string, and malformed content safely', () {
        for (final input in <Map<String, dynamic>>[
          <String, dynamic>{'content': ''},
          <String, dynamic>{'content': null},
          <String, dynamic>{'content': 123},
          <String, dynamic>{'content': '{bad'},
          <String, dynamic>{'content': '[1, 2, 3]'},
        ]) {
          final model = DynamicLiveModel.fromJson(input);
          expect(model.roomId, isNull);
          expect(model.liveStatus, isNull);
          expect(model.cover, isNull);
          expect(model.areaName, isNull);
          expect(model.title, isNull);
          expect(model.watchedShow, isNull);
        }
      });

      test('handles missing, null, and non-Map live_play_info safely', () {
        for (final content in <String>[
          '{}',
          '{"live_play_info": null}',
          '{"live_play_info": []}',
          '{"live_play_info": "not_a_map"}',
        ]) {
          final model = DynamicLiveModel.fromJson(<String, dynamic>{
            'content': content,
          });
          expect(model.roomId, isNull);
          expect(model.liveStatus, isNull);
          expect(model.title, isNull);
          expect(model.watchedShow, isNull);
        }
      });

      test('parses valid full JSON and tolerates non-Map watched_show', () {
        final full = DynamicLiveModel.fromJson(<String, dynamic>{
          'content': jsonEncode(<String, dynamic>{
            'live_play_info': <String, dynamic>{
              'room_id': 22637261,
              'live_status': 1,
              'cover': 'https://example.com/live.jpg',
              'area_name': '单机游戏',
              'title': 'Live Stream Title',
              'watched_show': <String, dynamic>{'text_large': '1.2万人看过'},
            },
          }),
        });
        expect(full.roomId, 22637261);
        expect(full.liveStatus, 1);
        expect(full.cover, 'https://example.com/live.jpg');
        expect(full.areaName, '单机游戏');
        expect(full.title, 'Live Stream Title');
        expect(full.watchedShow?.textLarge, '1.2万人看过');

        final badWatched = DynamicLiveModel.fromJson(<String, dynamic>{
          'content': jsonEncode(<String, dynamic>{
            'live_play_info': <String, dynamic>{
              'room_id': '999',
              'live_status': '0',
              'title': 'No Watched Map',
              'watched_show': <dynamic>[],
            },
          }),
        });
        expect(badWatched.roomId, 999);
        expect(badWatched.liveStatus, 0);
        expect(badWatched.title, 'No Watched Map');
        expect(badWatched.watchedShow, isNull);
      });
    });

    group('LiveRcmd.fromJson', () {
      test('handles empty, malformed, and non-Map content', () {
        expect(LiveRcmd.fromJson(<String, dynamic>{'content': ''}).content, isNull);
        expect(LiveRcmd.fromJson(<String, dynamic>{'content': null}).content, isNull);
        expect(LiveRcmd.fromJson(<String, dynamic>{'content': 42}).content, isNull);
        expect(
          LiveRcmd.fromJson(<String, dynamic>{'content': <dynamic>[]}).content,
          isNull,
        );
        expect(
          LiveRcmd.fromJson(<String, dynamic>{'content': '{bad'}).content,
          isNull,
        );
        expect(
          LiveRcmd.fromJson(<String, dynamic>{'content': '[1, 2]'}).content,
          isNull,
        );

        final nonMapPlayInfo = LiveRcmd.fromJson(<String, dynamic>{
          'content': '{"live_play_info": []}',
        });
        expect(nonMapPlayInfo.content, isNotNull);
        expect(nonMapPlayInfo.content!.livePlayInfo, isNull);
      });

      test('parses valid JSON payload', () {
        final model = LiveRcmd.fromJson(<String, dynamic>{
          'content': jsonEncode(<String, dynamic>{
            'live_play_info': <String, dynamic>{
              'room_id': 777,
              'live_status': 1,
              'title': 'Rcmd Live',
              'cover': 'https://example.com/rcmd.jpg',
              'area_name': '虚拟主播',
              'watched_show': <String, dynamic>{'text_large': '500人看过'},
            },
          }),
        });
        final info = model.content?.livePlayInfo;
        expect(info, isNotNull);
        expect(info!.roomId, 777);
        expect(info.liveStatus, 1);
        expect(info.title, 'Rcmd Live');
        expect(info.cover, 'https://example.com/rcmd.jpg');
        expect(info.areaName, '虚拟主播');
        expect(info.watchedShow?.textLarge, '500人看过');
      });
    });

    group('DynamicArchiveModel.fromJson', () {
      test('does not produce literal "null" when bvid is missing and epid is null', () {
        final missingBoth = DynamicArchiveModel.fromJson(<String, dynamic>{
          'title': 'No bvid or epid',
        });
        expect(missingBoth.bvid, isNot('null'));
        expect(missingBoth.bvid, ' ');
        expect(missingBoth.epid, isNull);

        final explicitNulls = DynamicArchiveModel.fromJson(<String, dynamic>{
          'bvid': null,
          'epid': null,
        });
        expect(explicitNulls.bvid, isNot('null'));
        expect(explicitNulls.bvid, ' ');

        final withEpid = DynamicArchiveModel.fromJson(<String, dynamic>{
          'epid': 12345,
        });
        expect(withEpid.bvid, '12345');
        expect(withEpid.epid, 12345);

        final withBvid = DynamicArchiveModel.fromJson(<String, dynamic>{
          'bvid': 'BV1xx411c7mD',
          'epid': 12345,
        });
        expect(withBvid.bvid, 'BV1xx411c7mD');
      });
    });

    group('DynamicsDataModel.fromJson', () {
      test('skips stray non-Map entries in items list', () {
        final data = DynamicsDataModel.fromJson(<String, dynamic>{
          'has_more': true,
          'offset': 'off_1',
          'total': '3',
          'items': <dynamic>[
            123,
            null,
            'bad',
            <dynamic>['nested'],
            <String, dynamic>{
              'id_str': '9001',
              'type': 'DYNAMIC_TYPE_WORD',
              'visible': true,
              'modules': <String, dynamic>{},
            },
          ],
        });

        expect(data.hasMore, isTrue);
        expect(data.offset, 'off_1');
        expect(data.total, 3);
        expect(data.items, hasLength(1));
        expect(data.items!.first.idStr, '9001');
        expect(data.loadNext, isNull);
      });

      test('sets loadNext when all items are non-Map entries', () {
        final data = DynamicsDataModel.fromJson(<String, dynamic>{
          'has_more': true,
          'items': <dynamic>[123, null, 'bad'],
        });

        expect(data.items, isEmpty);
        expect(data.loadNext, isTrue);
      });
    });

    group('ItemModulesModel.fromOpusJson', () {
      test('ignores non-Map entries and non-Map module_content / module_extend', () {
        final modules = ItemModulesModel.fromOpusJson(<dynamic>[
          null,
          123,
          'bad',
          <dynamic>[],
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_TOP',
            'module_top': <dynamic>[],
          },
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_TITLE',
            'module_title': 'not_a_map',
          },
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_AUTHOR',
            'module_author': 42,
          },
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_CONTENT',
            'module_content': <dynamic>[],
          },
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_EXTEND',
            'module_extend': 'not_a_map',
          },
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_STAT',
            'module_stat': null,
          },
        ]);

        expect(modules.moduleTop, isNull);
        expect(modules.moduleTag, isNull);
        expect(modules.moduleAuthor, isNull);
        expect(modules.moduleContent, isNull);
        expect(modules.moduleExtend, isNull);
        expect(modules.moduleStat, isNull);
      });

      test('filters non-Map items inside valid module_content and module_extend', () {
        final modules = ItemModulesModel.fromOpusJson(<dynamic>[
          'ignored',
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_CONTENT',
            'module_content': <String, dynamic>{
              'paragraphs': <dynamic>[
                null,
                'bad',
                <String, dynamic>{'para_type': 1, 'align': 0},
              ],
            },
          },
          <String, dynamic>{
            'module_type': 'MODULE_TYPE_EXTEND',
            'module_extend': <String, dynamic>{
              'items': <dynamic>[
                123,
                null,
                <String, dynamic>{'text': 'TopicTag'},
              ],
            },
          },
        ]);

        expect(modules.moduleContent, hasLength(1));
        expect(modules.moduleContent!.first.paraType, 1);
        expect(modules.moduleExtend, hasLength(1));
        expect(modules.moduleExtend!.first.text, 'TopicTag');
      });
    });

    group('ModuleAuthorModel.fromJson', () {
      test('handles non-Map icon_badge without throwing and parses valid badge', () {
        final listBadge = ModuleAuthorModel.fromJson(<String, dynamic>{
          'mid': 1001,
          'name': 'Author',
          'icon_badge': <dynamic>[],
        });
        expect(listBadge.badgeText, isNull);

        final strBadge = ModuleAuthorModel.fromJson(<String, dynamic>{
          'icon_badge': 'invalid',
        });
        expect(strBadge.badgeText, isNull);

        final validBadge = ModuleAuthorModel.fromJson(<String, dynamic>{
          'icon_badge': <String, dynamic>{'text': 'UP主'},
        });
        expect(validBadge.badgeText, 'UP主');

        final emptyBadge = ModuleAuthorModel.fromJson(<String, dynamic>{
          'icon_badge': <String, dynamic>{'text': ''},
        });
        expect(emptyBadge.badgeText, isNull);
      });
    });
  });

  group('Search & Topic models fromJson hardening', () {
    group('SearchVideoData.fromSearchAll & SearchVideoItemModel.fromJson', () {
      test('skips non-Map entries in result and nested item data', () {
        final data = SearchVideoData.fromSearchAll(<String, dynamic>{
          'numResults': 10,
          'result': <dynamic>[
            null,
            123,
            'stray',
            <dynamic>[],
            <String, dynamic>{
              'result_type': 'video',
              'data': <dynamic>[
                null,
                'bad',
                42,
                <String, dynamic>{
                  'id': 1,
                  'aid': 101,
                  'bvid': 'BV1test',
                  'title': null,
                  'duration': '--:--',
                  'mid': 55,
                  'author': 'Tester',
                },
                <String, dynamic>{
                  'id': 2,
                  'aid': 102,
                  'bvid': 'BV2test',
                  'title': '<em class="keyword">Dart</em> Video',
                  'duration': 42,
                  'mid': 56,
                  'author': 'Tester2',
                },
              ],
            },
            <String, dynamic>{
              'result_type': 'bili_user',
              'data': <dynamic>[
                null,
                'bad',
                <String, dynamic>{
                  'mid': 200,
                  'uname': 'UserA',
                  'official_verify': <dynamic>[],
                  'res': <dynamic>[
                    null,
                    99,
                    <String, dynamic>{
                      'aid': 301,
                      'title': 'User Video',
                      'duration': '1:30',
                    },
                  ],
                },
              ],
            },
            <String, dynamic>{
              'result_type': 'media_bangumi',
              'data': <dynamic>[
                null,
                'bad',
                <String, dynamic>{
                  'media_id': 500,
                  'title': '<em class="keyword">Anime</em>',
                },
              ],
            },
            <String, dynamic>{
              'result_type': 'activity',
              'data': <dynamic>[
                null,
                'bad',
                <String, dynamic>{
                  'id': 700,
                  'title': 'Live Event',
                  'url': '${HttpString.liveUrl}/12345',
                },
              ],
            },
            <String, dynamic>{
              'result_type': 'esports',
              'data': <dynamic>[
                null,
                'bad',
                <String, dynamic>{'contest': null},
              ],
            },
          ],
        });

        expect(data.numResults, 10);
        expect(data.list, hasLength(2));

        final firstVideo = data.list![0];
        expect(firstVideo.titleList, isEmpty);
        expect(firstVideo.title, '');
        expect(firstVideo.duration, 0);

        final secondVideo = data.list![1];
        expect(secondVideo.title, 'Dart Video');
        expect(secondVideo.titleList, const [
          (isEm: true, text: 'Dart'),
          (isEm: false, text: ' Video'),
        ]);
        expect(secondVideo.duration, 42);

        expect(data.searchUser, hasLength(1));
        expect(data.searchUser!.first.uname, 'UserA');
        expect(data.searchUser!.first.officialVerify, isNull);
        expect(data.searchUser!.first.res, hasLength(1));
        expect(data.searchUser!.first.res!.first.duration, 90);

        expect(data.searchMedia, hasLength(1));
        expect(data.searchMedia!.first.mediaId, 500);

        expect(data.searchActivity, hasLength(1));
        expect(data.searchActivity!.first.id, 700);

        expect(data.searchEsports, isNotNull);
        expect(data.searchEsports!.contest, isEmpty);
      });

      test('SearchVideoItemModel directly handles null title, malformed and numeric duration', () {
        final itemMalformed = SearchVideoItemModel.fromJson(<String, dynamic>{
          'title': null,
          'duration': '--:--',
        });
        expect(itemMalformed.title, '');
        expect(itemMalformed.titleList, isEmpty);
        expect(itemMalformed.duration, 0);

        final itemNumeric = SearchVideoItemModel.fromJson(<String, dynamic>{
          'title': 'Numeric Duration',
          'duration': 42,
        });
        expect(itemNumeric.title, 'Numeric Duration');
        expect(itemNumeric.duration, 42);
      });
    });

    group('SearchUserData.fromJson & SearchUser.fromJson', () {
      test('handles official_verify as non-Map and non-Map list elements', () {
        final userData = SearchUserData.fromJson(<String, dynamic>{
          'numResults': 2,
          'result': <dynamic>[
            null,
            123,
            'bad',
            <String, dynamic>{
              'mid': 11,
              'uname': 'NoVerify',
              'official_verify': <dynamic>[],
            },
            <String, dynamic>{
              'mid': 12,
              'uname': 'Verified',
              'official_verify': <String, dynamic>{
                'type': 0,
                'desc': '知名UP主',
              },
            },
          ],
        });

        expect(userData.numResults, 2);
        expect(userData.list, hasLength(2));
        expect(userData.list![0].officialVerify, isNull);
        expect(userData.list![1].officialVerify?.type, 0);
        expect(userData.list![1].officialVerify?.desc, '知名UP主');

        final searchUser = SearchUser.fromJson(<String, dynamic>{
          'mid': 88,
          'uname': 'Creator',
          'official_verify': <dynamic>[],
          'res': <dynamic>[
            null,
            'bad',
            123,
            <String, dynamic>{
              'aid': 999,
              'title': 'Clip',
              'duration': '2:05',
            },
          ],
        });

        expect(searchUser.mid, 88);
        expect(searchUser.officialVerify, isNull);
        expect(searchUser.res, hasLength(1));
        expect(searchUser.res!.first.aid, 999);
        expect(searchUser.res!.first.duration, 125);
      });
    });

    group('SearchEsports.fromJson', () {
      test('handles null contest and skips non-Map contest elements', () {
        final empty = SearchEsports.fromJson(<String, dynamic>{
          'contest': null,
        });
        expect(empty.contest, isEmpty);

        final mixed = SearchEsports.fromJson(<String, dynamic>{
          'contest': <dynamic>[
            null,
            123,
            'bad',
            <dynamic>[],
            <String, dynamic>{
              'ID': 42,
              'gameStage': 'Finals',
              'homeScore': 3,
              'awayScore': 1,
              'homeTeam': <String, dynamic>{'title': 'Team A'},
              'awayTeam': <String, dynamic>{'title': 'Team B'},
            },
          ],
        });

        expect(mixed.contest, hasLength(1));
        expect(mixed.contest.first.id, 42);
        expect(mixed.contest.first.gameStage, 'Finals');
        expect(mixed.contest.first.homeTeam?.title, 'Team A');
        expect(mixed.contest.first.awayTeam?.title, 'Team B');
      });
    });

    group('SearchSuggestItem.fromJson & SearchSuggestModel.fromJson', () {
      test('falls back from null name to term, handles both null, and skips non-Map tags', () {
        final fallback = SearchSuggestItem.fromJson(<String, dynamic>{
          'name': null,
          'term': 'fallback',
        });
        expect(fallback.term, 'fallback');
        expect(fallback.textRich, 'fallback');

        final bothNull = SearchSuggestItem.fromJson(<String, dynamic>{
          'name': null,
          'term': null,
        });
        expect(bothNull.term, isNull);
        expect(bothNull.textRich, '');

        final model = SearchSuggestModel.fromJson(<String, dynamic>{
          'tag': <dynamic>[
            null,
            123,
            'bad',
            <dynamic>[],
            <String, dynamic>{'name': null, 'term': 'fallback'},
            <String, dynamic>{'name': '<em>rich</em>', 'term': 'plain'},
          ],
        });

        expect(model.tag, hasLength(2));
        expect(model.tag![0].textRich, 'fallback');
        expect(model.tag![1].textRich, '<em>rich</em>');
        expect(model.tag![1].term, 'plain');
      });
    });

    group('SearchTrendingItemModel.fromJson', () {
      test('handles null keyword and null show_name safely', () {
        final bothNull = SearchTrendingItemModel.fromJson(<String, dynamic>{
          'keyword': null,
          'show_name': null,
        });
        expect(bothNull.keyword, '');
        expect(bothNull.showName, '');

        final showNameFallback = SearchTrendingItemModel.fromJson(
          <String, dynamic>{
            'keyword': 'flutter',
            'show_name': null,
          },
        );
        expect(showNameFallback.keyword, 'flutter');
        expect(showNameFallback.showName, 'flutter');

        final keywordNull = SearchTrendingItemModel.fromJson(<String, dynamic>{
          'keyword': null,
          'show_name': 'Display Only',
          'recommend_reason': '热·推荐',
        });
        expect(keywordNull.keyword, '');
        expect(keywordNull.showName, 'Display Only');
        expect(keywordNull.recommendReason, '热 推荐');
      });
    });

    group('TopicItem.fromJson', () {
      test('parses string id, null id, and null name safely', () {
        final stringId = TopicItem.fromJson(<String, dynamic>{
          'id': '42',
          'name': 'Dart Topic',
          'view': '100',
          'discuss': '20',
          'fav': '5',
          'like': '15',
        });
        expect(stringId.id, 42);
        expect(stringId.name, 'Dart Topic');
        expect(stringId.view, 100);
        expect(stringId.discuss, 20);
        expect(stringId.fav, 5);
        expect(stringId.like, 15);

        final nullFields = TopicItem.fromJson(<String, dynamic>{
          'id': null,
          'name': null,
        });
        expect(nullFields.id, 0);
        expect(nullFields.name, '');
        expect(nullFields.view, 0);
        expect(nullFields.discuss, 0);
        expect(nullFields.fav, 0);
        expect(nullFields.like, 0);
      });
    });
  });
}
