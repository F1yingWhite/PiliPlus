import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/article/article_view/data.dart';
import 'package:PiliPlus/models_new/article/article_view/ops.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/models_new/member/search_archive/list.dart';
import 'package:PiliPlus/models_new/member/season_web/archive.dart';
import 'package:PiliPlus/models_new/member_guard/data.dart';
import 'package:PiliPlus/models_new/member_guard/guard_top_list.dart';
import 'package:PiliPlus/models_new/msg/msg_sys/data.dart';
import 'package:PiliPlus/models_new/space/space/card.dart';
import 'package:PiliPlus/models_new/space/space/data.dart';
import 'package:PiliPlus/models_new/space/space/pr_info.dart';
import 'package:PiliPlus/models_new/space/space/top.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/models_new/space/space_opus/cover.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/ugc_season.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ColorScheme, Positioned, Widget;

VideoProgressIndicator? _findProgressIndicator(List<Widget> widgets) {
  for (final widget in widgets) {
    if (widget is Positioned && widget.child is VideoProgressIndicator) {
      return widget.child as VideoProgressIndicator;
    }
  }
  return null;
}

void main() {
  const colorScheme = ColorScheme.light();

  group('1. later/list.dart & history/list.dart', () {
    test('LaterItemModel.progressIndicator avoids NaN/Infinity/Null crashes', () {
      final zeroDuration = LaterItemModel(progress: 30, duration: 0);
      final zeroWidgets = zeroDuration.progressIndicator(colorScheme).toList();
      expect(zeroWidgets, hasLength(1));
      expect(zeroWidgets.single, isA<PBadge>());
      expect(_findProgressIndicator(zeroWidgets), isNull);

      final nullDuration = LaterItemModel(progress: 30, duration: null);
      final nullWidgets = nullDuration.progressIndicator(colorScheme).toList();
      expect(nullWidgets, hasLength(1));
      expect(nullWidgets.single, isA<PBadge>());
      expect(_findProgressIndicator(nullWidgets), isNull);

      final finishedZeroDuration = LaterItemModel(progress: -1, duration: 0);
      final finishedZeroWidgets = finishedZeroDuration
          .progressIndicator(colorScheme)
          .toList();
      expect(finishedZeroWidgets, hasLength(2));
      expect((finishedZeroWidgets.first as PBadge).text, '已看完');
      final finishedZeroBar = _findProgressIndicator(finishedZeroWidgets);
      expect(finishedZeroBar, isNotNull);
      expect(finishedZeroBar!.progress, 1.0);
      expect(finishedZeroBar.progress.isFinite, isTrue);

      final finishedNullDuration = LaterItemModel(progress: -1, duration: null);
      final finishedNullWidgets = finishedNullDuration
          .progressIndicator(colorScheme)
          .toList();
      expect(finishedNullWidgets, hasLength(2));
      final finishedNullBar = _findProgressIndicator(finishedNullWidgets);
      expect(finishedNullBar, isNotNull);
      expect(finishedNullBar!.progress, 1.0);

      final normal = LaterItemModel(progress: 30, duration: 100);
      final normalBar = _findProgressIndicator(
        normal.progressIndicator(colorScheme).toList(),
      );
      expect(normalBar, isNotNull);
      expect(normalBar!.progress, closeTo(0.3, 1e-9));

      final overflow = LaterItemModel(progress: 250, duration: 100);
      final overflowBar = _findProgressIndicator(
        overflow.progressIndicator(colorScheme).toList(),
      );
      expect(overflowBar, isNotNull);
      expect(overflowBar!.progress, 1.0);
    });

    test('LaterItemModel.fromJson handles title: null and PHP-style [] maps', () {
      final item = LaterItemModel.fromJson(<String, dynamic>{
        'aid': 1001,
        'title': null,
        'bangumi': <dynamic>[],
        'season': <dynamic>[],
        'rights': <dynamic>[],
        'owner': <dynamic>[],
        'stat': <dynamic>[],
        'dimension': <dynamic>[],
        'charging_pay': <dynamic>[],
        'pgc_label': '',
      });

      expect(item.aid, 1001);
      expect(item.title, isNull);
      expect(item.subtitle, isNull);
      expect(item.bangumi, isNull);
      expect(item.rights, isNull);
      expect(item.owner, isNull);
      expect(item.stat, isNull);
      expect(item.dimension, isNull);
      expect(item.isCharging, isFalse);
      expect(item.pgcLabel, isNull);

      final bangumiNullTitle = LaterItemModel.fromJson(<String, dynamic>{
        'title': null,
        'bangumi': <String, dynamic>{
          'ep_id': 77,
          'season': <String, dynamic>{'title': 'SeasonTitle'},
        },
      });
      expect(bangumiNullTitle.bangumi, isNotNull);
      expect(bangumiNullTitle.subtitle, isNull);

      final bangumiWithTitle = LaterItemModel.fromJson(<String, dynamic>{
        'title': 'SeasonTitle Episode 1',
        'bangumi': <String, dynamic>{
          'ep_id': 78,
          'season': <String, dynamic>{'title': 'SeasonTitle'},
        },
      });
      expect(bangumiWithTitle.subtitle, 'Episode 1');

      final bangumiNoSeasonTitle = LaterItemModel.fromJson(<String, dynamic>{
        'title': 'Standalone Episode',
        'bangumi': <String, dynamic>{
          'ep_id': 79,
          'season': <String, dynamic>{'title': null},
        },
      });
      expect(bangumiNoSeasonTitle.subtitle, 'Standalone Episode');
    });

    test('HistoryItemModel.progressIndicator avoids NaN/Infinity/Null crashes', () {
      final zeroDuration = HistoryItemModel(
        history: History(),
        progress: 45,
        duration: 0,
      );
      final zeroWidgets = zeroDuration.progressIndicator(colorScheme).toList();
      expect(zeroWidgets, hasLength(1));
      expect(zeroWidgets.single, isA<PBadge>());
      expect(_findProgressIndicator(zeroWidgets), isNull);

      final nullDuration = HistoryItemModel(
        history: History(),
        progress: 45,
        duration: null,
      );
      final nullWidgets = nullDuration.progressIndicator(colorScheme).toList();
      expect(nullWidgets, hasLength(1));
      expect(nullWidgets.single, isA<PBadge>());
      expect(_findProgressIndicator(nullWidgets), isNull);

      final finishedZeroDuration = HistoryItemModel(
        history: History(),
        progress: -1,
        duration: 0,
      );
      final finishedZeroWidgets = finishedZeroDuration
          .progressIndicator(colorScheme)
          .toList();
      expect(finishedZeroWidgets, hasLength(2));
      expect((finishedZeroWidgets.first as PBadge).text, '已看完');
      final finishedZeroBar = _findProgressIndicator(finishedZeroWidgets);
      expect(finishedZeroBar, isNotNull);
      expect(finishedZeroBar!.progress, 1.0);
      expect(finishedZeroBar.progress.isFinite, isTrue);

      final finishedNullDuration = HistoryItemModel(
        history: History(),
        progress: -1,
        duration: null,
      );
      final finishedNullBar = _findProgressIndicator(
        finishedNullDuration.progressIndicator(colorScheme).toList(),
      );
      expect(finishedNullBar, isNotNull);
      expect(finishedNullBar!.progress, 1.0);

      final normal = HistoryItemModel(
        history: History(),
        progress: 50,
        duration: 100,
      );
      final normalBar = _findProgressIndicator(
        normal.progressIndicator(colorScheme).toList(),
      );
      expect(normalBar, isNotNull);
      expect(normalBar!.progress, closeTo(0.5, 1e-9));
    });

    test('HistoryItemModel.fromJson falls back cleanly when history is [] or null', () {
      final fromList = HistoryItemModel.fromJson(<String, dynamic>{
        'title': 'Item',
        'history': <dynamic>[],
        'progress': 10,
        'duration': 0,
      });
      expect(fromList.title, 'Item');
      expect(fromList.history, isA<History>());
      expect(fromList.hasDuration, isFalse);

      final fromNull = HistoryItemModel.fromJson(<String, dynamic>{
        'history': null,
      });
      expect(fromNull.history, isA<History>());
    });
  });

  group('2. space/space_opus/cover.dart & video/video_detail/dimension.dart', () {
    test('Cover.fromJson guards against zero/negative/null dimensions', () {
      final zeroZero = Cover.fromJson(<String, dynamic>{
        'url': 'https://example.com/a.jpg',
        'width': 0,
        'height': 0,
      });
      expect(zeroZero.ratio, 1.0);
      expect(zeroZero.ratio.isNaN, isFalse);
      expect(zeroZero.ratio.isInfinite, isFalse);

      final zeroWidth = Cover.fromJson(<String, dynamic>{
        'width': 0,
        'height': 200,
      });
      expect(zeroWidth.ratio, 1.0);

      final zeroHeight = Cover.fromJson(<String, dynamic>{
        'width': 200,
        'height': 0,
      });
      expect(zeroHeight.ratio, 1.0);

      final negative = Cover.fromJson(<String, dynamic>{
        'width': -100,
        'height': 200,
      });
      expect(negative.ratio, 1.0);

      final missing = Cover.fromJson(const <String, dynamic>{});
      expect(missing.ratio, 1.0);

      final clampedHigh = Cover.fromJson(<String, dynamic>{
        'width': 100,
        'height': 1000,
      });
      expect(clampedHigh.ratio, 2.7);

      final clampedLow = Cover.fromJson(<String, dynamic>{
        'width': 1000,
        'height': 100,
      });
      expect(clampedLow.ratio, 0.68);
    });

    test('Dimension.fromJson returns null and calcLayoutInfo falls back for non-positive dims', () {
      expect(
        Dimension.fromJson(<String, dynamic>{'width': 0, 'height': 0}),
        isNull,
      );
      expect(
        Dimension.fromJson(<String, dynamic>{'width': 0, 'height': 1080}),
        isNull,
      );
      expect(
        Dimension.fromJson(<String, dynamic>{'width': 1920, 'height': 0}),
        isNull,
      );
      expect(
        Dimension.fromJson(<String, dynamic>{'width': -1920, 'height': 1080}),
        isNull,
      );
      expect(
        Dimension.fromJson(const <String, dynamic>{}),
        isNull,
      );
      expect(
        Dimension.fromJson(<String, dynamic>{'width': 'bad', 'height': 1080}),
        isNull,
      );

      for (final info in [
        Dimension.calcLayoutInfo(0, 0),
        Dimension.calcLayoutInfo(0, 1080),
        Dimension.calcLayoutInfo(1920, 0),
        Dimension.calcLayoutInfo(-10, 100),
        Dimension(width: 0, height: 0).layoutInfo,
      ]) {
        expect(info, Dimension.kVideoLayoutInfo);
        expect(info.isVertical, isFalse);
        expect(info.verticalLayout, isFalse);
        expect(info.ratio, Style.aspectRatio16x9);
        expect(info.ratio.isNaN, isFalse);
        expect(info.ratio.isInfinite, isFalse);
      }

      final rotated = Dimension.fromJson(<String, dynamic>{
        'width': 1920,
        'height': 1080,
        'rotate': 1,
      });
      expect(rotated, isNotNull);
      expect(rotated!.width, 1080);
      expect(rotated.height, 1920);
      expect(rotated.layoutInfo.isVertical, isTrue);
      expect(rotated.layoutInfo.verticalLayout, isTrue);
    });
  });

  group('3. space/space/top.dart & space/space/pr_info.dart', () {
    test('Top & TopImage handle cover: null, item: [], height: 0 safely', () {
      final top = Top.fromJson(<String, dynamic>{
        'result': <dynamic>[
          null,
          'not-a-map',
          123,
          <String, dynamic>{
            'cover': null,
            'item': <dynamic>[],
            'title': <dynamic>[],
          },
          <String, dynamic>{
            'cover': 'https://example.com/top.jpg',
            'item': <String, dynamic>{
              'image': <String, dynamic>{
                'location': '0-100-200',
                'height': 0,
              },
            },
          },
          <String, dynamic>{
            'cover': 'https://example.com/anim.jpg',
            'item': <String, dynamic>{
              'animation': <String, dynamic>{
                'location': '0-100-200',
                'height': -50,
              },
            },
          },
          <String, dynamic>{
            'cover': 'https://example.com/valid.jpg',
            'item': <String, dynamic>{
              'image': <String, dynamic>{
                'default_image': 'https://example.com/default.jpg',
                'location': '0-100-200',
                'height': 400,
              },
            },
            'title': <String, dynamic>{
              'title': 'Header',
              'sub_title': 'Sub',
              'sub_title_color_format': <dynamic>[],
            },
          },
        ],
      });

      expect(top.imgUrls, hasLength(4));

      final emptyImg = top.imgUrls![0];
      expect(emptyImg.fullCover, '');
      expect(emptyImg.header, '');
      expect(emptyImg.dy, 0.0);
      expect(emptyImg.title, isNull);

      final zeroHeightImg = top.imgUrls![1];
      expect(zeroHeightImg.dy, 0.0);
      expect(zeroHeightImg.dy.isNaN, isFalse);
      expect(zeroHeightImg.dy.isInfinite, isFalse);

      final negativeHeightImg = top.imgUrls![2];
      expect(negativeHeightImg.dy, 0.0);
      expect(negativeHeightImg.dy.isFinite, isTrue);

      final validImg = top.imgUrls![3];
      expect(validImg.header, 'https://example.com/default.jpg');
      expect(validImg.dy, closeTo(-0.25, 1e-9));
      expect(validImg.title?.title, 'Header');
      expect(validImg.title?.subTitleColorFormat, isNull);
    });

    test('SpacePrInfo has safe color defaults when content is null or empty', () {
      final nullContent = SpacePrInfo.fromJson(const <String, dynamic>{});
      expect(nullContent.content, isNull);
      expect(nullContent.textColor, '#999999');
      expect(nullContent.bgColor, '#e7e7e7');
      expect(nullContent.textColorNight, '#727272');
      expect(nullContent.bgColorNight, '#2A2A2A');

      final emptyContent = SpacePrInfo.fromJson(<String, dynamic>{
        'content': '',
      });
      expect(emptyContent.content, '');
      expect(emptyContent.textColor, '#999999');
      expect(emptyContent.bgColor, '#e7e7e7');
      expect(emptyContent.textColorNight, '#727272');
      expect(emptyContent.bgColorNight, '#2A2A2A');

      final withContent = SpacePrInfo.fromJson(<String, dynamic>{
        'content': 'Announcement',
        'text_color': '#112233',
        'bg_color': null,
      });
      expect(withContent.content, 'Announcement');
      expect(withContent.textColor, '#112233');
      expect(withContent.bgColor, '#e7e7e7');
      expect(withContent.textColorNight, '#727272');
      expect(withContent.bgColorNight, '#2A2A2A');
    });
  });

  group('4. space/space/card.dart, space/space/data.dart, space_archive/item.dart', () {
    test('SpaceCard.fromJson handles PHP [] nested objects and non-Map space_tag entries', () {
      final card = SpaceCard.fromJson(<String, dynamic>{
        'mid': '12345',
        'name': 'Tester',
        'level_info': <dynamic>[],
        'pendant': <dynamic>[],
        'official_verify': <dynamic>[],
        'vip': <dynamic>[],
        'likes': <dynamic>[],
        'achieve': <dynamic>[],
        'relation': <dynamic>[],
        'live_fans_wearing': <dynamic>[],
        'pr_info': <dynamic>[],
        'followings_followed_upper': <dynamic>[],
        'space_tag': <dynamic>[
          null,
          42,
          'invalid',
          <String, dynamic>{'type': 'location', 'title': 'IP属地：北京'},
          <String, dynamic>{'type': 'other', 'title': 'ignored'},
        ],
      });

      expect(card.mid, '12345');
      expect(card.levelInfo, isNull);
      expect(card.pendant, isNull);
      expect(card.officialVerify, isNull);
      expect(card.vip, isNull);
      expect(card.likes, isNull);
      expect(card.achieve, isNull);
      expect(card.relation, isNull);
      expect(card.liveFansWearing, isNull);
      expect(card.prInfo, isNull);
      expect(card.followingsFollowedUpper, isNull);
      expect(card.spaceTag, hasLength(1));
      expect(card.spaceTag!.single.type, 'location');
      expect(card.spaceTag!.single.title, 'IP属地：北京');
    });

    test('SpaceData.fromJson handles PHP [] nested objects and non-Map tab2/reservation entries', () {
      final data = SpaceData.fromJson(<String, dynamic>{
        'setting': <dynamic>[],
        'tab': <dynamic>[],
        'card': <dynamic>[],
        'images': <dynamic>[],
        'live': <dynamic>[],
        'elec': <dynamic>[],
        'archive': <dynamic>[],
        'series': <dynamic>[],
        'article': <dynamic>[],
        'season': <dynamic>[],
        'coin_archive': <dynamic>[],
        'like_archive': <dynamic>[],
        'audios': <dynamic>[],
        'favourite2': <dynamic>[],
        'comic': <dynamic>[],
        'ugc_season': <dynamic>[],
        'cheese': <dynamic>[],
        'guard': <dynamic>[],
        'tab2': <dynamic>[
          null,
          123,
          'bad',
          <String, dynamic>{'title': '主页', 'param': 'home'},
        ],
        'reservation_card_list': <dynamic>[null, 'bad'],
      });

      expect(data.setting, isNull);
      expect(data.tab, isNull);
      expect(data.card, isNull);
      expect(data.images, isNull);
      expect(data.live, isNull);
      expect(data.elec, isNull);
      expect(data.archive, isNull);
      expect(data.series, isNull);
      expect(data.article, isNull);
      expect(data.season, isNull);
      expect(data.coinArchive, isNull);
      expect(data.likeArchive, isNull);
      expect(data.audios, isNull);
      expect(data.favourite2, isNull);
      expect(data.comic, isNull);
      expect(data.ugcSeason, isNull);
      expect(data.cheese, isNull);
      expect(data.guard, isNull);
      expect(data.hasItem, isFalse);
      expect(data.tab2, hasLength(1));
      expect(data.tab2!.single.title, '主页');
      expect(data.reservationCardList, isEmpty);
    });

    test('SpaceArchiveItem.fromJson handles title: null, [] nested maps, and non-Map badges', () {
      final item = SpaceArchiveItem.fromJson(<String, dynamic>{
        'title': null,
        'duration': null,
        'badges': <dynamic>[
          null,
          'bad',
          <String, dynamic>{'text': '充电专属'},
        ],
        'history': <dynamic>[],
        'season': <dynamic>[],
      });

      expect(item.title, '');
      expect(item.duration, -1);
      expect(item.history, isNull);
      expect(item.season, isNull);
      expect(item.badges, hasLength(1));
      expect(item.badges!.single.text, '充电专属');
    });
  });

  group('5. member_guard, member/search_archive, member/season_web', () {
    test('MemberGuardData & GuardItem handle missing fields and malformed guard_top_list', () {
      final empty = MemberGuardData.fromJson(const <String, dynamic>{});
      expect(empty.guardTopList, isEmpty);
      expect(empty.hasMore, isNull);

      final wrongType = MemberGuardData.fromJson(<String, dynamic>{
        'guard_top_list': 'not-a-list',
      });
      expect(wrongType.guardTopList, isEmpty);

      final mixed = MemberGuardData.fromJson(<String, dynamic>{
        'guard_top_list': <dynamic>[
          null,
          123,
          'bad',
          const <String, dynamic>{},
          <String, dynamic>{
            'uid': 42,
            'username': 'Captain',
            'face': 'https://example.com/face.png',
            'guard_level': 3,
          },
        ],
        'has_more': 1,
      });

      expect(mixed.hasMore, 1);
      expect(mixed.guardTopList, hasLength(2));
      expect(mixed.guardTopList[0].uid, 0);
      expect(mixed.guardTopList[0].username, '');
      expect(mixed.guardTopList[0].face, '');
      expect(mixed.guardTopList[0].guardLevel, 0);
      expect(mixed.guardTopList[1].uid, 42);
      expect(mixed.guardTopList[1].username, 'Captain');
      expect(mixed.guardTopList[1].guardLevel, 3);

      final guardDefaults = GuardItem.fromJson(const <String, dynamic>{});
      expect(guardDefaults.uid, 0);
      expect(guardDefaults.username, '');
      expect(guardDefaults.face, '');
      expect(guardDefaults.guardLevel, 0);
    });

    test('SearchArchiveList.fromJson handles tlist: [] and malformed lists safely', () {
      final withListTlist = SearchArchiveList.fromJson(<String, dynamic>{
        'tlist': <dynamic>[],
        'vlist': <dynamic>[null, 'bad'],
        'slist': <dynamic>[null, 99],
      });
      expect(withListTlist.vlist, isEmpty);
      expect(withListTlist.tags, isEmpty);

      final withNonMap196 = SearchArchiveList.fromJson(<String, dynamic>{
        'tlist': <String, dynamic>{'196': <dynamic>[]},
      });
      expect(withNonMap196.tags, isNull);

      final withValid196 = SearchArchiveList.fromJson(<String, dynamic>{
        'tlist': <String, dynamic>{
          '196': <String, dynamic>{'tid': 196, 'name': '合集', 'count': 5},
        },
      });
      expect(withValid196.tags, hasLength(1));
      expect(withValid196.tags!.single.tid, 196);
      expect(withValid196.tags!.single.name, '合集');
    });

    test('SeasonArchive.fromJson handles stat: [] and title: null safely', () {
      final archive = SeasonArchive.fromJson(<String, dynamic>{
        'aid': 9001,
        'title': null,
        'duration': null,
        'stat': <dynamic>[],
      });

      expect(archive.aid, 9001);
      expect(archive.title, '');
      expect(archive.duration, -1);
      expect(archive.stat.view, isNull);
      expect(archive.stat.danmu, isNull);
      expect(archive.owner.name, '');
    });
  });

  group('6. video/video_detail/data.dart', () {
    test('VideoDetailData.seasonInfo handles partial ugcSeason / owner safely', () {
      expect(VideoDetailData().seasonInfo(0), isNull);

      final missingSeasonId = VideoDetailData(
        ugcSeason: UgcSeason(title: 'S'),
        owner: Owner(mid: 100, name: 'UP'),
      );
      expect(missingSeasonId.seasonInfo(0), isNull);

      final missingOwner = VideoDetailData(
        ugcSeason: UgcSeason(id: 10, title: 'S'),
      );
      expect(missingOwner.seasonInfo(0), isNull);

      final missingOwnerMid = VideoDetailData(
        ugcSeason: UgcSeason(id: 10),
        owner: Owner(name: 'UP'),
      );
      expect(missingOwnerMid.seasonInfo(0), isNull);

      final partialDefaults = VideoDetailData(
        ugcSeason: UgcSeason(id: 10, title: null, cover: null),
        owner: Owner(mid: 200, name: null),
      );
      final info = partialDefaults.seasonInfo(3);
      expect(info, isNotNull);
      expect(info!.index, 3);
      expect(info.id, 10);
      expect(info.title, '');
      expect(info.cover, '');
      expect(info.mid, 200);
      expect(info.uname, '');
    });

    test('VideoDetailData.fromJson handles PHP [] nested maps and non-Map list items', () {
      final detail = VideoDetailData.fromJson(<String, dynamic>{
        'bvid': 'BV1xx411c7mD',
        'rights': <dynamic>[],
        'stat': <dynamic>[],
        'owner': <dynamic>[],
        'dimension': <dynamic>[],
        'argue_info': <dynamic>[],
        'ugc_season': <dynamic>[],
        'desc_v2': <dynamic>[null, 'bad'],
        'pages': <dynamic>[null, 123],
        'staff': <dynamic>[null, 'bad'],
        'redirect_url': '',
      });

      expect(detail.bvid, 'BV1xx411c7mD');
      expect(detail.rights, isNull);
      expect(detail.stat, isNull);
      expect(detail.owner, isNull);
      expect(detail.dimension, isNull);
      expect(detail.argueInfo, isNull);
      expect(detail.ugcSeason, isNull);
      expect(detail.descV2, isEmpty);
      expect(detail.pages, isEmpty);
      expect(detail.staff, isEmpty);
      expect(detail.redirectUrl, isNull);
    });
  });

  group('7. article/article_view/ops.dart & data.dart', () {
    test('InsertCard & ArticleOps handle numeric int id and [] nested maps', () {
      final cardFromInt = InsertCard.fromJson(<String, dynamic>{
        'id': 123456,
        'status': 1,
        'width': 320,
        'height': 180,
      });
      expect(cardFromInt.id, '123456');
      expect(cardFromInt.status, '1');
      expect(cardFromInt.width, 320.0);
      expect(cardFromInt.height, 180.0);

      final cardEmptyId = InsertCard.fromJson(<String, dynamic>{'id': ''});
      expect(cardEmptyId.id, isNull);

      final opsListAttr = ArticleOps.fromJson(<String, dynamic>{
        'insert': <String, dynamic>{
          'video-card': <String, dynamic>{'id': 98765},
        },
        'attributes': <dynamic>[],
      });
      expect(opsListAttr.attributes, isNull);
      expect(opsListAttr.insert, isA<Insert>());
      expect((opsListAttr.insert as Insert).card?.id, '98765');

      final opsNonMapCard = ArticleOps.fromJson(<String, dynamic>{
        'insert': <String, dynamic>{
          'video-card': <dynamic>[],
        },
      });
      expect(opsNonMapCard.insert, isA<Insert>());
      expect((opsNonMapCard.insert as Insert).card, isNull);

      final opsRawMap = ArticleOps.fromJson(<String, dynamic>{
        'insert': <dynamic, dynamic>{
          'article-card': <String, dynamic>{'id': 55},
        },
      });
      expect((opsRawMap.insert as Insert).card?.id, '55');
    });

    test('ArticleViewData.fromJson handles [] nested maps and non-Map ops entries', () {
      final article = ArticleViewData.fromJson(<String, dynamic>{
        'id': 10,
        'author': <dynamic>[],
        'opus': <dynamic>[],
        'ops': <dynamic>[
          null,
          'bad',
          <String, dynamic>{
            'insert': <String, dynamic>{
              'live-card': <String, dynamic>{'id': 777},
            },
            'attributes': <dynamic>[],
          },
        ],
      });

      expect(article.id, 10);
      expect(article.author, isNull);
      expect(article.opus, isNull);
      expect(article.ops, hasLength(1));
      expect((article.ops!.single.insert as Insert).card?.id, '777');
    });
  });

  group('8. download/bili_download_entry_info.dart & bili_download_media_file_info.dart', () {
    test('BiliDownloadEntryInfo and sub-models handle minimal {} JSON with safe defaults', () {
      final entry = BiliDownloadEntryInfo.fromJson(
        const <String, dynamic>{},
        '/tmp/entry',
      );
      expect(entry.mediaType, 1);
      expect(entry.hasDashAudio, isFalse);
      expect(entry.audioOnly, isFalse);
      expect(entry.isCompleted, isFalse);
      expect(entry.totalBytes, 0);
      expect(entry.downloadedBytes, 0);
      expect(entry.title, '');
      expect(entry.cover, '');
      expect(entry.preferedVideoQuality, 0);
      expect(entry.qualityPithyDescription, '');
      expect(entry.guessedTotalBytes, 0);
      expect(entry.totalTimeMilli, 0);
      expect(entry.danmakuCount, 0);
      expect(entry.avid, 0);
      expect(entry.bvid, '');
      expect(entry.cid, 0);
      expect(entry.sortKey, 0);
      expect(entry.pageData, isNull);
      expect(entry.source, isNull);
      expect(entry.ep, isNull);
      expect(entry.seasonInfo, isNull);

      final entryWithLists = BiliDownloadEntryInfo.fromJson(<String, dynamic>{
        'season_id': 4321,
        'page_data': <dynamic>[],
        'source': <dynamic>[],
        'ep': <dynamic>[],
        'season_info': <dynamic>[],
      }, '/tmp/entry');
      expect(entryWithLists.seasonId, '4321');
      expect(entryWithLists.pageData, isNull);
      expect(entryWithLists.source, isNull);
      expect(entryWithLists.ep, isNull);
      expect(entryWithLists.seasonInfo, isNull);

      final seasonInfo = SeasonInfo.fromJson(const <String, dynamic>{});
      expect(seasonInfo.index, 0);
      expect(seasonInfo.id, 0);
      expect(seasonInfo.title, '');
      expect(seasonInfo.cover, '');
      expect(seasonInfo.mid, 0);
      expect(seasonInfo.uname, '');

      final pageInfo = PageInfo.fromJson(const <String, dynamic>{});
      expect(pageInfo.cid, 0);
      expect(pageInfo.page, 0);
      expect(pageInfo.hasAlias, isFalse);
      expect(pageInfo.tid, 0);
      expect(pageInfo.width, 0);
      expect(pageInfo.height, 0);
      expect(pageInfo.rotate, 0);

      final sourceInfo = SourceInfo.fromJson(const <String, dynamic>{});
      expect(sourceInfo.avId, 0);
      expect(sourceInfo.cid, 0);

      final epInfo = EpInfo.fromJson(const <String, dynamic>{});
      expect(epInfo.avId, 0);
      expect(epInfo.page, 0);
      expect(epInfo.danmaku, 0);
      expect(epInfo.cover, '');
      expect(epInfo.episodeId, 0);
      expect(epInfo.index, '');
      expect(epInfo.indexTitle, '');
      expect(epInfo.from, '');
      expect(epInfo.seasonType, 0);
      expect(epInfo.width, 0);
      expect(epInfo.height, 0);
      expect(epInfo.rotate, 0);
      expect(epInfo.link, '');
      expect(epInfo.bvid, '');
      expect(epInfo.sortIndex, 0);
    });

    test('Type1/Type2 download media models handle minimal {} and malformed lists safely', () {
      final type1 = Type1.fromJson(const <String, dynamic>{});
      expect(type1.availablePeriodMilli, 0);
      expect(type1.description, '');
      expect(type1.format, '');
      expect(type1.intact, isFalse);
      expect(type1.isDownloaded, isFalse);
      expect(type1.isResolved, isFalse);
      expect(type1.marlinToken, '');
      expect(type1.needLogin, isFalse);
      expect(type1.needVip, isFalse);
      expect(type1.parseTimestampMilli, 0);
      expect(type1.playerCodecConfigList, isEmpty);
      expect(type1.playerError, 0);
      expect(type1.quality, 0);
      expect(type1.segmentList, isEmpty);
      expect(type1.timeLength, 0);
      expect(type1.videoCodecId, 0);
      expect(type1.videoProject, isFalse);

      final type1Mixed = Type1.fromJson(<String, dynamic>{
        'player_codec_config_list': <dynamic>[null, 'bad', const <String, dynamic>{}],
        'segment_list': <dynamic>[
          null,
          123,
          <String, dynamic>{
            'backup_urls': <dynamic>[null, 42, 'https://backup.example.com'],
          },
        ],
      });
      expect(type1Mixed.playerCodecConfigList, hasLength(1));
      expect(type1Mixed.playerCodecConfigList.single.player, '');
      expect(type1Mixed.playerCodecConfigList.single.useIjkMediaCodec, isFalse);
      expect(type1Mixed.segmentList, hasLength(1));
      expect(
        type1Mixed.segmentList.single.backupUrls,
        ['https://backup.example.com'],
      );
      expect(type1Mixed.segmentList.single.bytes, 0);
      expect(type1Mixed.segmentList.single.url, '');

      final type1SegEmpty = Type1Segment.fromJson(const <String, dynamic>{});
      expect(type1SegEmpty.backupUrls, isEmpty);
      expect(type1SegEmpty.bytes, 0);
      expect(type1SegEmpty.duration, 0);
      expect(type1SegEmpty.md5, '');
      expect(type1SegEmpty.metaUrl, '');
      expect(type1SegEmpty.order, 0);
      expect(type1SegEmpty.url, '');

      final type2 = Type2.fromJson(const <String, dynamic>{});
      expect(type2.duration, 0);
      expect(type2.video, isEmpty);
      expect(type2.audio, isNull);

      final type2Mixed = Type2.fromJson(<String, dynamic>{
        'video': <dynamic>[null, 'bad', const <String, dynamic>{}],
        'audio': <dynamic>[null, const <String, dynamic>{}],
      });
      expect(type2Mixed.video, hasLength(1));
      expect(type2Mixed.audio, hasLength(1));

      final file = Type2File.fromJson(const <String, dynamic>{});
      expect(file.id, 0);
      expect(file.baseUrl, '');
      expect(file.backupUrl, isNull);
      expect(file.bandwidth, 0);
      expect(file.codecid, 0);
      expect(file.size, 0);
      expect(file.md5, '');
      expect(file.noRexcode, isFalse);
      expect(file.frameRate, '');
      expect(file.width, 1);
      expect(file.height, 1);
      expect(file.dashDrmType, 0);
    });
  });

  group('9. msg/msg_sys/data.dart', () {
    test('MsgSysItem.fromJson handles JSON array or non-String web field safely', () {
      final arrayContent = MsgSysItem.fromJson(<String, dynamic>{
        'id': 1,
        'content': '[1,2,3]',
      });
      expect(arrayContent.id, 1);
      expect(arrayContent.content, '[1,2,3]');

      final nonStringWeb = MsgSysItem.fromJson(<String, dynamic>{
        'id': 2,
        'content': '{"web": 123}',
      });
      expect(nonStringWeb.content, '{"web": 123}');

      final validWeb = MsgSysItem.fromJson(<String, dynamic>{
        'id': 3,
        'content': '{"web": "System notice"}',
      });
      expect(validWeb.content, 'System notice');

      final plainText = MsgSysItem.fromJson(<String, dynamic>{
        'id': 4,
        'content': 'not json at all',
      });
      expect(plainText.content, 'not json at all');

      final nullContent = MsgSysItem.fromJson(const <String, dynamic>{});
      expect(nullContent.content, isNull);
    });
  });
}
