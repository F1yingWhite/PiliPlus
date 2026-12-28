// Pure-Dart (stdlib only) HarmonyOS pubspec_overrides.yaml & ephemeral workspace
// generator for PiliPlus.
//
// Synchronized with the 91-dependency audit matrix (54 Pure Dart, 16 openharmony-sig
// OHOS forks + 3 transitive/federated OHOS overrides, 7 custom ohos_plugins/ bridges,
// 14 platform-only no-ops).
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
  })  : localPath = null,
        versionConstraint = null;

  const OverrideSpec.path(
    this.localPath, {
    required this.note,
    this.isTransitive = false,
  })  : url = null,
        path = null,
        ref = null,
        versionConstraint = null;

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

/// Verified `openharmony-sig` GitCode OHOS plugin overrides (16 direct + 3
/// transitive/federated), synced with `@pili-sdk-audit` matrix.
const Map<String, OverrideSpec> kOhosForkOverrides = <String, OverrideSpec>{
  // Direct OHOS plugin forks (16)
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
    ref: 'br_7.2.2_ohos_pub_dev',
    note: 'OHOS fork (exact v7.2.2 match)',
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
    note: 'OHOS fork (caveat: PiliPlus fork adds Android-only RemoteAndroidPlaybackInfo; AVSession bridge also available in bili_harmony_native)',
  ),
  'native_device_orientation': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_native_device_orientation.git',
    ref: 'br_2.1.3_ohos_dev',
    note: 'OHOS fork (caveat: PiliPlus fork adds OrientationParams; thin Dart shim needed in Phase 2)',
  ),
  'file_picker': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_file_picker.git',
    ref: 'br_v10.3.8_ohos',
    note: 'OHOS fork (caveat: v13 static FilePicker.pickFiles vs v10 FilePicker.platform.pickFiles; wrap in Phase 2)',
  ),
  'image_cropper': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/fluttertpc_image_cropper.git',
    path: 'image_cropper',
    ref: 'br_v12.2.1_ohos',
    note: 'OHOS fork from openharmony-sig/fluttertpc_image_cropper',
  ),

  // Transitive & federated OHOS overrides (3)
  'shared_preferences': OverrideSpec.git(
    url: 'https://gitcode.com/openharmony-sig/flutter_packages.git',
    path: 'packages/shared_preferences/shared_preferences',
    ref: 'br_shared_preferences-v2.5.4_ohos',
    note: 'Transitive OHOS fork (via chat_bottom_container; proven in biliharmony ca439ed)',
    isTransitive: true,
  ),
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
};

/// Local HarmonyOS plugins under `ohos_plugins/`.
const Map<String, OverrideSpec> kLocalOhosPluginOverrides = <String, OverrideSpec>{
  'bili_harmony_native': OverrideSpec.path(
    'ohos_plugins/bili_harmony_native',
    note: 'Local HarmonyOS native plugin (photo gallery, systemShare, window/device, bilimpv/AVSession/PiP/AVMux, liquid glass, desktop widget)',
  ),
};

/// 7 direct native plugins requiring custom `ohos_plugins/` bridges (backed by
/// `ohos/entry/src/main/ets/bili_plugins/` and `ohos_plugins/bili_harmony_native`).
const Map<String, String> kCustomBridgeNotes = <String, String>{
  'media_kit': 'Bridged on OHOS via libbilimpv.so (BiliPlayerPlugin / HarmonyPlayerBridge)',
  'media_kit_video': 'Bridged on OHOS via Flutter Texture + libbilimpv.so (HarmonyPlayerBridge)',
  'media_kit_libs_video': 'Android/iOS/Desktop only; OHOS bundles libmpv.so + libdep.so in ohos/entry/libs/arm64-v8a',
  'saver_gallery': 'Bridged on OHOS via photoAccessHelper (BiliMediaExportPlugin / HarmonyMediaExport)',
  'flutter_volume_controller': 'Bridged on OHOS via @kit.AudioKit AudioVolumeManager (BiliDevicePlugin / HarmonyDevice)',
  'screen_brightness_platform_interface': 'Bridged on OHOS via @kit.ArkUI window brightness + setAutoReset (BiliDevicePlugin / HarmonyDevice)',
  'chat_bottom_container': 'Android/iOS keyboard height plugin; needs lightweight OHOS viewInsets shim in Phase 2',
};

/// 14 desktop / Android / iOS-only plugins safely unused on OHOS.
/// Note: `jni` and `nativeapi` use Dart `native_toolchain_c` build hooks; if
/// `flutter build hap` rejects `ohos` target in `hook/build.dart`, add no-op
/// OHOS stubs under `ohos_plugins/` and register them in `kLocalOhosPluginOverrides`.
const Set<String> kPlatformNoOpPlugins = <String>{
  'audio_service_mpris',
  'dynamic_color',
  'flutter_displaymode',
  'jni',
  'live_photo_maker',
  'nativeapi',
  'nm',
  'permission_handler_android',
  'permission_handler_apple',
  'screen_retriever',
  'tray_manager',
  'webview_all_linux',
  'win32',
  'window_manager',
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
      upstreamOverrides[currentOverrideName!] = List<String>.from(currentOverrideBlock!);
    }
    currentOverrideName = null;
    currentOverrideBlock = null;
  }

  final topLevelKey = RegExp(r'^([A-Za-z0-9_]+):\s*(.*)$');
  final level2Key = RegExp(r'^  ([A-Za-z0-9_]+):\s*(.*)$');

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      if (currentSection == 'dependency_overrides' && currentOverrideBlock != null && trimmed.isNotEmpty) {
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

PluginCategory classifyPackage(String name) {
  if (kLocalOhosPluginOverrides.containsKey(name)) return PluginCategory.localOhosPlugin;
  if (kOhosForkOverrides.containsKey(name)) return PluginCategory.ohosFork;
  if (kCustomBridgeNotes.containsKey(name)) return PluginCategory.needsCustomBridge;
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
    ..writeln('# GENERATED BY tool/ohos_pubspec.dart -- DO NOT COMMIT (gitignored).')
    ..writeln('# Upstream pubspec.yaml remains 100% untouched for Android & daily sync.')
    ..writeln('#')
    ..writeln('# Upstream environment: sdk=${parsed.sdkConstraint ?? "unknown"}, flutter=${parsed.flutterConstraint ?? "unknown"}')
    ..writeln('# Recommended OHOS SDK: CPF-Flutter/flutter_flutter@oh-3.50.0-preview (Flutter 3.50.0 + Dart 3.14.0)')
    ..writeln('dependency_overrides:');

  final emitted = <String>{};

  // 1. Local HarmonyOS plugins under ohos_plugins/
  for (final entry in kLocalOhosPluginOverrides.entries) {
    for (final line in entry.value.toYamlLines(entry.key, pathPrefix: pathPrefix)) {
      out.writeln(line);
    }
    emitted.add(entry.key);
  }

  // 2. OHOS forks for direct dependencies + transitive/federated OHOS overrides
  final directSet = parsed.dependencies.toSet();
  for (final entry in kOhosForkOverrides.entries) {
    if (!directSet.contains(entry.key) && !(includeTransitiveOhosForks && entry.value.isTransitive)) {
      continue;
    }
    for (final line in entry.value.toYamlLines(entry.key, pathPrefix: pathPrefix)) {
      out.writeln(line);
    }
    emitted.add(entry.key);
  }

  // 3. Preserve non-conflicting upstream dependency_overrides so git overrides
  //    required by PiliPlus (e.g. media_kit forks, flutter_inappwebview_android/windows)
  //    are never silently dropped.
  var wroteHeader = false;
  for (final entry in parsed.upstreamOverrides.entries) {
    if (emitted.contains(entry.key)) continue;
    if (!wroteHeader) {
      out
        ..writeln('')
        ..writeln('  # Preserved from upstream pubspec.yaml dependency_overrides');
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

  final transitiveCount = kOhosForkOverrides.values.where((OverrideSpec s) => s.isTransitive).length;

  stdout
    ..writeln('=== PiliPlus OHOS Plugin Audit (from pubspec.yaml) ===')
    ..writeln('Upstream SDK:     ${parsed.sdkConstraint ?? "unspecified"}')
    ..writeln('Upstream Flutter: ${parsed.flutterConstraint ?? "unspecified"}')
    ..writeln('Total direct dependencies: ${parsed.dependencies.length}')
    ..writeln('')
    ..writeln('  [Pure Dart / Flutter]  (${counts[PluginCategory.pureDart]!.length}): ${counts[PluginCategory.pureDart]!.join(", ")}')
    ..writeln('  [OHOS Git Forks]       (${counts[PluginCategory.ohosFork]!.length} direct + $transitiveCount transitive/federated): ${counts[PluginCategory.ohosFork]!.join(", ")}')
    ..writeln('  [Local ohos_plugins/]  (${kLocalOhosPluginOverrides.length}): ${kLocalOhosPluginOverrides.keys.join(", ")}')
    ..writeln('  [Custom OHOS Bridge]   (${counts[PluginCategory.needsCustomBridge]!.length}): ${counts[PluginCategory.needsCustomBridge]!.join(", ")}')
    ..writeln('  [Platform No-Op]       (${counts[PluginCategory.platformNoOp]!.length}): ${counts[PluginCategory.platformNoOp]!.join(", ")}');
  if (counts[PluginCategory.unknown]!.isNotEmpty) {
    stdout.writeln('  [UNCLASSIFIED!]        (${counts[PluginCategory.unknown]!.length}): ${counts[PluginCategory.unknown]!.join(", ")}');
  } else {
    stdout.writeln('  [UNCLASSIFIED!]        (0): none');
  }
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

  final patched = StringBuffer();
  var inEnvironment = false;
  var injectedNativePlugin = false;
  final topLevelKey = RegExp(r'^([A-Za-z0-9_]+):');
  final envSdkRe = RegExp(r'^  sdk:\s*');
  final envFlutterRe = RegExp(r'^  flutter:\s*');

  for (final line in parsed.rawLines) {
    final top = topLevelKey.firstMatch(line);
    if (top != null) {
      inEnvironment = top.group(1) == 'environment';
      patched.writeln(line);
      if (top.group(1) == 'dependencies' && !injectedNativePlugin) {
        patched
          ..writeln('  # Injected for ephemeral OHOS build only (upstream pubspec.yaml untouched)')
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
      patched.writeln('  flutter: "$flutterConstraint"');
      continue;
    }

    patched.writeln(line);
  }

  File('${ephemeralDir.path}${Platform.pathSeparator}pubspec.yaml')
      .writeAsStringSync(patched.toString());

  final overridesYaml = buildOverridesYaml(parsed);
  File('${ephemeralDir.path}${Platform.pathSeparator}pubspec_overrides.yaml')
      .writeAsStringSync(overridesYaml);

  stdout
    ..writeln('Generated ephemeral OHOS pubspec.yaml (sdk: $sdkConstraint, flutter: $flutterConstraint) & pubspec_overrides.yaml in ${ephemeralDir.path}')
    ..writeln('NOTE: Directory junctions for lib/, assets/, ohos/, ohos_plugins/ are managed by tool/ohos_build.ps1.');
}

void main(List<String> args) {
  var pubspecPath = 'pubspec.yaml';
  var outputPath = 'pubspec_overrides.yaml';
  var reportOnly = false;
  var failOnUnknown = false;
  String? ephemeralDirPath;
  var ephemeralSdk = '>=3.14.0';
  var ephemeralFlutter = '>=3.50.0';

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--report') {
      reportOnly = true;
    } else if (arg == '--strict') {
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
        ..writeln('  --pubspec <path>         Path to upstream pubspec.yaml (default: pubspec.yaml)')
        ..writeln('  --output <path>          Output pubspec_overrides.yaml path (default: pubspec_overrides.yaml)')
        ..writeln('  --report                 Print dependency classification report without writing files')
        ..writeln('  --strict                 Exit non-zero if any dependency in pubspec.yaml is unclassified')
        ..writeln('  --ephemeral-dir <dir>    Generate ephemeral OHOS workspace pubspec + overrides')
        ..writeln('  --sdk <constraint>       Dart SDK constraint for --ephemeral-dir (default: ">=3.14.0")')
        ..writeln('  --flutter <constraint>   Flutter constraint for --ephemeral-dir (default: ">=3.50.0")');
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
    stderr.writeln('ERROR: Unclassified dependencies in pubspec.yaml: ${unknowns.join(", ")}');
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
    ..writeln('Wrote ${outFile.path} (${yaml.length} bytes). Upstream $pubspecPath was NOT modified.');
}
