import 'dart:collection';

import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/player_unite_grpc.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:media_kit/media_kit.dart';

/// Unified facade for PiliPlus custom stream fetching (`PlayerUnite` App gRPC)
/// + dynamic CDN routing & playback error failover.
///
/// Designed so upstream PiliPlus files only need 3 tiny hook call sites,
/// keeping automatic upstream rebases conflict-free.
abstract final class BiliStreamEngine {
  static const int maxFailoversPerSession = 4;
  static const int _maxTrackedUrls = 256;
  static const int _maxTrackedSessions = 64;

  static final LinkedHashSet<String> _grpcPathKeys = LinkedHashSet<String>();
  static final LinkedHashMap<String, Set<String>> _sessionTriedHosts =
      LinkedHashMap<String, Set<String>>();

  static String _pathKey(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.path.isEmpty) return url;
    return uri.path;
  }

  static void markGrpcUrls(Iterable<String> urls) {
    for (final u in urls) {
      if (u.isEmpty) continue;
      final key = _pathKey(u);
      _grpcPathKeys
        ..remove(key)
        ..add(key);
    }
    while (_grpcPathKeys.length > _maxTrackedUrls) {
      _grpcPathKeys.remove(_grpcPathKeys.first);
    }
  }

  /// Clears any stale gRPC path marker when Web WBI returns playurl for the
  /// same video/path so [applyMediaHeaders] sends Web Referer headers cleanly.
  static void unmarkWebUrls(PlayUrlModel model) {
    void removeUrl(String? u) {
      if (u == null || u.isEmpty) return;
      _grpcPathKeys.remove(_pathKey(u));
    }

    if (model.dash case final dash?) {
      if (dash.video case final videos?) {
        for (final v in videos) {
          removeUrl(v.baseUrl);
          v.backupUrl?.forEach(removeUrl);
        }
      }
      if (dash.audio case final audios?) {
        for (final a in audios) {
          removeUrl(a.baseUrl);
          a.backupUrl?.forEach(removeUrl);
        }
      }
    }
    if (model.durl case final durls?) {
      for (final d in durls) {
        removeUrl(d.url);
        d.backupUrl?.forEach(removeUrl);
      }
    }
  }

  static bool isGrpcStreamUrl(String url) {
    if (url.isEmpty) return false;
    return _grpcPathKeys.contains(_pathKey(url));
  }

  /// Tries official App gRPC `PlayViewUnite` first when eligible (logged-in
  /// video account with `accessKey` and no Web-only AI dubbing language).
  /// Returns `null` to signal seamless fallback to upstream Web WBI `videoUrl`.
  static Future<LoadingState<PlayUrlModel>?> tryPrimaryStream({
    int? avid,
    String? bvid,
    required int cid,
    required int qn,
    dynamic epid,
    required VideoType videoType,
    String? language,
    bool voiceBalance = false,
  }) async {
    // AI dubbed language switching and loudness normalization metadata come from Web WBI.
    if ((language != null && language.isNotEmpty) || voiceBalance) return null;

    // Guest users rely on Web `try_look=1` for 1080p; logged-in App accounts get
    // full quality & much lower risk-control rate via App gRPC PlayViewUnite.
    final accessKey = Accounts.video.accessKey;
    if (accessKey == null || accessKey.isEmpty) return null;

    final result = await PlayerUniteGrpc.fetch(
      avid: avid,
      bvid: bvid,
      cid: cid,
      qn: qn,
      epid: epid,
      videoType: videoType,
      voiceBalance: voiceBalance,
    );
    if (result == null) return null;

    markGrpcUrls(result.emittedUrls);
    return Success(result.model);
  }

  /// Rescue fallback if Web WBI `videoUrl` fails (e.g. -352 / 412 risk control
  /// for guest accounts or temporary Web API failure).
  static Future<LoadingState<PlayUrlModel>?> tryFallbackStream({
    int? avid,
    String? bvid,
    required int cid,
    required int qn,
    dynamic epid,
    required VideoType videoType,
    bool voiceBalance = false,
  }) async {
    final result = await PlayerUniteGrpc.fetch(
      avid: avid,
      bvid: bvid,
      cid: cid,
      qn: qn,
      epid: epid,
      videoType: videoType,
      voiceBalance: voiceBalance,
    );
    if (result == null) return null;

    markGrpcUrls(result.emittedUrls);
    return Success(result.model);
  }

  /// Selects the optimal healthy CDN URL via [CdnAccelerator].
  static String selectCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
    bool disableAudioCDN = false,
  }) {
    return CdnAccelerator.instance.selectUrl(
      urls,
      defaultCDNService: defaultCDNService,
      isAudio: isAudio,
      disableAudioCDN: disableAudioCDN,
    );
  }

  /// Returns ordered healthy backup URLs for [selectedUrl].
  static List<String> backupUrlsFor(
    String selectedUrl, {
    Set<String> excludeHosts = const <String>{},
  }) {
    return CdnAccelerator.instance.backupUrlsFor(
      selectedUrl,
      excludeHosts: excludeHosts,
    );
  }

  /// Applies the matching media HTTP headers before `player.open(...)`.
  /// Uses `headers` map instead of mpv's sticky `referrer` option so switching
  /// between App gRPC streams (no Referer) and Web streams (with Referer) works
  /// cleanly across videos.
  static void applyMediaHeaders(NativePlayer player, DataSource dataSource) {
    if (dataSource is FileSource) return;
    final isGrpc =
        isGrpcStreamUrl(dataSource.videoSource) ||
        (dataSource.audioSource != null &&
            isGrpcStreamUrl(dataSource.audioSource!));
    if (isGrpc) {
      player.setMediaHeader(
        userAgent: PlayerUniteGrpc.mediaUserAgent,
        headers: const <String, String>{},
      );
    } else {
      player.setMediaHeader(
        userAgent: BrowserUa.pc,
        headers: const <String, String>{'Referer': HttpString.baseUrl},
      );
    }
  }

  /// Handles mpv network/open errors by marking the failing CDN host unhealthy
  /// and automatically re-opening the active media on the next healthy UPOS
  /// mirror at the current playback position.
  static Future<void>? failoverAndRefresh(
    NativePlayer? player,
    DataSource dataSource,
    String errorEvent, {
    required Future<void>? Function() fallbackRefresh,
    bool isLive = false,
  }) {
    if (player == null || dataSource is FileSource || isLive) {
      return fallbackRefresh();
    }

    final currentList = player.current;
    if (currentList.isEmpty) return fallbackRefresh();
    final currentMedia = currentList.last;

    final sessionKey = _pathKey(dataSource.videoSource);
    final tried =
        _sessionTriedHosts.remove(sessionKey) ?? <String>{};
    _sessionTriedHosts[sessionKey] = tried;
    while (_sessionTriedHosts.length > _maxTrackedSessions) {
      _sessionTriedHosts.remove(_sessionTriedHosts.keys.first);
    }
    if (tried.length >= maxFailoversPerSession) {
      SmartDialog.showToast(
        '多条线路尝试失败，请稍后重试或切换画质',
        displayTime: const Duration(milliseconds: 1200),
      );
      return null;
    }

    // Extract failing URL from mpv error message if present.
    final failedUrlMatch = RegExp(r'https?://[^\s,;]+').firstMatch(errorEvent);
    final failedUrlFromError = failedUrlMatch?.group(0);
    String? failedHostFromError;
    if (failedUrlFromError != null) {
      final host = Uri.tryParse(failedUrlFromError)?.host.toLowerCase();
      if (host != null && host.isNotEmpty) {
        failedHostFromError = host;
        tried.add(host);
        CdnAccelerator.instance.recordHostFailure(host);
      }
    }

    final currentUri = currentMedia.uri;
    final rewrittenUri = _rewriteMediaUri(
      currentUri,
      tried,
      targetFailedHost: failedHostFromError,
    );
    if (rewrittenUri == null || rewrittenUri == currentUri) {
      SmartDialog.showToast(
        '视频链接打开失败，请稍后重试',
        displayTime: const Duration(milliseconds: 900),
      );
      return null;
    }

    if (kDebugMode) {
      debugPrint('[BiliStream] Failover switched CDN for $sessionKey');
    }
    SmartDialog.showToast(
      '线路异常，已自动切换备用 CDN',
      displayTime: const Duration(milliseconds: 900),
    );

    Map<String, dynamic>? nextExtras = currentMedia.extras;
    if (nextExtras != null &&
        (nextExtras.containsKey('bili-video-backups') ||
            nextExtras.containsKey('bili-audio-backups'))) {
      final updated = Map<String, dynamic>.from(nextExtras);
      final urls = _extractUrlsFromUri(rewrittenUri);
      if (urls.isNotEmpty) {
        final vBackups = backupUrlsFor(urls.first, excludeHosts: tried);
        if (vBackups.isNotEmpty) {
          updated['bili-video-backups'] = vBackups.join('\n');
        } else {
          updated.remove('bili-video-backups');
        }
      }
      if (urls.length >= 2) {
        final aBackups = backupUrlsFor(urls[1], excludeHosts: tried);
        if (aBackups.isNotEmpty) {
          updated['bili-audio-backups'] = aBackups.join('\n');
        } else {
          updated.remove('bili-audio-backups');
        }
      }
      nextExtras = updated;
    }

    final nextMedia = Media(
      rewrittenUri,
      start: player.state.position,
      extras: nextExtras,
    );
    return player.open(nextMedia, play: true);
  }

  static List<String> _extractUrlsFromUri(String mediaUri) {
    if (!mediaUri.startsWith('edl://')) return <String>[mediaUri];
    final out = <String>[];
    final headerRe = RegExp(r'%(\d+)%');
    var idx = 0;
    while (idx < mediaUri.length) {
      final m = headerRe.matchAsPrefix(mediaUri, idx);
      if (m != null) {
        final len = int.tryParse(m.group(1)!) ?? -1;
        final payloadStart = m.end;
        if (len >= 0 && payloadStart + len <= mediaUri.length) {
          final payload = mediaUri.substring(payloadStart, payloadStart + len);
          if (payload.startsWith('http://') || payload.startsWith('https://')) {
            out.add(payload);
          }
          idx = payloadStart + len;
          continue;
        }
      }
      idx++;
    }
    return out;
  }

  /// Rewrites either a plain `https://` URL or an mpv `edl://` dual-track URI
  /// (`%<len>%<video>;!new_stream;!no_chapters;%<len>%<audio>`) to the next
  /// healthy UPOS mirror, preserving trailing `,length=...` segment options and
  /// avoiding blacklisting healthy sibling tracks when [targetFailedHost] is known.
  static String? _rewriteMediaUri(
    String mediaUri,
    Set<String> triedHosts, {
    String? targetFailedHost,
  }) {
    if (!mediaUri.startsWith('edl://')) {
      final failedHost = Uri.tryParse(mediaUri)?.host.toLowerCase();
      if (failedHost != null && failedHost.isNotEmpty) {
        triedHosts.add(failedHost);
      }
      return CdnAccelerator.instance.nextFailoverUrl(
        mediaUri,
        alreadyTriedHosts: triedHosts,
      );
    }

    final headerRe = RegExp(r'%(\d+)%');
    final sb = StringBuffer();
    var idx = 0;
    var changed = false;
    while (idx < mediaUri.length) {
      final m = headerRe.matchAsPrefix(mediaUri, idx);
      if (m != null) {
        final len = int.tryParse(m.group(1)!) ?? -1;
        final payloadStart = m.end;
        if (len >= 0 && payloadStart + len <= mediaUri.length) {
          final payload = mediaUri.substring(payloadStart, payloadStart + len);
          final isHttp =
              payload.startsWith('http://') || payload.startsWith('https://');
          final host = isHttp
              ? (Uri.tryParse(payload)?.host.toLowerCase() ?? '')
              : '';
          final shouldRewrite =
              isHttp &&
              (targetFailedHost == null ||
                  targetFailedHost.isEmpty ||
                  host == targetFailedHost);
          if (shouldRewrite) {
            if (host.isNotEmpty) triedHosts.add(host);
            final next = CdnAccelerator.instance.nextFailoverUrl(
              payload,
              alreadyTriedHosts: triedHosts,
            );
            if (next != null && next != payload) {
              changed = true;
              sb.write('%${next.length}%$next');
              idx = payloadStart + len;
              continue;
            }
          }
          sb.write(mediaUri.substring(idx, payloadStart + len));
          idx = payloadStart + len;
          continue;
        }
      }
      sb.writeCharCode(mediaUri.codeUnitAt(idx));
      idx++;
    }
    return changed ? sb.toString() : null;
  }
}
