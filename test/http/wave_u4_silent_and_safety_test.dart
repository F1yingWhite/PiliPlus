import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _CaptureHttpClientAdapter implements HttpClientAdapter {
  _CaptureHttpClientAdapter(this._handler);

  Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> captured = <RequestOptions>[];

  set handler(Future<ResponseBody> Function(RequestOptions options) next) {
    _handler = next;
  }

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

ResponseBody _htmlResponse(
  String html, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    html,
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>['text/html; charset=utf-8'],
    },
  );
}

ResponseBody _plainResponse(String text, {int statusCode = 200}) {
  return ResponseBody.fromString(
    text,
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.textPlainContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;
  late Transformer originalTransformer;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-u4-http-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');

    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-u4-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
      SettingBoxKey.blockUserID: 'wave-u4-sb-user-id',
    });
    // Pre-seed WBI mixinKey for today so WbiSign.makSign never fires an extra
    // Api.userInfo network request during deterministic unit tests.
    await GStorage.localCache.putAll(<String, Object>{
      LocalCacheKey.mixinKey: '0123456789abcdef0123456789abcdef',
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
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

  late _CaptureHttpClientAdapter adapter;

  setUp(() {
    adapter = _CaptureHttpClientAdapter(
      (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{},
      }),
    );
    Request.dio.httpClientAdapter = adapter;
  });

  tearDown(() {
    Request.dio.httpClientAdapter = originalAdapter;
  });

  group('Wave U4 newly silenced HTTP endpoints send extra["silent"] == true', () {
    test('VideoHttp.aiConclusion sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{
          'code': 0,
          'model_result': <String, dynamic>{},
        },
      });

      final res = await VideoHttp.aiConclusion(
        bvid: 'BV1xx411c7mD',
        cid: 1001,
        upMid: 2002,
      );
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.aiConclusion);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('VideoHttp.roomEntryAction sends extra["silent"] == true', () async {
      await VideoHttp.roomEntryAction(roomId: 12345);
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.roomEntryAction);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('VideoHttp.historyReport sends extra["silent"] == true', () async {
      await VideoHttp.historyReport(aid: 12345, type: 3);
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.historyReport);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('VideoHttp.heartBeat sends extra["silent"] == true', () async {
      await VideoHttp.heartBeat(
        bvid: 'BV1xx411c7mD',
        cid: 1001,
        progress: 30,
        videoType: VideoType.ugc,
      );
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.heartBeat);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('LiveHttp.liveRoomInfoH5 sends extra["silent"] == true', () async {
      final res = await LiveHttp.liveRoomInfoH5(roomId: 12345);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.liveRoomInfoH5);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('LiveHttp.getLiveEmoticons sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'data': <Object?>[]},
      });

      final res = await LiveHttp.getLiveEmoticons(roomId: 12345);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.getLiveEmoticons);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('LiveHttp.liveFollow sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'list': <Object?>[]},
      });

      final res = await LiveHttp.liveFollow(1);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.liveFollow);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('LiveHttp.getLiveFavTag sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'tags': <Object?>[]},
      });

      final res = await LiveHttp.getLiveFavTag();
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.getLiveFavTag);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('LiveHttp.liveMedalName sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'medal_name': '测试勋章'},
      });

      final res = await LiveHttp.liveMedalName(12345);
      expect(res, isA<Success<String?>>());
      expect((res as Success<String?>).response, '测试勋章');
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.liveMasterInfo);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('DynamicsHttp.followUp sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{
          'up_list': <String, dynamic>{'items': <Object?>[]},
        },
      });

      final res = await DynamicsHttp.followUp();
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.followUp);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('DynamicsHttp.dynUpList sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'items': <Object?>[]},
      });

      final res = await DynamicsHttp.dynUpList(null);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.dynUplist);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('DynamicsHttp.dynTopicRcmd sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'topic_items': <Object?>[]},
      });

      final res = await DynamicsHttp.dynTopicRcmd(ps: 10);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.dynTopicRcmd);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('DynamicsHttp.followeeVotes sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'votes': <Object?>[]},
      });

      final res = await DynamicsHttp.followeeVotes(voteId: 999);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.followeeVotes);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('UserHttp.getUserRealName sends extra["silent"] == true', () async {
      final originalMain = Accounts.accountMode[AccountType.main.index];
      Accounts.accountMode[AccountType.main.index] = LoginAccount(
        cookieJar: DefaultCookieJar(),
        accessKey: 'wave_u4_access_key',
        buvid: 'wave-u4-test-buvid',
      );
      addTearDown(() {
        Accounts.accountMode[AccountType.main.index] = originalMain;
      });

      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'name': '实名用户'},
      });

      final res = await UserHttp.getUserRealName(12345);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.userRealName);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('UserHttp.vipExpAdd sends extra["silent"] == true', () async {
      final res = await UserHttp.vipExpAdd();
      expect(res, isA<Success<void>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.vipExpAdd);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('MemberHttp.followUpTags sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <Object?>[],
      });

      final res = await MemberHttp.followUpTags();
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.followUpTag);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('MemberHttp.getTopVideo sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <Object?>[],
      });

      final res = await MemberHttp.getTopVideo();
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.getTopVideoApi);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test(
      'LoginHttp.isGeetestConfigUnavailable sends extra["silent"] == true',
      () async {
        adapter.handler = (_) async => _plainResponse(
          '({"status":"error","error_code":"error_34"})',
        );

        final unavailable = await LoginHttp.isGeetestConfigUnavailable(
          'test_gt_token',
        );
        expect(unavailable, isTrue);
        expect(adapter.captured, hasLength(1));
        expect(
          adapter.captured.single.path,
          'https://api.geetest.com/gettype.php',
        );
        expect(adapter.captured.single.extra['silent'], isTrue);
      },
    );
  });

  group('Wave U4 non-Map HTML/WAF response safety', () {
    const htmlBody = '<html>502 Bad Gateway</html>';

    test(
      'VideoHttp.getSubtitles handles HTML/WAF response cleanly without throwing',
      () async {
        adapter.handler = (_) async => _htmlResponse(htmlBody);

        final res = await VideoHttp.getSubtitles(
          'https://aisubtitle.hdslb.com/bfs/ai_subtitle/test.json',
        );
        expect(res, isNull);
        expect(adapter.captured, hasLength(1));
        expect(adapter.captured.single.extra['silent'], isTrue);
      },
    );

    test(
      'VideoHttp.rcmdVideoList returns Error cleanly on HTML/WAF response',
      () async {
        adapter.handler = (_) async => _htmlResponse(htmlBody);

        final res = await VideoHttp.rcmdVideoList(ps: 10, freshIdx: 1);
        expect(res, isA<Error>());
      },
    );

    test(
      'LiveHttp.liveRoomInfoH5 returns Error cleanly on HTML/WAF response',
      () async {
        adapter.handler = (_) async => _htmlResponse(htmlBody);

        final res = await LiveHttp.liveRoomInfoH5(roomId: 12345);
        expect(res, isA<Error>());
      },
    );

    test(
      'SponsorBlock.userInfo returns Error cleanly on HTML/WAF 200 and 502 responses',
      () async {
        adapter.handler = (_) async => _htmlResponse(htmlBody, statusCode: 200);
        final res200 = await SponsorBlock.userInfo(
          const <String>['userName'],
          userId: 'wave-u4-user',
        );
        expect(res200, isA<Error>());

        adapter.handler = (_) async => _htmlResponse(htmlBody, statusCode: 502);
        final res502 = await SponsorBlock.userInfo(
          const <String>['userName'],
          userId: 'wave-u4-user',
        );
        expect(res502, isA<Error>());
      },
    );

    test(
      'SponsorBlock.getSkipSegments returns Error cleanly on HTML/WAF 200 and 502 responses',
      () async {
        adapter.handler = (_) async => _htmlResponse(htmlBody, statusCode: 200);
        final res200 = await SponsorBlock.getSkipSegments(
          bvid: 'BV1xx411c7mD',
          cid: 1001,
        );
        expect(res200, isA<Error>());

        adapter.handler = (_) async => _htmlResponse(htmlBody, statusCode: 502);
        final res502 = await SponsorBlock.getSkipSegments(
          bvid: 'BV1xx411c7mD',
          cid: 1001,
        );
        expect(res502, isA<Error>());
      },
    );

    test(
      'UserHttp.historyStatus returns Error cleanly on HTML/WAF response',
      () async {
        adapter.handler = (_) async => _htmlResponse(htmlBody);

        final res = await UserHttp.historyStatus();
        expect(res, isA<Error>());
      },
    );
  });

  group('Wave U4 response parsing & recursion guards', () {
    test(
      'LiveHttp.liveMedalName returns Success(null) when data.medal_name is null',
      () async {
        adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
          'code': 0,
          'data': <String, dynamic>{'medal_name': null},
        });

        final res = await LiveHttp.liveMedalName(99999);
        expect(res, isA<Success<String?>>());
        expect((res as Success<String?>).response, isNull);
      },
    );

    test(
      'MemberHttp.memberDynamic stops on repeated same offset ("loop") within <= 6 requests',
      () async {
        final prevAntiGoods = DynamicsDataModel.antiGoodsDyn;
        DynamicsDataModel.antiGoodsDyn = true;
        addTearDown(() => DynamicsDataModel.antiGoodsDyn = prevAntiGoods);

        adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
          'code': 0,
          'data': <String, dynamic>{
            'has_more': true,
            'offset': 'loop',
            'items': <Map<String, dynamic>>[
              <String, dynamic>{
                'id_str': '1001',
                'modules': <String, dynamic>{
                  'module_dynamic': <String, dynamic>{
                    'additional': <String, dynamic>{
                      'type': 'ADDITIONAL_TYPE_GOODS',
                    },
                  },
                },
              },
            ],
          },
        });

        final res = await MemberHttp.memberDynamic(mid: 12345);
        expect(res, isA<Success<DynamicsDataModel>>());
        expect(adapter.captured.length, lessThanOrEqualTo(6));
        expect(adapter.captured.length, 2);
      },
    );

    test(
      'MemberHttp.memberDynamic enforces depth < 5 cap on cycling loadNext offsets (<= 6 requests)',
      () async {
        final prevAntiGoods = DynamicsDataModel.antiGoodsDyn;
        DynamicsDataModel.antiGoodsDyn = true;
        addTearDown(() => DynamicsDataModel.antiGoodsDyn = prevAntiGoods);

        var callCount = 0;
        adapter.handler = (_) async {
          final nextOffset = 'loop_${callCount++}';
          return _jsonResponse(<String, dynamic>{
            'code': 0,
            'data': <String, dynamic>{
              'has_more': true,
              'offset': nextOffset,
              'items': const <Map<String, dynamic>>[
                <String, dynamic>{
                  'id_str': '2002',
                  'modules': <String, dynamic>{
                    'module_dynamic': <String, dynamic>{
                      'additional': <String, dynamic>{
                        'type': 'ADDITIONAL_TYPE_GOODS',
                      },
                    },
                  },
                },
              ],
            },
          });
        };

        final res = await MemberHttp.memberDynamic(mid: 12345);
        expect(res, isA<Success<DynamicsDataModel>>());
        expect(adapter.captured.length, 6);
        expect(adapter.captured.length, lessThanOrEqualTo(6));
      },
    );
  });
}
