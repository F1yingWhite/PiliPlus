import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/sliver_wrap.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/danmaku.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote_layout.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_threaded_indent_box.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _CapturedHttpRequest {
  _CapturedHttpRequest(RequestOptions options)
    : uri = options.uri,
      path = options.path,
      method = options.method,
      data = options.data,
      queryParameters = Map<String, dynamic>.from(options.queryParameters),
      headers = Map<String, dynamic>.from(options.headers),
      validateStatus = options.validateStatus;

  final Uri uri;
  final String path;
  final String method;
  final Object? data;
  final Map<String, dynamic> queryParameters;
  final Map<String, dynamic> headers;
  final ValidateStatus validateStatus;

  bool hasHeaderIgnoreCase(String name) {
    final target = name.toLowerCase();
    return headers.keys.any((key) => key.toLowerCase() == target);
  }

  String? headerValueIgnoreCase(String name) {
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        return entry.value?.toString();
      }
    }
    return null;
  }
}

class _ScriptedHttpAdapter implements HttpClientAdapter {
  _ScriptedHttpAdapter(this._handler);

  Future<ResponseBody> Function(RequestOptions options, int attempt) _handler;
  final List<_CapturedHttpRequest> captured = <_CapturedHttpRequest>[];
  int attempts = 0;

  set handler(
    Future<ResponseBody> Function(RequestOptions options, int attempt) next,
  ) {
    _handler = next;
  }

  void reset() {
    captured.clear();
    attempts = 0;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    captured.add(_CapturedHttpRequest(options));
    final attempt = attempts++;
    return _handler(options, attempt);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

class _TestOwner extends BaseOwner {
  _TestOwner({int? mid, String? name}) {
    this.mid = mid;
    this.name = name;
  }
}

class _TestStat extends BaseStat {
  _TestStat({int? view, int? like, int? danmu}) {
    this.view = view;
    this.like = like;
    this.danmu = danmu;
  }
}

class _TestVideoItem extends BaseSimpleVideoItemModel {
  _TestVideoItem() {
    title = 'Wave AJ Test Video';
    bvid = 'BV1xx411c7mD';
    cid = 10001;
    cover = '';
    duration = 120;
    owner = _TestOwner(mid: 42, name: 'TestUploader');
    stat = _TestStat(view: 100, like: 10, danmu: 5);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;
  late Transformer originalTransformer;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-aj-regression-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');

    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-aj-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 1,
      SettingBoxKey.retryDelay: 1,
      SettingBoxKey.blockServer: 'https://sb.example.com',
      SettingBoxKey.blockUserID: 'wave-aj-sb-user',
    });

    Request();
    originalAdapter = Request.dio.httpClientAdapter;
    originalTransformer = Request.dio.transformer;
    Request.dio.transformer = SyncTransformer();
  });

  tearDownAll(() async {
    Request.dio
      ..httpClientAdapter = originalAdapter
      ..transformer = originalTransformer;
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('1. SubtitleUtils.exts & SubtitleUtils.isJson', () {
    test(
      'SubtitleUtils.exts has no leading dots and includes all expected extensions',
      () {
        expect(SubtitleUtils.exts, isNotEmpty);
        for (final ext in SubtitleUtils.exts) {
          expect(
            ext.startsWith('.'),
            isFalse,
            reason: 'FilePicker requires extensions without leading dot: $ext',
          );
        }
        expect(
          SubtitleUtils.exts,
          containsAll(const <String>[
            'json',
            'vtt',
            'srt',
            'ass',
            'bcc',
            'subtitle',
          ]),
        );
      },
    );

    test(
      'SubtitleUtils.isJson matches json/bcc/subtitle case-insensitively and rejects vtt/srt',
      () {
        for (final matching in const <String>[
          'track.json',
          'TRACK.JSON',
          'bilibili.bcc',
          'BILIBILI.BCC',
          'cached.subtitle',
          'CACHED.SUBTITLE',
        ]) {
          expect(
            SubtitleUtils.isJson(matching),
            isTrue,
            reason: 'Expected isJson($matching) to be true',
          );
        }

        for (final nonMatching in const <String>[
          'track.vtt',
          'TRACK.VTT',
          'track.srt',
          'TRACK.SRT',
          'track.ass',
          'plain_no_ext',
          '',
        ]) {
          expect(
            SubtitleUtils.isJson(nonMatching),
            isFalse,
            reason: 'Expected isJson($nonMatching) to be false',
          );
        }
      },
    );
  });

  group('2. ProgressBar tiny width clamping safety', () {
    testWidgets(
      'pumps cleanly inside SizedBox(width: 4, height: 20) and SizedBox(width: 0, height: 20) with thumbRadius: 8',
      (tester) async {
        for (final width in const <double>[4.0, 0.0, 16.0]) {
          for (final canPaintOutside in const <bool>[false, true]) {
            await tester.pumpWidget(
              Directionality(
                textDirection: TextDirection.ltr,
                child: Center(
                  child: SizedBox(
                    width: width,
                    height: 20,
                    child: ProgressBar(
                      progress: 50,
                      total: 100,
                      buffered: 75,
                      thumbRadius: 8,
                      thumbCanPaintOutsideBar: canPaintOutside,
                      baseBarColor: Colors.grey,
                      progressBarColor: Colors.pink,
                      bufferedBarColor: Colors.pinkAccent,
                      thumbColor: Colors.pink,
                      thumbGlowColor: Colors.pink.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ),
            );

            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Expected zero ArgumentError for width=$width, thumbCanPaintOutsideBar=$canPaintOutside',
            );
            expect(find.byType(ProgressBar), findsOneWidget);
          }
        }
      },
    );
  });

  group('3. SliverFixedWrap 4 items -> 0 items rebuild safety', () {
    testWidgets(
      'rebuilding SliverFixedWrap from 4 items to 0 items throws zero ArgumentError',
      (tester) async {
        Widget buildList(int count) {
          return Directionality(
            textDirection: TextDirection.ltr,
            child: CustomScrollView(
              slivers: <Widget>[
                SliverFixedWrap(
                  mainAxisExtent: 36,
                  spacing: 8,
                  runSpacing: 8,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => SizedBox(
                      width: 80,
                      child: Text('Item $index'),
                    ),
                    childCount: count,
                  ),
                ),
              ],
            ),
          );
        }

        await tester.pumpWidget(buildList(4));
        expect(tester.takeException(), isNull);
        expect(find.text('Item 0'), findsOneWidget);
        expect(find.text('Item 3'), findsOneWidget);

        await tester.pumpWidget(buildList(0));
        expect(tester.takeException(), isNull);
        expect(find.text('Item 0'), findsNothing);

        // Ensure transitioning back from 0 to non-empty also works cleanly.
        await tester.pumpWidget(buildList(2));
        expect(tester.takeException(), isNull);
        expect(find.text('Item 0'), findsOneWidget);
        expect(find.text('Item 1'), findsOneWidget);
      },
    );
  });

  group('4. ModalBottomSheetLayout tight wide constraints safety', () {
    testWidgets(
      'pumps cleanly under BoxConstraints.tightFor(width: 800, height: 400) where minWidth > shortestSide',
      (tester) async {
        const childKey = ValueKey<String>('sheet-child');

        for (final adjustHeight in const <bool>[false, true]) {
          final sheet = adjustHeight
              ? const ModalBottomSheetLayout.all(
                  child: SizedBox(key: childKey, height: 120),
                )
              : const ModalBottomSheetLayout.width(
                  child: SizedBox(key: childKey, height: 120),
                );

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints.tightFor(
                    width: 800,
                    height: 400,
                  ),
                  child: sheet,
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason:
                'Expected zero BoxConstraints assertion error for adjustHeight=$adjustHeight',
          );
          final childSize = tester.getSize(find.byKey(childKey));
          expect(childSize.width, lessThanOrEqualTo(400.0));
          expect(childSize.width, greaterThan(0.0));
        }
      },
    );

    testWidgets(
      'pumps cleanly under ultra-wide tight constraints (1000 x 700) where minWidth > maxSheetWidth',
      (tester) async {
        const childKey = ValueKey<String>('wide-sheet-child');

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: OverflowBox(
              minWidth: 1000,
              maxWidth: 1000,
              minHeight: 700,
              maxHeight: 700,
              child: ModalBottomSheetLayout.width(
                child: SizedBox(key: childKey, height: 120),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final childSize = tester.getSize(find.byKey(childKey));
        expect(childSize.width, lessThanOrEqualTo(640.0));
      },
    );
  });

  group('5. CheckBoxText didUpdateWidget, height >= 40, and Semantics', () {
    testWidgets(
      'syncs checked state in didUpdateWidget, enforces height >= 40, and updates Semantics(checked)',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          final changes = <bool>[];
          Widget buildSubject(bool selected) {
            return MaterialApp(
              home: Scaffold(
                body: Center(
                  child: CheckBoxText(
                    text: '拉黑该用户',
                    selected: selected,
                    onChanged: changes.add,
                  ),
                ),
              ),
            );
          }

          await tester.pumpWidget(buildSubject(false));
          expect(tester.takeException(), isNull);

          final checkBoxFinder = find.byType(CheckBoxText);
          final size = tester.getSize(checkBoxFinder);
          expect(size.height, greaterThanOrEqualTo(40.0));

          expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
          expect(find.byIcon(Icons.check_box_outlined), findsNothing);
          expect(
            tester.getSemantics(checkBoxFinder),
            matchesSemantics(
              hasCheckedState: true,
              isChecked: false,
              hasTapAction: true,
              hasFocusAction: true,
              isFocusable: true,
              label: ' 拉黑该用户',
            ),
          );

          // Parent updates selected -> true; didUpdateWidget must update internal state & Semantics.
          await tester.pumpWidget(buildSubject(true));
          expect(tester.takeException(), isNull);
          expect(find.byIcon(Icons.check_box_outlined), findsOneWidget);
          expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
          expect(
            tester.getSemantics(checkBoxFinder),
            matchesSemantics(
              hasCheckedState: true,
              isChecked: true,
              hasTapAction: true,
              hasFocusAction: true,
              isFocusable: true,
              label: ' 拉黑该用户',
            ),
          );

          // Parent updates selected -> false; didUpdateWidget must reset internal state & Semantics.
          await tester.pumpWidget(buildSubject(false));
          expect(tester.takeException(), isNull);
          expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
          expect(
            tester.getSemantics(checkBoxFinder),
            matchesSemantics(
              hasCheckedState: true,
              isChecked: false,
              hasTapAction: true,
              hasFocusAction: true,
              isFocusable: true,
              label: ' 拉黑该用户',
            ),
          );

          // User tap toggles checked state, calls onChanged, and updates Semantics.
          await tester.tap(checkBoxFinder);
          await tester.pump();
          expect(changes, const <bool>[true]);
          expect(find.byIcon(Icons.check_box_outlined), findsOneWidget);
          expect(
            tester.getSemantics(checkBoxFinder),
            matchesSemantics(
              hasCheckedState: true,
              isChecked: true,
              hasTapAction: true,
              hasFocusAction: true,
              isFocusable: true,
              label: ' 拉黑该用户',
            ),
          );
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('6. VideoPopupMenu tooltip', () {
    testWidgets('exposes tooltip "更多" on PopupMenuButton', (tester) async {
      final item = _TestVideoItem();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: VideoPopupMenu(
                iconSize: 18,
                videoItem: item,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final popupBtn = tester.widget<PopupMenuButton<dynamic>>(
        find.byType(PopupMenuButton<dynamic>),
      );
      expect(popupBtn.tooltip, '更多');
      expect(find.byTooltip('更多'), findsOneWidget);
    });
  });

  group('7. RetryInterceptor redirect security & sendTimeout idempotency', () {
    test(
      'HTTPS -> HTTP same-host redirect strips Cookie and Authorization headers case-insensitively',
      () async {
        final adapter = _ScriptedHttpAdapter((options, attempt) async {
          if (attempt == 0) {
            return ResponseBody.fromString(
              '',
              302,
              headers: const <String, List<String>>{
                'location': <String>['http://example.com/downgraded'],
              },
            );
          }
          return ResponseBody.fromString('ok', 200);
        });
        final dio = Dio(
          BaseOptions(validateStatus: (s) => s != null && s < 300),
        )..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 1));

        final res = await dio.get<String>(
          'https://example.com/start',
          options: Options(
            followRedirects: true,
            maxRedirects: 3,
            headers: const <String, dynamic>{
              'Cookie': 'SESSDATA=secret',
              'Authorization': 'Bearer secret_token',
              'X-Keep': 'still-here',
            },
          ),
        );

        expect(res.data, 'ok');
        expect(adapter.captured, hasLength(2));
        expect(adapter.captured[0].uri.toString(), 'https://example.com/start');
        expect(
          adapter.captured[1].uri.toString(),
          'http://example.com/downgraded',
        );
        expect(adapter.captured[1].hasHeaderIgnoreCase('cookie'), isFalse);
        expect(
          adapter.captured[1].hasHeaderIgnoreCase('authorization'),
          isFalse,
        );
        expect(
          adapter.captured[1].headerValueIgnoreCase('x-keep'),
          'still-here',
        );
      },
    );

    test('non-http scheme redirect (file://) is rejected without following', () async {
      final adapter = _ScriptedHttpAdapter((options, attempt) async {
        return ResponseBody.fromString(
          '',
          302,
          headers: const <String, List<String>>{
            'location': <String>['file:///etc/passwd'],
          },
        );
      });
      final dio = Dio(
        BaseOptions(validateStatus: (s) => s != null && s < 300),
      )..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 2, 1));

      await expectLater(
        dio.get<String>(
          'https://example.com/redirect-to-file',
          options: Options(followRedirects: true, maxRedirects: 3),
        ),
        throwsA(isA<DioException>()),
      );
      expect(adapter.attempts, 1);
    });

    test(
      '302 redirect converts POST to GET, clears data, and removes content headers',
      () async {
        final adapter = _ScriptedHttpAdapter((options, attempt) async {
          if (attempt == 0) {
            return ResponseBody.fromString(
              '',
              302,
              headers: const <String, List<String>>{
                'location': <String>['https://example.com/after-post'],
              },
            );
          }
          return ResponseBody.fromString('done', 200);
        });
        final dio = Dio(
          BaseOptions(validateStatus: (s) => s != null && s < 300),
        )..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 1));

        final res = await dio.post<String>(
          'https://example.com/submit',
          data: const <String, Object>{'hello': 'world'},
          options: Options(
            followRedirects: true,
            maxRedirects: 3,
            contentType: Headers.jsonContentType,
            headers: const <String, dynamic>{'Content-Length': '17'},
          ),
        );

        expect(res.data, 'done');
        expect(res.isRedirect, isTrue);
        expect(adapter.captured, hasLength(2));
        expect(adapter.captured[0].method, 'POST');
        expect(adapter.captured[1].method, 'GET');
        expect(adapter.captured[1].data, isNull);
        expect(
          adapter.captured[1].hasHeaderIgnoreCase('content-type'),
          isFalse,
        );
        expect(
          adapter.captured[1].hasHeaderIgnoreCase('content-length'),
          isFalse,
        );
      },
    );

    test(
      'sendTimeout does NOT retry POST while it retries GET',
      () async {
        final postAdapter = _ScriptedHttpAdapter(
          (options, attempt) => Future<ResponseBody>.error(
            DioException(
              requestOptions: options,
              type: DioExceptionType.sendTimeout,
            ),
          ),
        );
        final postDio = Dio()..httpClientAdapter = postAdapter;
        postDio.interceptors.add(RetryInterceptor(postDio, 2, 1));

        await expectLater(
          postDio.post<String>(
            'https://example.com/mutate',
            data: const <String, Object>{'id': 1},
          ),
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.sendTimeout,
            ),
          ),
        );
        expect(postAdapter.attempts, 1);

        final getAdapter = _ScriptedHttpAdapter((options, attempt) async {
          if (attempt == 0) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.sendTimeout,
            );
          }
          return ResponseBody.fromString('recovered', 200);
        });
        final getDio = Dio()..httpClientAdapter = getAdapter;
        getDio.interceptors.add(RetryInterceptor(getDio, 2, 1));

        final res = await getDio.get<String>('https://example.com/read');
        expect(res.data, 'recovered');
        expect(getAdapter.attempts, 2);
      },
    );
  });

  group('8. DanmakuHttp.danmakuEditState / Api & SponsorBlock validateStatus', () {
    late _ScriptedHttpAdapter adapter;

    setUp(() {
      adapter = _ScriptedHttpAdapter(
        (options, attempt) async =>
            _jsonBody(const <String, dynamic>{'code': 0, 'message': 'ok'}),
      );
      Request.dio.httpClientAdapter = adapter;
    });

    tearDown(() {
      Request.dio.httpClientAdapter = originalAdapter;
    });

    test(
      'Api.danmakuEditState differs from Api.danmakuRecall and DanmakuHttp.danmakuEditState posts to Api.danmakuEditState',
      () async {
        expect(Api.danmakuEditState, isNot(Api.danmakuRecall));
        expect(Api.danmakuEditState, '/x/v2/dm/edit/state');
        expect(Api.danmakuRecall, '/x/dm/recall');

        final result = await DanmakuHttp.danmakuEditState(
          oid: 987654,
          ids: const <int>[101, 202],
          state: 1,
        );

        expect(result, isA<Success<String?>>());
        expect(adapter.captured, hasLength(1));
        final req = adapter.captured.single;
        expect(req.method, 'POST');
        expect(req.path, Api.danmakuEditState);
        expect(req.path, isNot(Api.danmakuRecall));
        expect(req.data, isA<Map<dynamic, dynamic>>());
        final body = req.data as Map<dynamic, dynamic>;
        expect(body['dmids'], '101,202');
        expect(body['oid'], 987654);
        expect(body['state'], 1);
        expect(body['type'], 1);
      },
    );

    test(
      'SponsorBlock validateStatus rejects 301/302/307 (triggering redirect) and accepts 200 and 404',
      () async {
        // Inspect validateStatus directly via a real SponsorBlock.ready() call.
        adapter.handler = (options, attempt) async =>
            ResponseBody.fromString('ok', 200);
        final okState = await SponsorBlock.ready();
        expect(okState, isA<Success<void>>());
        expect(adapter.captured, hasLength(1));

        final validateStatus = adapter.captured.single.validateStatus;
        expect(validateStatus(200), isTrue);
        expect(validateStatus(404), isTrue);
        expect(validateStatus(301), isFalse);
        expect(validateStatus(302), isFalse);
        expect(validateStatus(307), isFalse);
        expect(validateStatus(null), isFalse);

        // Also inspect non-silent _options.validateStatus via voteOnSponsorTime.
        adapter
          ..reset()
          ..handler = (options, attempt) async =>
              ResponseBody.fromString('ok', 200);
        final voteState = await SponsorBlock.voteOnSponsorTime(
          uuid: 'test-uuid',
          type: 1,
        );
        expect(voteState, isA<Success<void>>());
        final nonSilentValidateStatus = adapter.captured.single.validateStatus;
        expect(nonSilentValidateStatus(200), isTrue);
        expect(nonSilentValidateStatus(404), isTrue);
        expect(nonSilentValidateStatus(301), isFalse);
        expect(nonSilentValidateStatus(302), isFalse);
        expect(nonSilentValidateStatus(307), isFalse);
        expect(nonSilentValidateStatus(null), isFalse);

        // Verify 404 is accepted directly by validateStatus without retry/redirect.
        adapter
          ..reset()
          ..handler = (options, attempt) async =>
              ResponseBody.fromString('not found', 404);
        final notFoundState = await SponsorBlock.ready();
        expect(notFoundState, isA<Error>());
        expect((notFoundState as Error).code, 404);
        expect(adapter.attempts, 1);

        // Verify 301/302/307 are rejected by validateStatus so RetryInterceptor follows them.
        for (final redirectCode in const <int>[301, 302, 307]) {
          adapter
            ..reset()
            ..handler = (options, attempt) async {
              if (attempt == 0) {
                return ResponseBody.fromString(
                  '',
                  redirectCode,
                  headers: const <String, List<String>>{
                    'location': <String>['https://sb.example.com/api/ready-v2'],
                  },
                );
              }
              return ResponseBody.fromString('ok', 200);
            };

          final redirectedState = await SponsorBlock.ready();
          expect(
            redirectedState,
            isA<Success<void>>(),
            reason: 'Expected $redirectCode redirect to be followed cleanly',
          );
          expect(adapter.attempts, 2);
          expect(
            adapter.captured[1].uri.toString(),
            'https://sb.example.com/api/ready-v2',
          );
        }
      },
    );
  });

  group('9. ReplyThreadedIndentBox deep nesting, indent cap, & clean dispose', () {
    test(
      'indentWidthOf caps visual indent at maxVisualDepth (depth 25 == depth 10)',
      () {
        expect(
          RenderReplyThreadedIndentBox.indentWidthOf(25),
          RenderReplyThreadedIndentBox.indentWidthOf(10),
        );
        expect(
          RenderReplyThreadedIndentBox.indentWidthOf(25),
          (RenderReplyThreadedIndentBox.maxVisualDepth + 1) *
              RenderReplyThreadedIndentBox.indentStep,
        );
      },
    );

    testWidgets(
      'pumps depth: 25 inside narrow SizedBox(width: 120) and ultra-narrow SizedBox(width: 40) and disposes cleanly when untouched',
      (tester) async {
        const colors = <Color>[Colors.blue, Colors.green, Colors.orange];

        for (final width in const <double>[120.0, 40.0]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: width,
                  child: ReplyThreadedIndentBox(
                    depth: 25,
                    colors: colors,
                    divColor: Colors.grey,
                    onTapLine: () {},
                    onTapDot: (_) {},
                    onScrollLeft: () {},
                    child: const Text('Deeply nested reply'),
                  ),
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected zero negative BoxConstraints crash at width=$width',
          );
          expect(find.byType(ReplyThreadedIndentBox), findsOneWidget);
        }

        // Dispose untouched widget (no pointer events ever dispatched) to ensure
        // lazy gesture recognizers dispose without throwing.
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('10. VoteLayout tight BoxConstraints safety', () {
    testWidgets(
      'pumps cleanly under tight BoxConstraints.tightFor(width: 500) and tight wide constraints without minWidth > maxWidth assertion',
      (tester) async {
        for (final constraints in const <BoxConstraints>[
          BoxConstraints.tightFor(width: 500),
          BoxConstraints.tightFor(width: 800, height: 400),
          BoxConstraints.tightFor(width: 700, height: 550),
        ]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: constraints,
                  child: const VoteLayout(
                    left: SizedBox(height: 60),
                    right: SizedBox(height: 80),
                  ),
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected zero BoxConstraints assertion for $constraints',
          );
          expect(find.byType(VoteLayout), findsOneWidget);
        }
      },
    );
  });
}
