import 'package:flutter/services.dart';

/// Reported capabilities for HarmonyOS liquid glass / `UIMaterial` rendering.
class HarmonyMaterialCapabilities {
  const HarmonyMaterialCapabilities({
    required this.apiVersion,
    required this.supportsLiquidGlass,
    required this.supportsWindowBlur,
    required this.recommendedBlurSigma,
  });

  final int apiVersion;
  final bool supportsLiquidGlass;
  final bool supportsWindowBlur;
  final double recommendedBlurSigma;

  static const HarmonyMaterialCapabilities fallback = HarmonyMaterialCapabilities(
    apiVersion: 0,
    supportsLiquidGlass: false,
    supportsWindowBlur: false,
    recommendedBlurSigma: 20.0,
  );
}

/// Item pushed to the HarmonyOS `FollowUpdatesFormAbility` desktop widget.
class HarmonyFollowWidgetItem {
  const HarmonyFollowWidgetItem({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.author,
    this.publishedLabel = '',
    this.cover = '',
  });

  final String bvid;
  final int aid;
  final String title;
  final String author;
  final String publishedLabel;
  final String cover;

  Map<String, Object?> toMap() => <String, Object?>{
        'bvid': bvid,
        'aid': aid,
        'title': title,
        'author': author,
        'publishedLabel': publishedLabel,
        'cover': cover,
      };
}

/// Route payload dispatched when the user taps a `FollowUpdates` desktop card.
class HarmonyWidgetRoute {
  const HarmonyWidgetRoute({
    required this.action,
    required this.bvid,
    required this.aid,
  });

  final String action;
  final String bvid;
  final int aid;
}

/// Bridge for HarmonyOS liquid glass / window surface materials.
class HarmonyMaterialBridge {
  HarmonyMaterialBridge._();

  static const MethodChannel _channel = MethodChannel('com.piliplus.harmony/native');

  static Future<HarmonyMaterialCapabilities> getMaterialCapabilities() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>('getMaterialCapabilities');
      if (raw == null) return HarmonyMaterialCapabilities.fallback;
      return HarmonyMaterialCapabilities(
        apiVersion: (raw['apiVersion'] as num?)?.toInt() ?? 0,
        supportsLiquidGlass: raw['supportsLiquidGlass'] == true,
        supportsWindowBlur: raw['supportsWindowBlur'] == true,
        recommendedBlurSigma: (raw['recommendedBlurSigma'] as num?)?.toDouble() ?? 20.0,
      );
    } on MissingPluginException {
      return HarmonyMaterialCapabilities.fallback;
    } on PlatformException {
      return HarmonyMaterialCapabilities.fallback;
    }
  }

  /// Configures native window background tint / edge-to-edge full-screen layout.
  static Future<bool> configureWindowMaterial({
    String? backgroundHex,
    bool fullScreenLayout = true,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('configureWindowMaterial', <String, Object?>{
        'backgroundHex': ?backgroundHex,
        'fullScreenLayout': fullScreenLayout,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Bridge for HarmonyOS `FollowUpdatesFormAbility` desktop card updates and deep links.
class HarmonyWidgetBridge {
  HarmonyWidgetBridge._();

  static const MethodChannel _channel = MethodChannel('com.piliplus.harmony/widget');

  static void setRouteHandler(void Function(HarmonyWidgetRoute route)? onRoute) {
    if (onRoute == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onWidgetRoute' && call.arguments is Map) {
        final raw = call.arguments as Map<Object?, Object?>;
        onRoute(
          HarmonyWidgetRoute(
            action: raw['action']?.toString() ?? '',
            bvid: raw['bvid']?.toString() ?? '',
            aid: (raw['aid'] as num?)?.toInt() ?? 0,
          ),
        );
      }
    });
  }

  static Future<bool> publishFollowUpdates({
    required bool loggedIn,
    required List<HarmonyFollowWidgetItem> items,
    int? updatedAtMs,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('publishFollowUpdates', <String, Object?>{
        'loggedIn': loggedIn,
        'updatedAt': updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
        'items': items.map((HarmonyFollowWidgetItem e) => e.toMap()).toList(growable: false),
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> clearFollowUpdates({bool loggedIn = false}) async {
    try {
      final ok = await _channel.invokeMethod<bool>('clearFollowUpdates', <String, Object?>{
        'loggedIn': loggedIn,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<HarmonyWidgetRoute?> consumePendingRoute() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>('consumePendingRoute');
      if (raw == null) return null;
      return HarmonyWidgetRoute(
        action: raw['action']?.toString() ?? '',
        bvid: raw['bvid']?.toString() ?? '',
        aid: (raw['aid'] as num?)?.toInt() ?? 0,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
