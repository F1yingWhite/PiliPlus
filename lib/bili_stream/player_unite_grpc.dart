import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/bili_stream/ohos_codec_capability.dart';
import 'package:PiliPlus/bili_stream/proto_wire.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

/// App gRPC `PlayViewUnite` stream fetcher ported from BiliHarmony's
/// `PlayerUniteProto` / `PlayerUniteApi`.
///
/// Uses Bilibili's official mobile App gRPC endpoint
/// (`/bilibili.app.playerunite.v1.Player/PlayViewUnite`) with `Accounts.video`,
/// avoiding Web WBI risk-control rejections while falling back transparently to
/// upstream Web WBI playurl whenever unsupported or denied.
abstract final class PlayerUniteGrpc {
  static const String method =
      '/bilibili.app.playerunite.v1.Player/PlayViewUnite';

  /// Official App media User-Agent for PlayerUnite CDN URLs (no Web Referer).
  static const String mediaUserAgent = 'Bilibili Freedoooooom/MarkII';

  static Uint8List buildRequest({
    required int aid,
    required String bvid,
    required int cid,
    required int quality,
    required VideoType videoType,
    int epId = 0,
    int preferCodec = 0,
    bool voiceBalance = false,
  }) {
    final vod = BiliProtoWriter()
        .number(1, aid)
        .number(2, cid)
        .number(3, quality)
        .number(4, 0, omitZero: false)
        .number(5, 4048)
        .number(6, 0, omitZero: false)
        .number(7, 2) // force_host = 2 (HTTPS)
        .number(8, 1) // fourk = 1
        .number(9, preferCodec)
        .number(10, voiceBalance ? 1 : 0)
        .number(12, 0);

    final spmid = switch (videoType) {
      VideoType.ugc => 'main.ugc-video-detail.0.0',
      VideoType.pgc => 'pgc.pgc-video-detail.0.0',
      VideoType.pugv => 'pugv.pugv-video-detail.0.0',
    };

    final req = BiliProtoWriter()
        .message(1, vod.result())
        .text(2, spmid)
        .text(5, bvid);

    void addExtra(String key, String value) {
      req.message(4, BiliProtoWriter().text(1, key).text(2, value).result());
    }

    if (videoType == VideoType.pgc && epId > 0) {
      addExtra('ep_id', epId.toString());
      addExtra('is_need_view_info', 'true');
      addExtra('security_level', 'LEVEL_UNKNOWN');
    } else if (videoType == VideoType.pugv) {
      addExtra('biz_type', '3');
      if (epId > 0) addExtra('ep_id', epId.toString());
      addExtra('security_level', 'LEVEL_UNKNOWN');
    }

    return req.result();
  }

  /// Decodes a raw `PlayViewUniteReply` protobuf payload into a [PlayUrlModel]
  /// plus the set of raw stream URLs emitted by App gRPC.
  static ({PlayUrlModel model, List<String> emittedUrls}) decodeReply(
    Uint8List bytes, {
    required int expectedAid,
    required int expectedCid,
    required VideoType videoType,
    int expectedEpId = 0,
  }) {
    final reply = BiliProtoMessage(bytes);
    final arc = reply.message(6);
    final vod = reply.message(1);

    final aid = arc.number(2);
    final cid = arc.number(3);
    if (aid <= 0 ||
        cid <= 0 ||
        (expectedAid > 0 && aid != expectedAid) ||
        (expectedCid > 0 && cid != expectedCid)) {
      throw FormatException(
        _extractDenial(reply) ?? 'PlayViewUnite identity mismatch',
      );
    }

    // arc.is_drm != 0 -> fallback to Web or official client.
    if (arc.number(4) != 0) {
      throw const FormatException('PlayViewUnite content requires DRM');
    }

    final expectedBizType = switch (videoType) {
      VideoType.ugc => 1,
      VideoType.pgc => 2,
      VideoType.pugv => 3,
    };
    final bizType = arc.number(1);
    if (bizType != 0 && bizType != expectedBizType) {
      throw FormatException(
        'PlayViewUnite biz_type mismatch ($bizType != $expectedBizType)',
      );
    }

    if (videoType == VideoType.pgc && expectedEpId > 0) {
      final pgc = _extractPgc(reply);
      final business = pgc.message(3);
      if (business.number(12) != 0 || business.number(14) != 0) {
        throw const FormatException('PlayViewUnite PGC DRM/protected stream');
      }
    }

    final rawFormats = <Map<String, dynamic>>[];
    final codecsByQuality = <int, List<String>>{};
    final seenFormats = <int>{};
    final videos = <Map<String, dynamic>>[];
    final emittedUrls = <String>[];
    var segments = <Map<String, dynamic>>[];
    var segmentQuality = 0;

    for (final stream in vod.messages(5)) {
      final meta = stream.message(1);
      final qn = meta.number(1);
      if (qn <= 0) continue;

      final desc = meta.text(3);
      final newDesc = meta.text(11).isNotEmpty ? meta.text(11) : desc;
      final displayDesc = meta.text(12).isNotEmpty ? meta.text(12) : desc;

      if (seenFormats.add(qn)) {
        rawFormats.add({
          'quality': qn,
          'format': meta.text(2),
          'description': desc,
          'new_description': newDesc,
          'display_desc': displayDesc,
        });
      }

      // Skip streams explicitly denied for current account (e.g. need_vip / need_login).
      if (meta.number(4) != 0) continue;

      final tracks = stream.has(2)
          ? <BiliProtoMessage>[stream.message(2)]
          : stream.message(4).messages(1);

      for (final track in tracks) {
        // Encrypted widevine/fairplay track -> skip.
        if (track.text(12).isNotEmpty || track.text(13).isNotEmpty) continue;
        final item = _decodeDashVideo(track, qn, emittedUrls);
        if (item != null) {
          videos.add(item);
          final list = codecsByQuality.putIfAbsent(qn, () => <String>[]);
          final codecStr = item['codecs'] as String;
          if (!list.contains(codecStr)) {
            list.add(codecStr);
          }
        }
      }

      final parts = stream.message(3).messages(1);
      if (parts.length == 1 && qn > segmentQuality) {
        final url = parts.first.text(4);
        if (url.isNotEmpty) {
          final backups = parts.first.texts(5);
          emittedUrls
            ..add(url)
            ..addAll(backups);
          segments = [
            {
              'order': 1,
              'length': parts.first.number(2),
              'size': parts.first.number(3),
              'url': url,
              'backup_url': backups,
            },
          ];
          segmentQuality = qn;
        }
      }
    }

    final audios = <Map<String, dynamic>>[];
    for (final audio in vod.messages(6)) {
      final item = _decodeDashAudio(audio, emittedUrls);
      if (item != null) audios.add(item);
    }

    Map<String, dynamic>? dolbyJson;
    if (vod.has(7)) {
      final dolby = vod.message(7);
      final dolbyAudios = <Map<String, dynamic>>[];
      for (final audio in dolby.messages(2)) {
        final item = _decodeDashAudio(audio, emittedUrls);
        if (item != null) dolbyAudios.add(item);
      }
      if (dolbyAudios.isNotEmpty) {
        dolbyJson = {'type': dolby.number(1), 'audio': dolbyAudios};
      }
    }

    Map<String, dynamic>? flacJson;
    if (vod.has(9)) {
      final lossless = vod.message(9);
      if (lossless.has(2)) {
        final item = _decodeDashAudio(lossless.message(2), emittedUrls);
        if (item != null) flacJson = {'display': true, 'audio': item};
      }
    }

    if (videos.isEmpty && segments.isEmpty) {
      throw FormatException(
        _extractDenial(reply) ?? 'PlayViewUnite returned no playable tracks',
      );
    }

    // Sort video tracks descending by quality id to match Web playurl ordering.
    videos.sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));

    // Sort raw formats descending by quality BEFORE building support_formats,
    // accept_quality, and accept_description so indices stay 100% aligned.
    rawFormats.sort(
      (a, b) => (b['quality'] as int).compareTo(a['quality'] as int),
    );

    // Populate non-null `codecs` on every FormatItem and only emit playable
    // formats into `support_formats` when DASH videos are present, eliminating
    // false `missingVideoQualityBelowHighest` extra round-trips on normal opens.
    final formats = <Map<String, dynamic>>[];
    final acceptQuality = <int>[];
    final acceptDesc = <String>[];
    for (final fmt in rawFormats) {
      final qn = fmt['quality'] as int;
      final qnCodecs = codecsByQuality[qn];
      final hasTrack = qnCodecs != null && qnCodecs.isNotEmpty;
      if (videos.isNotEmpty && !hasTrack) continue;
      fmt['codecs'] = hasTrack ? qnCodecs : <String>['avc1.640032'];
      formats.add(fmt);
      if (hasTrack || (videos.isEmpty && qn == segmentQuality)) {
        acceptQuality.add(qn);
        acceptDesc.add((fmt['new_description'] as String?) ?? '');
      }
    }

    final vodQuality = vod.number(1);
    final vodTimelength = vod.number(3);
    final vodCodecId = vod.number(4);
    final data = <String, dynamic>{
      'quality':
          vodQuality > 0 &&
              (acceptQuality.isEmpty || acceptQuality.contains(vodQuality))
          ? vodQuality
          : (videos.isNotEmpty ? videos.first['id'] : segmentQuality),
      'format': vod.text(2),
      'timelength': vodTimelength > 0 ? vodTimelength : null,
      'video_codecid': vodCodecId > 0 ? vodCodecId : null,
      'accept_quality': acceptQuality,
      'accept_description': acceptDesc,
      'support_formats': formats,
    };

    if (videos.isNotEmpty) {
      final durationSec = vodTimelength > 0 ? (vodTimelength / 1000).ceil() : 0;
      data['dash'] = {
        'duration': durationSec,
        'video': videos,
        if (audios.isNotEmpty) 'audio': audios,
        'dolby': ?dolbyJson,
        'flac': ?flacJson,
      };
    } else if (segments.isNotEmpty) {
      data['durl'] = segments;
      data['quality'] = segmentQuality;
    }

    // playershared.HistoryInfo.current_video: progress is in seconds -> ms.
    final current = reply.message(8).message(1);
    final lastAid = current.number(5);
    if (lastAid == 0 || lastAid == aid) {
      final progressSec = current.number(1);
      if (progressSec > 0) {
        data['last_play_time'] = progressSec * 1000;
      }
      final lastCid = current.number(2);
      if (lastCid > 0) {
        data['last_play_cid'] = lastCid;
      }
    }

    final model = PlayUrlModel.fromJson(data);
    return (model: model, emittedUrls: emittedUrls);
  }

  static Map<String, dynamic>? _decodeDashVideo(
    BiliProtoMessage track,
    int quality,
    List<String> emittedUrls,
  ) {
    final baseUrl = track.text(1);
    if (baseUrl.isEmpty) return null;
    final codecId = track.number(4);
    final codecs = switch (codecId) {
      7 => 'avc1.640032',
      12 => 'hev1.1.6.L150.90',
      13 => 'av01.0.08M.08',
      _ => '',
    };
    if (codecs.isEmpty) return null;
    final backupUrls = track.texts(2);
    emittedUrls
      ..add(baseUrl)
      ..addAll(backupUrls);
    return {
      'id': quality,
      'base_url': baseUrl,
      'backup_url': backupUrls,
      'bandwidth': track.number(3),
      'codecid': codecId,
      'codecs': codecs,
      'mime_type': 'video/mp4',
      'frame_rate': track.text(9),
      'width': track.number(10),
      'height': track.number(11),
    };
  }

  static Map<String, dynamic>? _decodeDashAudio(
    BiliProtoMessage audio,
    List<String> emittedUrls,
  ) {
    if (audio.text(9).isNotEmpty || audio.text(10).isNotEmpty) return null;
    final baseUrl = audio.text(2);
    if (baseUrl.isEmpty) return null;
    final backupUrls = audio.texts(3);
    emittedUrls
      ..add(baseUrl)
      ..addAll(backupUrls);
    final rawCodecs = audio.text(6);
    return {
      'id': audio.number(1),
      'base_url': baseUrl,
      'backup_url': backupUrls,
      'bandwidth': audio.number(4),
      'mime_type': 'audio/mp4',
      'codecs': rawCodecs.isNotEmpty ? rawCodecs : 'mp4a.40.2',
    };
  }

  static BiliProtoMessage _extractPgc(BiliProtoMessage reply) {
    final supplement = reply.message(5);
    if (supplement.text(1) ==
        'type.googleapis.com/bilibili.app.playerunite.pgcanymodel.PGCAnyModel') {
      return supplement.message(2);
    }
    return BiliProtoMessage.empty;
  }

  static String? _extractDenial(BiliProtoMessage reply) {
    for (final entry in reply.message(9).messages(1)) {
      final dialog = entry.message(2);
      final title = dialog.message(3).text(1);
      if (title.isNotEmpty) return title;
      final sub = dialog.message(4).text(1);
      if (sub.isNotEmpty) return sub;
    }
    final pgcView = _extractPgc(reply).message(5);
    final msg = pgcView.message(1).text(2);
    if (msg.isNotEmpty) return msg;
    final title = pgcView.message(1).message(6).text(1);
    return title.isNotEmpty ? title : null;
  }

  /// Sends a `PlayViewUnite` gRPC request via PiliPlus's existing Dio + AccountManager
  /// pipeline (`Accounts.video`), returning `null` if it should fall back to Web WBI.
  static Future<({PlayUrlModel model, List<String> emittedUrls})?> fetch({
    int? avid,
    String? bvid,
    required int cid,
    required int qn,
    dynamic epid,
    required VideoType videoType,
    bool voiceBalance = false,
  }) async {
    final resolvedBvid = (bvid ?? '').trim();
    final resolvedAid =
        avid ??
        (resolvedBvid.isNotEmpty ? IdUtils.tryBv2av(resolvedBvid) ?? 0 : 0);
    final resolvedEpId = switch (epid) {
      final int v => v,
      final String s => int.tryParse(s) ?? 0,
      _ => 0,
    };

    if (cid <= 0 || (resolvedAid <= 0 && resolvedBvid.isEmpty)) {
      return null;
    }

    try {
      final resolvedQuality = qn > 0 ? qn : 120;
      var preferCodec = 0;
      try {
        final configured = Pref.preferCodecs;
        final resolvedCodecs = OhosCodecCapability.resolvePreferredCodecs(
          configured,
          isDefaultSetting: OhosCodecCapability.isDefaultPreferCodecsSetting(
            configured,
          ),
          height: resolvedQuality >= 120 ? 2160 : null,
        );
        if (resolvedCodecs.isNotEmpty) {
          preferCodec = OhosCodecCapability.preferCodecCode(
            resolvedCodecs.first,
          );
        }
      } catch (_) {}

      final payload = buildRequest(
        aid: resolvedAid,
        bvid: resolvedBvid,
        cid: cid,
        quality: resolvedQuality,
        videoType: videoType,
        epId: resolvedEpId,
        preferCodec: preferCodec,
        voiceBalance: voiceBalance,
      );

      final cancelToken = CancelToken();
      final response = await Request.http11Dio
          .post<Uint8List>(
            HttpString.appBaseUrl + method,
            data: GrpcReq.compressProtobuf(payload),
            cancelToken: cancelToken,
            options: Options(
              contentType: 'application/grpc',
              responseType: ResponseType.bytes,
              headers: const {'accept-encoding': 'identity'},
              sendTimeout: const Duration(milliseconds: 3500),
              receiveTimeout: const Duration(milliseconds: 4500),
              extra: {'account': Accounts.video, 'silent': true},
            ),
          )
          .timeout(
            const Duration(milliseconds: 5500),
            onTimeout: () {
              cancelToken.cancel('PlayViewUnite timeout');
              throw TimeoutException('PlayViewUnite timeout');
            },
          );

      final grpcStatus = response.headers['Grpc-Status']?.lastOrNull;
      if (grpcStatus != '0') {
        if (kDebugMode) {
          debugPrint(
            '[BiliStream] PlayViewUnite non-zero/missing status=$grpcStatus, falling back to Web',
          );
        }
        return null;
      }

      final raw = response.data;
      if (raw == null) {
        return null;
      }

      final decoded = Request.responseBytesDecoder(
        raw,
        response.headers.map,
      );
      final bytes = decoded is Uint8List
          ? decoded
          : Uint8List.fromList(decoded);

      final decompressed = GrpcReq.decompressProtobuf(bytes);
      return decodeReply(
        decompressed,
        expectedAid: resolvedAid,
        expectedCid: cid,
        videoType: videoType,
        expectedEpId: resolvedEpId,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[BiliStream] PlayViewUnite error ($e), falling back to Web',
        );
      }
      return null;
    }
  }
}
