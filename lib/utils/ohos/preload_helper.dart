import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';

/// HarmonyOS (OHOS) next-episode native media preloader bridge for
/// `BiliPlayerPlugin.ets` (`com.piliplus.harmony/player`) plus a 1-slot
/// signed-URL prefetch cache so preloaded streams match `queryVideoUrl()`
/// 100% for `<100ms` episode adoption.
///
/// Safe to import on all platforms: every method is an immediate no-op when
/// `!PlatformUtils.isOhos`.
abstract final class OhosPreloadHelper {
  static const MethodChannel _channel = MethodChannel(
    'com.piliplus.harmony/player',
  );

  static const Duration _prefetchTtl = Duration(seconds: 40);

  static int? _prefetchedCid;
  static PlayUrlModel? _prefetchedPlayUrl;
  static DateTime? _prefetchedAt;

  /// Requests native HarmonyOS preloading for the upcoming episode.
  static Future<bool> preloadMedia({
    required String videoUrl,
    String? audioUrl,
    List<String>? videoBackups,
    List<String>? audioBackups,
    Map<String, String>? headers,
    String? proxy,
    String? cacheProfile,
    bool exactStart = false,
    double startSeconds = 0.0,
    String? hwdec,
  }) async {
    if (!PlatformUtils.isOhos || videoUrl.isEmpty) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'preloadMedia',
        <String, Object?>{
          'videoUrl': videoUrl,
          if (audioUrl != null && audioUrl.isNotEmpty) 'audioUrl': audioUrl,
          if (videoBackups != null && videoBackups.isNotEmpty)
            'videoBackups': videoBackups,
          if (audioBackups != null && audioBackups.isNotEmpty)
            'audioBackups': audioBackups,
          if (headers != null && headers.isNotEmpty) 'headers': headers,
          if (proxy != null && proxy.isNotEmpty) 'proxy': proxy,
          'startSeconds': startSeconds > 0 ? startSeconds : 0.0,
          'cacheProfile': ?cacheProfile,
          'exactStart': exactStart,
          if (hwdec != null && hwdec.isNotEmpty) 'hwdec': hwdec,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Cancels any active native HarmonyOS preloaded instance.
  static Future<void> cancelPreload() async {
    if (!PlatformUtils.isOhos) return;
    try {
      await _channel.invokeMethod<void>('cancelPreload');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  /// Stores a prefetched [PlayUrlModel] for [cid] in the 1-slot 40s-TTL cache.
  static void cachePrefetchedPlayUrl(int cid, PlayUrlModel data) {
    if (!PlatformUtils.isOhos) return;
    _prefetchedCid = cid;
    _prefetchedPlayUrl = data;
    _prefetchedAt = DateTime.now();
  }

  /// Consumes and returns the cached [PlayUrlModel] for [cid] if fresh (<40s).
  static PlayUrlModel? takePrefetchedPlayUrl(int cid) {
    if (!PlatformUtils.isOhos) return null;
    final cachedCid = _prefetchedCid;
    final cachedData = _prefetchedPlayUrl;
    final cachedAt = _prefetchedAt;
    if (cachedCid == null || cachedData == null || cachedAt == null) {
      return null;
    }
    if (DateTime.now().difference(cachedAt) > _prefetchTtl) {
      clearPrefetchedPlayUrl();
      return null;
    }
    if (cachedCid != cid) {
      return null;
    }
    clearPrefetchedPlayUrl();
    return cachedData;
  }

  /// Clears the 1-slot prefetched [PlayUrlModel] cache.
  static void clearPrefetchedPlayUrl() {
    _prefetchedCid = null;
    _prefetchedPlayUrl = null;
    _prefetchedAt = null;
  }
}
