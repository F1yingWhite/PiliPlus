import 'dart:async';

import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, visibleForTesting;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;

/// Resolution/framerate tier for HarmonyOS hardware codec probing.
enum OhosCodecTier {
  fhd60(1920, 1080, 60),
  uhd4k60(3840, 2160, 60);

  const OhosCodecTier(this.width, this.height, this.frameRate);

  final int width;
  final int height;
  final int frameRate;
}

/// Snapshot of video decoder capabilities reported by `BiliPlayerPlugin.ets`
/// (`codecCapabilities`).
class OhosCodecCapabilities {
  const OhosCodecCapabilities({
    required this.ready,
    required this.avc,
    required this.hevc,
    required this.av1,
    required this.avcHardware,
    required this.hevcHardware,
    required this.av1Hardware,
  });

  factory OhosCodecCapabilities.fromMap(Map<dynamic, dynamic> map) {
    return OhosCodecCapabilities(
      ready: map['ready'] == true,
      avc: map['avc'] == true,
      hevc: map['hevc'] == true,
      av1: map['av1'] == true,
      avcHardware: map['avcHardware'] == true,
      hevcHardware: map['hevcHardware'] == true,
      av1Hardware: map['av1Hardware'] == true,
    );
  }

  final bool ready;
  final bool avc;
  final bool hevc;
  final bool av1;
  final bool avcHardware;
  final bool hevcHardware;
  final bool av1Hardware;
}

/// Probes and caches HarmonyOS hardware video decoder capabilities over the
/// direct `com.piliplus.harmony/player` MethodChannel without depending on
/// `package:bili_harmony_native`.
abstract final class OhosCodecCapability {
  static const MethodChannel _channel = MethodChannel(
    'com.piliplus.harmony/player',
  );

  static const Duration _failureCooldown = Duration(seconds: 30);

  static final Map<OhosCodecTier, OhosCodecCapabilities> _cache =
      <OhosCodecTier, OhosCodecCapabilities>{};
  static final Map<OhosCodecTier, Future<OhosCodecCapabilities?>> _inFlight =
      <OhosCodecTier, Future<OhosCodecCapabilities?>>{};
  static final Map<OhosCodecTier, DateTime> _lastFailureAt =
      <OhosCodecTier, DateTime>{};
  static bool _warmUpChainScheduled = false;

  @visibleForTesting
  static bool? debugIsOhosOverride;

  static bool get _isOhos => debugIsOhosOverride ?? PlatformUtils.isOhos;

  static bool _isInFailureCooldown(OhosCodecTier tier) {
    final failedAt = _lastFailureAt[tier];
    if (failedAt == null) return false;
    if (DateTime.now().difference(failedAt) >= _failureCooldown) {
      _lastFailureAt.remove(tier);
      return false;
    }
    return true;
  }

  static OhosCodecTier tierForHeight(int? height) =>
      (height != null && height > 1080)
      ? OhosCodecTier.uhd4k60
      : OhosCodecTier.fhd60;

  /// Returns cached capabilities for [tier], or `null` if not yet probed.
  static OhosCodecCapabilities? cached(OhosCodecTier tier) => _cache[tier];

  /// Returns cached capabilities for the given stream [height], falling back
  /// to the 1080p60 tier if the 4K60 tier has not completed yet.
  static OhosCodecCapabilities? cachedForHeight(int? height) {
    final tier = tierForHeight(height);
    return _cache[tier] ??
        (tier == OhosCodecTier.uhd4k60 ? _cache[OhosCodecTier.fhd60] : null);
  }

  /// Fire-and-forget warm-up of 1080p60 and then 4K60 hardware capability
  /// tiers sequentially on HarmonyOS to avoid startup thread-pool contention.
  /// Safe to call repeatedly; deduplicated per tier.
  static void warmUp() {
    if (!_isOhos) return;
    if (!_cache.containsKey(OhosCodecTier.fhd60) &&
        !_isInFailureCooldown(OhosCodecTier.fhd60)) {
      final fhdFuture = probeTier(OhosCodecTier.fhd60);
      if (!_cache.containsKey(OhosCodecTier.uhd4k60) &&
          !_inFlight.containsKey(OhosCodecTier.uhd4k60) &&
          !_isInFailureCooldown(OhosCodecTier.uhd4k60) &&
          !_warmUpChainScheduled) {
        _warmUpChainScheduled = true;
        unawaited(
          fhdFuture.whenComplete(() {
            _warmUpChainScheduled = false;
            if (!_isOhos) return;
            if (!_cache.containsKey(OhosCodecTier.uhd4k60) &&
                !_inFlight.containsKey(OhosCodecTier.uhd4k60) &&
                !_isInFailureCooldown(OhosCodecTier.uhd4k60)) {
              unawaited(probeTier(OhosCodecTier.uhd4k60));
            }
          }),
        );
      }
      return;
    }
    if (!_cache.containsKey(OhosCodecTier.uhd4k60) &&
        !_inFlight.containsKey(OhosCodecTier.uhd4k60) &&
        !_isInFailureCooldown(OhosCodecTier.uhd4k60)) {
      unawaited(probeTier(OhosCodecTier.uhd4k60));
    }
  }

  /// Probes hardware decoder capabilities for [tier], deduplicating concurrent
  /// requests and caching ready results.
  static Future<OhosCodecCapabilities?> probeTier(OhosCodecTier tier) {
    if (!_isOhos) return Future<OhosCodecCapabilities?>.value(null);
    final hit = _cache[tier];
    if (hit != null) return Future<OhosCodecCapabilities?>.value(hit);
    final pending = _inFlight[tier];
    if (pending != null) return pending;
    if (_isInFailureCooldown(tier)) {
      return Future<OhosCodecCapabilities?>.value(null);
    }

    final future = _invokeProbe(tier);
    _inFlight[tier] = future;
    future.whenComplete(() {
      if (identical(_inFlight[tier], future)) {
        _inFlight.remove(tier);
      }
    });
    return future;
  }

  static Future<OhosCodecCapabilities?> _invokeProbe(OhosCodecTier tier) async {
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>(
            'codecCapabilities',
            <String, Object>{
              'width': tier.width,
              'height': tier.height,
              'frameRate': tier.frameRate,
            },
          )
          .timeout(const Duration(seconds: 3));
      if (raw == null) {
        _lastFailureAt[tier] = DateTime.now();
        return null;
      }
      final caps = OhosCodecCapabilities.fromMap(raw);
      if (caps.ready) {
        _lastFailureAt.remove(tier);
        _cache[tier] = caps;
      } else {
        _lastFailureAt[tier] = DateTime.now();
      }
      return caps;
    } on MissingPluginException {
      _lastFailureAt[tier] = DateTime.now();
      return null;
    } on TimeoutException {
      _lastFailureAt[tier] = DateTime.now();
      if (kDebugMode) {
        debugPrint(
          '[BiliStream] OHOS codecCapabilities(${tier.name}) timed out',
        );
      }
      return null;
    } on PlatformException catch (e) {
      _lastFailureAt[tier] = DateTime.now();
      if (kDebugMode) {
        debugPrint(
          '[BiliStream] OHOS codecCapabilities(${tier.name}) failed: ${e.message}',
        );
      }
      return null;
    } catch (_) {
      _lastFailureAt[tier] = DateTime.now();
      return null;
    }
  }

  /// Returns whether the user has NOT explicitly overridden `preferCodecs` in
  /// `GStorage.setting`. Safely defaults to `true` when Hive is uninitialized.
  static bool isDefaultPreferCodecsSetting([
    List<VideoDecodeFormatType>? configured,
  ]) {
    try {
      if (GStorage.setting.containsKey(SettingBoxKey.preferCodecs)) {
        return false;
      }
      if (configured != null &&
          GStorage.setting.containsKey(SettingBoxKey.preferCodecsCellular)) {
        return configured.length == 2 &&
            configured[0] == VideoDecodeFormatType.AVC &&
            configured[1] == VideoDecodeFormatType.AV1;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  /// Resolves the effective codec priority list for playback / stream requests.
  ///
  /// - On non-OHOS platforms, returns [configured] unchanged.
  /// - On OHOS with default settings, promotes hardware-accelerated HEVC
  ///   (`[HEVC, AVC, if (av1Hardware) AV1]`) once probed, and uses a safe
  ///   hardware-friendly order (`[AVC, HEVC]`) before probing completes.
  /// - On OHOS for >1080p streams, demotes software-only AV1
  ///   (`av1Hardware == false`) behind hardware-supported HEVC/AVC so 4K60
  ///   never burns CPU/battery in software AV1 decoding.
  static List<VideoDecodeFormatType> resolvePreferredCodecs(
    List<VideoDecodeFormatType> configured, {
    required bool isDefaultSetting,
    int? height,
  }) {
    if (!_isOhos) return configured;

    warmUp();
    final caps = cachedForHeight(height);
    final isAbove1080p = height != null && height > 1080;

    if (isDefaultSetting) {
      if (caps != null && caps.ready) {
        if (caps.hevcHardware) {
          return <VideoDecodeFormatType>[
            VideoDecodeFormatType.HEVC,
            VideoDecodeFormatType.AVC,
            if (caps.av1Hardware) VideoDecodeFormatType.AV1,
          ];
        }
        return <VideoDecodeFormatType>[
          VideoDecodeFormatType.AVC,
          if (caps.hevc) VideoDecodeFormatType.HEVC,
          if (caps.av1Hardware) VideoDecodeFormatType.AV1,
        ];
      }
      // Safe order before native probe completes: avoid software AV1.
      return const <VideoDecodeFormatType>[
        VideoDecodeFormatType.AVC,
        VideoDecodeFormatType.HEVC,
      ];
    }

    if (isAbove1080p &&
        configured.contains(VideoDecodeFormatType.AV1) &&
        caps != null &&
        caps.ready &&
        !caps.av1Hardware) {
      final result = <VideoDecodeFormatType>[
        for (final codec in configured)
          if (codec != VideoDecodeFormatType.AV1) codec,
      ];
      if (caps.hevcHardware && !result.contains(VideoDecodeFormatType.HEVC)) {
        result.add(VideoDecodeFormatType.HEVC);
      }
      if ((caps.avcHardware || caps.avc) &&
          !result.contains(VideoDecodeFormatType.AVC)) {
        result.add(VideoDecodeFormatType.AVC);
      }
      result.add(VideoDecodeFormatType.AV1);
      return result;
    }

    return configured;
  }

  /// Maps a top preferred [VideoDecodeFormatType] to Bilibili's
  /// `PlayViewUnite` `prefer_codec_type` proto enum value.
  static int preferCodecCode(VideoDecodeFormatType top) => switch (top) {
    VideoDecodeFormatType.AVC => 1,
    VideoDecodeFormatType.HEVC => 2,
    VideoDecodeFormatType.AV1 => 3,
    VideoDecodeFormatType.DVH1 => 0,
  };

  @visibleForTesting
  static void setCachedForTest(
    OhosCodecTier tier,
    OhosCodecCapabilities caps,
  ) {
    _lastFailureAt.remove(tier);
    _cache[tier] = caps;
  }

  @visibleForTesting
  static void resetForTest() {
    _cache.clear();
    _inFlight.clear();
    _lastFailureAt.clear();
    _warmUpChainScheduled = false;
    debugIsOhosOverride = null;
  }
}
