import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/player_unite_grpc.dart';
import 'package:PiliPlus/bili_stream/proto_wire.dart';
import 'package:PiliPlus/common/widgets/image_viewer/loading_indicator.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/pages/match_info/widgets/team_info_layout.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http2/http2.dart' show TransportConnectionException;
import 'package:material_ui/material_ui.dart' hide LoadingIndicator;
import 'package:media_kit/media_kit.dart';

// Directly import the HarmonyOS plugin implementations under ohos_plugins/ so
// both root `flutter analyze` and `.ohos_ephemeral` `flutter test` target the
// OHOS implementations rather than upstream pub-cache packages.
// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/bili_harmony_native/lib/src/harmony_player_bridge.dart';
import '../../ohos_plugins/chat_bottom_container/lib/src/chat_bottom_panel_container.dart';
import '../../ohos_plugins/file_picker/lib/src/file_picker_ohos.dart';
import '../../ohos_plugins/native_device_orientation/lib/src/native_device_orientation_ohos.dart';
import '../../ohos_plugins/saver_gallery/lib/src/saver_gallery_ohos.dart';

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

String _readRepoFile(String relativePath) =>
    _resolveRepoFile(relativePath).readAsStringSync().replaceAll('\r\n', '\n');

String _extractBlock(String source, String startMarker, String endMarker) {
  final startIdx = source.indexOf(startMarker);
  expect(
    startIdx,
    isNonNegative,
    reason: 'Missing start marker "$startMarker"',
  );
  final endIdx = source.indexOf(endMarker, startIdx + startMarker.length);
  expect(
    endIdx,
    greaterThan(startIdx),
    reason: 'Missing end marker "$endMarker" after "$startMarker"',
  );
  return source.substring(startIdx, endIdx + endMarker.length);
}

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options, int attempt)
  _handler;
  int attempts = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final attempt = attempts++;
    return _handler(options, attempt);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeNativePlayer extends Fake implements NativePlayer {
  _FakeNativePlayer({
    required this.current,
    PlayerState? state,
  }) : state = state ?? PlayerState();

  @override
  final List<Media> current;

  @override
  final PlayerState state;

  final List<Media> openedMedia = <Media>[];

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    if (playable is Media) {
      openedMedia.add(playable);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Wave AV1: Wave AU Adversarial Fixes', () {
    test(
      'rank/zone/view.dart, pgc_index/view.dart, and live_area_detail/child/view.dart ref-count Get.delete via _refCounts',
      () {
        final targets = <(String, String)>[
          ('lib/pages/rank/zone/view.dart', 'ZoneController'),
          ('lib/pages/pgc_index/view.dart', 'PgcIndexController'),
          (
            'lib/pages/live_area_detail/child/view.dart',
            'LiveAreaChildController',
          ),
        ];

        for (final (path, controllerType) in targets) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('static final Map<String, int> _refCounts = {};'),
            reason: '$path must track ref-counts per controller tag',
          );
          expect(
            src,
            contains('_refCounts[_tag] = (_refCounts[_tag] ?? 0) + 1;'),
            reason: '$path must increment _refCounts[_tag] in initState',
          );
          final disposeBlock = _extractBlock(
            src,
            'void dispose() {',
            'super.dispose();',
          );
          expect(
            disposeBlock,
            contains('final remaining = (_refCounts[_tag] ?? 1) - 1;'),
            reason: '$path must decrement _refCounts[_tag] in dispose',
          );
          expect(
            disposeBlock,
            contains('if (remaining <= 0)'),
            reason: '$path must only delete controller when remaining <= 0',
          );
          expect(
            disposeBlock,
            contains('_refCounts.remove(_tag);'),
            reason: '$path must remove zeroed _refCounts entry',
          );
          expect(
            disposeBlock,
            contains('if (Get.isRegistered<$controllerType>(tag: _tag))'),
            reason: '$path must guard Get.delete with isRegistered',
          );
          expect(
            disposeBlock,
            contains('Get.delete<$controllerType>(tag: _tag);'),
            reason: '$path must delete $controllerType when last ref disposes',
          );
        }
      },
    );

    test(
      'follow/controller.dart defers FollowChildController deletion via _pendingDeleteTags and flushes in onClose()',
      () {
        final src = _readRepoFile(
          'lib/pages/follow/controller.dart',
        );

        expect(src, contains('final Set<String> _pendingDeleteTags = {};'));

        final delBlock = _extractBlock(
          src,
          'Future<void> onDelTag(int index, int tagid) async {',
          'void onClose() {',
        );
        expect(delBlock, contains('_pendingDeleteTags.add(childTag);'));
        expect(
          delBlock,
          contains('WidgetsBinding.instance.addPostFrameCallback((_) {'),
        );
        expect(
          delBlock,
          contains(
            'if (_pendingDeleteTags.remove(childTag) &&\n              Get.isRegistered<FollowChildController>(tag: childTag))',
          ),
        );
        expect(
          delBlock,
          contains('Get.delete<FollowChildController>(tag: childTag);'),
        );

        final closeBlock = _extractBlock(
          src,
          'void onClose() {',
          'super.onClose();',
        );
        expect(closeBlock, contains('for (final childTag in _pendingDeleteTags)'));
        expect(
          closeBlock,
          contains('Get.delete<FollowChildController>(tag: childTag);'),
        );
        expect(closeBlock, contains('_pendingDeleteTags.clear();'));
      },
    );

    testWidgets(
      'LoadingIndicator builds cleanly with semantics enabled and config.textDirection = TextDirection.ltr without external Semantics wrapper',
      (WidgetTester tester) async {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/loading_indicator.dart',
        );
        expect(src, contains('..textDirection = TextDirection.ltr'));

        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            const Center(
              child: LoadingIndicator(size: 48, progress: 0.65),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);

          final node = tester.getSemantics(find.byType(LoadingIndicator));
          final data = node.getSemanticsData();
          expect(data.textDirection, TextDirection.ltr);
          expect(data.value, '65');
          expect(data.minValue, '0');
          expect(data.maxValue, '100');

          // Also verify non-finite progress clamps cleanly with semantics active.
          await tester.pumpWidget(
            const Center(
              child: LoadingIndicator(size: 48, progress: double.nan),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(
            tester
                .getSemantics(find.byType(LoadingIndicator))
                .getSemanticsData()
                .value,
            '0',
          );
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    test(
      'BiliDevicePlugin.ets gates returningToSystemFromOverride on ctx !== null and clears pendingSystemColorModeSync on detach',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();

        final detachBlock = _extractBlock(
          src,
          'onDetachedFromAbility(): void {',
          'private ensureWindowEventListener(): void {',
        );
        expect(
          detachBlock,
          contains('this.pendingSystemColorModeSync = false;'),
        );

        final setColorBlock = _extractBlock(
          src,
          "if (method === 'setColorMode') {",
          "if (method === 'moveToBackground') {",
        );
        expect(
          setColorBlock,
          contains(
            "ctx !== null && normalizedMode === 'system' && prevMode !== 'system';",
          ),
        );
        expect(
          setColorBlock,
          contains('this.pendingSystemColorModeSync = returningToSystemFromOverride;'),
        );
      },
    );
  });

  group('Wave AV2: Dio Transport/Retry & BiliStream gRPC/CDN Failover', () {
    test(
      'RetryInterceptor handles multi-valued Location redirect header without throwing',
      () async {
        final requestedUrls = <String>[];
        final dio = Dio()
          ..httpClientAdapter = _ScriptedAdapter((options, attempt) async {
            requestedUrls.add(options.uri.toString());
            if (attempt == 0) {
              return ResponseBody.fromString(
                '',
                302,
                headers: const <String, List<String>>{
                  'location': <String>[
                    'https://target.example.com/ok',
                    'https://ignored.example.com/bad',
                  ],
                },
              );
            }
            return ResponseBody.fromString('redirected-ok', 200);
          });
        dio.options.validateStatus = (int? s) => s != null && s >= 200 && s < 300;
        dio.interceptors.add(RetryInterceptor(dio, 0, 10));

        final res = await dio.get<String>('https://origin.example.com/start');
        expect(res.data, 'redirected-ok');
        expect(res.isRedirect, isTrue);
        expect(requestedUrls, <String>[
          'https://origin.example.com/start',
          'https://target.example.com/ok',
        ]);
      },
    );

    test(
      'RetryInterceptor passes through 307/308 redirects carrying FormData without StateError',
      () async {
        for (final statusCode in const <int>[307, 308]) {
          var attempts = 0;
          final dio = Dio()
            ..httpClientAdapter = _ScriptedAdapter((options, attempt) async {
              attempts++;
              return ResponseBody.fromString(
                'temporary redirect',
                statusCode,
                headers: const <String, List<String>>{
                  'location': <String>['https://upload.example.com/next'],
                },
              );
            });
          dio.options.validateStatus =
              (int? s) => s != null && s >= 200 && s < 300;
          dio.interceptors.add(RetryInterceptor(dio, 1, 10));

          final formData = FormData.fromMap(<String, dynamic>{'k': 'v'});
          await expectLater(
            dio.post<String>(
              'https://upload.example.com/submit',
              data: formData,
            ),
            throwsA(
              isA<DioException>().having(
                (e) => e.response?.statusCode,
                'statusCode',
                statusCode,
              ),
            ),
          );
          expect(attempts, 1);
        }
      },
    );

    test(
      'RetryInterceptor invokes onResetConnection for POST failing with SocketException or TransportConnectionException',
      () async {
        for (final transportErr in <Object>[
          const SocketException('Connection reset by peer'),
          TransportConnectionException(0, 'HTTP/2 GOAWAY'),
        ]) {
          var resetCount = 0;
          var attempts = 0;
          final dio = Dio()
            ..httpClientAdapter = _ScriptedAdapter((options, attempt) {
              attempts++;
              return Future<ResponseBody>.error(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.unknown,
                  error: transportErr,
                ),
              );
            });
          dio.interceptors.add(
            RetryInterceptor(
              dio,
              2,
              10,
              onResetConnection: () => resetCount++,
            ),
          );

          await expectLater(
            dio.post<String>('https://api.example.com/mutate', data: 'body'),
            throwsA(isA<DioException>()),
          );
          expect(resetCount, 1);
          expect(attempts, 1);
        }
      },
    );

    test(
      'http/init.dart registers RetryInterceptor unconditionally, wires _MobileLifecycleObserver on mobile, and clears WBI cooldown on resume',
      () {
        final src = _readRepoFile('lib/http/init.dart');

        final ctorBlock = _extractBlock(
          src,
          'Request._internal() {',
          'Future<Response> get<T>(',
        );
        expect(ctorBlock, isNot(contains('if (Pref.retryCount > 0)')));
        expect(ctorBlock, contains('dio.interceptors.add(\n      RetryInterceptor('));
        expect(ctorBlock, contains('if (PlatformUtils.isMobile)'));
        expect(ctorBlock, contains('_watchMobileLifecycle();'));

        final observerBlock = _extractBlock(
          src,
          'class _MobileLifecycleObserver with WidgetsBindingObserver {',
          'break;\n    }\n  }\n}',
        );
        expect(observerBlock, contains('case AppLifecycleState.resumed:'));
        expect(observerBlock, contains('WbiSign.clearFailureCooldown();'));
        expect(
          observerBlock,
          contains('Request._resetAdaptersForNetworkChange(force: false);'),
        );
      },
    );

    test(
      'player_unite_grpc.dart uses IdUtils.tryBv2av, last Grpc-Status header, and GrpcReq.decompressProtobuf',
      () {
        final src = _readRepoFile(
          'lib/bili_stream/player_unite_grpc.dart',
        );

        final fetchBlock = _extractBlock(
          src,
          'static Future<({PlayUrlModel model, List<String> emittedUrls})?> fetch({',
          'return null;\n    }\n  }',
        );
        expect(fetchBlock, contains('IdUtils.tryBv2av(resolvedBvid)'));
        expect(
          fetchBlock,
          contains("response.headers['Grpc-Status']?.lastOrNull"),
        );
        expect(fetchBlock, contains('GrpcReq.decompressProtobuf(bytes)'));
      },
    );

    test(
      'CdnAccelerator locks uposTemplate onto healthy official UPOS URL over MCDN upgcxcode and configures proxy/cert on probe HttpClient',
      () {
        final cdn = CdnAccelerator(enableBackgroundProbe: false);
        addTearDown(cdn.dispose);

        const mcdnUpgcxcode =
            'https://xy112x53x210x11xy.mcdn.bilivideo.cn:4483/upgcxcode/10/20/video.m4s?os=mcdn&sign=mcdn_only';
        const officialUposUpgcxcode =
            'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/10/20/video.m4s?os=upos&sign=official_sig';

        final selected = cdn.selectUrl(
          const <String>[mcdnUpgcxcode, officialUposUpgcxcode],
          defaultCDNService: CDNService.ali,
          triggerProbe: false,
        );
        final uri = Uri.parse(selected);
        expect(uri.host, 'upos-sz-mirrorali.bilivideo.com');
        expect(uri.hasPort, isFalse);
        expect(uri.queryParameters['os'], 'upos');
        expect(uri.queryParameters['sign'], 'official_sig');

        // Contract check on _probeMirrors proxy and badCertificateCallback setup.
        final src = _resolveRepoFile(
          'lib/bili_stream/cdn_accelerator.dart',
        ).readAsStringSync();
        final probeBlock = _extractBlock(
          src,
          'Future<void> _probeMirrors(Uri templateUri, {required bool isGrpc}) async {',
          '_activeProbeClient = client;',
        );
        expect(probeBlock, contains('if (Pref.enableSystemProxy)'));
        expect(
          probeBlock,
          contains("client.findProxy = (_) => 'PROXY \$host:\$port';"),
        );
        expect(
          probeBlock,
          contains('if (kDebugMode || Pref.badCertificateCallback)'),
        );
        expect(
          probeBlock,
          contains('client.badCertificateCallback = (cert, host, port) => true;'),
        );
      },
    );

    testWidgets(
      'BiliStreamEngine delegates expired deadline URLs to fallbackRefresh without blacklisting healthy hosts and rewrites non-ASCII EDL using UTF-8 byte lengths',
      (WidgetTester tester) async {
        CdnAccelerator.instance.resetState();
        BiliStreamEngine.clearFailoverState();
        addTearDown(() {
          CdnAccelerator.instance.resetState();
          BiliStreamEngine.clearFailoverState();
        });

        // 1. Expired Unix-timestamp deadline delegates directly to fallbackRefresh
        // without blacklisting the healthy UPOS host.
        const expiredUrl =
            'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/v.m4s?os=upos&deadline=1600000000';
        final expiredPlayer = _FakeNativePlayer(
          current: const <Media>[Media(expiredUrl)],
        );
        var fallbackCalls = 0;
        await BiliStreamEngine.failoverAndRefresh(
          expiredPlayer,
          NetworkSource(videoSource: expiredUrl, audioSource: null),
          'tcp: failed to read $expiredUrl',
          fallbackRefresh: () async {
            fallbackCalls++;
          },
        );
        expect(fallbackCalls, 1);
        expect(expiredPlayer.openedMedia, isEmpty);
        expect(
          CdnAccelerator.instance.isHostInCooldown(
            'upos-sz-mirrorali.bilivideo.com',
          ),
          isFalse,
        );

        // 2. Non-ASCII EDL URI rewriting uses UTF-8 byte lengths (not UTF-16 length).
        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: const SizedBox.shrink(),
          ),
        );
        const videoAli =
            'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/测试视频.m4s?os=upos&deadline=2999999999';
        const videoCos =
            'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/测试视频.m4s?os=upos&deadline=2999999999';
        const audioHw =
            'https://upos-sz-mirrorhw.bilivideo.com/upgcxcode/1/2/音轨.m4s?os=upos&deadline=2999999999';

        CdnAccelerator.instance.selectUrl(
          const <String>[videoAli, videoCos],
          triggerProbe: false,
        );
        final vBytes = utf8.encode(videoAli).length;
        final aBytes = utf8.encode(audioHw).length;
        expect(vBytes, greaterThan(videoAli.length));

        final edlUri =
            'edl://%$vBytes%$videoAli;!new_stream;!no_chapters;%$aBytes%$audioHw';
        final edlPlayer = _FakeNativePlayer(
          current: <Media>[Media(edlUri)],
          state: PlayerState(position: const Duration(seconds: 12)),
        );
        var edlFallbackCalls = 0;
        await BiliStreamEngine.failoverAndRefresh(
          edlPlayer,
          NetworkSource(videoSource: videoAli, audioSource: audioHw),
          'http: connection reset on $videoAli',
          fallbackRefresh: () async {
            edlFallbackCalls++;
          },
        );
        await tester.pump(const Duration(seconds: 2));

        expect(edlFallbackCalls, 0);
        expect(edlPlayer.openedMedia, hasLength(1));
        final rewritten = edlPlayer.openedMedia.single.uri;
        final expectedVBytes = utf8.encode(videoCos).length;
        expect(
          rewritten,
          'edl://%$expectedVBytes%$videoCos;!new_stream;!no_chapters;%$aBytes%$audioHw',
        );
      },
    );

    test(
      'proto_wire throws FormatException (not RangeError) on near-INT64_MAX varint length',
      () {
        // Field 1, wire type 2 (length-delimited), varint length = 0x7FFFFFFFFFFFFFFF
        final malformed = Uint8List.fromList(const <int>[
          (1 << 3) | 2,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0x7F,
          0x00,
        ]);

        expect(
          () => BiliProtoMessage(malformed),
          throwsA(isA<FormatException>()),
        );
        expect(
          () => PlayerUniteGrpc.decodeReply(
            malformed,
            expectedAid: 1,
            expectedCid: 2,
            videoType: VideoType.ugc,
          ),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });

  group('Wave AV3: HTTP Endpoints', () {
    test(
      'http/msg.dart configures 60s sendTimeout, 30s receiveTimeout, and CancelToken on uploadImage/uploadBfs',
      () {
        final src = _resolveRepoFile('lib/http/msg.dart').readAsStringSync();

        final uploadImageBlock = _extractBlock(
          src,
          'static Future<LoadingState<Map>> uploadImage({',
          'static Future<LoadingState<UploadBfsResData>> uploadBfs({',
        );
        expect(uploadImageBlock, contains('CancelToken? cancelToken,'));
        expect(
          uploadImageBlock,
          contains('sendTimeout: const Duration(seconds: 60),'),
        );
        expect(
          uploadImageBlock,
          contains('receiveTimeout: const Duration(seconds: 30),'),
        );
        expect(uploadImageBlock, contains('cancelToken: cancelToken,'));

        final uploadBfsBlock = _extractBlock(
          src,
          'static Future<LoadingState<UploadBfsResData>> uploadBfs({',
          'static Future<LoadingState<void>> createTextDynamic(',
        );
        expect(uploadBfsBlock, contains('CancelToken? cancelToken,'));
        expect(
          uploadBfsBlock,
          contains('sendTimeout: const Duration(seconds: 60),'),
        );
        expect(
          uploadBfsBlock,
          contains('receiveTimeout: const Duration(seconds: 30),'),
        );
        expect(uploadBfsBlock, contains('cancelToken: cancelToken,'));
      },
    );

    test(
      'http/sponsor_block.dart enforces 5s silent timeouts and wires CancelToken through _get/getSkipSegments/getPortVideo',
      () {
        final src = _resolveRepoFile(
          'lib/http/sponsor_block.dart',
        ).readAsStringSync();

        final silentBlock = _extractBlock(
          src,
          'static final _silentOptions = Options(',
          'static String _api(String api)',
        );
        expect(
          silentBlock,
          contains('connectTimeout: const Duration(seconds: 5),'),
        );
        expect(
          silentBlock,
          contains('receiveTimeout: const Duration(seconds: 5),'),
        );
        expect(
          silentBlock,
          contains("extra: const {'account': NoAccount(), 'silent': true},"),
        );

        final getSkipBlock = _extractBlock(
          src,
          'static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({',
          'static Future<LoadingState<void>> voteOnSponsorTime({',
        );
        expect(getSkipBlock, contains('CancelToken? cancelToken,'));
        expect(getSkipBlock, contains('cancelToken: cancelToken,'));

        final getPortBlock = _extractBlock(
          src,
          'static Future<LoadingState<String>> getPortVideo({',
          'static Future<LoadingState<String>> postPortVideo({',
        );
        expect(getPortBlock, contains('CancelToken? cancelToken,'));
        expect(getPortBlock, contains('cancelToken: cancelToken,'));
      },
    );

    test(
      'dynamics.dart, user.dart, search.dart, reply.dart, and member.dart mark silent requests, use null-safe toast, and forward searchSuggest CancelToken',
      () {
        final dynamicsSrc = _resolveRepoFile(
          'lib/http/dynamics.dart',
        ).readAsStringSync();
        expect(
          dynamicsSrc,
          contains("options: Options(extra: const {'silent': true}),"),
        );

        final userSrc = _readRepoFile(
          'lib/http/user.dart',
        );
        final toViewBlock = _extractBlock(
          userSrc,
          'Api.toViewLater,',
          'return const Error(null);\n    }\n  }',
        );
        expect(toViewBlock, contains("extra: const {'silent': true},"));
        expect(
          toViewBlock,
          contains(
            "(res.data is Map ? res.data['message']?.toString() : null) ?? '操作失败'",
          ),
        );
        final toViewDelBlock = _extractBlock(
          userSrc,
          'Api.toViewDel,',
          'return const Error(null);\n    }\n  }',
        );
        expect(toViewDelBlock, contains("extra: const {'silent': true},"));
        expect(
          toViewDelBlock,
          contains(
            "(res.data is Map ? res.data['message']?.toString() : null) ?? '操作失败'",
          ),
        );

        final searchSrc = _resolveRepoFile(
          'lib/http/search.dart',
        ).readAsStringSync();
        final suggestBlock = _extractBlock(
          searchSrc,
          'static Future<LoadingState<SearchSuggestModel>> searchSuggest({',
          'if (res.data case {',
        );
        expect(suggestBlock, contains('CancelToken? cancelToken,'));
        expect(suggestBlock, contains('cancelToken: cancelToken,'));
        expect(
          suggestBlock,
          contains("options: Options(extra: const {'silent': true}),"),
        );
        final ab2cBlock = _extractBlock(
          searchSrc,
          'Api.ab2c,',
          'if (res.data case {',
        );
        expect(
          ab2cBlock,
          contains("options: Options(extra: const {'silent': true}),"),
        );

        final replySrc = _readRepoFile('lib/http/reply.dart');
        final subjectModifyBlock = _extractBlock(
          replySrc,
          'Api.replySubjectModify,',
          "if (res.data case {'code': 0})",
        );
        expect(subjectModifyBlock, contains("extra: const {'silent': true},"));

        final memberSrc = _resolveRepoFile(
          'lib/http/member.dart',
        ).readAsStringSync();
        final reportBlock = _extractBlock(
          memberSrc,
          "'reason_v2': ?reasonV2,",
          "SmartDialog.showToast('举报成功');",
        );
        expect(reportBlock, contains("extra: const {'silent': true},"));
      },
    );

    test(
      'http/login.dart pattern-matches getHDcode payload and splits comma-folded Set-Cookie headers in webExchangeCookie',
      () {
        final src = _resolveRepoFile('lib/http/login.dart').readAsStringSync();

        final hdBlock = _extractBlock(
          src,
          'getHDcode() async {',
          'static Future codePoll(String authCode) async {',
        );
        expect(
          hdBlock,
          contains(
            "'data': {'auth_code': final String authCode, 'url': final String url},",
          ),
        );
        expect(hdBlock, contains('return Success((authCode: authCode, url: url));'));

        expect(
          src,
          contains(
            "static final RegExp _setCookieSplitRegExp = RegExp(r',(?=[^;,]+?=)');",
          ),
        );
        final exchangeBlock = _extractBlock(
          src,
          'static Future webExchangeCookie({',
          'static Future oauth2AccessToken({',
        );
        expect(
          exchangeBlock,
          contains('for (final part in raw.split(_setCookieSplitRegExp))'),
        );
      },
    );
  });

  group('Wave AV4: Local OHOS Plugins', () {
    test(
      'ohos_player_channel.dart re-subscribes after upstream onDone and media_kit real.dart orders _eventSub, clears URLs on stop, guards setAudioTrack, and clears completed on seek',
      () async {
        final channelSrc = _resolveRepoFile(
          'ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart',
        ).readAsStringSync();
        final eventsBlock = _extractBlock(
          channelSrc,
          'static Stream<Map<String, Object?>> get events {',
          'static Future<OhosPlayerSessionHandle?> create({',
        );
        expect(eventsBlock, contains('controller.hasListener &&'));
        expect(eventsBlock, contains('_nativeEventsSub == null &&'));
        expect(eventsBlock, contains('_ensureNativeEventsSubscription();'));

        final realSrc = _readRepoFile(
          'ohos_plugins/media_kit/lib/src/player/native/player/real.dart',
        );
        final initBlock = _extractBlock(
          realSrc,
          '_sessionId = sid;',
          'textureIdNotifier.value = handle.textureId;',
        );
        expect(
          initBlock.indexOf(
            '_eventSub = OhosPlayerChannel.events.listen(_onNativeEvent);',
          ),
          lessThan(initBlock.indexOf('textureIdNotifier.value = handle.textureId;')),
        );
        final stopBlock = _extractBlock(
          realSrc,
          'Future<void> stop() async {',
          'Future<void> seek(Duration duration, {bool precise = true}) async {',
        );
        expect(stopBlock, contains("_activeVideoUrl = '';"));
        expect(stopBlock, contains("_activeAudioUrl = '';"));
        expect(
          realSrc,
          contains('if (_opened && sid != null && _activeVideoUrl.isNotEmpty)'),
        );

        // Behavioral verification: seek() after EOF emits completed=false.
        const playerChannel = MethodChannel('com.piliplus.harmony/player');
        const eventChannelName = 'com.piliplus.harmony/player/events';
        const eventMethodChannel = MethodChannel(eventChannelName);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(eventMethodChannel, (_) async => null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              if (call.method == 'create') {
                return const <String, Object>{
                  'sessionId': 9901,
                  'textureId': 9902,
                };
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(playerChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(eventMethodChannel, null);
        });

        final player = await Player.create();
        addTearDown(player.dispose);

        final completedEvents = <bool>[];
        final sub = player.stream.completed.listen(completedEvents.add);
        addTearDown(sub.cancel);

        await player.open(
          const Media('https://cdn.example.com/clip.m4s'),
          play: true,
        );
        final eofEnvelope = const StandardMethodCodec().encodeSuccessEnvelope(
          const <String, Object?>{
            'sessionId': 9901,
            'sourceVersion': 1,
            'type': 'state',
            'position': 30.0,
            'duration': 30.0,
            'paused': true,
            'buffering': false,
            'eof': true,
            'loaded': true,
          },
        );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(eventChannelName, eofEnvelope, (_) {});
        await Future<void>.delayed(Duration.zero);
        expect(player.state.completed, isTrue);

        await player.seek(const Duration(seconds: 5));
        await Future<void>.delayed(Duration.zero);
        expect(player.state.completed, isFalse);
        expect(completedEvents, containsAllInOrder(<bool>[true, false]));
      },
    );

    test(
      'flutter_volume_controller_ohos resets _listenerSubscription and checks hasListener; native_device_orientation_ohos resets _paused on cancel and new subscription',
      () async {
        final volSrc = _readRepoFile(
          'ohos_plugins/flutter_volume_controller/lib/src/flutter_volume_controller_ohos.dart',
        );
        final stopVolBlock = _extractBlock(
          volSrc,
          'static void _stopNativeVolumeStream() {',
          'static StreamSubscription<double>? addListener(',
        );
        expect(stopVolBlock, contains('_listenerSubscription = null;'));
        expect(
          volSrc,
          contains(
            '_volumeController.hasListener &&\n                identical(_listenerSubscription, sub)',
          ),
        );

        final oriSrc = _readRepoFile(
          'ohos_plugins/native_device_orientation/lib/src/native_device_orientation_ohos.dart',
        );
        final onOriBlock = _extractBlock(
          oriSrc,
          '@override\n  Stream<OrientationParams> onOrientationChanged({',
          '@override\n  Future<DeviceOrientation> orientation({',
        );
        expect(onOriBlock, contains('onCancel: () {\n        _paused = false;'));
        expect(
          onOriBlock,
          contains('if (!(_controller?.hasListener ?? false)) {\n      _paused = false;'),
        );

        // Behavioral verification: pause() while listening, cancel listener,
        // then subscribe freshly -> _paused resets and new events flow!
        const oriEventChannel = 'com.piliplus.harmony/orientation';
        const oriMethodChannel = MethodChannel(oriEventChannel);
        var listenCount = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(oriMethodChannel, (MethodCall call) async {
              if (call.method == 'listen') listenCount++;
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(oriMethodChannel, null);
        });

        final orientationPlugin = MethodChannelNativeDeviceOrientation();
        final sub1 = orientationPlugin.onOrientationChanged().listen((_) {});
        await orientationPlugin.pause();
        await sub1.cancel();

        final received = <OrientationParams>[];
        final sub2 = orientationPlugin.onOrientationChanged().listen(
          received.add,
        );
        addTearDown(sub2.cancel);
        expect(listenCount, greaterThanOrEqualTo(2));

        final eventBytes = const StandardMethodCodec().encodeSuccessEnvelope(
          'landscapeLeft',
        );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(oriEventChannel, eventBytes, (_) {});
        await Future<void>.delayed(Duration.zero);
        expect(
          received,
          <OrientationParams>[
            const OrientationParams(
              orientation: DeviceOrientation.landscapeLeft,
            ),
          ],
        );
      },
    );

    testWidgets(
      'chat_bottom_panel_container recovers to none via _dismissedWhileHeld when keyboard dismisses during hold timeout',
      (WidgetTester tester) async {
        final src = _resolveRepoFile(
          'ohos_plugins/chat_bottom_container/lib/src/chat_bottom_panel_container.dart',
        ).readAsStringSync();
        expect(src, contains('bool _dismissedWhileHeld = false;'));
        expect(
          src,
          contains('(_dismissedWhileHeld || !widget.inputFocusNode.hasFocus)'),
        );
        expect(src, contains('_dismissedWhileHeld = true;'));

        final controller = ChatBottomPanelContainerController<String>();
        final focusNode = FocusNode();
        addTearDown(focusNode.dispose);
        final transitions = <ChatBottomPanelType>[];

        Widget buildWithInset(double bottomInset) {
          return Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                size: const Size(400, 800),
                viewInsets: EdgeInsets.only(bottom: bottomInset),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ChatBottomPanelContainer<String>(
                  controller: controller,
                  inputFocusNode: focusNode,
                  otherPanelWidget: (_) => const SizedBox(height: 220),
                  onPanelTypeChange: (type, _) => transitions.add(type),
                ),
              ),
            ),
          );
        }

        // Keyboard opens -> learns keyboardHeight=260.
        await tester.pumpWidget(buildWithInset(260));
        await tester.pump();
        expect(controller.keyboardHeight, 260);

        // Switch keyboard -> other -> keyboard (triggers _holdKeyboardHeight).
        controller.updatePanelType(ChatBottomPanelType.other, data: 'emoji');
        await tester.pump();
        controller.updatePanelType(ChatBottomPanelType.keyboard);
        await tester.pump();

        // Keyboard dismisses while height is held (inset drops to 0).
        await tester.pumpWidget(buildWithInset(0));
        await tester.pump();

        // Wait past 450ms _kHoldTimeout -> recovers cleanly to .none!
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(controller.currentPanelType, ChatBottomPanelType.none);
        expect(transitions.last, ChatBottomPanelType.none);
      },
    );

    test(
      'file_picker_ohos normalizes file://docs URI with #, ?, and literal % without truncation',
      () async {
        const mediaExportChannel = MethodChannel(
          'com.piliplus.harmony/media_export',
        );
        const trickyUri =
            'file://docs/storage/Users/currentUser/Download/【EP#1】100% 教程?.mp4';
        const expectedPath =
            '/storage/Users/currentUser/Download/【EP#1】100% 教程?.mp4';

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(mediaExportChannel, (
              MethodCall call,
            ) async {
              if (call.method == 'saveBytesWithPicker') {
                return trickyUri;
              }
              if (call.method == 'pickFiles') {
                return <Object?>[trickyUri];
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(mediaExportChannel, null);
        });

        final savedUri = await FilePicker.saveFile(
          fileName: '【EP#1】100% 教程?.mp4',
          bytes: Uint8List.fromList(const <int>[1, 2, 3]),
        );
        expect(savedUri, isNotNull);
        expect(savedUri!.toFilePath(windows: false), expectedPath);

        final picked = await FilePicker.pickFiles();
        expect(picked, hasLength(1));
        expect(picked.single.path, expectedPath);
        expect(picked.single.name, '【EP#1】100% 教程?.mp4');
      },
    );

    test(
      'saver_gallery_ohos normalizes file://docs URI with #, ?, and literal % without truncation',
      () async {
        const trickyUri =
            'file://docs/storage/Users/currentUser/Download/【EP#1】100% 教程?.mp4';
        const expectedPath =
            '/storage/Users/currentUser/Download/【EP#1】100% 教程?.mp4';

        final res = await SaverGallery.saveFile(
          filePath: trickyUri,
          fileName: '【EP#1】100% 教程?.mp4',
        );
        expect(res.isSuccess, isFalse);
        expect(res.errorMessage, 'File does not exist: $expectedPath');
      },
    );
  });

  group('Wave AV5: Native Bridges, Helpers & bilimpv.cpp', () {
    test(
      'harmony_player_bridge uses _CachedEventStream, sends isPlaying/isLive PiP keys, and catches PlatformException in HarmonyAvMuxBridge',
      () async {
        final src = _resolveRepoFile(
          'ohos_plugins/bili_harmony_native/lib/src/harmony_player_bridge.dart',
        ).readAsStringSync();
        expect(src, contains('class _CachedEventStream {'));
        expect(src, contains('clearAndCleanup();'));

        const pipChannel = MethodChannel('com.piliplus.harmony/pip');
        const avmuxChannel = MethodChannel('com.piliplus.harmony/avmux');
        final pipCalls = <MethodCall>[];

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pipChannel, (MethodCall call) async {
              pipCalls.add(call);
              return true;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(avmuxChannel, (MethodCall call) {
              throw PlatformException(code: 'MUX_ERR', message: 'boom');
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(pipChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(avmuxChannel, null);
        });

        await HarmonyPipBridge.enterPip(
          width: 1280,
          height: 720,
          autoEnter: true,
          isLive: true,
          isPlaying: true,
        );
        await HarmonyPipBridge.updatePipState(isPlaying: false, isLive: true);
        expect(pipCalls, hasLength(2));
        expect(
          pipCalls[0].arguments,
          containsPair('isPlaying', true),
        );
        expect(pipCalls[0].arguments, containsPair('isLive', true));
        expect(
          pipCalls[1].arguments,
          const <String, Object?>{'isPlaying': false, 'isLive': true},
        );

        expect(
          await HarmonyAvMuxBridge.startMux(
            jobId: 'j1',
            videoPath: '/tmp/v.m4s',
            audioPath: '/tmp/a.m4s',
            outputPath: '/tmp/out.mp4',
          ),
          isNull,
        );
        await expectLater(HarmonyAvMuxBridge.cancelMux('j1'), completes);
        expect(await HarmonyAvMuxBridge.validateMp4('/tmp/out.mp4'), isNull);
      },
    );

    test(
      'BiliHarmonyNativePlugin.ets guards detached calls, handles moveToBackground, allows 0-byte saveBytesWithPicker, detects user cancel, and opens file:// via fs.open',
      () {
        final src = _resolveRepoFile(
          'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets',
        ).readAsStringSync();

        final onCallBlock = _extractBlock(
          src,
          'onMethodCall(call: MethodCall, result: MethodResult): void {',
          "if (method === 'getPlatformVersion') {",
        );
        expect(onCallBlock, contains('if (this.detached) {'));
        expect(onCallBlock, contains("result.error('DETACHED', 'Plugin detached', null);"));

        final bgBlock = _extractBlock(
          src,
          "if (method === 'moveToBackground') {",
          "if (method === 'saveImageToGallery') {",
        );
        expect(bgBlock, contains('bgCtx.moveAbilityToBackground()'));

        final saveBytesBlock = _extractBlock(
          src,
          "if (method === 'saveBytesWithPicker') {",
          'this.saveBytesWithPicker(',
        );
        expect(saveBytesBlock, contains('if (ctx === null || bytes === null) {'));
        expect(saveBytesBlock, isNot(contains('bytes.byteLength === 0')));

        expect(src, contains('if (this.isUserCancelError(err))'));
        expect(src, contains("if (sourcePath.startsWith('file://')) {"));
        expect(
          src,
          contains('srcFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);'),
        );
        expect(src, contains('await fs.copyFile(srcFile.fd, targetFile.fd);'));
      },
    );

    test(
      'avsession_helper, pip_helper, avmux_helper, android_helper, and bilimpv.cpp enforce Wave AV5 hardening invariants',
      () {
        final avsessionSrc = _resolveRepoFile(
          'lib/utils/ohos/avsession_helper.dart',
        ).readAsStringSync();
        final listenBlock = _extractBlock(
          avsessionSrc,
          'static void listenCommands(',
          'static Future<void> cancelCommands() async {',
        );
        expect(listenBlock, contains('_onCommand = onCommand;'));
        expect(
          listenBlock.indexOf('_onCommand = onCommand;'),
          lessThan(listenBlock.indexOf('if (_commandSub != null) return;')),
        );
        expect(listenBlock, contains('_subscribeCommands();'));
        final subscribeBlock = _extractBlock(
          avsessionSrc,
          'static void _subscribeCommands() {',
          'static void listenCommands(',
        );
        expect(subscribeBlock, contains('cancelOnError: true,'));

        final pipSrc = _resolveRepoFile(
          'lib/utils/ohos/pip_helper.dart',
        ).readAsStringSync();
        final pipInitBlock = _extractBlock(
          pipSrc,
          'static Future<void> init() async {',
          'static Future<bool> enter({',
        );
        expect(pipInitBlock, contains('} on MissingPluginException {'));
        expect(pipInitBlock, contains('_initialized = true;'));
        expect(pipSrc, contains('static Future<void> dispose() async {'));

        final avmuxSrc = _resolveRepoFile(
          'lib/utils/ohos/avmux_helper.dart',
        ).readAsStringSync();
        final cancelMsgBlock = _extractBlock(
          avmuxSrc,
          'static bool _isCancelledMessage(String? message) {',
          'static String _mapMuxError(',
        );
        expect(
          cancelMsgBlock,
          contains("message.toLowerCase().contains('cancel')"),
        );
        expect(cancelMsgBlock, isNot(contains('14000011')));
        expect(cancelMsgBlock, contains("message.contains('取消')"));

        final androidSrc = _resolveRepoFile(
          'lib/utils/android/android_helper.dart',
        ).readAsStringSync();
        final fraudBlock = _extractBlock(
          androidSrc,
          'final encodedPictures = pictures.isEmpty ? null : jsonEncode(pictures);',
          'jPictures?.release();',
        );
        expect(
          fraudBlock.indexOf('jsonEncode(pictures)'),
          lessThan(fraudBlock.indexOf('commentText.toJString()')),
        );
        expect(androidSrc, contains('final engineId = PlatformDispatcher.instance.engineId;'));
        expect(androidSrc, contains('if (engineId == null) return;'));

        final bilimpvSrc = _resolveRepoFile(
          'ohos/entry/src/main/cpp/bilimpv.cpp',
        ).readAsStringSync();
        final resizeBlock = _extractBlock(
          bilimpvSrc,
          'control.width = static_cast<int64_t>(std::round(width));',
          '} else {',
        );
        expect(
          resizeBlock,
          contains('if (control.width < 1 || control.height < 1) return Invalid(env);'),
        );
      },
    );
  });

  group('Wave AV6: MatchInfo, DanmakuBlock & Subscription', () {
    testWidgets(
      'match_info propagates errors, retries onRefresh, binds scrollController, and TeamInfoLayout adapts spacing cleanly in narrow widths',
      (WidgetTester tester) async {
        final ctrSrc = _readRepoFile(
          'lib/pages/match_info/controller.dart',
        );
        expect(ctrSrc, contains('if (oid == 0) {'));
        expect(ctrSrc, contains('if (loadingState.value is! Success) {'));
        expect(ctrSrc, contains('Future<void> onRefresh() {'));
        expect(ctrSrc, contains('if (infoState.value is! Success) {\n      return getMatchInfo();'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/match_info/view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains('controller: controller.scrollController,'));
        expect(viewSrc, contains('onReload: controller.getMatchInfo,'));
        expect(viewSrc, contains('() => SimpleScaffold('));

        final layoutSrc = _resolveRepoFile(
          'lib/pages/match_info/widgets/team_info_layout.dart',
        ).readAsStringSync();
        expect(layoutSrc, contains('final effectiveSpacing ='));
        expect(layoutSrc, contains('double clampX(double x, double childWidth)'));

        // Behavioral widget test in a very narrow container (160px).
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 160,
                height: 80,
                child: TeamInfoLayout(
                  homeTeam: SizedBox(width: 64, height: 32),
                  status: SizedBox(width: 48, height: 24),
                  awayTeam: SizedBox(width: 64, height: 32),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final renderObj = tester.renderObject<RenderTeamInfoLayout>(
          find.byType(TeamInfoLayout),
        );
        expect(renderObj.size.width, lessThanOrEqualTo(160));
      },
    );

    test(
      'danmaku_block sets isLoaded only on Success, validates UID digits before ascii.encode, uses nullable PlPlayerController?, and renders reloadable HttpError',
      () {
        final ctrSrc = _resolveRepoFile(
          'lib/pages/danmaku_block/controller.dart',
        ).readAsStringSync();
        expect(
          'isLoaded = true;'.allMatches(ctrSrc).length,
          1,
          reason: 'isLoaded = true must only be set in queryDanmakuFilter Success',
        );
        expect(ctrSrc, contains('rules[0].assignAll(response.rule);'));
        final addBlock = _extractBlock(
          ctrSrc,
          'if (type == 2) {',
          'getCrc32(ascii.encode(filter), 0).toRadixString(16);',
        );
        expect(addBlock, contains(r"if (!RegExp(r'^\d+$').hasMatch(filter))"));

        final viewSrc = _resolveRepoFile(
          'lib/pages/danmaku_block/view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains('PlPlayerController? plPlayerController;'));
        expect(viewSrc, contains('Get.arguments is PlPlayerController'));
        expect(viewSrc, contains('plPlayerController?.filters = ruleFilter;'));
        expect(viewSrc, contains('if (_controller.hasError.value && list.isEmpty)'));
        expect(viewSrc, contains('onReload: _controller.queryDanmakuFilter,'));
      },
    );

    test(
      'subscription item adds right: 36 padding and subscription_detail guards args is Map with scaled expandedHeight',
      () {
        final itemSrc = _resolveRepoFile(
          'lib/pages/subscription/widgets/item.dart',
        ).readAsStringSync();
        expect(itemSrc, contains('padding: const EdgeInsets.only(right: 36),'));
        expect(itemSrc, contains(r"'${item.mediaCount ?? 0}个视频'"));

        final detailSrc = _resolveRepoFile(
          'lib/pages/subscription_detail/view.dart',
        ).readAsStringSync();
        expect(
          detailSrc,
          contains("tag: Utils.makeHeroTag(args is Map ? args['id'] : null),"),
        );
        expect(
          detailSrc,
          contains(
            'final textScale = MediaQuery.textScalerOf(context).scale(14.0) / 14.0;',
          ),
        );
        expect(
          detailSrc,
          contains(
            'kToolbarHeight + (textScale > 1.0 ? 132.0 * textScale : 132.0),',
          ),
        );
        expect(detailSrc, contains(r"'共${info.mediaCount ?? 0}条视频'"));
      },
    );

    test(
      'subscription_detail/widget/sub_video_card.dart ellipsizes pubtime and wraps stats Row in FittedBox',
      () {
        final src = _resolveRepoFile(
          'lib/pages/subscription_detail/widget/sub_video_card.dart',
        ).readAsStringSync();

        final pubBlock = _extractBlock(
          src,
          'DateFormatUtils.dateFormat(videoItem.pubtime),',
          'StatWidget(',
        );
        expect(pubBlock, contains('maxLines: 1,'));
        expect(pubBlock, contains('overflow: TextOverflow.ellipsis,'));
        expect(pubBlock, contains('FittedBox('));
        expect(pubBlock, contains('fit: BoxFit.scaleDown,'));
      },
    );
  });

  group('Wave AV7: Member Subpages', () {
    test(
      'member_audio/widgets/item.dart guards null uid/id/title/ctime and wraps title in Expanded',
      () {
        final src = _readRepoFile(
          'lib/pages/member_audio/widgets/item.dart',
        );

        expect(src, contains('if (item.uid == null || item.id == null) return;'));
        expect(
          src,
          contains('Expanded(\n                      child: Text(\n                        item.title ?? \'\','),
        );
        expect(src, contains('item.ctime != null'));
        expect(src, contains('FittedBox('));
      },
    );

    test(
      'member_opus guards isLoading onRefresh, null-safes tabName, captures oldWidget, checks !_needsBuild, and passes _children ?? const []',
      () {
        final ctrSrc = _resolveRepoFile(
          'lib/pages/member_opus/controller.dart',
        ).readAsStringSync();
        expect(ctrSrc, contains('if (isLoading) return Future.syncValue(null);'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/member_opus/view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains("e.text ?? e.tabName ?? '',"));
        expect(viewSrc, contains("type.text ?? type.tabName ?? ''"));

        final colSrc = _resolveRepoFile(
          'lib/pages/member_opus/widgets/collection_item.dart',
        ).readAsStringSync();
        final coverBlock = _extractBlock(
          colSrc,
          'item.coverBottomText.text,',
          'style: const TextStyle(',
        );
        expect(coverBlock, contains('maxLines: 1,'));
        expect(coverBlock, contains('overflow: TextOverflow.ellipsis,'));

        final gridSrc = _readRepoFile(
          'lib/pages/member_opus/widgets/opus_grid.dart',
        );
        final updateBlock = _extractBlock(
          gridSrc,
          'void update(OpusGridBuilder newWidget) {',
          'renderObject.scheduleLayoutCallback();',
        );
        expect(
          updateBlock.indexOf('final oldWidget = widget as OpusGridBuilder;'),
          lessThan(updateBlock.indexOf('super.update(newWidget);')),
        );
        expect(
          updateBlock,
          contains('if (newWidget.updateShouldRebuild(oldWidget))'),
        );
        expect(
          gridSrc,
          contains('if (!_needsBuild && renderObject.noNeedsRebuild(opusGridInfo, expand))'),
        );
        expect(
          gridSrc,
          contains(
            '_children = updateChildren(\n          _children ?? const [],\n          built,\n          forgottenChildren: _forgottenChildren,\n        );',
          ),
        );
      },
    );

    test(
      'member_upower_rank/view.dart scopes tags with _routeTag, keys DefaultTabController by tabs.length, and guards item.mid != null',
      () {
        final src = _readRepoFile(
          'lib/pages/member_upower_rank/view.dart',
        );

        expect(
          src,
          contains('late final String _routeTag = widget.routeTag ?? Utils.makeHeroTag(_upMid);'),
        );
        expect(
          src,
          contains(
            "_tag = _isChild\n        ? _childTag(widget.tabIndex, widget.privilegeType)\n        : '\${_routeTag}_root_\${widget.privilegeType}';",
          ),
        );
        expect(src, contains('key: ValueKey(tabs.length),'));
        expect(src, contains('routeTag: _routeTag,'));
        expect(
          src,
          contains(
            "onTap: item.mid != null\n                          ? () => Get.toNamed('/member?mid=\${item.mid}')\n                          : null,",
          ),
        );
      },
    );

    test(
      'member_pgc copies initial items with List.of(items) and rebuilds gridDelegate in didChangeDependencies',
      () {
        final ctrSrc = _resolveRepoFile(
          'lib/pages/member_pgc/controller.dart',
        ).readAsStringSync();
        expect(
          ctrSrc,
          contains('Get.isRegistered<MemberController>(tag: heroTag)'),
        );
        expect(ctrSrc, contains('loadingState.value = Success(List.of(items));'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/member_pgc/view.dart',
        ).readAsStringSync();
        final depBlock = _extractBlock(
          viewSrc,
          'void didChangeDependencies() {',
          'Widget build(BuildContext context) {',
        );
        expect(depBlock, contains('if (_textScaler != textScaler)'));
        expect(depBlock, contains('gridDelegate = SliverGridDelegateWithExtentAndRatio('));
      },
    );

    test(
      'member_coin_arc, member_like_arc, member_shop, and member_season_series enforce null-safety, checkIsEnd, context.mounted, and refreshIndicator',
      () {
        for (final dir in const <String>[
          'lib/pages/member_coin_arc',
          'lib/pages/member_like_arc',
        ]) {
          final ctrSrc = _resolveRepoFile('$dir/controller.dart').readAsStringSync();
          expect(ctrSrc, contains('int? count;'));
          expect(ctrSrc, contains('void checkIsEnd(int length) {'));
          expect(ctrSrc, contains('if (count != null && length >= count!)'));

          final viewSrc = _resolveRepoFile('$dir/view.dart').readAsStringSync();
          expect(viewSrc, contains('void didChangeDependencies() {'));
          expect(viewSrc, contains('(widget.name ?? \'\')'));
        }

        final coinItemSrc = _resolveRepoFile(
          'lib/pages/member_coin_arc/widgets/item.dart',
        ).readAsStringSync();
        expect(coinItemSrc, contains('if (!mounted) return;'));
        expect(coinItemSrc, contains(r"'${item.title ?? ''}\n'"));

        final shopViewSrc = _resolveRepoFile(
          'lib/pages/member_shop/view.dart',
        ).readAsStringSync();
        expect(
          shopViewSrc,
          contains("(uri.scheme == 'http' ||"),
        );
        final shopItemSrc = _resolveRepoFile(
          'lib/pages/member_shop/widgets/item.dart',
        ).readAsStringSync();
        expect(shopItemSrc, contains('.whereType<String>()'));
        expect(
          shopItemSrc,
          contains(r"'${netPrice.priceSymbol ?? ''}${netPrice.netPrice ?? ''}'"),
        );

        final seriesSrc = _resolveRepoFile(
          'lib/pages/member_season_series/view.dart',
        ).readAsStringSync();
        expect(seriesSrc, contains('return refreshIndicator('));
        expect(seriesSrc, contains('if (id == null) return;'));
        expect(seriesSrc, contains('() => SimpleScaffold('));
      },
    );
  });

  group('Wave AV8: About, SponsorBlock & WebDAV', () {
    test(
      'about/view.dart wraps subtitle in Flexible and awaits GStorage.ensureVideoBox() before clearing storage',
      () {
        final src = _resolveRepoFile(
          'lib/pages/about/view.dart',
        ).readAsStringSync();

        final subtitleBlock = _extractBlock(
          src,
          'subtitle: Row(',
          'Icons.accessibility_new,',
        );
        expect(subtitleBlock, contains('Flexible('));
        expect(subtitleBlock, contains('使用Flutter开发的B站第三方客户端'));

        final clearBlock = _extractBlock(
          src,
          'await GStorage.ensureVideoBox();',
          'GStorage.video.clear(),',
        );
        expect(clearBlock, contains('GStorage.setting.clear(),'));
      },
    );

    test(
      'sponsor_block/view.dart strips trailing slashes, validates http/https server URL, and validates finite non-negative blockLimit via double.tryParse',
      () {
        final src = _resolveRepoFile(
          'lib/pages/sponsor_block/view.dart',
        ).readAsStringSync();

        final limitBlock = _extractBlock(
          src,
          'final v = double.tryParse(_textController.text.trim());',
          'setting.put(SettingBoxKey.blockLimit, _blockLimit);',
        );
        expect(limitBlock, contains('if (v == null || !v.isFinite || v < 0)'));

        final serverBlock = _extractBlock(
          src,
          ".replaceFirst(RegExp(r'/+\$'), '');",
          'setting.put(SettingBoxKey.blockServer, _blockServer);',
        );
        expect(serverBlock, contains('final uri = Uri.tryParse(trimmed);'));
        expect(
          serverBlock,
          contains("(uri.scheme != 'http' && uri.scheme != 'https')"),
        );
        expect(serverBlock, contains('uri.host.isEmpty'));
      },
    );

    test(
      'sponsor_block/block_mixin.dart buffers early segments until duration is known and debounces alwaysSkip',
      () {
        final src = _resolveRepoFile(
          'lib/pages/sponsor_block/block_mixin.dart',
        ).readAsStringSync();

        expect(src, contains('List<SegmentModel>? _pendingSBList;'));
        expect(src, contains('bool _isSkipping = false;'));
        expect(src, contains('(_pendingSBList ??= <SegmentModel>[]).addAll(parsed);'));
        expect(
          src,
          contains('Duration(milliseconds: isSkip ? item.segment.\$2 : item.segment.\$1),'),
        );
      },
    );

    test(
      'webdav shows busy toast, exposes resetClient(), returns Future<bool> from restore(), and refreshes view text controllers',
      () {
        final webdavSrc = _readRepoFile(
          'lib/pages/webdav/webdav.dart',
        );
        expect(webdavSrc, contains('void resetClient() {'));
        final backupBlock = _extractBlock(
          webdavSrc,
          'Future<void> backup() async {',
          'Future<bool> restore() async {',
        );
        expect(backupBlock, contains('WebDAV 操作正在进行中，请稍后再试'));
        expect(webdavSrc, contains('Future<bool> restore() async {'));
        final restoreBlock = _extractBlock(
          webdavSrc,
          'Future<bool> restore() async {',
          'return false;\n      }\n    } finally {',
        );
        expect(restoreBlock, contains('WebDAV 操作正在进行中，请稍后再试'));
        expect(restoreBlock, contains('resetClient();'));
        expect(restoreBlock, contains('return true;'));

        final viewSrc = _readRepoFile(
          'lib/pages/webdav/view.dart',
        );
        expect(viewSrc, contains('final ok = await WebDav().restore();'));
        expect(viewSrc, contains('if (ok && mounted) {'));
        expect(viewSrc, contains('_uriCtr.text = Pref.webdavUri;'));
        expect(viewSrc, contains('_usernameCtr.text = Pref.webdavUsername;'));
        expect(viewSrc, contains('_passwordCtr.text = Pref.webdavPassword;'));
        expect(viewSrc, contains('_directoryCtr.text = Pref.webdavDirectory;'));
        expect(
          viewSrc,
          contains('if (uri.trim().isEmpty) {\n                  WebDav().resetClient();'),
        );
      },
    );
  });
}
