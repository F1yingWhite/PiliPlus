import 'dart:typed_data';

import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/player_unite_grpc.dart';
import 'package:PiliPlus/bili_stream/proto_wire.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _buildMockPlayViewUniteReply({
  int aid = 170001,
  int cid = 279786,
  int bizType = 1,
  int isDrm = 0,
  int historySec = 42,
}) {
  final dashVideo = BiliProtoWriter()
      .text(
        1,
        'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/10/20/video_1080p.m4s?os=upos',
      )
      .text(
        2,
        'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/10/20/video_1080p.m4s?os=upos',
      )
      .number(3, 2500000)
      .number(4, 7) // AVC
      .text(9, '30.000')
      .number(10, 1920)
      .number(11, 1080)
      .result();

  final streamMeta = BiliProtoWriter()
      .number(1, 80)
      .text(2, 'hdflv2')
      .text(3, '高清 1080P')
      .text(11, '1080P 高清')
      .text(12, '1080P')
      .result();

  final stream = BiliProtoWriter()
      .message(1, streamMeta)
      .message(2, dashVideo)
      .result();

  final deniedVipMeta = BiliProtoWriter()
      .number(1, 120)
      .text(2, 'hdflv2')
      .text(3, '超清 4K')
      .number(4, 1)
      .text(11, '4K 超清')
      .text(12, '4K')
      .result();
  final deniedVipStream = BiliProtoWriter().message(1, deniedVipMeta).result();

  final dashAudio = BiliProtoWriter()
      .number(1, 30280)
      .text(
        2,
        'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/10/20/audio.m4s?os=upos',
      )
      .number(4, 192000)
      .text(6, 'mp4a.40.2')
      .result();

  final vod = BiliProtoWriter()
      .number(1, 80)
      .text(2, 'hdflv2')
      .number(3, 180000)
      .number(4, 7)
      .message(5, deniedVipStream)
      .message(5, stream)
      .message(6, dashAudio)
      .result();

  final arc = BiliProtoWriter()
      .number(1, bizType)
      .number(2, aid)
      .number(3, cid)
      .number(4, isDrm)
      .result();

  final historyCurrent = BiliProtoWriter()
      .number(1, historySec)
      .number(2, cid)
      .number(5, aid)
      .result();

  final history = BiliProtoWriter().message(1, historyCurrent).result();

  return BiliProtoWriter()
      .message(1, vod)
      .message(6, arc)
      .message(8, history)
      .result();
}

void main() {
  group('PlayerUniteGrpc protobuf codec', () {
    test(
      'builds valid PlayViewUniteReq and decodes UGC reply to PlayUrlModel',
      () {
        final reqBytes = PlayerUniteGrpc.buildRequest(
          aid: 170001,
          bvid: 'BV17x411w7KC',
          cid: 279786,
          quality: 120,
          videoType: VideoType.ugc,
          voiceBalance: true,
        );
        final reqMsg = BiliProtoMessage(reqBytes);
        expect(reqMsg.text(5), 'BV17x411w7KC');
        expect(reqMsg.message(1).number(1), 170001);
        expect(reqMsg.message(1).number(2), 279786);
        expect(reqMsg.message(1).number(5), 4048);
        expect(reqMsg.message(1).number(7), 2);
        expect(reqMsg.message(1).number(10), 1);

        final replyBytes = _buildMockPlayViewUniteReply();
        final decoded = PlayerUniteGrpc.decodeReply(
          replyBytes,
          expectedAid: 170001,
          expectedCid: 279786,
          videoType: VideoType.ugc,
        );
        expect(decoded.model.quality, 80);
        expect(decoded.model.timeLength, 180000);
        expect(decoded.model.lastPlayTime, 42000);
        expect(decoded.model.dash?.video?.length, 1);
        expect(decoded.model.dash?.video?.first.codecid, 7);
        expect(decoded.model.dash?.audio?.length, 1);
        expect(decoded.emittedUrls.length, 3);
        expect(decoded.model.acceptQuality, [80]);
        expect(
          decoded.model.supportFormats!.every(
            (f) => f.codecs?.isNotEmpty == true,
          ),
          isTrue,
        );

        final (
          targetQa,
          targetFmt,
          targetDecode,
          targetVideo,
        ) = VideoUtils.findTargetVideo(
          decoded.model.dash!.video!,
          120,
          decoded.model.acceptQuality,
          decoded.model.supportFormats!,
          const [VideoDecodeFormatType.HEVC, VideoDecodeFormatType.AVC],
        );
        expect(targetQa, 80);
        expect(targetFmt.codecs, isNotEmpty);
        expect(targetDecode, VideoDecodeFormatType.AVC);
        expect(targetVideo.id, 80);
      },
    );

    test('rejects DRM-flagged PlayViewUnite replies for safe fallback', () {
      final replyBytes = _buildMockPlayViewUniteReply(isDrm: 1);
      expect(
        () => PlayerUniteGrpc.decodeReply(
          replyBytes,
          expectedAid: 170001,
          expectedCid: 279786,
          videoType: VideoType.ugc,
        ),
        throwsFormatException,
      );
    });

    test('rejects aid/cid mismatch replies', () {
      final replyBytes = _buildMockPlayViewUniteReply(aid: 999, cid: 888);
      expect(
        () => PlayerUniteGrpc.decodeReply(
          replyBytes,
          expectedAid: 170001,
          expectedCid: 279786,
          videoType: VideoType.ugc,
        ),
        throwsFormatException,
      );
    });
  });

  group('CdnAccelerator routing & failover', () {
    test('intercepts PCDN/MCDN/302 hosts and promotes healthy official mirror', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      const pcdn =
          'https://xy112x53x210x11xy.mcdn.bilivideo.cn:4483/upgcxcode/1/2/video.m4s?os=mcdn';
      const redirect302 =
          'https://upos-sz-302ppio.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos';
      const healthy =
          'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos';

      final selected = cdn.selectUrl([pcdn, redirect302, healthy]);
      expect(selected, healthy);
    });

    test('rewrites pure-PCDN upgcxcode URL to healthy UPOS mirror pool', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      const pcdn =
          'https://xy112x53x210x11xy.mcdn.bilivideo.cn:4483/upgcxcode/1/2/video.m4s?os=mcdn';

      final selected = cdn.selectUrl([pcdn]);
      final host = Uri.parse(selected).host;
      expect(CdnAccelerator.candidatePool.contains(host), isTrue);
      expect(selected.contains('/upgcxcode/1/2/video.m4s?os=mcdn'), isTrue);
    });

    test('never rewrites /v1/resource/upgcxcode mcdn paths onto UPOS hosts', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      const mcdnV1 =
          'https://xy223x247x68x187xy.mcdn.bilivideo.cn:8082/v1/resource/upgcxcode/86/97/279786/audio.m4s?os=cosbv';
      const trueUpos =
          'https://upos-sz-mirrorhwb.bilivideo.com/upgcxcode/86/97/279786/audio.m4s?os=hwbbv';

      final selectedWithBackup = cdn.selectUrl([
        mcdnV1,
        trueUpos,
      ], defaultCDNService: CDNService.ali);
      expect(
        Uri.parse(selectedWithBackup).path,
        '/upgcxcode/86/97/279786/audio.m4s',
      );
      expect(
        Uri.parse(selectedWithBackup).host,
        'upos-sz-mirrorali.bilivideo.com',
      );

      final selectedOnlyV1 = cdn.selectUrl([
        mcdnV1,
      ], defaultCDNService: CDNService.ali);
      expect(Uri.parse(selectedOnlyV1).host, CdnAccelerator.defaultProxyHost);
    });

    test('preserves Akamai hdnts URL without rewriting host', () {
      final cdn = CdnAccelerator(enableBackgroundProbe: false);
      const akamai =
          'https://upos-hz-mirrorakam.akamaized.net/upgcxcode/1/2/video.m4s?hdnts=abc123';
      const mirror =
          'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos';

      final selected = cdn.selectUrl([
        mirror,
        akamai,
      ], defaultCDNService: CDNService.akamai);
      expect(selected, akamai);
    });

    test('failover marks dead host unhealthy and switches to next UPOS mirror', () {
      var now = DateTime(2026, 12, 28, 9, 0);
      final cdn = CdnAccelerator(
        clock: () => now,
        enableBackgroundProbe: false,
      );
      const url1 =
          'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/1/2/video.m4s?os=upos';

      final selected = cdn.selectUrl([url1], defaultCDNService: CDNService.ali);
      expect(Uri.parse(selected).host, 'upos-sz-mirrorali.bilivideo.com');

      // Simulate playback failure on ali -> must switch to another healthy mirror.
      final next = cdn.nextFailoverUrl(selected);
      expect(next, isNotNull);
      expect(Uri.parse(next!).host, isNot('upos-sz-mirrorali.bilivideo.com'));
      expect(cdn.isHostInCooldown('upos-sz-mirrorali.bilivideo.com'), isTrue);

      // Even if user preferred ali, cooldown bypasses it until 60 minutes elapse.
      final secondSelect = cdn.selectUrl([
        url1,
      ], defaultCDNService: CDNService.ali);
      expect(
        Uri.parse(secondSelect).host,
        isNot('upos-sz-mirrorali.bilivideo.com'),
      );

      // After 61 minutes cooldown expires.
      now = now.add(const Duration(minutes: 61));
      expect(cdn.isHostInCooldown('upos-sz-mirrorali.bilivideo.com'), isFalse);
    });
  });
}
