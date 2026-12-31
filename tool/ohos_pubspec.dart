// Pure-Dart (stdlib only) HarmonyOS pubspec_overrides.yaml & ephemeral workspace
// generator for PiliPlus.
//
// Synchronized with the 91-dependency audit matrix (54 Pure Dart, 14 openharmony-sig
// OHOS forks + 3 transitive/federated OHOS overrides, 10 direct local ohos_plugins/
// bridges & shims (+ bili_harmony_native), 13 platform-only no-ops).
//
// Reads upstream `pubspec.yaml` WITHOUT ever modifying it, preserves
// non-conflicting upstream `dependency_overrides`, and generates:
//   1. `pubspec_overrides.yaml` (gitignored) mapping OHOS-incompatible plugins
//      to `openharmony-sig` OHOS forks or local `ohos_plugins/`.
//   2. Optionally an ephemeral OHOS build workspace (`--ephemeral-dir`) that
//      relaxes upstream's exact `flutter: 3.50.4` pin to `>=3.50.0` (for
//      `CPF-Flutter/flutter_flutter@oh-3.50.0-preview`, Flutter 3.50.0 + Dart 3.14.0)
//      and injects `bili_harmony_native` without touching upstream `pubspec.yaml`.
//
// Usage:
//   dart tool/ohos_pubspec.dart
//   dart tool/ohos_pubspec.dart --report --strict
//   dart tool/ohos_pubspec.dart --output pubspec_overrides.yaml
//   dart tool/ohos_pubspec.dart --ephemeral-dir .ohos_ephemeral --sdk ">=3.14.0" --flutter ">=3.50.0"

import 'dart:io';

enum PluginCategory {
  pureDart,
  ohosFork,
  localOhosPlugin,
  needsCustomBridge,
  platformNoOp,
  unknown,
}

class OverrideSpec {
  const OverrideSpec.git({
    required this.url,
    this.path,
    this.ref,
    required this.note,
    this.isTransitive = false,
  }) : localPath = null,
       versionConstraint = null;

  const OverrideSpec.path(
    this.localPath, {
    required this.note,
    this.isTransitive = false,
  }) : url = null,
       path = null,
       ref = null,
       versionConstraint = null;

  const OverrideSpec.version(
    this.versionConstraint, {
    required this.note,
    this.isTransitive = false,
  }) : url = null,
       path = null,
       ref = null,
       localPath = null;

  final String? url;
  final String? path;
  final String? ref;
  final String? localPath;
  final String? versionConstraint;
  final String note;
  final bool isTransitive;

  List<String> toYamlLines(String packageName, {String pathPrefix = ''}) {
    final lines = <String>['  # $note', '  $packageName:'];
    if (localPath != null) {
      lines.add('    path: $pathPrefix$localPath');
    } else if (url != null) {
      lines
        ..add('    git:')
        ..add('      url: $url');
      if (path != null && path!.isNotEmpty) {
        lines.add('      path: $path');
      }
      if (ref != null && ref!.isNotEmpty) {
        lines.add('      ref: $ref');
      }
    } else if (versionConstraint != null) {
      lines.add('    $versionConstraint');
    }
    return lines;
  }
}

/// Verified `openharmony-sig` GitCode OHOS plugin overrides (14 direct + 3
/// transitive/federated), synced with `@pili-sdk-audit` matrix.
/// Note: `file_picker` (v13 static API) and `native_device_orientation`
/// (PiliPlus `OrientationParams` fork) now use local `ohos_plugins/` overrides.
const Map<String, OverrideSpec> kOhosForkOverrides = <String, OverrideSpec>{
  // Direct OHOS plugin forks (14)
  'path_provider': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_packages.git',
    path: 'packages/path_provider/path_provider',
    ref: 'br_path_provider-v2.1.5_ohos',
    note: 'OHOS fork (proven in biliharmony ca439ed)',
  ),
  'url_launcher': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_packages.git',
    path: 'packages/url_launcher/url_launcher',
    ref: 'br_url_launcher-v6.3.2_ohos',
    note: 'OHOS fork (proven in biliharmony ca439ed)',
  ),
  'image_picker': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_packages.git',
    path: 'packages/image_picker/image_picker',
    ref: 'br_image_picker-v1.2.1_ohos',
    note: 'OHOS fork from openharmony-sig/flutter_packages',
  ),
  'battery_plus': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_plus_plugins.git',
    path: 'packages/battery_plus/battery_plus',
    ref: 'br_battery_plus-v7.0.0_ohos',
    note: 'OHOS fork (exact v7.0.0 major match)',
  ),
  'connectivity_plus': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_plus_plugins.git',
    path: 'packages/connectivity_plus/connectivity_plus',
    ref: 'br_connectivity_plus-v7.0.0_ohos',
    note: 'OHOS fork (exact v7.0.0 major match)',
  ),
  'device_info_plus': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_plus_plugins.git',
    path: 'packages/device_info_plus/device_info_plus',
    ref: 'br_device_info_plus-v12.3.0_ohos',
    note: 'OHOS fork (PiliPlus guards androidInfo/iosInfo with Platform.is*)',
  ),
  'package_info_plus': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_plus_plugins.git',
    path: 'packages/package_info_plus/package_info_plus',
    ref: 'br_package_info_plus-v9.0.0_ohos',
    note: 'OHOS fork (consumed transitively by catcher_2)',
  ),
  'share_plus': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_plus_plugins.git',
    path: 'packages/share_plus/share_plus',
    ref: 'br_share_plus-v12.0.1_ohos',
    note: 'OHOS fork (proven in biliharmony ca439ed; supports SharePlus.instance.share)',
  ),
  'wakelock_plus': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_wakelock_plus.git',
    path: 'wakelock_plus',
    ref: 'br_v1.6.1_ohos_pub_dev',
    note: 'OHOS fork from openharmony-sig/fluttertpc_wakelock_plus',
  ),
  'flutter_inappwebview': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_inappwebview.git',
    path: 'flutter_inappwebview',
    ref: 'br_v6.1.5_ohos',
    note: 'OHOS fork (exact v6.1.5 match)',
  ),
  'app_links': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_app_links.git',
    path: 'app_links',
    ref: 'br_7.2.2_ohos_pub_dev',
    note: 'OHOS fork (exact v7.2.2 match; monorepo subdir app_links)',
  ),
  'audio_session': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_audio_session.git',
    ref: 'br_v0.2.2_ohos',
    note: 'OHOS fork from openharmony-sig/flutter_audio_session',
  ),
  'audio_service': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_audio_service.git',
    path: 'audio_service',
    ref: 'br_v0.18.18_ohos',
    note: 'OHOS fork (compatible with PiliPlus audio_handler.dart 0.18.18 API surface)',
  ),
  'image_cropper': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_image_cropper.git',
    path: 'image_cropper',
    ref: 'br_v12.2.1_ohos',
    note: 'OHOS fork from openharmony-sig/fluttertpc_image_cropper',
  ),

  // Transitive & federated OHOS overrides (2)
  // Note: `shared_preferences` is no longer in the OHOS dependency graph now
  // that `chat_bottom_container` is overridden by our pure-Dart local plugin.
  'sqflite': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_sqflite.git',
    path: 'sqflite',
    ref: 'br_v2.4.2_ohos',
    note: 'Transitive OHOS fork (via cached_network_image_ce/flutter_cache_manager; proven in biliharmony ca439ed)',
    isTransitive: true,
  ),
  'permission_handler_ohos': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_permission_handler.git',
    path: 'permission_handler_ohos',
    ref: 'br_v13.0.2_ohos_dev',
    note: 'Federated OHOS implementation for permission_handler_platform_interface',
    isTransitive: true,
  ),
  'win32': OverrideSpec.version(
    '^5.10.1',
    note: 'Align win32 with openharmony-sig flutter_plus_plugins & win32_registry (Windows-only, unused on OHOS)',
    isTransitive: true,
  ),
};

/// Local HarmonyOS plugins & shims under `ohos_plugins/` (11 total:
/// `bili_harmony_native` + 10 direct upstream dependency overrides).
const Map<String, OverrideSpec> kLocalOhosPluginOverrides =
    <String, OverrideSpec>{
      'bili_harmony_native': OverrideSpec.path(
        'ohos_plugins/bili_harmony_native',
        note: 'Local HarmonyOS native plugin (photo gallery, systemShare, window/device, bilimpv/AVSession/PiP/AVMux, liquid glass, desktop widget)',
      ),
      'media_kit': OverrideSpec.path(
        'ohos_plugins/media_kit',
        note: 'Local OHOS media_kit bridge backed by libbilimpv.so via BiliPlayerPlugin (com.piliplus.harmony/player)',
      ),
      'media_kit_video': OverrideSpec.path(
        'ohos_plugins/media_kit_video',
        note: 'Local OHOS media_kit_video rendering Flutter Texture + subtitle overlay for libbilimpv.so',
      ),
      'media_kit_libs_video': OverrideSpec.path(
        'ohos_plugins/media_kit_libs_video',
        note: 'Local OHOS no-op package (libmpv.so + libdep.so + libbilimpv.so bundled natively in ohos/entry/libs/arm64-v8a)',
      ),
      'saver_gallery': OverrideSpec.path(
        'ohos_plugins/saver_gallery',
        note: 'Local OHOS saver_gallery bridge backed by BiliMediaExportPlugin (photoAccessHelper + DocumentViewPicker)',
      ),
      'flutter_volume_controller': OverrideSpec.path(
        'ohos_plugins/flutter_volume_controller',
        note: 'Local OHOS flutter_volume_controller bridge backed by BiliDevicePlugin (@kit.AudioKit AudioVolumeManager)',
      ),
      'screen_brightness_platform_interface': OverrideSpec.path(
        'ohos_plugins/screen_brightness_platform_interface',
        note: 'Local OHOS screen_brightness_platform_interface bridge backed by BiliDevicePlugin (@kit.ArkUI window brightness + autoReset)',
      ),
      'chat_bottom_container': OverrideSpec.path(
        'ohos_plugins/chat_bottom_container',
        note: 'Local OHOS chat_bottom_container driven by MediaQuery.viewInsetsOf(context).bottom / uiScale',
      ),
      'nativeapi': OverrideSpec.path(
        'ohos_plugins/nativeapi',
        note: 'Local pure-Dart nativeapi no-op stub (eliminates cnativeapi native_toolchain_c build hook on OHOS)',
      ),
      'file_picker': OverrideSpec.path(
        'ohos_plugins/file_picker',
        note: 'Local OHOS file_picker v13 static API shim backed by BiliMediaExportPlugin (DocumentViewPicker)',
      ),
      'native_device_orientation': OverrideSpec.path(
        'ohos_plugins/native_device_orientation',
        note: 'Local OHOS native_device_orientation shim matching PiliPlus OrientationParams fork',
      ),
      'window_manager': OverrideSpec.path(
        'ohos_plugins/window_manager',
        note: 'Local pure-Dart stub for desktop-only window_manager (eliminates nativeapi_flutter desktop compile deps on OHOS)',
      ),
      'screen_retriever': OverrideSpec.path(
        'ohos_plugins/screen_retriever',
        note: 'Local pure-Dart stub for desktop-only screen_retriever (eliminates nativeapi_flutter desktop compile deps on OHOS)',
      ),
      'tray_manager': OverrideSpec.path(
        'ohos_plugins/tray_manager',
        note: 'Local pure-Dart stub for desktop-only tray_manager (eliminates nativeapi_flutter desktop compile deps on OHOS)',
      ),
    };

/// Remaining direct native plugins still needing custom `ohos_plugins/` bridges.
/// All 7 original custom bridges (plus file_picker, native_device_orientation,
/// and nativeapi) are now implemented in `kLocalOhosPluginOverrides`.
const Map<String, String> kCustomBridgeNotes = <String, String>{};

/// 13 desktop / Android / iOS-only plugins safely unused on OHOS.
/// Note: `jni` (1.3.0) uses legacy `ffiPlugin` for android/linux/windows only
/// with no `hook/build.dart`, so upstream `jni` compiles cleanly on OHOS.
const Set<String> kPlatformNoOpPlugins = <String>{
  'audio_service_mpris',
  'dynamic_color',
  'flutter_displaymode',
  'jni',
  'live_photo_maker',
  'nm',
  'permission_handler_android',
  'permission_handler_apple',
  'webview_all_linux',
  'win32',
};

/// 54 pure-Dart / Flutter UI packages requiring no OHOS native code.
/// Note: `piliplus_share` is pure Dart internal UI/layout widgets (NOT native share).
/// `material_ui` and `cupertino_ui` require `lib/scripts/patch.ps1` on Flutter 3.50+.
const Set<String> kPureDartPackages = <String>{
  'flutter',
  'flutter_localizations',
  'archive',
  'brotli',
  'cached_network_image_ce',
  'canvas_danmaku',
  'catcher_2',
  'characters',
  'collection',
  'cookie_jar',
  'crypto',
  'cupertino_ui',
  'dio',
  'dio_http2_adapter',
  'dlna_dart',
  'easy_debounce',
  'encrypt',
  'extended_nested_scroll_view',
  'ffi',
  'fixnum',
  'fl_chart',
  'flex_seed_scheme',
  'flutter_html',
  'flutter_smart_dialog',
  'flutter_sortable_wrap',
  'flutter_staggered_grid_view',
  'flutter_svg',
  'font_awesome_flutter',
  'get',
  'hive_ce',
  'html',
  'http2',
  'intl',
  'json_annotation',
  'logger',
  'material_color_utilities',
  'material_design_icons_flutter',
  'material_ui',
  'mime',
  'path',
  'path_provider_platform_interface',
  'permission_handler_platform_interface',
  'piliplus_share',
  'pretty_qr_code',
  'protobuf',
  're_highlight',
  'stream_transform',
  'super_sliver_list',
  'synchronized',
  'uuid',
  'vector_math',
  'web_socket_channel',
  'webdav_client',
  'webview_platform_interface',
};

class ParsedPubspec {
  ParsedPubspec({
    required this.rawLines,
    required this.sdkConstraint,
    required this.flutterConstraint,
    required this.dependencies,
    required this.upstreamOverrides,
  });

  final List<String> rawLines;
  final String? sdkConstraint;
  final String? flutterConstraint;
  final List<String> dependencies;
  final Map<String, List<String>> upstreamOverrides;
}

ParsedPubspec parsePubspec(File file) {
  final lines = file.readAsLinesSync();
  String? currentSection;
  String? sdkConstraint;
  String? flutterConstraint;
  final dependencies = <String>[];
  final upstreamOverrides = <String, List<String>>{};

  String? currentOverrideName;
  List<String>? currentOverrideBlock;

  void flushOverride() {
    if (currentOverrideName != null && currentOverrideBlock != null) {
      upstreamOverrides[currentOverrideName!] = List<String>.from(
        currentOverrideBlock!,
      );
    }
    currentOverrideName = null;
    currentOverrideBlock = null;
  }

  final topLevelKey = RegExp(r'^([A-Za-z0-9_]+):\s*(.*)$');
  final level2Key = RegExp(r'^  ([A-Za-z0-9_]+):\s*(.*)$');

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      if (currentSection == 'dependency_overrides' &&
          currentOverrideBlock != null &&
          trimmed.isNotEmpty) {
        currentOverrideBlock!.add(rawLine);
      }
      continue;
    }

    final topMatch = topLevelKey.firstMatch(rawLine);
    if (topMatch != null) {
      flushOverride();
      currentSection = topMatch.group(1);
      continue;
    }

    if (currentSection == 'environment') {
      final m = level2Key.firstMatch(rawLine);
      if (m != null) {
        final k = m.group(1);
        final v = m.group(2)?.trim().replaceAll('"', '').replaceAll("'", '');
        if (k == 'sdk') sdkConstraint = v;
        if (k == 'flutter') flutterConstraint = v;
      }
      continue;
    }

    if (currentSection == 'dependencies') {
      final m = level2Key.firstMatch(rawLine);
      if (m != null) {
        dependencies.add(m.group(1)!);
      }
      continue;
    }

    if (currentSection == 'dependency_overrides') {
      final m = level2Key.firstMatch(rawLine);
      if (m != null) {
        flushOverride();
        currentOverrideName = m.group(1)!;
        currentOverrideBlock = <String>[rawLine];
      } else if (currentOverrideBlock != null) {
        currentOverrideBlock!.add(rawLine);
      }
    }
  }
  flushOverride();

  return ParsedPubspec(
    rawLines: lines,
    sdkConstraint: sdkConstraint,
    flutterConstraint: flutterConstraint,
    dependencies: dependencies,
    upstreamOverrides: upstreamOverrides,
  );
}

bool _isPlatformNoOpVersionPin(String name, OverrideSpec spec) =>
    spec.versionConstraint != null && kPlatformNoOpPlugins.contains(name);

PluginCategory classifyPackage(String name) {
  if (kLocalOhosPluginOverrides.containsKey(name)) {
    return PluginCategory.localOhosPlugin;
  }
  final ohosFork = kOhosForkOverrides[name];
  if (ohosFork != null && !_isPlatformNoOpVersionPin(name, ohosFork)) {
    return PluginCategory.ohosFork;
  }
  if (kCustomBridgeNotes.containsKey(name)) {
    return PluginCategory.needsCustomBridge;
  }
  if (kPlatformNoOpPlugins.contains(name)) return PluginCategory.platformNoOp;
  if (kPureDartPackages.contains(name)) return PluginCategory.pureDart;
  return PluginCategory.unknown;
}

String buildOverridesYaml(
  ParsedPubspec parsed, {
  String pathPrefix = '',
  bool includeTransitiveOhosForks = true,
}) {
  final out = StringBuffer()
    ..writeln(
      '# GENERATED BY tool/ohos_pubspec.dart -- DO NOT COMMIT (gitignored).',
    )
    ..writeln(
      '# Upstream pubspec.yaml remains 100% untouched for Android & daily sync.',
    )
    ..writeln('#')
    ..writeln(
      '# Upstream environment: sdk=${parsed.sdkConstraint ?? "unknown"}, flutter=${parsed.flutterConstraint ?? "unknown"}',
    )
    ..writeln(
      '# Recommended OHOS SDK: CPF-Flutter/flutter_flutter@oh-3.50.0-preview (Flutter 3.50.0 + Dart 3.14.0)',
    )
    ..writeln('dependency_overrides:');

  final emitted = <String>{};

  // 1. Local HarmonyOS plugins under ohos_plugins/
  for (final entry in kLocalOhosPluginOverrides.entries) {
    for (final line in entry.value.toYamlLines(
      entry.key,
      pathPrefix: pathPrefix,
    )) {
      out.writeln(line);
    }
    emitted.add(entry.key);
  }

  // 2. OHOS forks for direct dependencies + transitive/federated OHOS overrides
  final directSet = parsed.dependencies.toSet();
  for (final entry in kOhosForkOverrides.entries) {
    if (!directSet.contains(entry.key) &&
        !(includeTransitiveOhosForks && entry.value.isTransitive)) {
      continue;
    }
    for (final line in entry.value.toYamlLines(
      entry.key,
      pathPrefix: pathPrefix,
    )) {
      out.writeln(line);
    }
    emitted.add(entry.key);
  }

  // 3. Preserve non-conflicting upstream dependency_overrides except upstream
  //    Android/iOS/Windows platform sub-packages superseded by OHOS overrides
  //    (otherwise `pub get` still clones unused upstream git repositories).
  const skippedUpstreamOverrides = <String>{
    'media_kit_libs_android_video',
    'media_kit_libs_ios_video',
    'media_kit_libs_windows_video',
    'media_kit_native_event_loop',
    'flutter_inappwebview_android',
    'flutter_inappwebview_windows',
  };
  var wroteHeader = false;
  for (final entry in parsed.upstreamOverrides.entries) {
    if (emitted.contains(entry.key) ||
        skippedUpstreamOverrides.contains(entry.key)) {
      continue;
    }
    if (!wroteHeader) {
      out
        ..writeln('')
        ..writeln(
          '  # Preserved from upstream pubspec.yaml dependency_overrides',
        );
      wroteHeader = true;
    }
    for (final line in entry.value) {
      out.writeln(line);
    }
    emitted.add(entry.key);
  }

  return out.toString();
}

void printAuditReport(ParsedPubspec parsed) {
  final counts = <PluginCategory, List<String>>{
    for (final c in PluginCategory.values) c: <String>[],
  };
  for (final dep in parsed.dependencies) {
    counts[classifyPackage(dep)]!.add(dep);
  }

  final transitiveCount = kOhosForkOverrides.entries
      .where(
        (MapEntry<String, OverrideSpec> e) =>
            e.value.isTransitive &&
            !_isPlatformNoOpVersionPin(e.key, e.value),
      )
      .length;

  stdout
    ..writeln('=== PiliPlus OHOS Plugin Audit (from pubspec.yaml) ===')
    ..writeln('Upstream SDK:     ${parsed.sdkConstraint ?? "unspecified"}')
    ..writeln('Upstream Flutter: ${parsed.flutterConstraint ?? "unspecified"}')
    ..writeln('Total direct dependencies: ${parsed.dependencies.length}')
    ..writeln('')
    ..writeln(
      '  [Pure Dart / Flutter]  (${counts[PluginCategory.pureDart]!.length}): ${counts[PluginCategory.pureDart]!.join(", ")}',
    )
    ..writeln(
      '  [OHOS Git Forks]       (${counts[PluginCategory.ohosFork]!.length} direct + $transitiveCount transitive/federated): ${counts[PluginCategory.ohosFork]!.join(", ")}',
    )
    ..writeln(
      '  [Local ohos_plugins/]  (${counts[PluginCategory.localOhosPlugin]!.length} direct + bili_harmony_native = ${kLocalOhosPluginOverrides.length} total): ${counts[PluginCategory.localOhosPlugin]!.join(", ")}',
    )
    ..writeln(
      '  [Custom OHOS Bridge]   (${counts[PluginCategory.needsCustomBridge]!.length}): ${counts[PluginCategory.needsCustomBridge]!.join(", ")}',
    )
    ..writeln(
      '  [Platform No-Op]       (${counts[PluginCategory.platformNoOp]!.length}): ${counts[PluginCategory.platformNoOp]!.join(", ")}',
    );
  if (counts[PluginCategory.unknown]!.isNotEmpty) {
    stdout.writeln(
      '  [UNCLASSIFIED!]        (${counts[PluginCategory.unknown]!.length}): ${counts[PluginCategory.unknown]!.join(", ")}',
    );
  } else {
    stdout.writeln('  [UNCLASSIFIED!]        (0): none');
  }
}

/// Detects whether the active Flutter SDK wrapping the running Dart binary
/// reports `0.0.0-unknown` (as seen on shallow/preview `flutter_ohos_350`
/// checkouts without git version tags), where any `environment.flutter` pin
/// causes `flutter pub get` version solving to fail.
bool _detectUnknownFlutterSdkVersion() {
  try {
    final dartExe = File(Platform.resolvedExecutable);
    // <flutter_root>/bin/cache/dart-sdk/bin/dart(.exe)
    final cacheDir = dartExe.parent.parent.parent;
    final versionJson = File(
      '${cacheDir.path}${Platform.pathSeparator}flutter.version.json',
    );
    if (versionJson.existsSync()) {
      final raw = versionJson.readAsStringSync();
      if (raw.contains('0.0.0-unknown')) {
        return true;
      }
    }
    final flutterRoot = cacheDir.parent.parent;
    final versionFile = File(
      '${flutterRoot.path}${Platform.pathSeparator}version',
    );
    if (versionFile.existsSync()) {
      final raw = versionFile.readAsStringSync().trim();
      if (raw.isEmpty || raw.contains('0.0.0-unknown')) {
        return true;
      }
    }
  } catch (_) {}
  return false;
}

/// Writes an ephemeral OHOS build pubspec.yaml + pubspec_overrides.yaml into
/// [ephemeralDir] without touching the repository's upstream `pubspec.yaml`.
void writeEphemeralWorkspace({
  required Directory repoRoot,
  required Directory ephemeralDir,
  required ParsedPubspec parsed,
  required String sdkConstraint,
  required String flutterConstraint,
}) {
  if (!ephemeralDir.existsSync()) {
    ephemeralDir.createSync(recursive: true);
  }

  final normalizedFlutter = flutterConstraint.trim().toLowerCase();
  final unknownSdk = _detectUnknownFlutterSdkVersion();
  final dropFlutterPin =
      normalizedFlutter.isEmpty ||
      normalizedFlutter == 'none' ||
      normalizedFlutter == 'any' ||
      unknownSdk;

  final patched = StringBuffer();
  var inEnvironment = false;
  var inFlutter = false;
  var inFlutterAssets = false;
  var skippingAssetEntry = false;
  var skippedAssetIndent = -1;
  var injectedNativePlugin = false;
  final topLevelKey = RegExp(r'^([A-Za-z0-9_]+):');
  final level2Key = RegExp(r'^  ([A-Za-z0-9_]+):');
  final envSdkRe = RegExp(r'^  sdk:\s*');
  final envFlutterRe = RegExp(r'^  flutter:\s*');
  final shadersAssetRe = RegExp(
    r'''^(\s*)-\s*(?:path:\s*)?["']?assets/shaders/?["']?\s*(?:#.*)?$''',
  );

  for (final line in parsed.rawLines) {
    final top = topLevelKey.firstMatch(line);
    if (top != null) {
      inEnvironment = top.group(1) == 'environment';
      inFlutter = top.group(1) == 'flutter';
      inFlutterAssets = false;
      skippingAssetEntry = false;
      patched.writeln(line);
      if (top.group(1) == 'dependencies' && !injectedNativePlugin) {
        patched
          ..writeln(
            '  # Injected for ephemeral OHOS build only (upstream pubspec.yaml untouched)',
          )
          ..writeln('  bili_harmony_native:')
          ..writeln('    path: ohos_plugins/bili_harmony_native');
        injectedNativePlugin = true;
      }
      continue;
    }

    if (inEnvironment && envSdkRe.hasMatch(line)) {
      patched.writeln('  sdk: "$sdkConstraint"');
      continue;
    }
    if (inEnvironment && envFlutterRe.hasMatch(line)) {
      if (dropFlutterPin) {
        patched.writeln(
          '  # flutter constraint omitted for OHOS preview SDK '
          '(${unknownSdk ? "detected 0.0.0-unknown" : "requested $flutterConstraint"})',
        );
      } else {
        patched.writeln('  flutter: "$flutterConstraint"');
      }
      continue;
    }

    if (inFlutter) {
      final sub = level2Key.firstMatch(line);
      if (sub != null) {
        inFlutterAssets = sub.group(1) == 'assets';
        skippingAssetEntry = false;
        patched.writeln(line);
        continue;
      }
      if (inFlutterAssets) {
        final trimmed = line.trim();
        if (skippingAssetEntry) {
          if (trimmed.isNotEmpty) {
            final indent = line.length - line.trimLeft().length;
            if (indent > skippedAssetIndent) {
              continue;
            }
          }
          skippingAssetEntry = false;
        }
        final shaderMatch = shadersAssetRe.firstMatch(line);
        if (shaderMatch != null) {
          skippingAssetEntry = true;
          skippedAssetIndent = shaderMatch.group(1)!.length;
          patched.writeln(
            '${shaderMatch.group(1)}# Omitted for ephemeral OHOS HAP (~410 KB unused Anime4K GLSL shaders): $trimmed',
          );
          continue;
        }
      }
    }

    patched.writeln(line);
  }

  File('${ephemeralDir.path}${Platform.pathSeparator}pubspec.yaml')
      .writeAsStringSync(patched.toString());

  final overridesYaml = buildOverridesYaml(parsed);
  File('${ephemeralDir.path}${Platform.pathSeparator}pubspec_overrides.yaml')
      .writeAsStringSync(overridesYaml);

  final flutterSummary = dropFlutterPin
      ? (unknownSdk ? 'omitted (SDK reports 0.0.0-unknown)' : 'omitted')
      : flutterConstraint;
  stdout
    ..writeln(
      'Generated ephemeral OHOS pubspec.yaml (sdk: $sdkConstraint, flutter: $flutterSummary) & pubspec_overrides.yaml in ${ephemeralDir.path}',
    )
    ..writeln(
      'NOTE: Directory junctions for lib/, assets/, ohos/, ohos_plugins/ are managed by tool/ohos_build.ps1.',
    );
}

void main(List<String> args) {
  var pubspecPath = 'pubspec.yaml';
  var outputPath = 'pubspec_overrides.yaml';
  var reportOnly = false;
  var failOnUnknown = false;
  String? ephemeralDirPath;
  var ephemeralSdk = '>=3.14.0';
  var ephemeralFlutter = 'none';

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--report' || arg == '--report-only') {
      reportOnly = true;
    } else if (arg == '--strict' || arg == '--strict-audit') {
      failOnUnknown = true;
    } else if (arg == '--pubspec' && i + 1 < args.length) {
      pubspecPath = args[++i];
    } else if (arg == '--output' && i + 1 < args.length) {
      outputPath = args[++i];
    } else if (arg == '--ephemeral-dir' && i + 1 < args.length) {
      ephemeralDirPath = args[++i];
    } else if (arg == '--sdk' && i + 1 < args.length) {
      ephemeralSdk = args[++i];
    } else if (arg == '--flutter' && i + 1 < args.length) {
      ephemeralFlutter = args[++i];
    } else if (arg == '--help' || arg == '-h') {
      stdout
        ..writeln('Usage: dart tool/ohos_pubspec.dart [options]')
        ..writeln(
          '  --pubspec <path>         Path to upstream pubspec.yaml (default: pubspec.yaml)',
        )
        ..writeln(
          '  --output <path>          Output pubspec_overrides.yaml path (default: pubspec_overrides.yaml)',
        )
        ..writeln(
          '  --report / --report-only Print dependency classification report without writing files',
        )
        ..writeln(
          '  --strict / --strict-audit Exit non-zero if any dependency in pubspec.yaml is unclassified',
        )
        ..writeln(
          '  --ephemeral-dir <dir>    Generate ephemeral OHOS workspace pubspec + overrides',
        )
        ..writeln(
          '  --sdk <constraint>       Dart SDK constraint for --ephemeral-dir (default: ">=3.14.0")',
        )
        ..writeln(
          '  --flutter <constraint>   Flutter constraint for --ephemeral-dir (default: "none"; auto-omitted on 0.0.0-unknown SDK)',
        );
      return;
    }
  }

  final pubspecFile = File(pubspecPath);
  if (!pubspecFile.existsSync()) {
    stderr.writeln('ERROR: Cannot find $pubspecPath');
    exitCode = 2;
    return;
  }

  final parsed = parsePubspec(pubspecFile);
  printAuditReport(parsed);

  final unknowns = parsed.dependencies
      .where((String d) => classifyPackage(d) == PluginCategory.unknown)
      .toList();
  if (failOnUnknown && unknowns.isNotEmpty) {
    stderr.writeln(
      'ERROR: Unclassified dependencies in pubspec.yaml: ${unknowns.join(", ")}',
    );
    exitCode = 3;
    return;
  }

  if (reportOnly) return;

  if (ephemeralDirPath != null && ephemeralDirPath.isNotEmpty) {
    writeEphemeralWorkspace(
      repoRoot: pubspecFile.parent,
      ephemeralDir: Directory(ephemeralDirPath),
      parsed: parsed,
      sdkConstraint: ephemeralSdk,
      flutterConstraint: ephemeralFlutter,
    );
    return;
  }

  final yaml = buildOverridesYaml(parsed);
  final outFile = File(outputPath)..writeAsStringSync(yaml);
  stdout
    ..writeln('')
    ..writeln(
      'Wrote ${outFile.path} (${yaml.length} bytes). Upstream $pubspecPath was NOT modified.',
    );
}
