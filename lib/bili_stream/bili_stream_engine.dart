import 'dart:collection';
import 'dart:convert' show utf8;

import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/bili_stream/ohos_codec_capability.dart';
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
  static final LinkedHashMap<String, int> _sessionFailoverAttempts =
      LinkedHashMap<String, int>();

  static final RegExp _httpUrlRe = RegExp(r'https?://[^\s,;]+');
  static final RegExp _headerRe = RegExp(r'%(\d+)%');
  static final RegExp _expiredSignatureRe = RegExp(
    r'\b(?:403|410)\b|forbidden|gone',
    caseSensitive: false,
  );

  static bool _networkHookRegistered = false;

  static void _ensureNetworkHook() {
    if (_networkHookRegistered) return;
    _networkHookRegistered = true;
    final prev = CdnAccelerator.instance.onNetworkChanged;
    CdnAccelerator.instance.onNetworkChanged = () {
      prev?.call();
      clearFailoverState();
    };
  }

  /// Clears per-session CDN failover history (called on network changes).
  static void clearFailoverState() {
    _sessionTriedHosts.clear();
    _sessionFailoverAttempts.clear();
  }

  static const int _minValidDeadlineSec = 1000000000;

  static bool _isExpiredSignatureError(String errorEvent) {
    final withoutUrls = errorEvent.replaceAll(_httpUrlRe, '');
    return _expiredSignatureRe.hasMatch(withoutUrls);
  }

  static bool _isUrlDeadlineExpired(
    String url,
    int nowSec, {
    int depth = 0,
  }) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final deadlineStr = uri.queryParameters['deadline'];
    if (deadlineStr != null && deadlineStr.isNotEmpty) {
      final deadline = int.tryParse(deadlineStr);
      if (deadline != null &&
          deadline >= _minValidDeadlineSec &&
          nowSec >= deadline - 5) {
        return true;
      }
    }
    if (depth < 4) {
      final innerUrl = uri.queryParameters['url'];
      if (innerUrl != null && innerUrl.isNotEmpty && innerUrl != url) {
        return _isUrlDeadlineExpired(innerUrl, nowSec, depth: depth + 1);
      }
    }
    return false;
  }

  static String _pathKey(String url, {int depth = 0}) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    if (uri.path.isEmpty || uri.path == '/') {
      if (depth < 4) {
        final innerUrl = uri.queryParameters['url'];
        if (innerUrl != null && innerUrl.isNotEmpty && innerUrl != url) {
          return _pathKey(innerUrl, depth: depth + 1);
        }
      }
      return url;
    }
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

  /// Returns whether [tryPrimaryStream] is eligible to send an App gRPC
  /// `PlayViewUnite` request for the given parameters.
  static bool canTryPrimaryStream({
    String? language,
    bool voiceBalance = false,
  }) {
    // AI dubbed language switching and loudness normalization metadata come from Web WBI.
    if ((language != null && language.isNotEmpty) || voiceBalance) {
      return false;
    }
    // Guest users rely on Web `try_look=1` for 1080p; logged-in App accounts get
    // full quality & much lower risk-control rate via App gRPC PlayViewUnite.
    final accessKey = Accounts.video.accessKey;
    return accessKey != null && accessKey.isNotEmpty;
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
    OhosCodecCapability.warmUp();
    if (!canTryPrimaryStream(language: language, voiceBalance: voiceBalance)) {
      return null;
    }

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
    _ensureNetworkHook();
    OhosCodecCapability.warmUp();
    final urlList = urls is List<String> ? urls : urls.toList(growable: false);
    final isGrpc = urlList.any(isGrpcStreamUrl);
    return CdnAccelerator.instance.selectUrl(
      urlList,
      defaultCDNService: defaultCDNService,
      isAudio: isAudio,
      disableAudioCDN: disableAudioCDN,
      isGrpc: isGrpc,
    );
  }

  /// Returns ordered healthy backup URLs for [selectedUrl].
  static List<String> backupUrlsFor(
    String selectedUrl, {
    Set<String> excludeHosts = const <String>{},
  }) {
    _ensureNetworkHook();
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
    _ensureNetworkHook();
    if (dataSource.videoSource.isNotEmpty) {
      final vKey = _pathKey(dataSource.videoSource);
      _sessionTriedHosts.remove(vKey);
      _sessionFailoverAttempts.remove(vKey);
    }
    final audioSource = dataSource.audioSource;
    if (audioSource != null && audioSource.isNotEmpty) {
      final aKey = _pathKey(audioSource);
      _sessionTriedHosts.remove(aKey);
      _sessionFailoverAttempts.remove(aKey);
    }
    final isGrpc =
        isGrpcStreamUrl(dataSource.videoSource) ||
        (audioSource != null && isGrpcStreamUrl(audioSource));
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
    _ensureNetworkHook();

    if (_isExpiredSignatureError(errorEvent)) {
      if (kDebugMode) {
        debugPrint(
          '[BiliStream] Expired/forbidden stream error, delegating to fallbackRefresh',
        );
      }
      return fallbackRefresh();
    }

    final currentList = player.current;
    if (currentList.isEmpty) return fallbackRefresh();
    final currentMedia = currentList.last;
    final currentUri = currentMedia.uri;

    // Extract failing URL from mpv error message if present.
    final failedUrlMatch = _httpUrlRe.firstMatch(errorEvent);
    final failedUrlFromError = failedUrlMatch?.group(0);

    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final hasExpiredDeadline =
        (failedUrlFromError != null &&
            _isUrlDeadlineExpired(failedUrlFromError, nowSec)) ||
        _extractUrlsFromUri(
          currentUri,
        ).any((u) => _isUrlDeadlineExpired(u, nowSec));
    if (hasExpiredDeadline) {
      if (kDebugMode) {
        debugPrint(
          '[BiliStream] Expired CDN URL deadline, delegating to fallbackRefresh',
        );
      }
      return fallbackRefresh();
    }

    final sessionKey = _pathKey(dataSource.videoSource);
    final tried = _sessionTriedHosts.remove(sessionKey) ?? <String>{};
    _sessionTriedHosts[sessionKey] = tried;
    while (_sessionTriedHosts.length > _maxTrackedSessions) {
      _sessionTriedHosts.remove(_sessionTriedHosts.keys.first);
    }

    final attempts = _sessionFailoverAttempts.remove(sessionKey) ?? 0;
    _sessionFailoverAttempts[sessionKey] = attempts;
    while (_sessionFailoverAttempts.length > _maxTrackedSessions) {
      _sessionFailoverAttempts.remove(_sessionFailoverAttempts.keys.first);
    }
    if (attempts >= maxFailoversPerSession) {
      SmartDialog.showToast(
        '多条线路尝试失败，请稍后重试或切换画质',
        displayTime: const Duration(milliseconds: 1200),
      );
      return null;
    }

    String? failedHostFromError;
    if (failedUrlFromError != null) {
      final host = Uri.tryParse(failedUrlFromError)?.host.toLowerCase();
      if (host != null && host.isNotEmpty) {
        failedHostFromError = host;
        tried.add(host);
        CdnAccelerator.instance.recordHostFailure(host);
      }
    }

    final rewrittenUri = _rewriteMediaUri(
      currentUri,
      tried,
      targetFailedHost: failedHostFromError,
    );
    if (rewrittenUri == null || rewrittenUri == currentUri) {
      if (kDebugMode) {
        debugPrint(
          '[BiliStream] CDN failover mirrors exhausted for $sessionKey, delegating to fallbackRefresh',
        );
      }
      return fallbackRefresh();
    }

    _sessionFailoverAttempts[sessionKey] = attempts + 1;

    if (kDebugMode) {
      debugPrint('[BiliStream] Failover switched CDN for $sessionKey');
    }
    SmartDialog.showToast(
      '线路异常，已自动切换备用 CDN',
      displayTime: const Duration(milliseconds: 900),
    );

    var nextExtras = currentMedia.extras;
    if (nextExtras != null &&
        (nextExtras.containsKey('bili-video-backups') ||
            nextExtras.containsKey('bili-audio-backups'))) {
      final updated = <String, String>{
        for (final entry in nextExtras.entries)
          entry.key: entry.value.toString(),
      };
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

    final nextMedia = currentMedia.copyWith(
      uri: rewrittenUri,
      start: player.state.position > Duration.zero
          ? player.state.position
          : currentMedia.start,
      extras: nextExtras,
    );
    return player.open(nextMedia, play: true);
  }

  /// Advances from UTF-16 index [start] in [text] by exactly [byteLen] UTF-8
  /// bytes (matching mpv EDL `%<len>%` byte-length framing). Returns the
  /// resulting UTF-16 end index, or `null` if [byteLen] is negative, exceeds
  /// remaining bytes, or splits a multi-byte character.
  static int? _advanceUtf8Bytes(String text, int start, int byteLen) {
    if (byteLen < 0) return null;
    var idx = start;
    var remaining = byteLen;
    while (remaining > 0) {
      if (idx >= text.length) return null;
      final unit = text.codeUnitAt(idx);
      final int charBytes;
      final int charUnits;
      if (unit <= 0x7F) {
        charBytes = 1;
        charUnits = 1;
      } else if (unit <= 0x7FF) {
        charBytes = 2;
        charUnits = 1;
      } else if (unit >= 0xD800 &&
          unit <= 0xDBFF &&
          idx + 1 < text.length &&
          (text.codeUnitAt(idx + 1) & 0xFC00) == 0xDC00) {
        charBytes = 4;
        charUnits = 2;
      } else {
        charBytes = 3;
        charUnits = 1;
      }
      if (charBytes > remaining) return null;
      remaining -= charBytes;
      idx += charUnits;
    }
    return idx;
  }

  static List<String> _extractUrlsFromUri(String mediaUri) {
    if (!mediaUri.startsWith('edl://')) return <String>[mediaUri];
    final out = <String>[];
    var idx = 0;
    while (idx < mediaUri.length) {
      final m = _headerRe.matchAsPrefix(mediaUri, idx);
      if (m != null) {
        final len = int.tryParse(m.group(1)!) ?? -1;
        final payloadStart = m.end;
        final payloadEnd = _advanceUtf8Bytes(mediaUri, payloadStart, len);
        if (payloadEnd != null) {
          final payload = mediaUri.substring(payloadStart, payloadEnd);
          if (payload.startsWith('http://') || payload.startsWith('https://')) {
            out.add(payload);
          }
          idx = payloadEnd;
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

    String? effectiveTarget =
        (targetFailedHost != null && targetFailedHost.isNotEmpty)
        ? targetFailedHost.toLowerCase()
        : null;
    final urls = _extractUrlsFromUri(mediaUri);
    if (effectiveTarget != null) {
      final matchesAny = urls.any(
        (u) => Uri.tryParse(u)?.host.toLowerCase() == effectiveTarget,
      );
      if (!matchesAny) {
        effectiveTarget = null;
      }
    }
    if (effectiveTarget == null) {
      for (final u in urls) {
        final host = Uri.tryParse(u)?.host.toLowerCase();
        if (host != null && host.isNotEmpty) {
          triedHosts.add(host);
        }
      }
    }

    final sb = StringBuffer();
    var idx = 0;
    var changed = false;
    while (idx < mediaUri.length) {
      final m = _headerRe.matchAsPrefix(mediaUri, idx);
      if (m != null) {
        final len = int.tryParse(m.group(1)!) ?? -1;
        final payloadStart = m.end;
        final payloadEnd = _advanceUtf8Bytes(mediaUri, payloadStart, len);
        if (payloadEnd != null) {
          final payload = mediaUri.substring(payloadStart, payloadEnd);
          final isHttp =
              payload.startsWith('http://') || payload.startsWith('https://');
          final host = isHttp
              ? (Uri.tryParse(payload)?.host.toLowerCase() ?? '')
              : '';
          final shouldRewrite =
              isHttp &&
              (effectiveTarget == null ||
                  effectiveTarget.isEmpty ||
                  host == effectiveTarget);
          if (shouldRewrite) {
            if (host.isNotEmpty) triedHosts.add(host);
            final next = CdnAccelerator.instance.nextFailoverUrl(
              payload,
              alreadyTriedHosts: triedHosts,
            );
            if (next != null && next != payload) {
              changed = true;
              final byteLen = utf8.encode(next).length;
              sb.write('%$byteLen%$next');
              idx = payloadEnd;
              continue;
            }
          }
          sb.write(mediaUri.substring(idx, payloadEnd));
          idx = payloadEnd;
          continue;
        }
      }
      sb.writeCharCode(mediaUri.codeUnitAt(idx));
      idx++;
    }
    return changed ? sb.toString() : null;
  }
}
