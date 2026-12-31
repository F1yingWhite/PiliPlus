import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/ohos_codec_capability.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

(String userAgent, String? referer) playerHeaders(bool grpc) {
  if (grpc) return const (Constants.userAgentApp, null);
  return const (BrowserUa.pc, HttpString.baseUrl);
}

abstract final class VideoUtils {
  static CDNService cdnService = Pref.defaultCDNService;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) {
    return BiliStreamEngine.selectCdnUrl(
      urls,
      defaultCDNService: defaultCDNService ?? cdnService,
      isAudio: isAudio,
      disableAudioCDN: disableAudioCDN,
    );
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    if (e.urlInfo.isEmpty) return '';
    final urlInfo = e.urlInfo.getOrFirst(index);
    final host = (liveCdnUrl != null && liveCdnUrl!.isNotEmpty)
        ? liveCdnUrl!
        : urlInfo.host;
    return host + e.baseUrl + urlInfo.extra;
  }

  static VideoDecodeFormatType selectCodec(
    Iterable<String> codecs,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    if (codecs.isEmpty) {
      return preferCodecs.isNotEmpty
          ? preferCodecs.first
          : VideoDecodeFormatType.AVC;
    }
    if (preferCodecs.isNotEmpty) {
      int bestIndex = preferCodecs.length;
      for (final e in codecs) {
        for (int i = 0; i < bestIndex; i++) {
          if (preferCodecs[i].codes.any(e.startsWith)) {
            bestIndex = i;
            if (bestIndex == 0) {
              return preferCodecs[0];
            }
            break;
          }
        }
      }
      if (bestIndex < preferCodecs.length) {
        return preferCodecs[bestIndex];
      }
    }
    return VideoDecodeFormatType.fromString(codecs.first);
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    final highestVideoQa = videoList.first.id;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      final availableIds = videoList.map((e) => e.id).toSet();
      final validAccept = acceptQuality
          .where(availableIds.contains)
          .toList(growable: false);
      if (validAccept.isNotEmpty) {
        return validAccept.findTargetMedia((e) => e, preferQuality);
      }
    }

    return videoList.findTargetMedia((e) => e.id, preferQuality).id;
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetQaVideoList = videoList
        .where((e) => e.id == targetQuality)
        .toList();
    final candidates = targetQaVideoList.isNotEmpty
        ? targetQaVideoList
        : <VideoItem>[videoList.first];

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => supportFormats.isNotEmpty
          ? supportFormats.first
          : FormatItem(quality: candidates.first.id),
    );

    final candidateHeight = candidates
        .map((e) => e.height)
        .whereType<int>()
        .fold<int?>(null, (acc, h) => acc == null || h > acc ? h : acc);

    final effectivePreferCodecs = PlatformUtils.isOhos
        ? OhosCodecCapability.resolvePreferredCodecs(
            preferCodecs,
            isDefaultSetting: OhosCodecCapability.isDefaultPreferCodecsSetting(
              preferCodecs,
            ),
            height: candidateHeight ?? (targetQuality >= 120 ? 2160 : null),
          )
        : preferCodecs;

    final candidateCodecs = candidates
        .map((e) => e.codecs)
        .whereType<String>()
        .where((c) => c.isNotEmpty)
        .toList(growable: false);
    final formatCodecs = targetFormat.codecs;
    final availableCodecs = candidateCodecs.isNotEmpty
        ? candidateCodecs
        : (formatCodecs != null && formatCodecs.isNotEmpty
              ? formatCodecs
              : const <String>[]);

    var targetDecode = availableCodecs.isNotEmpty
        ? VideoUtils.selectCodec(availableCodecs, effectivePreferCodecs)
        : (effectivePreferCodecs.isNotEmpty
              ? effectivePreferCodecs.first
              : VideoDecodeFormatType.AVC);

    var fellBack = false;
    final targetVideo = candidates.firstWhere(
      (e) => targetDecode.codes.any((c) => e.codecs?.startsWith(c) ?? false),
      orElse: () {
        fellBack = true;
        return candidates.first;
      },
    );
    if (fellBack) {
      final fallbackCodec = targetVideo.codecs;
      if (fallbackCodec != null && fallbackCodec.isNotEmpty) {
        targetDecode = VideoDecodeFormatType.fromString(fallbackCodec);
      }
    }

    return (targetVideo.id, targetFormat, targetDecode, targetVideo);
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id).rank,
      preferredRank,
    );
  }
}
