import 'dart:typed_data';

import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/ohos_codec_capability.dart';
import 'package:PiliPlus/bili_stream/player_unite_grpc.dart';
import 'package:PiliPlus/bili_stream/proto_wire.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/url_info.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _buildDashVideoTrack({
  required String baseUrl,
  List<String> backups = const <String>[],
  int bandwidth = 2000000,
  int codecId = 7,
  String frameRate = '30.000',
  int width = 1920,
  int height = 1080,
  String widevinePssh = '',
  String fairplayKey = '',
}) {
  final writer = BiliProtoWriter()
    ..text(1, baseUrl);
  for (final backup in backups) {
    writer.text(2, backup);
  }
  writer
    ..number(3, bandwidth)
    ..number(4, codecId)
    ..text(9, frameRate)
    ..number(10, width)
    ..number(11, height)
    ..text(12, widevinePssh)
    ..text(13, fairplayKey);
  return writer.result();
}

Uint8List _buildStreamMeta({
  required int quality,
  String format = 'hdflv2',
  String desc = '',
  int deniedFlag = 0,
  String newDesc = '',
  String displayDesc = '',
}) {
  return BiliProtoWriter()
      .number(1, quality)
      .text(2, format)
      .text(3, desc)
      .number(4, deniedFlag)
      .text(11, newDesc)
      .text(12, displayDesc)
      .result();
}

Uint8List _buildReply({
  required List<Uint8List> streams,
  int aid = 170001,
  int cid = 279786,
  int bizType = 1,
  int vodQuality = 80,
  int timelength = 120000,
  int codecId = 7,
}) {
  final vod = BiliProtoWriter()
    ..number(1, vodQuality)
    ..text(2, 'hdflv2')
    ..number(3, timelength)
    ..number(4, codecId);
  for (final stream in streams) {
    vod.message(5, stream);
  }

  final audio = BiliProtoWriter()
      .number(1, 30280)
      .text(
        2,
        'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/10/20/audio.m4s?os=upos',
      )
      .number(4, 192000)
      .text(6, 'mp4a.40.2')
      .result();
  vod.message(6, audio);

  final arc = BiliProtoWriter()
      .number(1, bizType)
      .number(2, aid)
      .number(3, cid)
      .result();

  return BiliProtoWriter()
      .message(1, vod.result())
      .message(6, arc)
      .result();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BiliProtoMessage & BiliProtoWriter', () {
    test('reuses BiliProtoMessage.empty singleton for absent nested messages', () {
      final msg = BiliProtoMessage(Uint8List(0));
      expect(msg.has(1), isFalse);
      expect(msg.number(1), 0);
      expect(msg.number(1, fallback: -42), -42);
      expect(msg.text(1), '');
      expect(msg.texts(1), isEmpty);
      expect(msg.messages(1), isEmpty);

      final missingA = msg.message(99);
      final missingB = BiliProtoMessage.empty.message(1);
      expect(identical(missingA, BiliProtoMessage.empty), isTrue);
      expect(identical(missingB, BiliProtoMessage.empty), isTrue);
    });

    test(
      'caches wire-type-0 varints and decodes numbers, text, repeated texts, and nested messages',
      () {
        final child1 = BiliProtoWriter()
            .number(1, 42)
            .text(2, 'alpha')
            .result();
        final child2 = BiliProtoWriter()
            .number(1, 99)
            .text(2, 'beta')
            .result();

        final payload = BiliProtoWriter()
            .number(1, 0, omitZero: false)
            .number(2, 1 << 60)
            .number(3, 123456789)
            .text(4, 'hello 世界')
            .text(5, 'first')
            .text(5, '')
            .text(5, 'second')
            .message(6, child1)
            .message(6, child2)
            .result();

        final msg = BiliProtoMessage(payload);
        expect(msg.has(1), isTrue);
        expect(msg.number(1, fallback: 7), 0);
        expect(msg.number(2), 1 << 60);
        expect(msg.number(3), 123456789);
        expect(msg.number(3), 123456789);
        expect(msg.number(4, fallback: -1), -1);
        expect(msg.text(4), 'hello 世界');
        expect(msg.texts(5), ['first', 'second']);
        expect(msg.message(6).number(1), 42);
        expect(msg.message(6).text(2), 'alpha');
        expect(msg.messages(6).length, 2);
        expect(msg.messages(6)[1].number(1), 99);
        expect(msg.messages(6)[1].text(2), 'beta');
        expect(identical(msg.message(7), BiliProtoMessage.empty), isTrue);
      },
    );

    test('skips fixed64 (wire 1) and fixed32 (wire 5) fields cleanly', () {
      final raw = BytesBuilder()
        // field 1, wire 1 (8 bytes)
        ..addByte((1 << 3) | 1)
        ..add(const [1, 2, 3, 4, 5, 6, 7, 8])
        // field 2, wire 5 (4 bytes)
        ..addByte((2 << 3) | 5)
        ..add(const [9, 10, 11, 12])
        // field 3, wire 0, varint 80
        ..addByte((3 << 3) | 0)
        ..addByte(80)
        // field 4, wire 2, length 2, "ok"
        ..addByte((4 << 3) | 2)
        ..addByte(2)
        ..add(const [0x6f, 0x6b]);

      final msg = BiliProtoMessage(raw.toBytes());
      expect(msg.has(1), isTrue);
      expect(msg.has(2), isTrue);
      expect(msg.number(1, fallback: -1), -1);
      expect(msg.number(3), 80);
      expect(msg.text(4), 'ok');
    });

    test('writes 64-bit negative varints and rejects malformed wire inputs', () {
      final negBytes = BiliProtoWriter().number(1, -1).result();
      // Tag byte (0x08) + 10-byte two's complement varint for -1.
      expect(negBytes.length, 11);
      expect(negBytes.first, (1 << 3) | 0);
      expect(negBytes.last, 0x01);

      // Field number 0 -> invalid.
      expect(
        () => BiliProtoMessage(Uint8List.fromList(const [0x00, 0x01])),
        throwsFormatException,
      );
      // Unsupported wire type 3.
      expect(
        () => BiliProtoMessage(Uint8List.fromList(const [(1 << 3) | 3])),
        throwsFormatException,
      );
      // Truncated varint.
      expect(
        () => BiliProtoMessage(Uint8List.fromList(const [(1 << 3) | 0, 0x80])),
        throwsFormatException,
      );
      // Varint > 10 bytes.
      expect(
        () => BiliProtoMessage(
          Uint8List.fromList(const [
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
            0x80,
            0x01,
          ]),
        ),
        throwsFormatException,
      );
      // Truncated length-delimited payload.
      expect(
        () => BiliProtoMessage(
          Uint8List.fromList(const [(1 << 3) | 2, 0x05, 0x61, 0x62]),
        ),
        throwsFormatException,
      );
    });
  });

  group('PlayerUniteGrpc.decodeReply', () {
    test(
      'sorts unsorted support_formats descending with aligned acceptQuality and acceptDesc',
      () {
        Uint8List makeStream(int qn, String newDesc, String urlSuffix) {
          final meta = _buildStreamMeta(
            quality: qn,
            desc: newDesc,
            newDesc: newDesc,
            displayDesc: '$qn',
          );
          final track = _buildDashVideoTrack(
            baseUrl:
                'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/10/20/$urlSuffix.m4s?os=upos',
          );
          return BiliProtoWriter()
              .message(1, meta)
              .message(2, track)
              .result();
        }

        // Deliberately unsorted input order: [32, 80, 64].
        final replyBytes = _buildReply(
          streams: [
            makeStream(32, '480P 清晰', 'v480'),
            makeStream(80, '1080P 高清', 'v1080'),
            makeStream(64, '720P 高清', 'v720'),
          ],
          vodQuality: 80,
        );

        final decoded = PlayerUniteGrpc.decodeReply(
          replyBytes,
          expectedAid: 170001,
          expectedCid: 279786,
          videoType: VideoType.ugc,
        );

        expect(decoded.model.acceptQuality, [80, 64, 32]);
        expect(decoded.model.acceptDesc, ['1080P 高清', '720P 高清', '480P 清晰']);
        expect(
          decoded.model.supportFormats?.map((f) => f.quality).toList(),
          [80, 64, 32],
        );
        expect(
          decoded.model.supportFormats?.map((f) => f.newDesc).toList(),
          ['1080P 高清', '720P 高清', '480P 清晰'],
        );
        expect(
          decoded.model.dash?.video?.map((v) => v.id).toList(),
          [80, 64, 32],
        );
        expect(decoded.model.missingVideoQualityBelowHighest, -1);
      },
    );

    test(
      'omits denied VIP/login formats from support_formats so missingVideoQualityBelowHighest is -1',
      () {
        final denied4k = BiliProtoWriter()
            .message(
              1,
              _buildStreamMeta(
                quality: 120,
                desc: '超清 4K',
                deniedFlag: 1,
                newDesc: '4K 超清',
              ),
            )
            .result();

        final playable1080Plus = BiliProtoWriter()
            .message(
              1,
              _buildStreamMeta(
                quality: 112,
                desc: '高清 1080P+',
                newDesc: '1080P+ 高码率',
              ),
            )
            .message(
              2,
              _buildDashVideoTrack(
                baseUrl:
                    'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/10/20/v1080p.m4s?os=upos',
                codecId: 12,
              ),
            )
            .result();

        // Denied quality BELOW highest playable (80 < 112) must also be omitted.
        final denied1080 = BiliProtoWriter()
            .message(
              1,
              _buildStreamMeta(
                quality: 80,
                desc: '高清 1080P',
                deniedFlag: 2,
                newDesc: '1080P 高清',
              ),
            )
            .result();

        final playable720 = BiliProtoWriter()
            .message(
              1,
              _buildStreamMeta(
                quality: 64,
                desc: '高清 720P',
                newDesc: '720P 高清',
              ),
            )
            .message(
              2,
              _buildDashVideoTrack(
                baseUrl:
                    'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/10/20/v720.m4s?os=upos',
                codecId: 7,
              ),
            )
            .result();

        final replyBytes = _buildReply(
          streams: [denied4k, playable1080Plus, denied1080, playable720],
          vodQuality: 120, // Requested denied quality -> should fall back to 112.
        );

        final decoded = PlayerUniteGrpc.decodeReply(
          replyBytes,
          expectedAid: 170001,
          expectedCid: 279786,
          videoType: VideoType.ugc,
        );

        expect(decoded.model.quality, 112);
        expect(decoded.model.acceptQuality, [112, 64]);
        expect(
          decoded.model.supportFormats?.map((f) => f.quality).toList(),
          [112, 64],
        );
        expect(decoded.model.missingVideoQualityBelowHighest, -1);
      },
    );

    test(
      'skips encrypted tracks and deduplicates codecs on multi-track stream',
      () {
        final multiTracks = BiliProtoWriter()
            .message(
              1,
              _buildDashVideoTrack(
                baseUrl:
                    'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/avc.m4s?os=upos',
                codecId: 7,
              ),
            )
            .message(
              1,
              _buildDashVideoTrack(
                baseUrl:
                    'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/hevc.m4s?os=upos',
                codecId: 12,
              ),
            )
            .message(
              1,
              _buildDashVideoTrack(
                baseUrl:
                    'https://upos-sz-mirrorhw.bilivideo.com/upgcxcode/1/2/avc_dup.m4s?os=upos',
                codecId: 7,
              ),
            )
            .message(
              1,
              _buildDashVideoTrack(
                baseUrl:
                    'https://upos-sz-mirrorhw.bilivideo.com/upgcxcode/1/2/drm.m4s?os=upos',
                codecId: 13,
                widevinePssh: 'widevine-pssh-data',
              ),
            )
            .result();

        final stream = BiliProtoWriter()
            .message(
              1,
              _buildStreamMeta(
                quality: 80,
                desc: '1080P',
                newDesc: '1080P 高清',
              ),
            )
            .message(4, multiTracks)
            .result();

        final replyBytes = _buildReply(streams: [stream], vodQuality: 80);
        final decoded = PlayerUniteGrpc.decodeReply(
          replyBytes,
          expectedAid: 170001,
          expectedCid: 279786,
          videoType: VideoType.ugc,
        );

        expect(decoded.model.dash?.video?.length, 3);
        expect(
          decoded.model.supportFormats?.single.codecs,
          ['avc1.640032', 'hev1.1.6.L150.90'],
        );
        expect(decoded.model.missingVideoQualityBelowHighest, -1);
      },
    );

    test('decodes single-segment durl stream when no DASH videos exist', () {
      final segItem = BiliProtoWriter()
          .number(2, 60000)
          .number(3, 5000000)
          .text(
            4,
            'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/seg.mp4?os=upos',
          )
          .text(
            5,
            'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/seg.mp4?os=upos',
          )
          .result();
      final segVideo = BiliProtoWriter().message(1, segItem).result();
      final stream = BiliProtoWriter()
          .message(
            1,
            _buildStreamMeta(quality: 64, desc: '720P', newDesc: '720P 高清'),
          )
          .message(3, segVideo)
          .result();

      final replyBytes = _buildReply(streams: [stream], vodQuality: 80);
      final decoded = PlayerUniteGrpc.decodeReply(
        replyBytes,
        expectedAid: 170001,
        expectedCid: 279786,
        videoType: VideoType.ugc,
      );

      expect(decoded.model.dash, isNull);
      expect(decoded.model.durl?.length, 1);
      expect(decoded.model.quality, 64);
      expect(decoded.model.acceptQuality, [64]);
      expect(decoded.model.supportFormats?.single.codecs, ['avc1.640032']);
    });
  });

  group('CdnAccelerator.isBadHostOrUrl', () {
    test('detects IPv6, IPv4, PCDN, MCDN, os=pcdn/mcdn, P2P, and non-default ports', () {
      final badUrls = <String>[
        'http://[240e::1]/upgcxcode/1/2/video.m4s',
        'https://[2408:8207:1::1]:443/upgcxcode/1/2/video.m4s',
        'http://123.45.67.89/upgcxcode/1/2/video.m4s',
        'https://node1.pcdn.bilivideo.com/upgcxcode/1/2/video.m4s',
        'https://node1.pcdn.bilivideo.cn/upgcxcode/1/2/video.m4s',
        'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/video.m4s?os=pcdn',
        'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/video.m4s?os=mcdn',
        'https://xy112x53x210x11xy.mcdn.bilivideo.cn/upgcxcode/1/2/video.m4s',
        'https://edge.mcdn.bilivideo.cn/upgcxcode/1/2/video.m4s',
        'https://upos-sz-mirror14b.bilivideo.com/upgcxcode/1/2/video.m4s',
        'https://upos-sz-302ppio.bilivideo.com/upgcxcode/1/2/video.m4s',
        'https://cache.szbdyd.com/upgcxcode/1/2/video.m4s',
        'https://upos-sz-mirrorcos.bilivideo.com:8080/upgcxcode/1/2/video.m4s',
        '/relative/no-host/video.m4s',
      ];

      for (final raw in badUrls) {
        expect(
          CdnAccelerator.isBadHostOrUrl(Uri.parse(raw)),
          isTrue,
          reason: 'Expected bad URL: $raw',
        );
      }
    });

    test('allows official UPOS mirrors and Akamai hdnts URLs', () {
      final goodUrls = <String>[
        'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos',
        'https://upos-sz-mirrorcos.bilivideo.com:443/upgcxcode/1/2/video.m4s',
        'http://upos-sz-mirrorali.bilivideo.com:80/upgcxcode/1/2/video.m4s',
        'https://upos-hz-mirrorakam.akamaized.net/upgcxcode/1/2/video.m4s?hdnts=exp=1700000000~hmac=abc',
      ];

      for (final raw in goodUrls) {
        expect(
          CdnAccelerator.isBadHostOrUrl(Uri.parse(raw)),
          isFalse,
          reason: 'Expected healthy URL: $raw',
        );
      }
    });

    test('backupUrlsFor excludes bad and cooled-down hosts and yields healthy mirrors', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      const primary =
          'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos';
      const pcdnBackup =
          'https://edge.pcdn.bilivideo.com/upgcxcode/1/2/video.m4s?os=pcdn';
      const healthyBackup =
          'https://upos-sz-mirrorhw.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos';

      cdn.recordHostFailure('upos-sz-mirrorcos.bilivideo.com');
      final selected = cdn.selectUrl([primary, pcdnBackup, healthyBackup]);
      final backups = cdn.backupUrlsFor(selected, maxCount: 4);

      expect(backups, isNotEmpty);
      expect(backups.first, healthyBackup);
      expect(
        backups.any((u) => u.contains('pcdn.bilivideo.com')),
        isFalse,
      );
      expect(
        backups.any((u) => u.contains('upos-sz-mirrorcos.bilivideo.com')),
        isFalse,
      );
    });
  });

  group('OhosCodecCapability', () {
    const channel = MethodChannel('com.piliplus.harmony/player');

    tearDown(() {
      OhosCodecCapability.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('preferCodecCode maps every VideoDecodeFormatType deterministically', () {
      expect(OhosCodecCapability.preferCodecCode(VideoDecodeFormatType.AVC), 1);
      expect(
        OhosCodecCapability.preferCodecCode(VideoDecodeFormatType.HEVC),
        2,
      );
      expect(OhosCodecCapability.preferCodecCode(VideoDecodeFormatType.AV1), 3);
      expect(
        OhosCodecCapability.preferCodecCode(VideoDecodeFormatType.DVH1),
        0,
      );
    });

    test('tierForHeight selects fhd60 up to 1080p and uhd4k60 above 1080p', () {
      expect(OhosCodecCapability.tierForHeight(null), OhosCodecTier.fhd60);
      expect(OhosCodecCapability.tierForHeight(1080), OhosCodecTier.fhd60);
      expect(OhosCodecCapability.tierForHeight(1081), OhosCodecTier.uhd4k60);
      expect(OhosCodecCapability.tierForHeight(2160), OhosCodecTier.uhd4k60);
    });

    test(
      'resolvePreferredCodecs handles non-OHOS, unprobed OHOS, HW HEVC, and 4K software AV1 demotion',
      () {
        const configured = <VideoDecodeFormatType>[
          VideoDecodeFormatType.AV1,
          VideoDecodeFormatType.HEVC,
        ];

        // Non-OHOS passes through unchanged.
        OhosCodecCapability.debugIsOhosOverride = false;
        expect(
          OhosCodecCapability.resolvePreferredCodecs(
            configured,
            isDefaultSetting: true,
            height: 2160,
          ),
          configured,
        );

        // OHOS with default setting before probe completes: safe [AVC, HEVC].
        OhosCodecCapability.debugIsOhosOverride = true;
        expect(
          OhosCodecCapability.resolvePreferredCodecs(
            configured,
            isDefaultSetting: true,
            height: 1080,
          ),
          const [VideoDecodeFormatType.AVC, VideoDecodeFormatType.HEVC],
        );

        // OHOS with HW HEVC + no HW AV1 promotes HEVC over AVC and omits AV1.
        OhosCodecCapability.setCachedForTest(
          OhosCodecTier.fhd60,
          const OhosCodecCapabilities(
            ready: true,
            avc: true,
            hevc: true,
            av1: true,
            avcHardware: true,
            hevcHardware: true,
            av1Hardware: false,
          ),
        );
        expect(
          OhosCodecCapability.resolvePreferredCodecs(
            configured,
            isDefaultSetting: true,
            height: 1080,
          ),
          const [VideoDecodeFormatType.HEVC, VideoDecodeFormatType.AVC],
        );

        // OHOS with explicit user config at 4K demotes software-only AV1 behind HW HEVC/AVC.
        OhosCodecCapability.setCachedForTest(
          OhosCodecTier.uhd4k60,
          const OhosCodecCapabilities(
            ready: true,
            avc: true,
            hevc: true,
            av1: true,
            avcHardware: true,
            hevcHardware: true,
            av1Hardware: false,
          ),
        );
        expect(
          OhosCodecCapability.resolvePreferredCodecs(
            configured,
            isDefaultSetting: false,
            height: 2160,
          ),
          const [
            VideoDecodeFormatType.HEVC,
            VideoDecodeFormatType.AVC,
            VideoDecodeFormatType.AV1,
          ],
        );

        // Same explicit user config at 1080p is respected unchanged.
        expect(
          OhosCodecCapability.resolvePreferredCodecs(
            configured,
            isDefaultSetting: false,
            height: 1080,
          ),
          configured,
        );

        // When HW AV1 is available on default setting, AV1 is included after HEVC/AVC.
        OhosCodecCapability.setCachedForTest(
          OhosCodecTier.fhd60,
          const OhosCodecCapabilities(
            ready: true,
            avc: true,
            hevc: true,
            av1: true,
            avcHardware: true,
            hevcHardware: true,
            av1Hardware: true,
          ),
        );
        expect(
          OhosCodecCapability.resolvePreferredCodecs(
            configured,
            isDefaultSetting: true,
            height: 1080,
          ),
          const [
            VideoDecodeFormatType.HEVC,
            VideoDecodeFormatType.AVC,
            VideoDecodeFormatType.AV1,
          ],
        );
      },
    );

    test('probeTier handles MissingPluginException and PlatformException safely', () async {
      OhosCodecCapability.debugIsOhosOverride = true;

      // No handler registered -> MissingPluginException -> returns null cleanly.
      final missingRes = await OhosCodecCapability.probeTier(
        OhosCodecTier.fhd60,
      );
      expect(missingRes, isNull);
      expect(OhosCodecCapability.cached(OhosCodecTier.fhd60), isNull);

      // PlatformException -> returns null cleanly.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) => Future<Object?>.error(
              PlatformException(code: 'UNAVAILABLE', message: 'no codec'),
            ),
          );
      final platformErrRes = await OhosCodecCapability.probeTier(
        OhosCodecTier.uhd4k60,
      );
      expect(platformErrRes, isNull);
      expect(OhosCodecCapability.cached(OhosCodecTier.uhd4k60), isNull);
    });

    test('probeTier caches ready capabilities and skips repeat channel invokes', () async {
      OhosCodecCapability.debugIsOhosOverride = true;
      var callCount = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            callCount++;
            expect(call.method, 'codecCapabilities');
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

      final first = await OhosCodecCapability.probeTier(OhosCodecTier.fhd60);
      final second = await OhosCodecCapability.probeTier(OhosCodecTier.fhd60);

      expect(callCount, 1);
      expect(first, isNotNull);
      expect(first!.ready, isTrue);
      expect(first.hevcHardware, isTrue);
      expect(identical(first, second), isTrue);
    });
  });

  group('VideoDecodeFormatType.fromString', () {
    test('maps known codec prefixes and falls back safely to AVC on unknown strings', () {
      expect(
        VideoDecodeFormatType.fromString('dvh1.05.06'),
        VideoDecodeFormatType.DVH1,
      );
      expect(
        VideoDecodeFormatType.fromString('av01.0.08M.08'),
        VideoDecodeFormatType.AV1,
      );
      expect(
        VideoDecodeFormatType.fromString('hev1.1.6.L150.90'),
        VideoDecodeFormatType.HEVC,
      );
      expect(
        VideoDecodeFormatType.fromString('hvc1.1.6.L120.90'),
        VideoDecodeFormatType.HEVC,
      );
      expect(
        VideoDecodeFormatType.fromString('avc1.640032'),
        VideoDecodeFormatType.AVC,
      );

      // Unknown / malformed / empty codecs must never throw StateError.
      expect(VideoDecodeFormatType.fromString(''), VideoDecodeFormatType.AVC);
      expect(
        VideoDecodeFormatType.fromString('vp09.00.10.08'),
        VideoDecodeFormatType.AVC,
      );
      expect(
        VideoDecodeFormatType.fromString('unknown-codec'),
        VideoDecodeFormatType.AVC,
      );
    });
  });

  group('VideoUtils safety', () {
    tearDown(() {
      VideoUtils.liveCdnUrl = null;
    });

    test(
      'findTargetVideo handles missing quality ID in videoList and missing supportFormats cleanly',
      () {
        final video64 = VideoItem(
          id: 64,
          codecs: 'avc1.640032',
          height: 720,
          quality: VideoQuality.high720,
        );
        final (
          targetQa,
          targetFmt,
          targetDecode,
          targetVideo,
        ) = VideoUtils.findTargetVideo(
          [video64],
          80, // Missing in videoList
          [120, 80, 64], // acceptQuality contains qualities absent from videoList
          const <FormatItem>[], // Empty supportFormats must not throw StateError
          const [VideoDecodeFormatType.HEVC, VideoDecodeFormatType.AVC],
        );

        expect(targetQa, 64);
        expect(targetFmt.quality, 64);
        expect(targetDecode, VideoDecodeFormatType.AVC);
        expect(identical(targetVideo, video64), isTrue);
      },
    );

    test(
      'findTargetVideo handles null and empty codecs without null-unwrap or StateError',
      () {
        final videoNullCodec = VideoItem(
          id: 80,
          codecs: null,
          height: 1080,
          quality: VideoQuality.high1080,
        );
        final fmtNullCodecs = FormatItem(quality: 80, codecs: null);

        final (
          targetQa1,
          targetFmt1,
          targetDecode1,
          targetVideo1,
        ) = VideoUtils.findTargetVideo(
          [videoNullCodec],
          80,
          const [80],
          [fmtNullCodecs],
          const <VideoDecodeFormatType>[],
        );

        expect(targetQa1, 80);
        expect(identical(targetFmt1, fmtNullCodecs), isTrue);
        expect(targetDecode1, VideoDecodeFormatType.AVC);
        expect(identical(targetVideo1, videoNullCodec), isTrue);

        // FormatItem with empty codecs falls back to VideoItem.codecs.
        final videoHevc = VideoItem(
          id: 80,
          codecs: 'hev1.1.6.L150.90',
          height: 1080,
          quality: VideoQuality.high1080,
        );
        final fmtEmptyCodecs = FormatItem(quality: 80, codecs: const <String>[]);
        final (
          targetQa2,
          _,
          targetDecode2,
          targetVideo2,
        ) = VideoUtils.findTargetVideo(
          [videoNullCodec, videoHevc],
          80,
          const [80],
          [fmtEmptyCodecs],
          const [VideoDecodeFormatType.HEVC, VideoDecodeFormatType.AVC],
        );

        expect(targetQa2, 80);
        expect(targetDecode2, VideoDecodeFormatType.HEVC);
        expect(identical(targetVideo2, videoHevc), isTrue);
      },
    );

    test(
      'getLiveCdnUrl uses urlInfo.host when liveCdnUrl is empty or null and overrides when non-empty',
      () {
        final codec = CodecItem(
          codecName: 'avc',
          currentQn: LiveQuality.origin,
          acceptQn: [LiveQuality.origin],
          baseUrl: '/live-bvc/123/stream.m3u8',
          urlInfo: [
            UrlInfo(
              host: 'https://d1--cn-gotcha01.bilivideo.com',
              extra: '?expires=999',
            ),
            UrlInfo(
              host: 'https://d1--cn-gotcha02.bilivideo.com',
              extra: '?expires=888',
            ),
          ],
        );

        VideoUtils.liveCdnUrl = '';
        expect(
          VideoUtils.getLiveCdnUrl(codec),
          'https://d1--cn-gotcha01.bilivideo.com/live-bvc/123/stream.m3u8?expires=999',
        );

        VideoUtils.liveCdnUrl = null;
        expect(
          VideoUtils.getLiveCdnUrl(codec, index: 1),
          'https://d1--cn-gotcha02.bilivideo.com/live-bvc/123/stream.m3u8?expires=888',
        );

        // Out-of-bounds index safely falls back to first urlInfo.
        expect(
          VideoUtils.getLiveCdnUrl(codec, index: 99),
          'https://d1--cn-gotcha01.bilivideo.com/live-bvc/123/stream.m3u8?expires=999',
        );

        VideoUtils.liveCdnUrl = 'https://custom-live.bilivideo.com';
        expect(
          VideoUtils.getLiveCdnUrl(codec),
          'https://custom-live.bilivideo.com/live-bvc/123/stream.m3u8?expires=999',
        );
      },
    );
  });
}
