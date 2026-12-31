import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/ohos_codec_capability.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class _InMemoryBox<T> extends Fake implements Box<T> {
  final Map<dynamic, T> _data = <dynamic, T>{};

  @override
  bool get isOpen => true;

  @override
  T? get(dynamic key, {T? defaultValue}) {
    return _data.containsKey(key) ? _data[key] : defaultValue;
  }

  @override
  bool containsKey(dynamic key) => _data.containsKey(key);

  @override
  Future<void> put(dynamic key, T value) {
    _data[key] = value;
    return Future<void>.value();
  }

  @override
  Future<void> delete(dynamic key) {
    _data.remove(key);
    return Future<void>.value();
  }

  @override
  Future<int> clear() {
    final count = _data.length;
    _data.clear();
    return Future<int>.value(count);
  }
}

class _FakeNativePlayer extends Fake implements NativePlayer {
  _FakeNativePlayer({
    required this.current,
    PlayerState? state,
  }) : state = state ?? PlayerState();

  @override
  List<Media> current;

  @override
  PlayerState state;

  final List<Media> openedMedia = <Media>[];
  final List<bool> openPlayFlags = <bool>[];

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    if (playable is Media) {
      openedMedia.add(playable);
      openPlayFlags.add(play);
      current = <Media>[playable];
    }
  }

  @override
  void setMediaHeader({
    String? userAgent,
    String? referer,
    Map<String, String>? headers,
  }) {}
}

Media _createMediaWithHeaders(
  String uri, {
  Map<String, String>? httpHeaders,
  Duration? start,
  Duration? end,
  Map<String, String>? extras,
}) {
  return Function.apply(
        Media.new,
        <Object?>[uri],
        <Symbol, Object?>{
          #httpHeaders: httpHeaders,
          #start: start,
          #end: end,
          #extras: extras,
        },
      )
      as Media;
}

Map<String, String>? _readMediaHttpHeaders(Media media) {
  // ignore: avoid_dynamic_calls
  final Object? headers = (media as dynamic).httpHeaders;
  return headers is Map<String, String> ? headers : null;
}

String _buildDualTrackEdl(String videoUrl, String audioUrl) {
  final vLen = utf8.encode(videoUrl).length;
  final aLen = utf8.encode(audioUrl).length;
  return 'edl://%$vLen%$videoUrl;!new_stream;!no_chapters;%$aLen%$audioUrl';
}

List<String> _parseEdlUrls(String edlUri) {
  expect(edlUri.startsWith('edl://'), isTrue);
  final out = <String>[];
  final headerRe = RegExp(r'%(\d+)%');
  var idx = 0;
  while (idx < edlUri.length) {
    final m = headerRe.matchAsPrefix(edlUri, idx);
    if (m != null) {
      final len = int.parse(m.group(1)!);
      final payloadStart = m.end;
      expect(payloadStart + len, lessThanOrEqualTo(edlUri.length));
      final payload = edlUri.substring(payloadStart, payloadStart + len);
      expect(utf8.encode(payload).length, len);
      if (payload.startsWith('http://') || payload.startsWith('https://')) {
        out.add(payload);
      }
      idx = payloadStart + len;
      continue;
    }
    idx++;
  }
  return out;
}

class _FakeHttpHeaders extends Fake implements HttpHeaders {
  final Map<String, Object> values = <String, Object>{};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name.toLowerCase()] = value;
  }
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpClientResponse(this._statusCode, this._chunks);

  final int _statusCode;
  final List<List<int>> _chunks;

  @override
  int get statusCode => _statusCode;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable(_chunks).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest extends Fake implements HttpClientRequest {
  _FakeHttpClientRequest(this._responseCompleter);

  final Completer<HttpClientResponse> _responseCompleter;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();

  @override
  HttpHeaders get headers => _headers;

  @override
  Future<HttpClientResponse> close() => _responseCompleter.future;
}

class _FakeHttpClient extends Fake implements HttpClient {
  @override
  Duration? connectionTimeout;

  final List<Uri> requestedUrls = <Uri>[];
  final List<Completer<HttpClientResponse>> pendingResponses =
      <Completer<HttpClientResponse>>[];
  final Completer<void> firstRequestStarted = Completer<void>();
  int closeCalls = 0;
  int forceCloseCalls = 0;
  bool abortPendingOnClose = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requestedUrls.add(url);
    final completer = Completer<HttpClientResponse>();
    pendingResponses.add(completer);
    if (!firstRequestStarted.isCompleted) {
      firstRequestStarted.complete();
    }
    return _FakeHttpClientRequest(completer);
  }

  @override
  void close({bool force = false}) {
    closeCalls++;
    if (force) {
      forceCloseCalls++;
    }
    if (abortPendingOnClose) {
      for (final c in pendingResponses) {
        if (!c.isCompleted) {
          c.completeError(const HttpException('probe cancelled'));
        }
      }
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GStorage.setting = _InMemoryBox<dynamic>();
    GStorage.localCache = _InMemoryBox<dynamic>();
    GStorage.video = _InMemoryBox<dynamic>();
    GStorage.userInfo = _InMemoryBox<UserInfoData>();
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.localCache.clear();
    await GStorage.video.clear();
    await GStorage.userInfo.clear();
  });

  group('Wave AF4 BiliStreamEngine dual-track EDL failover & Media preservation', () {
    setUp(() {
      BiliStreamEngine.clearFailoverState();
      CdnAccelerator.instance.resetState();
    });

    tearDown(() {
      BiliStreamEngine.clearFailoverState();
      CdnAccelerator.instance
        ..resetState()
        ..dispose();
    });

    testWidgets(
      'generic error on dual-track EDL blacklists both initial hosts upfront and preserves Media httpHeaders and end',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: const SizedBox.shrink(),
          ),
        );

        const hostA = 'upos-sz-mirrorali.bilivideo.com';
        const hostB = 'upos-sz-mirrorcos.bilivideo.com';
        const videoUrl =
            'https://$hostA/upgcxcode/10/20/video_af4.m4s?os=upos&deadline=999';
        const audioUrl =
            'https://$hostB/upgcxcode/10/20/audio_af4.m4s?os=upos&deadline=999';
        final edlUri = _buildDualTrackEdl(videoUrl, audioUrl);

        const originalHeaders = <String, String>{
          'Referer': 'https://www.bilibili.com',
          'X-Test-Header': 'preserve-af4',
        };
        const originalStart = Duration(seconds: 5);
        const originalEnd = Duration(minutes: 2, seconds: 15);
        const resumePosition = Duration(seconds: 42);

        final initialMedia = _createMediaWithHeaders(
          edlUri,
          httpHeaders: originalHeaders,
          start: originalStart,
          end: originalEnd,
          extras: const <String, String>{
            'custom-opt': 'keep',
            'bili-video-backups': 'stale-video-backup',
            'bili-audio-backups': 'stale-audio-backup',
          },
        );
        final player = _FakeNativePlayer(
          current: <Media>[initialMedia],
          state: PlayerState(position: resumePosition),
        );
        final dataSource = NetworkSource(
          videoSource: videoUrl,
          audioSource: audioUrl,
        );

        var fallbackCalled = 0;
        final future = BiliStreamEngine.failoverAndRefresh(
          player,
          dataSource,
          'tcp: ffurl_read returned -5',
          fallbackRefresh: () {
            fallbackCalled++;
            return Future<void>.value();
          },
        );
        await future;

        expect(fallbackCalled, 0);
        expect(player.openedMedia.length, 1);
        expect(player.openPlayFlags, const <bool>[true]);

        final nextMedia = player.openedMedia.single;
        final rewrittenUrls = _parseEdlUrls(nextMedia.uri);
        expect(rewrittenUrls.length, 2);

        final rewrittenVideoHost = Uri.parse(rewrittenUrls[0]).host;
        final rewrittenAudioHost = Uri.parse(rewrittenUrls[1]).host;

        // Track 1 must NOT rewrite onto host B (audio's host), and neither
        // track may land on host A or host B after generic failure.
        expect(rewrittenVideoHost, isNot(hostA));
        expect(rewrittenVideoHost, isNot(hostB));
        expect(rewrittenAudioHost, isNot(hostA));
        expect(rewrittenAudioHost, isNot(hostB));
        expect(CdnAccelerator.candidatePool, contains(rewrittenVideoHost));
        expect(CdnAccelerator.candidatePool, contains(rewrittenAudioHost));

        // Crucially, neither rewritten host may be blacklisted after Track 2
        // finishes rewriting, while both initial hosts are now in cooldown.
        expect(
          CdnAccelerator.instance.isHostInCooldown(rewrittenVideoHost),
          isFalse,
        );
        expect(
          CdnAccelerator.instance.isHostInCooldown(rewrittenAudioHost),
          isFalse,
        );
        expect(CdnAccelerator.instance.isHostInCooldown(hostA), isTrue);
        expect(CdnAccelerator.instance.isHostInCooldown(hostB), isTrue);

        // nextMedia must preserve httpHeaders, end, and custom extras while
        // resuming at player.state.position and filtering blacklisted hosts
        // out of regenerated backup lists.
        expect(_readMediaHttpHeaders(nextMedia), originalHeaders);
        expect(nextMedia.end, originalEnd);
        expect(nextMedia.start, resumePosition);
        expect(nextMedia.extras?['custom-opt'], 'keep');

        final videoBackups =
            (nextMedia.extras?['bili-video-backups']?.toString() ?? '')
                .split('\n')
                .where((e) => e.isNotEmpty)
                .toList();
        final audioBackups =
            (nextMedia.extras?['bili-audio-backups']?.toString() ?? '')
                .split('\n')
                .where((e) => e.isNotEmpty)
                .toList();
        expect(videoBackups, isNotEmpty);
        expect(audioBackups, isNotEmpty);
        expect(
          videoBackups.any((u) => u.contains(hostA) || u.contains(hostB)),
          isFalse,
        );
        expect(
          audioBackups.any((u) => u.contains(hostA) || u.contains(hostB)),
          isFalse,
        );

        unawaited(SmartDialog.dismiss<void>(status: SmartStatus.allToast));
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets(
      'host-specific error on dual-track EDL rewrites only the failing track and preserves currentMedia.start when position is zero',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: const SizedBox.shrink(),
          ),
        );

        const hostA = 'upos-sz-mirrorali.bilivideo.com';
        const hostB = 'upos-sz-mirrorcos.bilivideo.com';
        const videoUrl =
            'https://$hostA/upgcxcode/30/40/video_specific.m4s?os=upos';
        const audioUrl =
            'https://$hostB/upgcxcode/30/40/audio_specific.m4s?os=upos';
        final edlUri = _buildDualTrackEdl(videoUrl, audioUrl);

        const headers = <String, String>{'X-Session': 'targeted'};
        const originalStart = Duration(seconds: 18);
        const originalEnd = Duration(minutes: 4);

        final player = _FakeNativePlayer(
          current: <Media>[
            _createMediaWithHeaders(
              edlUri,
              httpHeaders: headers,
              start: originalStart,
              end: originalEnd,
            ),
          ],
          state: PlayerState(position: Duration.zero),
        );
        final dataSource = NetworkSource(
          videoSource: videoUrl,
          audioSource: audioUrl,
        );

        var fallbackCalled = 0;
        await BiliStreamEngine.failoverAndRefresh(
          player,
          dataSource,
          'http: failed to open $videoUrl',
          fallbackRefresh: () {
            fallbackCalled++;
            return Future<void>.value();
          },
        );

        expect(fallbackCalled, 0);
        expect(player.openedMedia.length, 1);

        final nextMedia = player.openedMedia.single;
        final rewrittenUrls = _parseEdlUrls(nextMedia.uri);
        expect(rewrittenUrls.length, 2);
        expect(Uri.parse(rewrittenUrls[0]).host, isNot(hostA));
        expect(rewrittenUrls[1], audioUrl);
        expect(CdnAccelerator.instance.isHostInCooldown(hostA), isTrue);
        expect(CdnAccelerator.instance.isHostInCooldown(hostB), isFalse);
        expect(_readMediaHttpHeaders(nextMedia), headers);
        expect(nextMedia.start, originalStart);
        expect(nextMedia.end, originalEnd);

        unawaited(SmartDialog.dismiss<void>(status: SmartStatus.allToast));
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  group('Wave AF4 CdnAccelerator _probeGen cancellation', () {
    test(
      'resetState() clears failure/latency state and invalidates pending probe generation cleanly',
      () async {
        final now = DateTime.utc(2026, 6, 1, 12);
        final cdn = CdnAccelerator(
          clock: () => now,
          enableBackgroundProbe: true,
        );
        addTearDown(cdn.dispose);

        const aliUrl =
            'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/v.m4s?os=upos';
        const cosUrl =
            'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/v.m4s?os=upos';
        const hwHost = 'upos-sz-mirrorhw.bilivideo.com';

        // Seed failure cooldown + learned latency state.
        cdn
          ..recordHostFailure('upos-sz-mirrorcos.bilivideo.com')
          ..recordHostSuccess(hwHost, latencyMs: 18);
        expect(cdn.isHostInCooldown('upos-sz-mirrorcos.bilivideo.com'), isTrue);

        // With hwHost measured at 18ms (< 120ms), unmeasured aliUrl gets overridden.
        final overridden = cdn.selectUrl(
          const <String>[aliUrl],
          triggerProbe: false,
        );
        expect(Uri.parse(overridden).host, hwHost);

        // Intercept the 1500ms probe start delay timer so we can control generation firing.
        final capturedTimers = <void Function()>[];
        final createdClients = <_FakeHttpClient>[];

        await HttpOverrides.runZoned(
          () async {
            runZoned(
              () {
                // Triggers gen-0 background probe (schedules _probeStartDelay timer),
                // and while _probing is true a second call must NOT schedule another probe.
                cdn
                  ..selectUrl(const <String>[aliUrl], triggerProbe: true)
                  ..selectUrl(const <String>[cosUrl], triggerProbe: true);
              },
              zoneSpecification: ZoneSpecification(
                createTimer: (self, parent, zone, duration, f) {
                  capturedTimers.add(f);
                  return parent.createTimer(zone, const Duration(hours: 1), () {})
                    ..cancel();
                },
              ),
            );

            expect(capturedTimers.length, 1);

            // Reset state before gen-0 timer fires -> clears cooldown, latency,
            // and increments _probeGen.
            cdn.resetState();

            expect(
              cdn.isHostInCooldown('upos-sz-mirrorcos.bilivideo.com'),
              isFalse,
            );
            // Latency cache is cleared, so aliUrl is no longer overridden to hwHost.
            expect(
              cdn.selectUrl(const <String>[aliUrl], triggerProbe: false),
              aliUrl,
            );

            // Fire the stale gen-0 delay callback -> must bail out at `gen != _probeGen`
            // without opening an HttpClient.
            capturedTimers.removeAt(0)();
            await Future<void>.delayed(Duration.zero);
            expect(createdClients, isEmpty);

            // A new selectUrl(triggerProbe: true) immediately schedules gen-1 cleanly.
            runZoned(
              () {
                cdn.selectUrl(const <String>[aliUrl], triggerProbe: true);
              },
              zoneSpecification: ZoneSpecification(
                createTimer: (self, parent, zone, duration, f) {
                  capturedTimers.add(f);
                  return parent.createTimer(zone, const Duration(hours: 1), () {})
                    ..cancel();
                },
              ),
            );
            expect(capturedTimers.length, 1);

            // Disposing cancels gen-1 cleanly; firing its stale callback creates no HttpClient.
            cdn.dispose();
            capturedTimers.removeAt(0)();
            await Future<void>.delayed(Duration.zero);
            expect(createdClients, isEmpty);
          },
          createHttpClient: (_) {
            final c = _FakeHttpClient();
            createdClients.add(c);
            return c;
          },
        );
      },
    );

    test(
      'resetState() and dispose() force-close active probe HttpClient and discard stale probe results',
      () async {
        final now = DateTime.utc(2026, 6, 1, 13);
        final cdn = CdnAccelerator(
          clock: () => now,
          enableBackgroundProbe: true,
        );
        addTearDown(cdn.dispose);

        const aliUrl =
            'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/9/9/v.m4s?os=upos';

        final createdClients = <_FakeHttpClient>[];

        await HttpOverrides.runZoned(
          () async {
            // Execute the 1500ms probe start delay on a microtask so _probeMirrors
            // enters HttpClient.getUrl immediately without real wall-clock delay.
            runZoned(
              () {
                cdn.selectUrl(const <String>[aliUrl], triggerProbe: true);
              },
              zoneSpecification: ZoneSpecification(
                createTimer: (self, parent, zone, duration, f) {
                  if (duration == const Duration(milliseconds: 1500)) {
                    scheduleMicrotask(f);
                    return parent.createTimer(
                      zone,
                      const Duration(hours: 1),
                      () {},
                    )..cancel();
                  }
                  return parent.createTimer(zone, duration, f);
                },
              ),
            );

            await Future<void>.delayed(Duration.zero);
            expect(createdClients.length, 1);
            // Keep pending responses open even after force-close so we can verify
            // stale 500/200 completions from gen-0 cannot mutate post-reset state.
            final client1 = createdClients.single..abortPendingOnClose = false;
            await client1.firstRequestStarted.future;
            expect(client1.requestedUrls, isNotEmpty);

            // resetState() must force-close the active HttpClient and bump _probeGen.
            cdn.resetState();
            expect(client1.forceCloseCalls, greaterThanOrEqualTo(1));

            // Deliver stale HTTP 500 and HTTP 200 responses from gen-0 after reset.
            for (var i = 0; i < client1.pendingResponses.length; i++) {
              final completer = client1.pendingResponses[i];
              if (!completer.isCompleted) {
                completer.complete(
                  i == 0
                      ? _FakeHttpClientResponse(500, const <List<int>>[])
                      : _FakeHttpClientResponse(200, const <List<int>>[
                          <int>[1, 2, 3, 4],
                        ]),
                );
              }
            }
            await Future<void>.delayed(const Duration(milliseconds: 20));

            // Stale 500 must NOT blacklist the host; stale 200 must NOT poison latency.
            for (final uri in client1.requestedUrls) {
              expect(cdn.isHostInCooldown(uri.host), isFalse);
            }
            expect(
              cdn.selectUrl(const <String>[aliUrl], triggerProbe: false),
              aliUrl,
            );

            // Start a second active probe and verify dispose() force-closes it cleanly.
            runZoned(
              () {
                cdn.selectUrl(const <String>[aliUrl], triggerProbe: true);
              },
              zoneSpecification: ZoneSpecification(
                createTimer: (self, parent, zone, duration, f) {
                  if (duration == const Duration(milliseconds: 1500)) {
                    scheduleMicrotask(f);
                    return parent.createTimer(
                      zone,
                      const Duration(hours: 1),
                      () {},
                    )..cancel();
                  }
                  return parent.createTimer(zone, duration, f);
                },
              ),
            );
            await Future<void>.delayed(Duration.zero);
            expect(createdClients.length, 2);
            final client2 = createdClients[1];
            await client2.firstRequestStarted.future;

            expect(cdn.dispose, returnsNormally);
            expect(client2.forceCloseCalls, greaterThanOrEqualTo(1));
            expect(cdn.dispose, returnsNormally);
            await Future<void>.delayed(const Duration(milliseconds: 20));
          },
          createHttpClient: (_) {
            final c = _FakeHttpClient();
            createdClients.add(c);
            return c;
          },
        );
      },
    );
  });

  group('Wave AF4 OhosCodecCapability 30s failure backoff', () {
    const channel = MethodChannel('com.piliplus.harmony/player');

    tearDown(() {
      OhosCodecCapability.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test(
      'ready: false triggers 30s backoff across probeTier and warmUp until resetForTest()',
      () async {
        OhosCodecCapability.debugIsOhosOverride = true;
        var channelCallCount = 0;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'codecCapabilities');
              channelCallCount++;
              return <String, Object>{
                'ready': false,
                'avc': true,
                'hevc': false,
                'av1': false,
                'avcHardware': false,
                'hevcHardware': false,
                'av1Hardware': false,
              };
            });

        // First probe invokes channel once and receives ready: false (not cached).
        final first = await OhosCodecCapability.probeTier(OhosCodecTier.fhd60);
        expect(first, isNotNull);
        expect(first!.ready, isFalse);
        expect(OhosCodecCapability.cached(OhosCodecTier.fhd60), isNull);
        expect(channelCallCount, 1);

        // Immediate second probe within 30s cooldown must NOT re-invoke channel.
        final second = await OhosCodecCapability.probeTier(OhosCodecTier.fhd60);
        expect(second, isNull);
        expect(channelCallCount, 1);

        // Mark uhd4k60 cached so warmUp() only considers fhd60, and verify warmUp()
        // respects the 30s cooldown without re-invoking the channel.
        OhosCodecCapability.setCachedForTest(
          OhosCodecTier.uhd4k60,
          const OhosCodecCapabilities(
            ready: true,
            avc: true,
            hevc: true,
            av1: false,
            avcHardware: true,
            hevcHardware: true,
            av1Hardware: false,
          ),
        );
        OhosCodecCapability.warmUp();
        await Future<void>.delayed(Duration.zero);
        expect(channelCallCount, 1);

        // resetForTest() clears the failure cooldown so probing invokes channel again.
        OhosCodecCapability.resetForTest();
        OhosCodecCapability.debugIsOhosOverride = true;
        final afterReset = await OhosCodecCapability.probeTier(
          OhosCodecTier.fhd60,
        );
        expect(afterReset, isNotNull);
        expect(channelCallCount, 2);
      },
    );

    test(
      'PlatformException triggers 30s backoff across probeTier and warmUp until resetForTest()',
      () async {
        OhosCodecCapability.debugIsOhosOverride = true;
        var channelCallCount = 0;
        var shouldFail = true;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'codecCapabilities');
              channelCallCount++;
              if (shouldFail) {
                throw PlatformException(
                  code: 'CODEC_PROBE_ERROR',
                  message: 'native media_codec unavailable',
                );
              }
              return <String, Object>{
                'ready': true,
                'avc': true,
                'hevc': true,
                'av1': false,
                'avcHardware': true,
                'hevcHardware': true,
                'av1Hardware': false,
              };
            });

        // Pre-cache fhd60 so warmUp() targets uhd4k60 directly.
        OhosCodecCapability.setCachedForTest(
          OhosCodecTier.fhd60,
          const OhosCodecCapabilities(
            ready: true,
            avc: true,
            hevc: true,
            av1: false,
            avcHardware: true,
            hevcHardware: true,
            av1Hardware: false,
          ),
        );

        final first = await OhosCodecCapability.probeTier(
          OhosCodecTier.uhd4k60,
        );
        expect(first, isNull);
        expect(OhosCodecCapability.cached(OhosCodecTier.uhd4k60), isNull);
        expect(channelCallCount, 1);

        // Immediate second probeTier and warmUp within 30s cooldown skip channel.
        final second = await OhosCodecCapability.probeTier(
          OhosCodecTier.uhd4k60,
        );
        expect(second, isNull);
        OhosCodecCapability.warmUp();
        await Future<void>.delayed(Duration.zero);
        expect(channelCallCount, 1);

        // resetForTest() clears cooldown -> subsequent probe hits channel and caches ready caps.
        shouldFail = false;
        OhosCodecCapability.resetForTest();
        OhosCodecCapability.debugIsOhosOverride = true;
        final recovered = await OhosCodecCapability.probeTier(
          OhosCodecTier.uhd4k60,
        );
        expect(channelCallCount, 2);
        expect(recovered, isNotNull);
        expect(recovered!.ready, isTrue);
        expect(recovered.hevcHardware, isTrue);
        expect(
          identical(
            OhosCodecCapability.cached(OhosCodecTier.uhd4k60),
            recovered,
          ),
          isTrue,
        );
      },
    );
  });

  group('Wave AF4 VideoUtils.findTargetVideo candidate-first codec selection', () {
    test(
      'selects hardware avc1 over software av01 when supportFormats nominally lists [hev1, avc1] but candidates only have [av01, avc1]',
      () {
        final av1Video = VideoItem(
          id: 80,
          codecs: 'av01.0.08M.08',
          height: 1080,
          quality: VideoQuality.high1080,
        );
        final avcVideo = VideoItem(
          id: 80,
          codecs: 'avc1.640032',
          height: 1080,
          quality: VideoQuality.high1080,
        );
        final format80 = FormatItem(
          quality: 80,
          codecs: const <String>['hev1.1.6.L150.90', 'avc1.640032'],
        );

        final model = PlayUrlModel(
          quality: 80,
          acceptQuality: const <int>[80],
          supportFormats: <FormatItem>[format80],
          dash: Dash(video: <VideoItem>[av1Video, avcVideo]),
        );

        final (
          targetQuality,
          targetFormat,
          targetDecode,
          targetVideo,
        ) = VideoUtils.findTargetVideo(
          model.dash!.video!,
          80,
          model.acceptQuality,
          model.supportFormats!,
          const <VideoDecodeFormatType>[
            VideoDecodeFormatType.HEVC,
            VideoDecodeFormatType.AVC,
          ],
        );

        expect(targetQuality, 80);
        expect(identical(targetFormat, format80), isTrue);
        expect(targetDecode, VideoDecodeFormatType.AVC);
        expect(identical(targetVideo, avcVideo), isTrue);
        expect(targetVideo.codecs, 'avc1.640032');
      },
    );

    test(
      'updates targetDecode to match fallback candidate codec when preferred codecs are absent',
      () {
        final av1Only = VideoItem(
          id: 80,
          codecs: 'av01.0.08M.08',
          height: 1080,
          quality: VideoQuality.high1080,
        );
        final format80 = FormatItem(
          quality: 80,
          codecs: const <String>['hev1.1.6.L150.90'],
        );

        final (
          targetQuality,
          _,
          targetDecode,
          targetVideo,
        ) = VideoUtils.findTargetVideo(
          <VideoItem>[av1Only],
          80,
          const <int>[80],
          <FormatItem>[format80],
          const <VideoDecodeFormatType>[VideoDecodeFormatType.HEVC],
        );

        expect(targetQuality, 80);
        expect(identical(targetVideo, av1Only), isTrue);
        expect(targetDecode, VideoDecodeFormatType.AV1);
      },
    );
  });

  group('Wave AF4 HomeController.setTabConfig bounds safety', () {
    setUp(() {
      Get.put<AccountService>(AccountService());
    });

    tearDown(Get.reset);

    test(
      'filters negative, out-of-bounds, non-int, and duplicate tabBarSort entries without throwing',
      () async {
        await GStorage.setting.put(
          SettingBoxKey.tabBarSort,
          <dynamic>[
            -1,
            HomeTabType.values.length,
            999,
            'rcmd',
            null,
            HomeTabType.hot.index,
            HomeTabType.rcmd.index,
            HomeTabType.hot.index,
          ],
        );

        final controller = HomeController()..setTabConfig();
        addTearDown(controller.tabController.dispose);

        expect(controller.tabs, const <HomeTabType>[
          HomeTabType.hot,
          HomeTabType.rcmd,
        ]);
        expect(controller.tabController.length, 2);
        expect(controller.tabController.index, 1);
      },
    );

    test(
      'falls back to HomeTabType.values when all persisted tab indices are invalid and clamps initialIndex when rcmd is omitted',
      () async {
        await GStorage.setting.put(
          SettingBoxKey.tabBarSort,
          <dynamic>[-5, 42, 'invalid', null],
        );

        final controller = HomeController()..setTabConfig();
        expect(controller.tabs, HomeTabType.values);
        expect(controller.tabController.length, HomeTabType.values.length);
        expect(
          controller.tabController.index,
          HomeTabType.values.indexOf(HomeTabType.rcmd),
        );
        controller.tabController.dispose();

        // Valid subset excluding rcmd -> initialIndex safely clamped to 0.
        await GStorage.setting.put(
          SettingBoxKey.tabBarSort,
          <int>[HomeTabType.live.index, HomeTabType.hot.index],
        );
        final subsetController = HomeController()..setTabConfig();
        addTearDown(subsetController.tabController.dispose);

        expect(subsetController.tabs, const <HomeTabType>[
          HomeTabType.live,
          HomeTabType.hot,
        ]);
        expect(subsetController.tabController.length, 2);
        expect(subsetController.tabController.index, 0);
      },
    );
  });
}
