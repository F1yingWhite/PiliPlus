import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

/// Dynamic Bilibili CDN accelerator & automatic failover router ported from
/// BiliHarmony's `BiliAcceleratorCore` + `BiliAcceleratorRouting`.
///
/// Key improvements over PiliPlus's static `VideoUtils.getCdnUrl`:
/// 1. Classifies and intercepts slow/broken PCDN, MCDN, IP, non-default-port,
///    and 302-redirect P2P nodes instead of blindly hitting `proxy-tf`.
/// 2. Preserves Akamai signed URLs (`hdnts`) intact so host rewrites never
///    cause 403 errors.
/// 3. Tracks failed hosts with a 60-minute cooldown and learned mirror speeds
///    via non-blocking background range probes.
/// 4. Remembers each active track's candidate URLs so playback errors trigger
///    immediate failover to the next healthy UPOS mirror instead of retrying
///    the exact same dead URL.
class CdnAccelerator {
  CdnAccelerator({
    DateTime Function()? clock,
    this.enableBackgroundProbe = true,
  }) : _clock = clock ?? DateTime.now;

  static final CdnAccelerator instance = CdnAccelerator();

  /// Healthy UPOS mirror pool supporting arbitrary UPOS-signed paths.
  /// Intentionally excludes Akamai (requires server-issued `hdnts` signature).
  static const List<String> candidatePool = <String>[
    'upos-sz-mirrorali.bilivideo.com',
    'upos-sz-mirrorcos.bilivideo.com',
    'upos-sz-mirrorhw.bilivideo.com',
    'upos-tf-all-hw.bilivideo.com',
    'upos-tf-all-tx.bilivideo.com',
    'upos-sz-mirroraliov.bilivideo.com',
    'upos-sz-mirrorcosov.bilivideo.com',
    'upos-sz-mirrorhwov.bilivideo.com',
  ];

  static const String defaultProxyHost = 'proxy-tf-all-ws.bilivideo.com';
  static const Duration failureCooldown = Duration(minutes: 60);
  static const Duration probeInterval = Duration(minutes: 10);
  static const Duration probeTimeout = Duration(milliseconds: 2500);
  static const int _maxTrackRecords = 96;

  static final RegExp _ipRe = RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$');
  static final RegExp _xyMcdnRe = RegExp(
    r'^xy(?:\d+x){3}\d+xy\.mcdn\.bilivideo\.(?:cn|com|net)$',
    caseSensitive: false,
  );
  static final RegExp _mcdnHostRe = RegExp(
    r'\.mcdn\.bilivideo\.(?:cn|com|net)$',
    caseSensitive: false,
  );

  static const List<String> _knownP2pSuffixes = <String>[
    '.szbdyd.com',
    '.mountaintoys.cn',
    '.nexusedgeio.com',
    '.ahdohpiechei.com',
  ];

  static const Set<String> _knownP2pHosts = <String>{
    'upos-sz-mirror14b.bilivideo.com',
  };

  final DateTime Function() _clock;
  final bool enableBackgroundProbe;

  /// Host -> timestamp when it last failed.
  final Map<String, DateTime> _failedHosts = <String, DateTime>{};

  /// Host -> measured probe latency in ms (lower is faster).
  final Map<String, int> _hostLatencyMs = <String, int>{};

  /// Selected URL -> original candidate URLs for automatic failover.
  final LinkedHashMap<String, List<String>> _trackCandidates =
      LinkedHashMap<String, List<String>>();

  DateTime? _lastProbeAt;
  bool _probing = false;

  void resetState() {
    _failedHosts.clear();
    _hostLatencyMs.clear();
    _trackCandidates.clear();
    _lastProbeAt = null;
    _probing = false;
  }

  static bool isBiliCdnHost(String hostname) {
    final h = hostname.toLowerCase();
    return h.endsWith('.bilivideo.com') ||
        h.endsWith('.bilivideo.cn') ||
        h.endsWith('.bilivideo.net') ||
        h.endsWith('.akamaized.net');
  }

  static bool isAkamaiHost(String hostname) =>
      hostname.toLowerCase().endsWith('.akamaized.net');

  static bool isMcdnHost(String hostname) => _mcdnHostRe.hasMatch(hostname);

  static bool isKnownP2pHost(String hostname) {
    final h = hostname.toLowerCase();
    if (_knownP2pHosts.contains(h)) return true;
    for (final suffix in _knownP2pSuffixes) {
      if (h.length > suffix.length && h.endsWith(suffix)) return true;
    }
    final dot = h.indexOf('.');
    final firstLabel = dot >= 0 ? h.substring(0, dot) : h;
    return h.startsWith('upos-') && firstLabel.contains('302');
  }

  static bool isBadHostOrUrl(Uri uri) {
    final h = uri.host.toLowerCase();
    if (h.isEmpty) return true;
    if (_ipRe.hasMatch(h) || _xyMcdnRe.hasMatch(h) || isMcdnHost(h)) {
      return true;
    }
    if (isKnownP2pHost(h)) return true;
    if (uri.hasPort && uri.port != 80 && uri.port != 443) return true;
    if (uri.queryParameters['os']?.toLowerCase() == 'mcdn') return true;
    return false;
  }

  static bool isUposRewritable(Uri uri) {
    final path = uri.path;
    if (!path.startsWith('/upgcxcode/')) return false;
    if (isAkamaiHost(uri.host)) return false;
    return true;
  }

  bool isHostInCooldown(String host) {
    final key = host.toLowerCase();
    final failedAt = _failedHosts[key];
    if (failedAt == null) return false;
    if (_clock().difference(failedAt) >= failureCooldown) {
      _failedHosts.remove(key);
      return false;
    }
    return true;
  }

  void recordHostFailure(String urlOrHost) {
    final host = _extractHost(urlOrHost);
    if (host.isEmpty) return;
    _failedHosts[host] = _clock();
    _hostLatencyMs.remove(host);
    if (kDebugMode) {
      debugPrint('[BiliStream] Marked CDN host unhealthy (60m): $host');
    }
  }

  void recordHostSuccess(String urlOrHost, {int? latencyMs}) {
    final host = _extractHost(urlOrHost);
    if (host.isEmpty) return;
    _failedHosts.remove(host);
    if (latencyMs != null && latencyMs > 0) {
      final prev = _hostLatencyMs[host];
      _hostLatencyMs[host] = prev == null
          ? latencyMs
          : ((prev * 0.6) + (latencyMs * 0.4)).round();
    }
  }

  /// Selects the best healthy URL for a video/audio track and records all
  /// candidates for automatic failover if playback fails.
  String selectUrl(
    Iterable<String> rawUrls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
    bool disableAudioCDN = false,
    Set<String> excludeHosts = const <String>{},
    bool allowCooldownFallback = true,
  }) {
    final urls = rawUrls.where((u) => u.isNotEmpty).toList(growable: false);
    if (urls.isEmpty) return '';

    final preferredHost = _resolvePreferredHost(
      defaultCDNService,
      isAudio: isAudio,
      disableAudioCDN: disableAudioCDN,
    );

    // Explicit Akamai choice: keep the server-issued Akamai URL untouched.
    if (defaultCDNService == CDNService.akamai &&
        !(isAudio && disableAudioCDN)) {
      for (final u in urls) {
        final uri = Uri.tryParse(u);
        if (uri != null &&
            isAkamaiHost(uri.host) &&
            !_isExcluded(uri.host, excludeHosts)) {
          _rememberCandidates(u, urls);
          return u;
        }
      }
    }

    // 1. Find a clean, non-bad, non-excluded UPOS/official URL from API candidates.
    String? healthyCandidate;
    String? uposTemplate;
    String? szbdydRewritten;
    String? mcdnV1;

    for (final raw in urls) {
      final uri = Uri.tryParse(raw);
      if (uri == null || uri.host.isEmpty) continue;

      if (uri.host.toLowerCase().endsWith('.szbdyd.com')) {
        final src = uri.queryParameters['xy_usource'];
        if (src != null && src.isNotEmpty && isBiliCdnHost(src)) {
          final host = _isExcluded(src, excludeHosts)
              ? _pickBestMirror(
                  excludeHosts: excludeHosts,
                  allowCooldownFallback: allowCooldownFallback,
                )
              : src.toLowerCase();
          if (host.isNotEmpty) {
            szbdydRewritten ??= _replaceHost(uri, host);
          }
          continue;
        }
      }

      if (isUposRewritable(uri)) {
        uposTemplate ??= raw;
      }

      if (!isBadHostOrUrl(uri) && !_isExcluded(uri.host, excludeHosts)) {
        healthyCandidate ??= raw;
      } else if (uri.path.startsWith('/v1/resource/')) {
        mcdnV1 ??= raw;
      }
    }

    String chosen;
    if (preferredHost != null &&
        !_isExcluded(preferredHost, excludeHosts) &&
        uposTemplate != null) {
      // Honor explicit user CDN mirror unless that host is currently unhealthy.
      chosen = _replaceHost(Uri.parse(uposTemplate), preferredHost);
    } else if (healthyCandidate != null &&
        (preferredHost == null || _isExcluded(preferredHost, excludeHosts))) {
      // If we have a healthy API-issued URL, still prefer a verified faster UPOS
      // mirror if it is rewritable and we already learned a faster healthy host.
      final parsed = Uri.parse(healthyCandidate);
      if (isUposRewritable(parsed) && _hostLatencyMs.isNotEmpty) {
        final best = _pickBestMirror(
          excludeHosts: excludeHosts,
          allowCooldownFallback: allowCooldownFallback,
        );
        chosen = best.isNotEmpty ? _replaceHost(parsed, best) : healthyCandidate;
      } else {
        chosen = healthyCandidate;
      }
    } else if (uposTemplate != null) {
      final best = _pickBestMirror(
        excludeHosts: excludeHosts,
        allowCooldownFallback: allowCooldownFallback,
      );
      if (best.isEmpty) return '';
      chosen = _replaceHost(Uri.parse(uposTemplate), best);
    } else if (szbdydRewritten != null) {
      chosen = szbdydRewritten;
    } else if (mcdnV1 != null && !_isExcluded(defaultProxyHost, excludeHosts)) {
      chosen = Uri(
        scheme: 'https',
        host: defaultProxyHost,
        queryParameters: {'url': mcdnV1},
      ).toString();
    } else {
      chosen = urls.first;
    }

    _rememberCandidates(chosen, urls);
    if (enableBackgroundProbe && uposTemplate != null) {
      _maybeProbeInBackground(Uri.parse(uposTemplate));
    }
    return chosen;
  }

  /// Given a URL that just failed in mpv, marks its host failed and returns
  /// the next healthy candidate URL (or `null` if exhausted).
  String? nextFailoverUrl(
    String failedUrl, {
    Set<String> alreadyTriedHosts = const <String>{},
  }) {
    final failedHost = _extractHost(failedUrl);
    if (failedHost.isNotEmpty) {
      recordHostFailure(failedHost);
    }

    final excluded = <String>{
      ...alreadyTriedHosts.map((e) => e.toLowerCase()),
      if (failedHost.isNotEmpty) failedHost,
    };

    final originalCandidates = _trackCandidates[failedUrl];
    if (originalCandidates != null && originalCandidates.isNotEmpty) {
      final candidate = selectUrl(
        originalCandidates,
        excludeHosts: excluded,
        allowCooldownFallback: false,
      );
      if (candidate.isNotEmpty &&
          candidate != failedUrl &&
          !excluded.contains(_extractHost(candidate))) {
        _rememberCandidates(candidate, originalCandidates);
        return candidate;
      }
    }

    // Direct UPOS host failover even if track was not registered in cache.
    final parsed = Uri.tryParse(failedUrl);
    if (parsed != null && isUposRewritable(parsed)) {
      final nextMirror = _pickBestMirror(
        excludeHosts: excluded,
        allowCooldownFallback: false,
      );
      if (nextMirror.isNotEmpty && !excluded.contains(nextMirror)) {
        final nextUrl = _replaceHost(parsed, nextMirror);
        if (originalCandidates != null) {
          _rememberCandidates(nextUrl, originalCandidates);
        }
        return nextUrl;
      }
    }

    return null;
  }

  /// Returns ordered healthy backup URLs for [selectedUrl] so native libmpv
  /// (`bili-dash-video` / `bili-dash-audio`) can failover across CDN mirrors
  /// immediately on connect/open failure without dropping the session.
  List<String> backupUrlsFor(
    String selectedUrl, {
    Set<String> excludeHosts = const <String>{},
    int maxCount = 5,
  }) {
    if (selectedUrl.isEmpty || maxCount <= 0) return const <String>[];
    final primaryUri = Uri.tryParse(selectedUrl);
    if (primaryUri == null ||
        (primaryUri.scheme != 'http' && primaryUri.scheme != 'https')) {
      return const <String>[];
    }

    final seenHosts = <String>{
      primaryUri.host.toLowerCase(),
      ...excludeHosts.map((e) => e.toLowerCase()),
    };
    final out = <String>[];

    // 1. Include healthy non-bad API-issued backup candidates first.
    final originalCandidates = _trackCandidates[selectedUrl];
    if (originalCandidates != null) {
      for (final raw in originalCandidates) {
        if (out.length >= maxCount) break;
        final uri = Uri.tryParse(raw);
        if (uri == null || uri.host.isEmpty) continue;
        final host = uri.host.toLowerCase();
        if (seenHosts.contains(host)) continue;
        if (isBadHostOrUrl(uri) || isHostInCooldown(host)) continue;
        seenHosts.add(host);
        out.add(raw);
      }
    }

    // 2. Append healthy UPOS mirrors if the stream path is UPOS-rewritable.
    if (out.length < maxCount && isUposRewritable(primaryUri)) {
      final mirrors =
          candidatePool
              .where((h) => !seenHosts.contains(h) && !isHostInCooldown(h))
              .toList()
            ..sort((a, b) {
              final la = _hostLatencyMs[a];
              final lb = _hostLatencyMs[b];
              if (la != null && lb != null) return la.compareTo(lb);
              if (la != null) return -1;
              if (lb != null) return 1;
              return candidatePool.indexOf(a).compareTo(
                candidatePool.indexOf(b),
              );
            });
      for (final host in mirrors) {
        if (out.length >= maxCount) break;
        seenHosts.add(host);
        out.add(_replaceHost(primaryUri, host));
      }
    }

    return out;
  }

  String _pickBestMirror({
    Set<String> excludeHosts = const <String>{},
    bool allowCooldownFallback = true,
  }) {
    final healthy = <String>[];
    for (final host in candidatePool) {
      if (!_isExcluded(host, excludeHosts)) {
        healthy.add(host);
      }
    }

    if (healthy.isEmpty) {
      if (!allowCooldownFallback) return '';
      for (final host in candidatePool) {
        if (!excludeHosts.contains(host)) return host;
      }
      return candidatePool.first;
    }

    // Prefer fastest measured healthy host when available.
    healthy.sort((a, b) {
      final la = _hostLatencyMs[a];
      final lb = _hostLatencyMs[b];
      if (la != null && lb != null) return la.compareTo(lb);
      if (la != null) return -1;
      if (lb != null) return 1;
      return candidatePool.indexOf(a).compareTo(candidatePool.indexOf(b));
    });

    return healthy.first;
  }

  String? _resolvePreferredHost(
    CDNService? service, {
    required bool isAudio,
    required bool disableAudioCDN,
  }) {
    if (service == null) return null;
    if (isAudio && disableAudioCDN) return null;
    if (service == CDNService.baseUrl ||
        service == CDNService.backupUrl ||
        service == CDNService.akamai) {
      return null;
    }
    return service.host?.toLowerCase();
  }

  bool _isExcluded(String host, Set<String> excludeHosts) {
    final h = host.toLowerCase();
    return excludeHosts.contains(h) || isHostInCooldown(h);
  }

  static String _replaceHost(Uri uri, String newHost) {
    final authority = newHost.toLowerCase();
    final path = uri.path.isEmpty ? '/' : uri.path;
    final query = uri.hasQuery ? '?${uri.query}' : '';
    final fragment = uri.hasFragment ? '#${uri.fragment}' : '';
    return 'https://$authority$path$query$fragment';
  }

  static String _extractHost(String urlOrHost) {
    final trimmed = urlOrHost.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('://')) {
      return (Uri.tryParse(trimmed)?.host ?? '').toLowerCase();
    }
    return trimmed.split('/').first.split(':').first.toLowerCase();
  }

  void _rememberCandidates(String key, List<String> candidates) {
    _trackCandidates.remove(key);
    _trackCandidates[key] = candidates;
    while (_trackCandidates.length > _maxTrackRecords) {
      _trackCandidates.remove(_trackCandidates.keys.first);
    }
  }

  void _maybeProbeInBackground(Uri templateUri) {
    if (_probing) return;
    final now = _clock();
    if (_lastProbeAt != null && now.difference(_lastProbeAt!) < probeInterval) {
      return;
    }
    _probing = true;
    _lastProbeAt = now;
    unawaited(_probeMirrors(templateUri));
  }

  Future<void> _probeMirrors(Uri templateUri) async {
    final client = HttpClient()..connectionTimeout = probeTimeout;
    try {
      final targets = candidatePool
          .where((h) => !isHostInCooldown(h))
          .take(3)
          .toList(growable: false);
      await Future.wait(
        targets.map((host) async {
          final sw = Stopwatch()..start();
          try {
            final probeUrl = Uri.parse(_replaceHost(templateUri, host));
            final req = await client.getUrl(probeUrl).timeout(probeTimeout);
            req.headers
              ..set(HttpHeaders.rangeHeader, 'bytes=0-32767')
              ..set(HttpHeaders.refererHeader, 'https://www.bilibili.com/')
              ..set(
                HttpHeaders.userAgentHeader,
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
              );
            final res = await req.close().timeout(probeTimeout);
            if (res.statusCode == 200 || res.statusCode == 206) {
              await res.drain<void>().timeout(probeTimeout);
              recordHostSuccess(host, latencyMs: sw.elapsedMilliseconds);
            } else if (res.statusCode >= 500) {
              // Only blacklist on 5xx server failures; 403 during background
              // probe indicates signature/header mismatch rather than a dead CDN.
              await res.drain<void>().timeout(probeTimeout);
              recordHostFailure(host);
            } else {
              await res.drain<void>().timeout(probeTimeout);
            }
          } catch (_) {
            // Probe timeout or transient error: leave cooldown untouched unless playback fails.
          }
        }),
      );
    } finally {
      client.close(force: true);
      _probing = false;
    }
  }
}
