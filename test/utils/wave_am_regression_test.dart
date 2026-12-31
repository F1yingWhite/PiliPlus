import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/common/widgets/svg/level_icon.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/models/login/model.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models_new/article/article_view/opus.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_note/list.dart';
import 'package:PiliPlus/models_new/history/data.dart';
import 'package:PiliPlus/models_new/later/data.dart';
import 'package:PiliPlus/models_new/live/live_contribution_rank/item.dart';
import 'package:PiliPlus/models_new/live/live_follow/data.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/live/live_second_list/data.dart';
import 'package:PiliPlus/models_new/media_list/media_list.dart';
import 'package:PiliPlus/models_new/member/search_archive/vlist.dart';
import 'package:PiliPlus/models_new/msg/msg_like_detail/data.dart';
import 'package:PiliPlus/models_new/msg/msg_reply/data.dart';
import 'package:PiliPlus/models_new/msgfeed_unread/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/brief.dart';
import 'package:PiliPlus/models_new/pgc/pgc_review/list.dart';
import 'package:PiliPlus/models_new/reply/content.dart';
import 'package:PiliPlus/models_new/reply/data.dart';
import 'package:PiliPlus/models_new/reply2reply/data.dart';
import 'package:PiliPlus/models_new/reply_interaction/data.dart';
import 'package:PiliPlus/models_new/reply_interaction/interact_status.dart';
import 'package:PiliPlus/models_new/search/search_trending/data.dart';
import 'package:PiliPlus/models_new/single_unread/data.dart';
import 'package:PiliPlus/models_new/space/space/reservation_card_list.dart';
import 'package:PiliPlus/models_new/space/space/tab2.dart';
import 'package:PiliPlus/models_new/sub/sub_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_play_info/data.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle_info.dart';
import 'package:PiliPlus/models_new/video/video_play_info/view_point.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart' show ThemeExt;
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _CaptureHttpClientAdapter implements HttpClientAdapter {
  _CaptureHttpClientAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> captured = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    captured.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

Widget _wrapTestApp(Widget child) {
  return MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
      extensions: const <ThemeExtension<dynamic>>[ThemeExt()],
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;
  late Transformer originalTransformer;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-am-regression-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));

    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-am-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
    });

    Request();
    originalAdapter = Request.dio.httpClientAdapter;
    originalTransformer = Request.dio.transformer;
    Request.dio.transformer = SyncTransformer();
  });

  tearDownAll(() async {
    Request.dio.httpClientAdapter = originalAdapter;
    Request.dio.transformer = originalTransformer;
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('1. Tier-1 Hardened Models (Wave AM)', () {
    test(
      'ViewPoint.fromJson, fromCache, and toSegment guard nulls and non-finite durations',
      () {
        final empty = ViewPoint.fromJson(const <String, dynamic>{});
        expect(empty.type, isNull);
        expect(empty.from, isNull);
        expect(empty.to, isNull);
        expect(empty.content, isNull);
        expect(empty.imgUrl, isNull);

        final malformed = ViewPoint.fromJson(<String, dynamic>{
          'type': double.nan,
          'from': 'bad',
          'to': double.infinity,
          'content': 123,
          'imgUrl': const <Object>[],
        });
        expect(malformed.type, isNull);
        expect(malformed.from, isNull);
        expect(malformed.to, isNull);
        expect(malformed.content, isNull);
        expect(malformed.imgUrl, isNull);

        final cached = ViewPoint.fromCache(<dynamic>[
          'bad',
          <String, dynamic>{'to': 10},
        ]);
        expect(cached, isNotNull);
        expect(cached, hasLength(1));
        expect(cached!.first.to, 10);
        expect(ViewPoint.fromCache('not-a-list'), isNull);

        final segZero = ViewPoint(to: null).toSegment(0);
        expect(segZero.end, 0.0);
        expect(segZero.to, isNull);

        final segNan = ViewPoint(to: 50).toSegment(double.nan);
        expect(segNan.end, 0.0);
        expect(segNan.to, 50);

        final segInf = ViewPoint(to: 50).toSegment(double.infinity);
        expect(segInf.end, 0.0);

        final segValid = ViewPoint(to: 50).toSegment(100);
        expect(segValid.end, 0.5);
      },
    );

    test(
      'VListItemModel, Stat, and PlayStat guard null titles, placeholder stats, and NaN progress',
      () {
        final item = VListItemModel.fromJson(<String, dynamic>{
          'title': null,
          'length': 120,
          'play': '--',
          'video_review': '--',
          'playback_position': double.nan,
        });
        expect(item.title, '');
        expect(item.duration, 120);
        expect(item.stat.view, isNull);
        expect(item.stat.danmu, isNull);
        expect(item.progress, isNull);

        final validProgress = VListItemModel.fromJson(<String, dynamic>{
          'title': 'demo',
          'length': 120,
          'playback_position': 50,
        });
        expect(validProgress.progress, 60);

        final completed = VListItemModel.fromJson(<String, dynamic>{
          'title': 'done',
          'length': 120,
          'playback_position': 100,
        });
        expect(completed.progress, -1);

        final stat = Stat.fromJson(const <String, dynamic>{
          'view': '--',
          'danmaku': '--',
          'like': '--',
        });
        expect(stat.view, isNull);
        expect(stat.danmu, isNull);
        expect(stat.like, isNull);

        final playStat = PlayStat.fromJson(const <String, dynamic>{
          'view': '--',
          'play': '--',
          'danmaku': '--',
        });
        expect(playStat.view, isNull);
        expect(playStat.danmu, isNull);
      },
    );

    test(
      'SearchTrendingData initializes topCount safely without LateInitializationError',
      () {
        final data = SearchTrendingData.fromJson(<String, dynamic>{
          'list': <dynamic>[
            null,
            <String, dynamic>{'keyword': 'hi'},
          ],
        }, needsTop: false);

        expect(data.topCount, 0);
        expect(data.list, isNotNull);
        expect(data.list, hasLength(1));
        expect(data.list!.first.keyword, 'hi');

        final withTop = SearchTrendingData.fromJson(<String, dynamic>{
          'list': <dynamic>[
            null,
            <String, dynamic>{'keyword': 'regular'},
          ],
          'top_list': <dynamic>[
            null,
            <String, dynamic>{'keyword': 'pinned'},
          ],
        }, needsTop: true);
        expect(withTop.topCount, 1);
        expect(withTop.list, hasLength(2));
        expect(withTop.list!.first.keyword, 'pinned');
      },
    );

    test(
      'PgcReviewItemModel guards invalid/NaN score and malformed nested maps',
      () {
        final bad = PgcReviewItemModel.fromJson(const <String, dynamic>{
          'score': 'bad',
          'author': <Object>[],
          'stat': <Object>[],
        });
        expect(bad.score, 0);
        expect(bad.author, isNull);
        expect(bad.stat, isNull);

        final nanScore = PgcReviewItemModel.fromJson(<String, dynamic>{
          'score': double.nan,
        });
        expect(nanScore.score, 0);

        final valid = PgcReviewItemModel.fromJson(const <String, dynamic>{
          'score': 10,
        });
        expect(valid.score, 5);
      },
    );

    test(
      'Brief.fromJson skips null images and normalizes invalid aspect_ratio to 1',
      () {
        final brief = Brief.fromJson(<String, dynamic>{
          'img': <dynamic>[
            null,
            <String, dynamic>{'aspect_ratio': -5},
            <String, dynamic>{'aspect_ratio': double.nan},
            <String, dynamic>{'aspect_ratio': 0},
            <String, dynamic>{'aspect_ratio': double.infinity},
            <String, dynamic>{'aspect_ratio': 2.0},
          ],
        });

        expect(brief.img, isNotNull);
        expect(brief.img, hasLength(5));
        expect(
          brief.img!.map((e) => e.aspectRatio).toList(),
          <num>[1, 1, 1, 1, 2.0],
        );
      },
    );

    test(
      'ReplyInteractData and InteractStatus fall back to safe defaults on empty/malformed JSON',
      () {
        final emptyData = ReplyInteractData.fromJson(const <String, dynamic>{});
        expect(emptyData.upReplySelection.canModify, isFalse);
        expect(emptyData.upReplySelection.status, 0);
        expect(emptyData.upReply.canModify, isFalse);
        expect(emptyData.upReply.status, 0);

        final malformedData = ReplyInteractData.fromJson(
          const <String, dynamic>{
            'up_reply_selection': <Object>[],
            'up_reply': 'bad',
          },
        );
        expect(malformedData.upReplySelection.canModify, isFalse);
        expect(malformedData.upReplySelection.status, 0);
        expect(malformedData.upReply.canModify, isFalse);
        expect(malformedData.upReply.status, 0);

        final emptyStatus = InteractStatus.fromJson(const <String, dynamic>{});
        expect(emptyStatus.canModify, isFalse);
        expect(emptyStatus.status, 0);

        final badStatus = InteractStatus.fromJson(const <String, dynamic>{
          'can_modify': 1,
          'status': 'bad',
        });
        expect(badStatus.canModify, isFalse);
        expect(badStatus.status, 0);
      },
    );

    test(
      'ReplyContent guards malformed jump_url, members, pictures, and non-finite picture_scale',
      () {
        final content = ReplyContent.fromJson(<String, dynamic>{
          'jump_url': const <Object>[],
          'members': 'bad',
          'pictures': <dynamic>[null],
          'picture_scale': double.infinity,
        });
        expect(content.jumpUrl, isNull);
        expect(content.members, isNull);
        expect(content.pictures, isEmpty);
        expect(content.pictureScale, isNull);

        final nanScale = ReplyContent.fromJson(<String, dynamic>{
          'picture_scale': double.nan,
        });
        expect(nanScale.pictureScale, isNull);

        final valid = ReplyContent.fromJson(const <String, dynamic>{
          'jump_url': <String, dynamic>{'k': 'v'},
          'picture_scale': 1.5,
        });
        expect(valid.jumpUrl, const <String, dynamic>{'k': 'v'});
        expect(valid.pictureScale, 1.5);
      },
    );

    test(
      'CaptchaDataModel and GeetestData guard malformed nested containers and missing fields',
      () {
        final captcha = CaptchaDataModel.fromJson(const <String, dynamic>{
          'geetest': <Object>[],
          'tencent': <Object>[],
        });
        expect(captcha.geetest, isNull);
        expect(captcha.tencent, isNull);

        final emptyGeetest = GeetestData.fromJson(const <String, dynamic>{});
        expect(emptyGeetest.challenge, '');
        expect(emptyGeetest.gt, '');

        final wrongTypes = GeetestData.fromJson(const <String, dynamic>{
          'challenge': 123,
          'gt': null,
        });
        expect(wrongTypes.challenge, '');
        expect(wrongTypes.gt, '');
      },
    );
  });

  group('2. Tier-2 & Companion Hardened Models (Wave AM)', () {
    test(
      'Live models tolerate malformed nested maps and null list entries',
      () {
        final rankItem = LiveContributionRankItem.fromJson(
          const <String, dynamic>{
            'uinfo': <Object>[],
            'uid': '123',
          },
        );
        expect(rankItem.uid, 123);
        expect(rankItem.uinfoMedal, isNull);

        final followData = LiveFollowData.fromJson(<String, dynamic>{
          'list': <dynamic>[
            null,
            <String, dynamic>{'live_status': 1},
            <String, dynamic>{'live_status': 0},
          ],
        });
        expect(followData.list, isNotNull);
        expect(followData.list, hasLength(1));

        final secondData = LiveSecondData.fromJson(<String, dynamic>{
          'list': <dynamic>[null],
          'new_tags': 'bad',
        });
        expect(secondData.cardList, isEmpty);
        expect(secondData.newTags, isNull);

        final roomH5 = RoomInfoH5Data.fromJson(const <String, dynamic>{
          'room_info': <Object>[],
          'anchor_info': <Object>[],
          'watched_show': <Object>[],
        });
        expect(roomH5.roomInfo, isNull);
        expect(roomH5.anchorInfo, isNull);
        expect(roomH5.watchedShow, isNull);
      },
    );

    test(
      'MediaListItemModel, PlayInfoData, and SubtitleInfo tolerate malformed payloads',
      () {
        final mediaItem = MediaListItemModel.fromJson(<String, dynamic>{
          'badge': const <Object>[],
          'cnt_info': const <Object>[],
          'upper': const <Object>[],
          'pages': <dynamic>[null],
        });
        expect(mediaItem.badge, isNull);
        expect(mediaItem.cntInfo, isNull);
        expect(mediaItem.upper, isNull);
        expect(mediaItem.pages, isEmpty);

        final playInfo = PlayInfoData.fromJson(<String, dynamic>{
          'subtitle': const <Object>[],
          'interaction': const <Object>[],
          'view_points': <dynamic>[null],
        });
        expect(playInfo.subtitle, isNull);
        expect(playInfo.interaction, isNull);
        expect(playInfo.viewPoints, isEmpty);

        final subtitleInfo = SubtitleInfo.fromJson(<String, dynamic>{
          'subtitles': <dynamic>[
            null,
            <String, dynamic>{'id': 1},
          ],
        });
        expect(subtitleInfo.subtitles, isNotNull);
        expect(subtitleInfo.subtitles, hasLength(1));
        expect(subtitleInfo.subtitles!.first.id, 1);
      },
    );

    test(
      'ArticleOpus, ReservationCardItem, SpaceTab2, and SpaceTabFilter guard malformed fields',
      () {
        final opus = ArticleOpus.fromJson(const <String, dynamic>{
          'content': <Object>[],
        });
        expect(opus.content, isNull);

        final reservation = ReservationCardItem.fromJson(
          const <String, dynamic>{
            'desc_text_1': <Object>[],
            'lottery_prize_info': <Object>[],
            'total': 'x',
          },
        );
        expect(reservation.descText1, isNull);
        expect(reservation.lotteryPrizeInfo, isNull);
        expect(reservation.total, 0);
        expect(reservation.isFollow, isFalse);

        final tab2 = SpaceTab2.fromJson(<String, dynamic>{
          'items': <dynamic>[null],
        });
        expect(tab2.items, isEmpty);

        final filter = SpaceTabFilter.fromJson(const <String, dynamic>{
          'meta': 123,
        });
        expect(filter.meta, 'all');
      },
    );

    test(
      'Fav, Sub, History, and Later models tolerate malformed maps and null list entries',
      () {
        final favNote = FavNoteItemModel.fromJson(const <String, dynamic>{
          'arc': <Object>[],
        });
        expect(favNote.pic, isNull);

        final favDetail = FavDetailData.fromJson(<String, dynamic>{
          'info': const <Object>[],
          'medias': <dynamic>[null],
        }, pageDesc: true);
        expect(favDetail.info, isNull);
        expect(favDetail.medias, isEmpty);

        final subDetail = SubDetailData.fromJson(<String, dynamic>{
          'info': const <Object>[],
          'medias': <dynamic>[null],
        }, pageDesc: true);
        expect(subDetail.info, isNull);
        expect(subDetail.medias, isEmpty);

        final history = HistoryData.fromJson(<String, dynamic>{
          'tab': 'bad',
          'list': <dynamic>[null],
        });
        expect(history.tab, isNull);
        expect(history.list, isEmpty);

        final later = LaterData.fromJson(<String, dynamic>{
          'list': <dynamic>[null],
          'count': '9',
        });
        expect(later.list, isEmpty);
        expect(later.count, 9);
      },
    );

    test(
      'Message and Unread models tolerate malformed counts, nested maps, and null items',
      () {
        final singleUnread = SingleUnreadData.fromJson(<String, dynamic>{
          'unfollow_unread': 'bad',
          'follow_unread': double.nan,
        });
        expect(singleUnread.unfollowUnread, 0);
        expect(singleUnread.followUnread, 0);

        final feedUnread = MsgFeedUnreadData.fromJson(const <String, dynamic>{
          'at': null,
          'like': '5',
        });
        expect(feedUnread.at, 0);
        expect(feedUnread.like, 5);
        expect(feedUnread.reply, 0);
        expect(feedUnread.sysMsg, 0);

        final likeDetail = MsgLikeDetailData.fromJson(<String, dynamic>{
          'page': const <Object>[],
          'card': const <Object>[],
          'items': <dynamic>[null],
        });
        expect(likeDetail.page, isNull);
        expect(likeDetail.card, isNull);
        expect(likeDetail.items, isEmpty);

        final msgReply = MsgReplyData.fromJson(<String, dynamic>{
          'cursor': const <Object>[],
          'items': <dynamic>[null],
        });
        expect(msgReply.cursor, isNull);
        expect(msgReply.items, isEmpty);
      },
    );

    test(
      'ReplyData and ReplyReplyData tolerate malformed nested fields and null list entries',
      () {
        final replyData = ReplyData.fromJson(<String, dynamic>{
          'cursor': const <Object>[],
          'top': const <Object>[],
          'upper': const <Object>[],
          'control': const <Object>[],
          'replies': <dynamic>[null],
          'top_replies': 'bad',
        });
        expect(replyData.cursor, isNull);
        expect(replyData.top, isNull);
        expect(replyData.upper, isNull);
        expect(replyData.control, isNull);
        expect(replyData.replies, isEmpty);
        expect(replyData.topReplies, isNull);

        final reply2Reply = ReplyReplyData.fromJson(<String, dynamic>{
          'root': const <Object>[],
          'control': const <Object>[],
          'replies': <dynamic>[null],
        });
        expect(reply2Reply.root, isNull);
        expect(reply2Reply.control, isNull);
        expect(reply2Reply.replies, isEmpty);
      },
    );
  });

  group('3. Adversarial Storage, HTTP & UI Fixes (Wave AM)', () {
    test(
      'LoginHttp.loginByPwd and loginBySms return status=false map on malformed RSA PEM key',
      () async {
        final pwdRes = await LoginHttp.loginByPwd(
          username: 'tester',
          password: 'secret',
          key: 'not-a-valid-rsa-pem',
          salt: 'salt123',
        );
        expect(pwdRes, isA<Map>());
        expect(pwdRes['status'], isFalse);
        expect(pwdRes['code'], -1);

        final smsRes = await LoginHttp.loginBySms(
          captchaKey: 'cap-key',
          tel: '13800000000',
          code: '123456',
          cid: '86',
          key: '-----BEGIN PUBLIC KEY-----\nINVALID!\n-----END PUBLIC KEY-----',
        );
        expect(smsRes, isA<Map>());
        expect(smsRes['status'], isFalse);
        expect(smsRes['code'], -1);
      },
    );

    test(
      'MsgHttp.uploadImage and uploadBfs return Error on nonexistent file path without throwing',
      () async {
        final missingPath =
            '${tempDir.path}${Platform.pathSeparator}nonexistent_wave_am_upload.png';
        expect(File(missingPath).existsSync(), isFalse);

        final imgRes = await MsgHttp.uploadImage(
          path: missingPath,
          bucket: 'im',
          dir: 'new_dyn',
        );
        expect(imgRes, isA<Error>());
        expect((imgRes as Error).errMsg, isNotEmpty);

        final bfsRes = await MsgHttp.uploadBfs(
          path: missingPath,
          category: 'daily',
          biz: 'new_dyn',
        );
        expect(bfsRes, isA<Error>());
        expect((bfsRes as Error).errMsg, isNotEmpty);
      },
    );

    test(
      'ReplyHttp.replyList encodes pagination_str with jsonEncode for special offset chars',
      () async {
        const rawOffset = r'a\b"c';
        final adapter = _CaptureHttpClientAdapter((options) async {
          return _jsonResponse(<String, dynamic>{
            'code': 0,
            'data': <String, dynamic>{
              'replies': <dynamic>[],
            },
          });
        });
        Request.dio.httpClientAdapter = adapter;
        addTearDown(() {
          Request.dio.httpClientAdapter = originalAdapter;
        });

        final res = await ReplyHttp.replyList(
          isLogin: false,
          oid: 10001,
          nextOffset: rawOffset,
          type: 1,
          page: 1,
        );

        expect(res, isA<Success<ReplyData>>());
        expect(adapter.captured, hasLength(1));
        final paginationStr =
            adapter.captured.single.queryParameters['pagination_str'];
        expect(paginationStr, isA<String>());
        expect(
          jsonDecode(paginationStr as String),
          const <String, dynamic>{'offset': rawOffset},
        );
      },
    );

    test(
      'Pref reflects reassigned GStorage.video box dynamically instead of stale static final',
      () async {
        final originalVideoBox = GStorage.video;
        final altVideoBox = await Hive.openBox(
          'video_alt_wave_am',
          bytes: Uint8List(0),
        );
        addTearDown(() async {
          GStorage.video = originalVideoBox;
          if (altVideoBox.isOpen) {
            await altVideoBox.close();
          }
        });

        await originalVideoBox.put(VideoBoxKey.playSpeedDefault, 1.25);
        expect(Pref.playSpeedDefault, 1.25);

        await altVideoBox.put(VideoBoxKey.playSpeedDefault, 2.5);
        await altVideoBox.put(
          VideoBoxKey.playRepeat,
          PlayRepeat.singleCycle.index,
        );
        GStorage.video = altVideoBox;

        expect(Pref.playSpeedDefault, 2.5);
        expect(Pref.playRepeat, PlayRepeat.singleCycle);

        GStorage.video = originalVideoBox;
        expect(Pref.playSpeedDefault, 1.25);
      },
    );

    testWidgets(
      'UserLevel flash toggle false -> true updates semantics label via markNeedsSemanticsUpdate',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            _wrapTestApp(const UserLevel(6, flash: false)),
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSemantics(find.byType(UserLevel)).label, '6级');

          await tester.pumpWidget(
            _wrapTestApp(const UserLevel(6, flash: true)),
          );
          expect(tester.takeException(), isNull);
          final flashLabel = tester.getSemantics(find.byType(UserLevel)).label;
          expect(flashLabel, '硬核6级');
          expect(flashLabel, contains('硬核'));

          await tester.pumpWidget(
            _wrapTestApp(const UserLevel(5, flash: false)),
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSemantics(find.byType(UserLevel)).label, '5级');
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'ImageGridView caps decoded pixels for ultra-tall long pictures under 4 MB ceiling',
      (tester) async {
        const pathProviderChannel = MethodChannel(
          'plugins.flutter.io/path_provider',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, (call) async {
              return tempDir.path;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(pathProviderChannel, null);
        });

        const imgWidth = 1080;
        const imgHeight = 15000;
        final model = ImageModel(
          width: imgWidth,
          height: imgHeight,
          url: 'https://i0.hdslb.com/bfs/test/long_pic_wave_am.jpg',
        );
        expect(model.isLongPic, isTrue);

        await tester.pumpWidget(
          _wrapTestApp(
            SizedBox(
              width: 400,
              child: ImageGridView(picArr: <ImageModel>[model]),
            ),
          ),
        );
        // Drain any non-fatal image-load exceptions cleanly while inspecting widget tree.
        tester.takeException();

        final images = tester.widgetList<Image>(find.byType(Image)).toList();
        final resizedProviders = images
            .map((w) => w.image)
            .whereType<ResizeImage>()
            .where((r) => r.imageProvider is CachedNetworkImageProvider)
            .toList();
        expect(resizedProviders, hasLength(1));

        final cappedW = resizedProviders.single.width;
        expect(cappedW, isNotNull);
        expect(cappedW!, lessThanOrEqualTo(720));
        expect(cappedW, greaterThan(0));

        final decodedPixels = cappedW * (cappedW * imgHeight / imgWidth);
        expect(decodedPixels, lessThanOrEqualTo(1048576));
      },
    );
  });
}
