import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/player_unite_grpc.dart';
import 'package:PiliPlus/bili_stream/proto_wire.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

class _FakeNativePlayer extends Fake implements NativePlayer {
  int setMediaHeaderCalls = 0;
  String? lastUserAgent;
  String? lastReferer;
  Map<String, String>? lastHeaders;

  @override
  void setMediaHeader({
    String? userAgent,
    String? referer,
    Map<String, String>? headers,
  }) {
    setMediaHeaderCalls++;
    lastUserAgent = userAgent;
    lastReferer = referer;
    lastHeaders = headers == null ? null : Map<String, String>.from(headers);
  }
}

void main() {
  group('Wave V3 proto_wire 64-bit varint round-trip', () {
    const int64Min = -9223372036854775808;
    const int64Max = 9223372036854775807;

    test('round-trips -1, -42, INT64_MIN, 0, and INT64_MAX individually', () {
      const cases = <(int, int)>[
        (-1, 11), // 1-byte tag + 10-byte negative varint
        (-42, 11), // 1-byte tag + 10-byte negative varint
        (int64Min, 11), // 1-byte tag + 10-byte two's-complement varint
        (0, 2), // 1-byte tag + 1-byte zero varint (omitZero: false)
        (int64Max, 10), // 1-byte tag + 9-byte positive varint
      ];

      for (final (value, expectedLen) in cases) {
        final encoded = BiliProtoWriter()
            .number(1, value, omitZero: false)
            .result();
        expect(
          encoded.length,
          expectedLen,
          reason: 'Unexpected wire length for varint $value',
        );
        final decoded = BiliProtoMessage(encoded);
        expect(decoded.has(1), isTrue);
        expect(
          decoded.number(1, fallback: 12345),
          value,
          reason: 'Round-trip mismatch for varint $value',
        );
      }
    });

    test('encodes exact 10-byte wire bytes for -1 and INT64_MIN', () {
      final minusOneBytes = BiliProtoWriter().number(1, -1).result();
      expect(
        minusOneBytes,
        Uint8List.fromList(const <int>[
          (1 << 3) | 0,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0x01,
        ]),
      );
      expect(BiliProtoMessage(minusOneBytes).number(1), -1);

      final minBytes = BiliProtoWriter().number(1, int64Min).result();
      expect(
        minBytes,
        Uint8List.fromList(const <int>[
          (1 << 3) | 0,
          0x80,
          0x80,
          0x80,
          0x80,
          0x80,
          0x80,
          0x80,
          0x80,
          0x80,
          0x01,
        ]),
      );
      expect(BiliProtoMessage(minBytes).number(1), int64Min);
    });

    test('round-trips all boundary values together in one message', () {
      final payload = BiliProtoWriter()
          .number(1, -1)
          .number(2, -42)
          .number(3, int64Min)
          .number(4, 0, omitZero: false)
          .number(5, int64Max)
          .text(6, 'after-varints')
          .result();

      final msg = BiliProtoMessage(payload);
      expect(msg.number(1), -1);
      expect(msg.number(2), -42);
      expect(msg.number(3), int64Min);
      expect(msg.has(4), isTrue);
      expect(msg.number(4, fallback: -99), 0);
      expect(msg.number(5), int64Max);
      expect(msg.text(6), 'after-varints');
    });
  });

  group('Wave V3 CdnAccelerator hardening', () {
    test('excludeHosts is case-insensitive and excludes lowercase mirrors', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      addTearDown(cdn.dispose);

      const cosUrl =
          'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/10/20/video.m4s?os=upos';
      const hwUrl =
          'https://upos-sz-mirrorhw.bilivideo.com/upgcxcode/10/20/video.m4s?os=upos';

      // Excludes cosUrl from candidate list when excludeHosts is uppercase.
      final selectedFromList = cdn.selectUrl(
        const <String>[cosUrl, hwUrl],
        excludeHosts: const <String>{'UPOS-SZ-MIRRORCOS.BILIVIDEO.COM'},
        triggerProbe: false,
      );
      expect(Uri.parse(selectedFromList).host, 'upos-sz-mirrorhw.bilivideo.com');

      // Excludes preferred CDNService.cos when excluded in uppercase.
      final selectedWithPreferred = cdn.selectUrl(
        const <String>[cosUrl],
        defaultCDNService: CDNService.cos,
        excludeHosts: const <String>{'UPOS-SZ-MIRRORCOS.BILIVIDEO.COM'},
        triggerProbe: false,
      );
      final selectedHost = Uri.parse(selectedWithPreferred).host;
      expect(selectedHost, isNot('upos-sz-mirrorcos.bilivideo.com'));
      expect(CdnAccelerator.candidatePool, contains(selectedHost));

      // backupUrlsFor also respects uppercase excludeHosts.
      final backups = cdn.backupUrlsFor(
        hwUrl,
        excludeHosts: const <String>{'UPOS-SZ-MIRRORCOS.BILIVIDEO.COM'},
      );
      expect(
        backups.any((u) => Uri.parse(u).host == 'upos-sz-mirrorcos.bilivideo.com'),
        isFalse,
      );
    });

    test('rejects bad xy_usource (.mcdn., .pcdn., .szbdyd.com) and falls back to healthy UPOS mirror', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      addTearDown(cdn.dispose);

      const badCases = <String>[
        // Non-UPOS path with MCDN xy_usource -> rewritten via szbdydRewritten fallback
        'https://node1.szbdyd.com/v1/resource/1001.m4s?xy_usource=xy112x53x210x11xy.mcdn.bilivideo.cn',
        // UPOS path with MCDN xy_usource
        'https://node1.szbdyd.com/upgcxcode/10/20/video.m4s?xy_usource=edge.mcdn.bilivideo.com',
        // UPOS path with PCDN xy_usource
        'https://node1.szbdyd.com/upgcxcode/10/20/video.m4s?xy_usource=edge.pcdn.bilivideo.com',
        // UPOS path with .szbdyd.com PCDN xy_usource
        'https://node1.szbdyd.com/upgcxcode/10/20/video.m4s?xy_usource=other.szbdyd.com',
      ];

      for (final raw in badCases) {
        final selected = cdn.selectUrl(<String>[raw], triggerProbe: false);
        final uri = Uri.parse(selected);
        expect(
          CdnAccelerator.isBadHostOrUrl(uri),
          isFalse,
          reason: 'Bad xy_usource should never be selected for $raw -> $selected',
        );
        expect(
          CdnAccelerator.candidatePool,
          contains(uri.host),
          reason: 'Expected fallback to healthy UPOS mirror for $raw -> $selected',
        );
      }

      // Healthy UPOS xy_usource is honored when not excluded.
      const healthySzbdyd =
          'https://node1.szbdyd.com/v1/resource/1001.m4s?xy_usource=upos-sz-mirrorhw.bilivideo.com';
      final chosenHealthy = cdn.selectUrl(
        const <String>[healthySzbdyd],
        triggerProbe: false,
      );
      expect(Uri.parse(chosenHealthy).host, 'upos-sz-mirrorhw.bilivideo.com');
    });

    test('nextFailoverUrl passes triggerProbe: false and switches to next healthy mirror', () {
      var now = DateTime.utc(2026, 1, 1, 12);
      final cdn = CdnAccelerator(
        clock: () => now,
        enableBackgroundProbe: true,
      );
      addTearDown(cdn.dispose);

      const aliUrl =
          'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/v.m4s?os=upos';
      const cosUrl =
          'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/v.m4s?os=upos';

      var scheduledTimers = 0;
      String? failoverUrl;

      runZoned(
        () {
          // Register candidates without triggering probe.
          final initial = cdn.selectUrl(
            const <String>[aliUrl, cosUrl],
            triggerProbe: false,
          );
          expect(initial, aliUrl);
          expect(scheduledTimers, 0);

          // Failover must pass triggerProbe: false (0 probe timers scheduled)
          // and switch to the next healthy mirror.
          failoverUrl = cdn.nextFailoverUrl(initial);
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, f) {
            scheduledTimers++;
            return parent.createTimer(zone, duration, () {})..cancel();
          },
        ),
      );

      expect(scheduledTimers, 0);
      expect(failoverUrl, cosUrl);
      expect(cdn.isHostInCooldown('upos-sz-mirrorali.bilivideo.com'), isTrue);

      // Control check: verify our timer interceptor catches background probes
      // when triggerProbe is true on a fresh instance.
      final probeCdn = CdnAccelerator(
        clock: () => now,
        enableBackgroundProbe: true,
      );
      addTearDown(probeCdn.dispose);
      var probeTimers = 0;
      runZoned(
        () {
          probeCdn.selectUrl(const <String>[aliUrl], triggerProbe: true);
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, f) {
            probeTimers++;
            return parent.createTimer(zone, duration, () {})..cancel();
          },
        ),
      );
      expect(probeTimers, 1);
    });

    test('dispose() can be called safely and idempotently', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);

      expect(cdn.dispose, returnsNormally);
      expect(cdn.dispose, returnsNormally);

      const url =
          'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/v.m4s?os=upos';
      final chosen = cdn.selectUrl(const <String>[url], triggerProbe: false);
      expect(chosen, url);

      expect(cdn.dispose, returnsNormally);
      expect(cdn.dispose, returnsNormally);
    });
  });

  group('Wave V3 BiliStreamEngine hardening', () {
    test('clearFailoverState() runs cleanly and idempotently', () {
      expect(BiliStreamEngine.clearFailoverState, returnsNormally);
      expect(BiliStreamEngine.clearFailoverState, returnsNormally);
    });

    test('MCDN proxy URLs produce distinct path keys for different inner URLs', () {
      const innerA =
          'https://xy112x53x210x11xy.mcdn.bilivideo.cn/v1/resource/wave-v3-alpha-30080.m4s?sign=aaa';
      const innerB =
          'https://xy112x53x210x11xy.mcdn.bilivideo.cn/v1/resource/wave-v3-beta-30080.m4s?sign=bbb';

      final proxyA = Uri(
        scheme: 'https',
        host: CdnAccelerator.defaultProxyHost,
        queryParameters: const <String, String>{'url': innerA},
      ).toString();
      final proxyB = Uri(
        scheme: 'https',
        host: CdnAccelerator.defaultProxyHost,
        queryParameters: const <String, String>{'url': innerB},
      ).toString();

      BiliStreamEngine.markGrpcUrls(<String>[proxyA]);

      // Proxied URL A and its unwrapped inner URL match gRPC tracking,
      // whereas a different proxied inner URL B must NOT collide on path '/'.
      expect(BiliStreamEngine.isGrpcStreamUrl(proxyA), isTrue);
      expect(BiliStreamEngine.isGrpcStreamUrl(innerA), isTrue);
      expect(BiliStreamEngine.isGrpcStreamUrl(proxyB), isFalse);
      expect(BiliStreamEngine.isGrpcStreamUrl(innerB), isFalse);

      final player = _FakeNativePlayer();

      // Observable applyMediaHeaders for proxyA -> App gRPC headers (no Referer).
      BiliStreamEngine.applyMediaHeaders(
        player,
        NetworkSource(videoSource: proxyA, audioSource: null),
      );
      expect(player.setMediaHeaderCalls, 1);
      expect(player.lastUserAgent, PlayerUniteGrpc.mediaUserAgent);
      expect(player.lastHeaders, isEmpty);

      // Observable applyMediaHeaders for proxyB -> Web headers (with Referer).
      BiliStreamEngine.applyMediaHeaders(
        player,
        NetworkSource(videoSource: proxyB, audioSource: null),
      );
      expect(player.setMediaHeaderCalls, 2);
      expect(player.lastUserAgent, BrowserUa.pc);
      expect(
        player.lastHeaders,
        const <String, String>{'Referer': HttpString.baseUrl},
      );

      expect(BiliStreamEngine.clearFailoverState, returnsNormally);
    });
  });
}
