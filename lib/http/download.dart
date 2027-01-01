import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:collection/collection.dart';

abstract final class DownloadHttp {
  static const String referer = "https://www.bilibili.com/";
  static const String userAgent = "Bilibili Freedoooooom/MarkII";

  static List<String> _collectBackupUrls(
    String selectedUrl,
    Iterable<String> rawPlayUrls,
  ) {
    if (selectedUrl.isEmpty) return const <String>[];
    final seen = <String>{selectedUrl};
    final result = <String>[];
    void addCandidate(String url) {
      if (url.isEmpty || !seen.add(url)) return;
      result.add(url);
    }

    for (final url in BiliStreamEngine.backupUrlsFor(selectedUrl)) {
      addCandidate(url);
    }
    for (final url in rawPlayUrls) {
      if (url.isEmpty) continue;
      final uri = Uri.tryParse(url);
      if (uri != null && CdnAccelerator.isBadHostOrUrl(uri)) continue;
      addCandidate(url);
    }
    if (result.isEmpty) {
      for (final url in rawPlayUrls) {
        addCandidate(url);
      }
    }
    return result;
  }

  static Future<BiliDownloadMediaInfo> getVideoUrl({
    required BiliDownloadEntryInfo entry,
    SourceInfo? source,
    PageInfo? pageData,
    EpInfo? ep,
  }) async {
    final isLogin = Accounts.get(AccountType.video).isLogin;
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      seasonId: entry.seasonId,
      epid: ep?.episodeId,
      qn: entry.preferedVideoQuality,
      tryLook: !isLogin && Pref.p1080,
      videoType: switch (ep?.from) {
        'pugv' => VideoType.pugv,
        != null when isLogin => VideoType.pgc,
        _ => VideoType.ugc,
      },
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      final dash = response.dash;

      // segments
      if (ep != null) entry.segments = response.clipInfoList;
      // volume
      entry.volume = response.volume;

      if (dash != null) {
        final dashVideo = dash.video;
        final supportFormats = response.supportFormats;
        if (dashVideo == null ||
            dashVideo.isEmpty ||
            supportFormats == null ||
            supportFormats.isEmpty) {
          throw DownloadStatus.failPlayUrl;
        }
        final (
          int targetQuality,
          FormatItem targetFormat,
          VideoDecodeFormatType targetDecode,
          VideoItem videoDash,
        ) = VideoUtils.findTargetVideo(
          dashVideo,
          entry.preferedVideoQuality,
          response.acceptQuality,
          supportFormats,
          Pref.preferCodecs,
        );
        final videoUrl = VideoUtils.getCdnUrl(videoDash.playUrls);

        entry
          ..mediaType = 2
          ..typeTag = targetQuality.toString()
          ..videoQuality = targetQuality
          ..preferedVideoQuality = targetQuality
          ..qualityPithyDescription =
              targetFormat.displayDesc ??
              VideoQuality.fromCode(targetQuality).shortDesc;

        Type2File? audioFile;
        final List<AudioItem>? audioList = dash.audio;
        if (audioList != null && audioList.isNotEmpty) {
          final preferAudioQa =
              entry.preferedAudioQuality ?? Pref.defaultAudioQa;
          final audioDash = VideoUtils.findTargetAudio(
            audioList,
            preferAudioQa,
          );

          final audioUrl = VideoUtils.getCdnUrl(
            audioDash.playUrls,
            isAudio: true,
          );
          if (audioUrl.isNotEmpty) {
            final audioBackupUrls = _collectBackupUrls(
              audioUrl,
              audioDash.playUrls,
            );
            entry
              ..preferedAudioQuality = audioDash.id
              ..audioQuality = audioDash.id
              ..audioQualityPithyDescription = audioDash.quality;

            audioFile = Type2File(
              id: audioDash.id,
              baseUrl: audioUrl,
              backupUrl: audioBackupUrls.isNotEmpty ? audioBackupUrls : null,
              bandwidth: audioDash.bandWidth ?? 0,
              codecid: audioDash.codecid ?? 0,
              size: 0,
              md5: '',
              noRexcode: false,
              frameRate: audioDash.frameRate ?? '',
              width: audioDash.width ?? 1,
              height: audioDash.height ?? 1,
              dashDrmType: 0,
            );
            entry.hasDashAudio = true;
          }
        }

        final Type2File videoFile;
        if (entry.audioOnly) {
          if (audioFile != null) {
            videoFile = audioFile;
            audioFile = null;
          } else {
            throw DownloadStatus.noAudioFile;
          }
        } else {
          if (videoUrl.isEmpty) {
            throw DownloadStatus.failPlayUrl;
          }
          final videoBackupUrls = _collectBackupUrls(
            videoUrl,
            videoDash.playUrls,
          );
          videoFile = Type2File(
            id: videoDash.id,
            baseUrl: videoUrl,
            backupUrl: videoBackupUrls.isNotEmpty ? videoBackupUrls : null,
            bandwidth: videoDash.bandWidth ?? 0,
            codecid: videoDash.codecid ?? 0,
            size: 0,
            md5: '',
            noRexcode: false,
            frameRate: videoDash.frameRate ?? '',
            width: videoDash.width ?? 1,
            height: videoDash.height ?? 1,
            dashDrmType: 0,
          );
        }

        return Type2(
          duration:
              dash.duration ??
              ((response.timeLength ?? entry.totalTimeMilli) ~/ 1000),
          video: [videoFile],
          audio: audioFile != null ? [audioFile] : null,
          referer: referer,
          userAgent: userAgent,
        );
      } else {
        if (entry.audioOnly) {
          throw DownloadStatus.noAudioFile;
        }
        final durl = response.durl;
        if (durl == null || durl.isEmpty) {
          throw DownloadStatus.failPlayUrl;
        }
        final first = durl.first;
        final durlUrl = VideoUtils.getCdnUrl(first.playUrls);
        if (durlUrl.isEmpty) {
          throw DownloadStatus.failPlayUrl;
        }
        final durlBackupUrls = _collectBackupUrls(durlUrl, first.playUrls);
        final List<Type1Segment> segmentList = [
          Type1Segment(
            backupUrls: durlBackupUrls,
            bytes: first.size ?? 0,
            duration: first.length ?? 0,
            md5: '',
            metaUrl: '',
            order: first.order ?? 0,
            url: durlUrl,
          ),
        ];
        final FormatItem? formatItem = response.supportFormats
            ?.firstWhereOrNull((e) => e.quality == response.quality);
        final String description =
            formatItem?.displayDesc ?? VideoQuality.clear480.shortDesc;
        final int targetVideoQa =
            formatItem?.quality ?? VideoQuality.clear480.code;

        entry
          ..mediaType = 1
          ..typeTag = targetVideoQa.toString()
          ..videoQuality = targetVideoQa
          ..preferedVideoQuality = targetVideoQa
          ..qualityPithyDescription = description;

        final List<Type1PlayerCodecConfig> playerCodecConfigList = [
          Type1PlayerCodecConfig(
            player: "IJK_PLAYER",
            useIjkMediaCodec: false,
          ),
          Type1PlayerCodecConfig(
            player: "ANDROID_PLAYER",
            useIjkMediaCodec: false,
          ),
        ];

        return Type1(
          from: pageData?.from ?? ep?.from,
          quality: entry.preferedVideoQuality,
          typeTag: entry.typeTag,
          description: description,
          playerCodecConfigList: playerCodecConfigList,
          segmentList: segmentList,
          parseTimestampMilli: 0,
          availablePeriodMilli: 0,
          isDownloaded: false,
          isResolved: true,
          timeLength: 0,
          marlinToken: '',
          videoCodecId: 0,
          videoProject: true,
          format: response.format ?? '',
          playerError: 0,
          needVip: false,
          needLogin: false,
          intact: false,
          referer: referer,
          userAgent: userAgent,
        );
      }
    } else {
      final err = res.toString();
      throw err.isNotEmpty ? err : DownloadStatus.failPlayUrl;
    }
  }
}
