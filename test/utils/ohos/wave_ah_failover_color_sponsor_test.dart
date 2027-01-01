import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';

int? _sessionIdOf(Player player) => (player as dynamic).sessionId as int?;

Future<void> _firstFrameFutureOf(Player player) =>
    (player as dynamic).firstFrameFuture as Future<void>;

class _NoOpHttpClientAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(const <String, dynamic>{'code': 0, 'data': <String, dynamic>{}}),
      200,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _PendingSkipSegmentsRequest {
  _PendingSkipSegmentsRequest({
    required this.bvid,
    required this.cid,
    required this.completer,
  });

  final String bvid;
  final int cid;
  final Completer<List<Map<String, dynamic>>> completer;
}

class _SponsorBlockDelayInterceptor extends Interceptor {
  final List<_PendingSkipSegmentsRequest> requests =
      <_PendingSkipSegmentsRequest>[];
  final StreamController<_PendingSkipSegmentsRequest> _arrivedController =
      StreamController<_PendingSkipSegmentsRequest>.broadcast();

  Stream<_PendingSkipSegmentsRequest> get onRequestArrived =>
      _arrivedController.stream;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!options.path.contains(SponsorBlockApi.skipSegments)) {
      handler.next(options);
      return;
    }

    final bvid = options.queryParameters['videoID']?.toString() ?? '';
    final cid = int.tryParse(options.queryParameters['cid']?.toString() ?? '') ?? 0;
    final completer = Completer<List<Map<String, dynamic>>>();
    final pending = _PendingSkipSegmentsRequest(
      bvid: bvid,
      cid: cid,
      completer: completer,
    );
    requests.add(pending);
    _arrivedController.add(pending);

    try {
      final data = await completer.future;
      handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: data,
        ),
      );
    } catch (error) {
      handler.reject(
        DioException(requestOptions: options, error: error),
      );
    }
  }

  Future<void> dispose() async {
    for (final req in requests) {
      if (!req.completer.isCompleted) {
        req.completer.complete(const <Map<String, dynamic>>[]);
      }
    }
    requests.clear();
    await _arrivedController.close();
  }
}

class _TestBlockConfig with BlockConfigMixin {
  _TestBlockConfig({
    SkipType defaultSkipType = SkipType.alwaysSkip,
  }) : _settings = SegmentType.values
           .map((type) => Pair(first: type, second: defaultSkipType))
           .toList();

  final List<Pair<SegmentType, SkipType>> _settings;

  @override
  SkipType get pgcSkipType => SkipType.disable;

  @override
  bool get enableSponsorBlock => true;

  @override
  List<Color> get blockColor =>
      SegmentType.values.map((type) => type.color).toList();

  @override
  double get blockLimit => 0;

  @override
  List<Pair<SegmentType, SkipType>> get blockSettings => _settings;
}

class _TestBlockController extends GetxController with BlockMixin {
  _TestBlockController({
    required this.blockConfig,
    this.player,
    this.autoPlay = false,
    this.preInitPlayer = false,
    this.timeLength = 120000,
    RxString? videoLabel,
  }) : _videoLabel = videoLabel ?? ''.obs;

  @override
  final BlockConfigMixin blockConfig;

  @override
  final Player? player;

  @override
  final bool autoPlay;

  @override
  final bool preInitPlayer;

  @override
  final int? timeLength;

  final RxString _videoLabel;

  @override
  RxString get videoLabel => _videoLabel;

  @override
  int get currPosInMilliseconds => 0;

  @override
  bool get isUgc => true;

  final List<Duration> seekCalls = <Duration>[];

  @override
  Future<void> onSeek(Duration duration) async {
    seekCalls.add(duration);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const playerChannel = MethodChannel('com.piliplus.harmony/player');
  const eventChannelName = 'com.piliplus.harmony/player/events';
  const eventMethodChannel = MethodChannel(eventChannelName);

  var nextSessionId = 400;
  var nextTextureId = 4000;

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;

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

    tempDir = await Directory.systemTemp.createTemp('piliplus-wave-ah-test-');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-ah-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
      SettingBoxKey.blockToast: false,
      SettingBoxKey.blockTrack: false,
      SettingBoxKey.blockServer: 'https://bsbsb.top',
    });
    Request();
    originalAdapter = Request.dio.httpClientAdapter;
    Request.dio.httpClientAdapter = _NoOpHttpClientAdapter();
  });

  tearDownAll(() async {
    Request.dio.httpClientAdapter = originalAdapter;
    await GStorage.close();
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(eventMethodChannel, null);
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
          if (call.method == 'create') {
            return <String, Object>{
              'sessionId': nextSessionId++,
              'textureId': nextTextureId++,
            };
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(playerChannel, null);
  });

  group('Wave AH1: ColourUtils safe hex parsing', () {
    test(
      'parse2Int, parseColor, and parseMedalColor return 0xFF000000 fallback '
      'for malformed inputs without throwing RangeError or FormatException',
      () {
        const malformedInputs = <String>['', '#', 'not-hex', '#GGHHII'];

        for (final input in malformedInputs) {
          expect(
            () => ColourUtils.parse2Int(input),
            returnsNormally,
            reason: 'parse2Int($input) must not throw',
          );
          expect(
            ColourUtils.parse2Int(input),
            0xFF000000,
            reason: 'parse2Int($input) fallback mismatch',
          );
          expect(
            ColourUtils.parseColor(input),
            const Color(0xFF000000),
            reason: 'parseColor($input) fallback mismatch',
          );
          expect(
            () => ColourUtils.parseMedalColor(input),
            returnsNormally,
            reason: 'parseMedalColor($input) must not throw',
          );
          expect(
            ColourUtils.parseMedalColor(input),
            const Color(0xFF000000),
            reason: 'parseMedalColor($input) fallback mismatch',
          );
        }
      },
    );

    test(
      'parse2Int, parseColor, and parseMedalColor parse valid 6-digit hex '
      'with and without leading hash accurately',
      () {
        expect(ColourUtils.parse2Int('#1a2B3c'), 0xFF1a2B3c);
        expect(ColourUtils.parse2Int('1a2B3c'), 0xFF1a2B3c);
        expect(ColourUtils.parseColor('#1a2B3c'), const Color(0xFF1a2B3c));
        expect(ColourUtils.parseColor('1a2B3c'), const Color(0xFF1a2B3c));

        const expectedSixDigitMedal = Color.fromARGB(0x3c, 0x00, 0x1a, 0x2b);
        expect(ColourUtils.parseMedalColor('#1a2B3c'), expectedSixDigitMedal);
        expect(ColourUtils.parseMedalColor('1a2B3c'), expectedSixDigitMedal);

        const expectedRgbaMedal = Color.fromARGB(0x80, 0x1a, 0x2b, 0x3c);
        expect(ColourUtils.parseMedalColor('#1a2B3c80'), expectedRgbaMedal);
        expect(ColourUtils.parseMedalColor('1a2B3c80'), expectedRgbaMedal);
      },
    );
  });

  group('Wave AH3: NativePlayer error failover, UNSUPPORTED_CODEC & firstFrameFuture', () {
    test(
      'mid-stream terminal video error clears playing & buffering, completes '
      'firstFrameFuture, and emits mid-stream tcp error',
      () async {
        final player = await Player.create();
        addTearDown(player.dispose);

        await player.open(
          const Media('https://cdn.example.com/video.m4s'),
          play: true,
        );

        final playingEvents = <bool>[];
        final bufferingEvents = <bool>[];
        final errors = <String>[];
        final playingSub = player.stream.playing.listen(playingEvents.add);
        final bufferingSub = player.stream.buffering.listen(bufferingEvents.add);
        final errorSub = player.stream.error.listen(errors.add);
        addTearDown(() async {
          await playingSub.cancel();
          await bufferingSub.cancel();
          await errorSub.cancel();
        });

        // Mark source loaded and playing + buffering mid-stream.
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'ready',
          'duration': 120.0,
        });
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 15.0,
          'duration': 120.0,
          'bufferedSeconds': 18.0,
          'paused': false,
          'buffering': true,
          'eof': false,
          'loaded': true,
        });

        expect(player.state.playing, isTrue);
        expect(player.state.buffering, isTrue);

        playingEvents.clear();
        bufferingEvents.clear();

        // Emit mid-stream terminal error.
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'error',
          'errorCode': -14,
          'errorMessage': 'AVPlayer buffering stall timeout',
        });

        expect(player.state.playing, isFalse);
        expect(player.state.buffering, isFalse);
        expect(playingEvents, orderedEquals(const <bool>[false]));
        expect(bufferingEvents, orderedEquals(const <bool>[false]));
        expect(
          errors,
          orderedEquals(const <String>[
            'tcp: ffurl_read returned -14 (AVPlayer buffering stall timeout)',
          ]),
        );
        await expectLater(
          _firstFrameFutureOf(player).timeout(const Duration(seconds: 1)),
          completes,
        );
      },
    );

    test(
      'UNSUPPORTED_CODEC error emits Could not open codec instead of Failed to open '
      'and clears playing/buffering while completing firstFrameFuture',
      () async {
        final player = await Player.create();
        addTearDown(player.dispose);

        await player.open(
          const Media('https://cdn.example.com/av01.m4s'),
          play: true,
        );

        final errors = <String>[];
        final errorSub = player.stream.error.listen(errors.add);
        addTearDown(errorSub.cancel);

        // Emit UNSUPPORTED_CODEC before ready (_loaded == false) to verify it
        // takes precedence over "Failed to open ...".
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'error',
          'errorCode': -22,
          'errorMessage': 'UNSUPPORTED_CODEC: av01',
        });

        expect(
          errors,
          orderedEquals(const <String>[
            'Could not open codec (UNSUPPORTED_CODEC: av01)',
          ]),
        );
        expect(errors.single, isNot(startsWith('Failed to open')));
        expect(player.state.playing, isFalse);
        expect(player.state.buffering, isFalse);
        await expectLater(
          _firstFrameFutureOf(player).timeout(const Duration(seconds: 1)),
          completes,
        );
      },
    );

    test(
      'audio-only error emits Can not open external file without clearing video '
      'playing state or prematurely completing firstFrameFuture',
      () async {
        final player = await Player.create();
        addTearDown(player.dispose);

        await player.open(
          const Media(
            'https://cdn.example.com/video.m4s',
            extras: <String, String>{
              'audio-files': 'https://cdn.example.com/audio.m4s',
            },
          ),
          play: true,
        );

        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'ready',
          'duration': 90.0,
        });
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 2.0,
          'duration': 90.0,
          'bufferedSeconds': 10.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });

        expect(player.state.playing, isTrue);
        expect(player.state.buffering, isFalse);

        var firstFrameCompleted = false;
        unawaited(
          _firstFrameFutureOf(player).then((_) {
            firstFrameCompleted = true;
          }),
        );

        final playingEvents = <bool>[];
        final errors = <String>[];
        final playingSub = player.stream.playing.listen(playingEvents.add);
        final errorSub = player.stream.error.listen(errors.add);
        addTearDown(() async {
          await playingSub.cancel();
          await errorSub.cancel();
        });

        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'error',
          'loaded': true,
          'errorCode': -1,
          'errorMessage': '音轨加载失败: timeout',
        });

        expect(
          errors,
          orderedEquals(const <String>[
            'Can not open external file https://cdn.example.com/audio.m4s (音轨加载失败: timeout)',
          ]),
        );
        expect(player.state.playing, isTrue);
        expect(playingEvents, isEmpty);
        expect(firstFrameCompleted, isFalse);

        // Subsequent real firstFrame still completes firstFrameFuture cleanly.
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'event',
          'kind': 'firstFrame',
          'width': 1920,
          'height': 1080,
        });
        await expectLater(
          _firstFrameFutureOf(player).timeout(const Duration(seconds: 1)),
          completes,
        );
        expect(firstFrameCompleted, isTrue);
      },
    );
  });

  group('Wave AH4: BlockMixin cancellation & token race guards', () {
    late _SponsorBlockDelayInterceptor interceptor;

    setUp(() {
      interceptor = _SponsorBlockDelayInterceptor();
      Request.dio.interceptors.insert(0, interceptor);
    });

    tearDown(() async {
      Request.dio.interceptors.remove(interceptor);
      await interceptor.dispose();
    });

    test(
      'resetBlock() invalidates an in-flight querySponsorBlock without injecting '
      'stale segments, labels, or listeners',
      () async {
        final player = await Player.create();
        addTearDown(player.dispose);
        await player.open(
          const Media('https://cdn.example.com/episode1.m4s'),
          play: true,
        );

        final controller = _TestBlockController(
          blockConfig: _TestBlockConfig(),
          player: player,
          autoPlay: true,
          timeLength: 120000,
        );
        addTearDown(controller.onClose);

        final arrivedFuture = interceptor.onRequestArrived.first;
        final queryFuture = controller.querySponsorBlock(
          bvid: 'BV1staleReset01',
          cid: 1001,
        );
        final pending = await arrivedFuture.timeout(const Duration(seconds: 2));

        // Reset before the in-flight SponsorBlock request resolves.
        controller.resetBlock();

        pending.completer.complete(<Map<String, dynamic>>[
          const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[10.0, 25.0],
            'UUID': 'stale-seg-1',
            'videoDuration': 120.0,
          },
          const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[0.0, 0.0],
            'UUID': 'stale-label-1',
            'videoDuration': 120.0,
          },
        ]);

        await queryFuture.timeout(const Duration(seconds: 2));

        // Even if buffer arrives now, stale query must not have attached a listener.
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 12.0,
          'duration': 120.0,
          'bufferedSeconds': 30.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });

        expect(controller.segmentProgressList, isEmpty);
        expect(controller.getFirstSegment(), isNull);
        expect(controller.videoLabel.value, isEmpty);
        expect(controller.blockListener, isNull);
        expect(controller.seekCalls, isEmpty);
      },
    );

    test(
      'newer querySponsorBlock invalidates older slow response via resetBlock token',
      () async {
        final controller = _TestBlockController(
          blockConfig: _TestBlockConfig(),
          timeLength: 120000,
        );
        addTearDown(controller.onClose);

        final firstArrived = interceptor.onRequestArrived.first;
        final query1 = controller.querySponsorBlock(
          bvid: 'BV1oldEpisode01',
          cid: 1001,
        );
        final req1 = await firstArrived.timeout(const Duration(seconds: 2));

        final secondArrived = interceptor.onRequestArrived.first;
        final query2 = controller.querySponsorBlock(
          bvid: 'BV1newEpisode02',
          cid: 2002,
        );
        final req2 = await secondArrived.timeout(const Duration(seconds: 2));

        // Newer episode resolves first.
        req2.completer.complete(<Map<String, dynamic>>[
          const <String, dynamic>{
            'category': 'intro',
            'segment': <num>[30.0, 45.0],
            'UUID': 'fresh-seg-2',
            'videoDuration': 120.0,
          },
        ]);
        await query2.timeout(const Duration(seconds: 2));

        // Older episode resolves later and must be discarded.
        req1.completer.complete(<Map<String, dynamic>>[
          const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[5.0, 15.0],
            'UUID': 'stale-seg-1',
            'videoDuration': 120.0,
          },
        ]);
        await query1.timeout(const Duration(seconds: 2));

        expect(controller.segmentProgressList, hasLength(1));
        expect(controller.segmentProgressList.single.start, closeTo(0.25, 1e-6));
        expect(controller.segmentProgressList.single.end, closeTo(0.375, 1e-6));
      },
    );

    test(
      'cancelBlockListener() invalidates an in-flight initSkip awaiting buffer.first '
      'and prevents stale position listener attachment',
      () async {
        final player = await Player.create();
        addTearDown(player.dispose);

        await player.open(
          const Media('https://cdn.example.com/init_skip.m4s'),
          play: true,
        );

        final controller = _TestBlockController(
          blockConfig: _TestBlockConfig(defaultSkipType: SkipType.alwaysSkip),
          player: player,
          autoPlay: false,
          preInitPlayer: false,
          timeLength: 120000,
        );
        addTearDown(controller.onClose);

        controller.handleSBData(<SegmentItemModel>[
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[10.0, 25.0],
            'UUID': 'seg-skip-1',
            'videoDuration': 120.0,
          }),
        ]);

        // Start initSkip while player.stream.buffer has not emitted yet.
        final cancelledInit = controller.initSkip();
        await Future<void>.delayed(Duration.zero);
        expect(controller.blockListener, isNull);

        // Cancel before buffer.first resolves.
        controller.cancelBlockListener();

        // Now emit buffer + position inside the skip range.
        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 12.0,
          'duration': 120.0,
          'bufferedSeconds': 20.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });

        await cancelledInit.timeout(const Duration(seconds: 1));
        expect(controller.blockListener, isNull);
        expect(controller.seekCalls, isEmpty);

        // Positive control: uncancelled initSkip attaches once buffer emits,
        // skips on position hit, and detaches cleanly on cancelBlockListener().
        final activeInit = controller.initSkip();
        await Future<void>.delayed(Duration.zero);

        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 5.0,
          'duration': 120.0,
          'bufferedSeconds': 30.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });
        await activeInit.timeout(const Duration(seconds: 1));
        expect(controller.blockListener, isNotNull);

        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 15.0,
          'duration': 120.0,
          'bufferedSeconds': 35.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });
        expect(
          controller.seekCalls,
          orderedEquals(const <Duration>[Duration(milliseconds: 25000)]),
        );

        controller.cancelBlockListener();
        expect(controller.blockListener, isNull);

        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 18.0,
          'duration': 120.0,
          'bufferedSeconds': 40.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });
        expect(controller.seekCalls, hasLength(1));
      },
    );

    test(
      'resetBlock() also invalidates an in-flight initSkip awaiting buffer.first',
      () async {
        final player = await Player.create();
        addTearDown(player.dispose);

        await player.open(
          const Media('https://cdn.example.com/reset_init_skip.m4s'),
          play: true,
        );

        final controller = _TestBlockController(
          blockConfig: _TestBlockConfig(defaultSkipType: SkipType.alwaysSkip),
          player: player,
          autoPlay: false,
          preInitPlayer: false,
          timeLength: 120000,
        );
        addTearDown(controller.onClose);

        controller.handleSBData(<SegmentItemModel>[
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[10.0, 25.0],
            'UUID': 'seg-reset-skip',
            'videoDuration': 120.0,
          }),
        ]);

        final initFuture = controller.initSkip();
        await Future<void>.delayed(Duration.zero);

        controller.resetBlock();

        await emitNativeEvent(<String, Object?>{
          'sessionId': _sessionIdOf(player),
          'sourceVersion': 1,
          'type': 'state',
          'position': 12.0,
          'duration': 120.0,
          'bufferedSeconds': 20.0,
          'paused': false,
          'buffering': false,
          'eof': false,
          'loaded': true,
        });

        await initFuture.timeout(const Duration(seconds: 1));
        expect(controller.blockListener, isNull);
        expect(controller.segmentProgressList, isEmpty);
        expect(controller.seekCalls, isEmpty);
      },
    );
  });
}
