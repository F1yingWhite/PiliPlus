import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/setting/pages/display_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/audio_output_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/file_picker/lib/src/file_picker_ohos.dart';
import '../../ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart';

Directory _resolveRepoRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    final gitPath = '${dir.path}${Platform.pathSeparator}.git';
    if (Directory(gitPath).existsSync() || File(gitPath).existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      return Directory.current.absolute;
    }
    dir = parent;
  }
}

File _resolveRepoFile(String relativePath) {
  final root = _resolveRepoRoot();
  final normalized = relativePath.replaceAll('/', Platform.pathSeparator);
  final file = File('${root.path}${Platform.pathSeparator}$normalized');
  if (file.existsSync()) {
    return file;
  }
  fail(
    'Could not locate repo file "$relativePath" under repo root ${root.path}',
  );
}

String _readRepoFile(String relativePath) =>
    _resolveRepoFile(relativePath).readAsStringSync().replaceAll('\r\n', '\n');

String _extractBlock(String source, String startMarker, String endMarker) {
  final startIdx = source.indexOf(startMarker);
  expect(
    startIdx,
    isNonNegative,
    reason: 'Missing start marker "$startMarker"',
  );
  final endIdx = source.indexOf(endMarker, startIdx + startMarker.length);
  expect(
    endIdx,
    greaterThan(startIdx),
    reason: 'Missing end marker "$endMarker" after "$startMarker"',
  );
  return source.substring(startIdx, endIdx + endMarker.length);
}

class _TestListController extends CommonListController<List<String>, String> {
  _TestListController(this._fetcher);

  final Future<LoadingState<List<String>>> Function(int page) _fetcher;

  @override
  Future<LoadingState<List<String>>> customGetData() => _fetcher(page);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveTempDir;

  setUpAll(() async {
    hiveTempDir = await Directory.systemTemp.createTemp('piliplus_wave_ay_');
    Hive.init(hiveTempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
  });

  tearDownAll(() async {
    await Hive.close();
    if (hiveTempDir.existsSync()) {
      hiveTempDir.deleteSync(recursive: true);
    }
  });

  group('Wave AY1: Android Native Layer (7 files)', () {
    test(
      'MediaHelper.java uses long action and delegates playbackStateToKeyCode to AudioService.toKeyCode(action)',
      () {
        final src = _readRepoFile(
          'android/app/src/main/java/com/example/piliplus/MediaHelper.java',
        );
        expect(
          src,
          contains(
            'static RemoteAction getRemoteAction(Context context, @DrawableRes int resId, String title, long action)',
          ),
        );
        final keyCodeBlock = _extractBlock(
          src,
          'private static int playbackStateToKeyCode(long action) {',
          '}',
        );
        expect(keyCodeBlock, contains('return AudioService.toKeyCode(action);'));
      },
    );

    test(
      'AndroidHelper.java setPipActions passes PlaybackState long flags with zero (int) narrowing casts',
      () {
        final src = _readRepoFile(
          'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
        );
        final pipBlock = _extractBlock(
          src,
          'private static void setPipActions(',
          'builder.setActions(actionList);',
        );
        expect(pipBlock, contains('PlaybackState.ACTION_REWIND'));
        expect(pipBlock, contains('PlaybackState.ACTION_PAUSE'));
        expect(pipBlock, contains('PlaybackState.ACTION_PLAY'));
        expect(pipBlock, contains('PlaybackState.ACTION_FAST_FORWARD'));
        expect(pipBlock, isNot(contains('(int)')));
      },
    );

    test(
      'AndroidHelper.java fontFamilies parses font_fallback.xml & vendor fonts_customization.xml and isDomainVerified guards nulls',
      () {
        final src = _readRepoFile(
          'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
        );
        final fontBlock = _extractBlock(
          src,
          'public static String[] fontFamilies() {',
          'public static void updateDocProvider(',
        );
        expect(
          fontBlock,
          contains('parseFontFamiliesFromXml("/system/etc/font_fallback.xml", families);'),
        );
        expect(
          fontBlock,
          contains('parseFontFamiliesFromXml("/vendor/etc/fonts_customization.xml", families);'),
        );

        final verifyBlock = _extractBlock(
          src,
          'public static boolean isDomainVerified(@NonNull String domain) {',
          'public static String openUrl(',
        );
        expect(verifyBlock, contains('if (context == null) return false;'));
        expect(verifyBlock, contains('if (manager == null) return false;'));
        expect(verifyBlock, contains('if (userState == null) return false;'));
        expect(verifyBlock, contains('if (stateValue == null) return false;'));
      },
    );

    test(
      'MainActivity.kt sets HostActivity before super.onCreate and enables edge-to-edge WindowCompat & contrast flags',
      () {
        final src = _readRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/MainActivity.kt',
        );
        final onCreateBlock = _extractBlock(
          src,
          'override fun onCreate(savedInstanceState: Bundle?) {',
          'override fun onDestroy() {',
        );
        final setHostIdx = onCreateBlock.indexOf('AndroidHelper.HostActivity.set(this)');
        final superCreateIdx = onCreateBlock.indexOf('super.onCreate(savedInstanceState)');
        expect(setHostIdx, isNonNegative);
        expect(superCreateIdx, greaterThan(setHostIdx));
        expect(
          onCreateBlock,
          contains('WindowCompat.setDecorFitsSystemWindows(window, false)'),
        );
        expect(
          onCreateBlock,
          contains('window.isStatusBarContrastEnforced = false'),
        );
        expect(
          onCreateBlock,
          contains('window.isNavigationBarContrastEnforced = false'),
        );
      },
    );

    test(
      'BiliDocumentsProvider.kt validates mt:createSymlink with isWithinRoot & NUL guard and uses cross-FS copyRecursively in moveDocument',
      () {
        final src = _readRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
        );
        final symlinkBlock = _extractBlock(
          src,
          '"mt:createSymlink" -> try {',
          '"mt:setLastModified" -> try {',
        );
        expect(symlinkBlock, contains("target.contains('\\u0000')"));
        expect(
          symlinkBlock,
          contains('if (parentDir == null || !isWithinRoot(rootDir, parentDir))'),
        );
        expect(symlinkBlock, contains('if (!isWithinRoot(rootDir, resolvedTarget))'));
        expect(symlinkBlock, contains('Os.symlink(target, file.path)'));

        final moveBlock = _extractBlock(
          src,
          'override fun moveDocument(',
          'override fun renameDocument(',
        );
        expect(moveBlock, contains('if (sourceFile.renameTo(targetFile))'));
        expect(
          moveBlock,
          contains('sourceFile.copyRecursively(targetFile, overwrite = false)'),
        );
        expect(moveBlock, contains('if (deleteSafely(sourceFile))'));
      },
    );

    test(
      'BiliDocumentsProvider.kt preserves extensions in createDocument and trims trailing slash in renameDocument',
      () {
        final src = _readRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
        );
        final createBlock = _extractBlock(
          src,
          'override fun createDocument(',
          'override fun removeDocument(',
        );
        expect(
          createBlock,
          contains(r'val candidate = if (hasExtension) "$base (${i++}).$ext" else "$displayName (${i++})"'),
        );

        final renameBlock = _extractBlock(
          src,
          'override fun renameDocument(',
          'override fun getDocumentType(',
        );
        expect(
          renameBlock,
          contains("return documentId.trimEnd('/').substringBeforeLast('/').appendChild(displayName)"),
        );
      },
    );

    test(
      'proguard-rules.pro keeps mediakitandroidhelper, AndroidManifest.xml drops READ_MEDIA_*, and build.gradle.kts enables V2/V3 signing only',
      () {
        final proguard = _readRepoFile('android/app/proguard-rules.pro');
        expect(
          proguard,
          contains('-keep class com.alexmercerind.mediakitandroidhelper.** { *; }'),
        );

        final manifest = _readRepoFile(
          'android/app/src/main/AndroidManifest.xml',
        );
        expect(manifest, isNot(contains('READ_MEDIA_IMAGES')));
        expect(manifest, isNot(contains('READ_MEDIA_VIDEO')));
        expect(manifest, isNot(contains('READ_MEDIA_AUDIO')));

        final gradle = _readRepoFile('android/app/build.gradle.kts');
        expect(gradle, contains('enableV1Signing = false'));
        expect(gradle, contains('enableV2Signing = true'));
        expect(gradle, contains('enableV3Signing = true'));
      },
    );
  });

  group('Wave AY2: Android Playback, FGS, libmpv, AudioPage & PiP (7 files)', () {
    test(
      'AudioOutput.defaultValue equals audiotrack,aaudio,opensles (behavioral)',
      () {
        expect(AudioOutput.defaultValue, 'audiotrack,aaudio,opensles');
        expect(
          AudioOutput.values,
          const <AudioOutput>[
            AudioOutput.audiotrack,
            AudioOutput.aaudio,
            AudioOutput.opensles,
          ],
        );
        expect(Pref.audioOutput, 'audiotrack,aaudio,opensles');
      },
    );

    test(
      'audio_handler.dart configures androidNotificationOngoing/androidStopForegroundOnPause false and tightens updatePipActions guard',
      () {
        final src = _readRepoFile('lib/services/audio_handler.dart');
        final initBlock = _extractBlock(
          src,
          'return AudioService.init(',
          'typedef _StatusConfig =',
        );
        expect(initBlock, contains('androidNotificationOngoing: false,'));
        expect(initBlock, contains('androidStopForegroundOnPause: false,'));

        final pipBlock = _extractBlock(
          src,
          'if (Platform.isAndroid) {\n      if (onPlay == null &&',
          'else if (PlatformUtils.isOhos && OhosPipHelper.isActive)',
        );
        expect(pipBlock, contains('onPlay == null &&'));
        expect(pipBlock, contains('AndroidHelper.isPipMode ||'));
        expect(
          pipBlock,
          contains('PlPlayerController.instance?.isAutoEnterPip == true &&'),
        );
        expect(
          pipBlock,
          contains('PlPlayerController.instance?.visible == true'),
        );
      },
    );

    test(
      'storage_pref.dart configures Android videoSync audio, autosync 0, and bufferSize 16.0 while preserving OHOS/default parity',
      () {
        final src = _readRepoFile('lib/utils/storage_pref.dart');
        final videoSyncBlock = _extractBlock(
          src,
          'static String get videoSync =>',
          'static String get autosync =>',
        );
        expect(
          videoSyncBlock,
          contains("Platform.isAndroid ? 'audio' : 'display-resample'"),
        );

        final autosyncBlock = _extractBlock(
          src,
          'static String get autosync =>',
          'static CDNService get defaultCDNService',
        );
        expect(autosyncBlock, contains("SettingBoxKey.autosync, '0'"));
        expect(Pref.autosync, '0');

        final bufferBlock = _extractBlock(
          src,
          'static double get bufferSize {',
          'static double get bufferSec {',
        );
        expect(
          bufferBlock,
          contains('final defaultValue = Platform.isAndroid ? 16.0 : 4.0;'),
        );
      },
    );

    test(
      'pl_player/controller.dart suppresses transient playing:false during track-switch and uses fast absolute+keyframes seek',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final updateBlock = _extractBlock(
          src,
          'void _updatePlaybackState({Duration? position, String? debugLabel}) {',
          'void _startListeners(',
        );
        expect(
          updateBlock,
          contains('if (_processing && _autoPlay && !playerStatus.isPlaying) return;'),
        );

        final seekBlock = _extractBlock(
          src,
          'Future<void> seekTo(Duration position, {bool precise = true}) async {',
          'void _syncDanmakuSpeed(',
        );
        expect(seekBlock, contains('if (position < Duration.zero) position = Duration.zero;'));
        expect(seekBlock, contains('if (PlatformUtils.isOhos && !precise)'));
        expect(seekBlock, contains('await player?.seek(position);'));
      },
    );

    test(
      'pl_player/controller.dart sets extras["vid"] = "no" for onlyPlayAudio (not background) and sets stream-lavf-o & network-timeout 10 via setProperty',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final openBlock = _extractBlock(
          src,
          'if (!PlatformUtils.isOhos) {\n      if (dataSource is! FileSource) {',
          'Future<void>? refreshPlayer()',
        );
        expect(openBlock, contains("..setProperty(\n            'stream-lavf-o',"));
        expect(openBlock, contains("..setProperty('network-timeout', '10');"));
        expect(openBlock, contains("player.setProperty('stream-lavf-o', '');"));
        expect(
          openBlock,
          contains("if (onlyPlayAudio.value) {\n      extras['vid'] = 'no';\n    }"),
        );
        expect(openBlock, isNot(contains('isBackgroundAudioOnly')));
      },
    );

    test(
      'pl_player/controller.dart toggleDanmaku clears danmakuController and stacked dispose (_playerCount > 1) resets lock/controls/fullscreen',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final toggleBlock = _extractBlock(
          src,
          'void toggleDanmaku() {',
          'if (!tempPlayerConf) {',
        );
        expect(toggleBlock, contains('if (!newVal) {\n      danmakuController?.clear();\n    }'));

        final stackedBlock = _extractBlock(
          src,
          'if (!_isCloseAll && _playerCount > 1) {',
          'return;\n    }',
        );
        expect(stackedBlock, contains('showSystemBar(force: true);'));
        expect(stackedBlock, contains('_setFullScreen(false);'));
        expect(stackedBlock, contains('controlsLock.value = false;'));
        expect(stackedBlock, contains('showControls.value = false;'));
      },
    );

    test(
      'pl_player/view/view.dart guards Android PiP inactive & !isPipMode before isBackgroundAudioOnly while preserving vertical OSD capsules',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
        final lifecycleBlock = _extractBlock(
          src,
          'if (Platform.isAndroid && AndroidHelper.isPipMode && state == .inactive) {',
          'void _cancelActiveGesture() {',
        );
        expect(
          lifecycleBlock,
          contains('if (Platform.isAndroid && AndroidHelper.isPipMode && state == .inactive) {\n      return;\n    }'),
        );
        expect(
          lifecycleBlock,
          contains('else if (state == .paused || state == .detached)'),
        );
        expect(
          lifecycleBlock,
          contains('plPlayerController.isBackgroundAudioOnly = true;'),
        );

        final osdBlock = _extractBlock(
          src,
          'Widget _buildOsdPill({',
          'mainAxisSize: MainAxisSize.min,',
        );
        expect(osdBlock, contains('width: 42,'));
        expect(osdBlock, contains('BorderRadius.all(Radius.circular(21))'));
      },
    );

    test(
      'audio/base_controller.dart configures Android ao & activates audioSessionHandler before play; player_focus.dart delegates keyD & allows KeyUpEvent when locked',
      () {
        final audioSrc = _readRepoFile('lib/pages/audio/base_controller.dart');
        final onPlayBlock = _extractBlock(
          audioSrc,
          'Future<void> onPlay() async {',
          'Future<void> onPause(',
        );
        final setActiveIdx = onPlayBlock.indexOf('await audioSessionHandler?.setActive(true);');
        final playIdx = onPlayBlock.indexOf('await player!.play();');
        expect(setActiveIdx, isNonNegative);
        expect(playIdx, greaterThan(setActiveIdx));

        final initPlayerBlock = _extractBlock(
          audioSrc,
          'Future<void> _initPlayer() async {',
          '...Pref.initBuffer(),',
        );
        expect(
          initPlayerBlock,
          contains("if (Platform.isAndroid) 'ao': Pref.audioOutput,"),
        );

        final focusSrc = _readRepoFile('lib/pages/video/widgets/player_focus.dart');
        final lockBlock = _extractBlock(
          focusSrc,
          'bool _handleKey(BuildContext context, KeyEvent event) {',
          'final isKeyQ = key == LogicalKeyboardKey.keyQ;',
        );
        expect(lockBlock, contains('event is! KeyUpEvent &&'));

        final keyDBlock = _extractBlock(
          focusSrc,
          'case LogicalKeyboardKey.keyD:',
          'case LogicalKeyboardKey.keyP:',
        );
        expect(keyDBlock, contains('plPlayerController.toggleDanmaku();'));
      },
    );
  });

  group('Wave AY3: Android 120Hz/LTPO, Predictive Back, MediaStore, OpenUrl & Export (7 files)', () {
    test(
      'DisplayModeHelper.resolveSavedMode resolves exact match and ±1.5Hz same-resolution LTPO fallback (behavioral)',
      () {
        const mode60 = DisplayMode(
          id: 1,
          width: 1080,
          height: 2400,
          refreshRate: 60.0,
        );
        const mode120 = DisplayMode(
          id: 2,
          width: 1080,
          height: 2400,
          refreshRate: 120.0,
        );
        const mode120AltRes = DisplayMode(
          id: 3,
          width: 1440,
          height: 3200,
          refreshRate: 120.0,
        );
        final supported = <DisplayMode>[
          DisplayMode.auto,
          mode60,
          mode120,
          mode120AltRes,
        ];

        // Exact string match wins directly.
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: mode120.toString(),
            supported: supported,
            active: mode60,
          ),
          mode120,
        );

        // LTPO refresh rate drift within ±1.5Hz matches same active resolution.
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: '#99 1080x2400 @ 119.2Hz',
            supported: supported,
            active: mode60,
          ),
          mode120,
        );
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: '#99 1080x2400 @ 121.4Hz',
            supported: supported,
            active: mode60,
          ),
          mode120,
        );
      },
    );

    test(
      'DisplayModeHelper.resolveSavedMode falls back to DisplayMode.auto on null/empty/out-of-tolerance/mismatched resolution (behavioral)',
      () {
        const mode60 = DisplayMode(
          id: 1,
          width: 1080,
          height: 2400,
          refreshRate: 60.0,
        );
        const mode120 = DisplayMode(
          id: 2,
          width: 1440,
          height: 3200,
          refreshRate: 120.0,
        );
        final supported = <DisplayMode>[DisplayMode.auto, mode60, mode120];

        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: null,
            supported: supported,
            active: mode60,
          ),
          DisplayMode.auto,
        );
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: '',
            supported: supported,
            active: mode60,
          ),
          DisplayMode.auto,
        );
        // > 1.5Hz delta does not snap.
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: '#99 1080x2400 @ 90.0Hz',
            supported: supported,
            active: mode60,
          ),
          DisplayMode.auto,
        );
        // Different resolution (1440x3200 vs active 1080x2400) does not match.
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: '#99 1080x2400 @ 120.0Hz',
            supported: supported,
            active: mode60,
          ),
          DisplayMode.auto,
        );
      },
    );

    test(
      'display_mode.dart persists immediately in onChanged without fetchAll overwrite; main.dart & max_screen_size.dart apply saved mode and preserve lockTmpPadding',
      () {
        final dmSrc = _readRepoFile('lib/pages/setting/pages/display_mode.dart');
        final onChangedBlock = _extractBlock(
          dmSrc,
          'onChanged: (newMode) async {',
          'groupValue: preferred,',
        );
        expect(
          onChangedBlock,
          matches(
            RegExp(
              r'setting\.put\(\s*SettingBoxKey\.displayMode,\s*newMode\.toString\(\),?\s*\);',
            ),
          ),
        );
        final fetchBlock = _extractBlock(
          dmSrc,
          'Future<void> fetchAll() async {',
          'Future<void> init() async {',
        );
        expect(fetchBlock, isNot(contains('setting.put(')));

        final mainSrc = _readRepoFile('lib/main.dart');
        expect(mainSrc, contains('void lockTmpPadding('));
        expect(mainSrc, contains('void unlockTmpPadding()'));
        final postFrameBlock = _extractBlock(
          mainSrc,
          'WidgetsBinding.instance.addPostFrameCallback((_) {',
          'GStorage.refreshAccountTokens();',
        );
        expect(postFrameBlock, contains('DisplayModeHelper.applySavedMode()'));

        final maxScreenSrc = _readRepoFile('lib/utils/max_screen_size.dart');
        final configChangedBlock = _extractBlock(
          maxScreenSrc,
          'static void _onConfigurationChanged() {',
          'static void _initScreenSize() {',
        );
        expect(
          configChangedBlock,
          contains('unawaited(DisplayModeHelper.applySavedMode());'),
        );
      },
    );

    test(
      'ThemeUtils.getThemeData configures PredictiveBackPageTransitionsBuilder on TargetPlatform.android (behavioral)',
      () {
        final theme = ThemeUtils.getThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
          isDynamic: false,
        );
        expect(
          theme.pageTransitionsTheme.builders[TargetPlatform.android],
          isA<PredictiveBackPageTransitionsBuilder>(),
        );
      },
    );

    test(
      'image_utils.dart sniffs JPEG/PNG/GIF/WebP/ftyp/EBML magic bytes in _sniffMediaExtension and cleans temp files in finally',
      () {
        final src = _readRepoFile('lib/utils/image_utils.dart');
        final sniffBlock = _extractBlock(
          src,
          'static Future<String> _sniffMediaExtension(',
          'static Future<({String filePath, String fileName, File? tempFile})>',
        );
        // JPEG, PNG, GIF, WebP, ftyp (avif/heic/heif/mov/mp4), EBML (mkv)
        expect(sniffBlock, contains('header[0] == 0xFF'));
        expect(sniffBlock, contains('header[0] == 0x89'));
        expect(sniffBlock, contains('header[0] == 0x47'));
        expect(sniffBlock, contains('header[8] == 0x57'));
        expect(sniffBlock, contains('header[4] == 0x66'));
        expect(sniffBlock, contains('header[0] == 0x1A'));
        expect(sniffBlock, contains("return 'jpg';"));
        expect(sniffBlock, contains("return 'png';"));
        expect(sniffBlock, contains("return 'gif';"));
        expect(sniffBlock, contains("return 'webp';"));
        expect(sniffBlock, contains("return 'mkv';"));

        final prepBlock = _extractBlock(
          src,
          '_prepareAndroidMediaStoreFile({',
          'static Future<void> onShareImg(',
        );
        expect(prepBlock, contains('_sniffMediaExtension('));

        expect(src, contains('await tempFile.tryDel();'));
        expect(src, contains('for (final tempFile in tempFiles) {\n            await tempFile.tryDel();'));
      },
    );

    test(
      'android_helper.dart exposes dynamic isPipAvailable getter and openUrl multi-domain host/wildcard check with JString release in finally',
      () {
        final src = _readRepoFile('lib/utils/android/android_helper.dart');
        expect(
          src,
          contains('static bool get isPipAvailable => AndroidHelper.isPipAvailable;'),
        );
        final candidatesBlock = _extractBlock(
          src,
          'static Set<String> _domainCandidates(String url, String? domain) {',
          'static bool _isAnyDomainVerified(',
        );
        expect(candidatesBlock, contains('final candidates = <String>{host};'));
        expect(candidatesBlock, contains("..add('*.\$registrable')"));

        final verifyBlock = _extractBlock(
          src,
          'static bool _isAnyDomainVerified(Iterable<String> domains) {',
          'static bool openUrl(',
        );
        expect(verifyBlock, contains('jDomain?.release();'));

        final openBlock = _extractBlock(
          src,
          'static bool openUrl(String url, {String? domain}) {',
          'jUrl?.release();\n    }\n  }',
        );
        expect(openBlock, contains('jStr?.release();'));
        expect(openBlock, contains('jUrl?.release();'));
      },
    );

    test(
      'export_import.dart wraps FilePicker.saveFile in try/catch with ConfigArchive.exportBytes() and 导出成功/导出失败 toasts',
      () {
        final src = _readRepoFile('lib/common/widgets/dialog/export_import.dart');
        final mobileExportBlock = _extractBlock(
          src,
          'final Uint8List bytes;',
          'Future<void> _importAllDataFromArchive(',
        );
        expect(mobileExportBlock, contains('bytes = await ConfigArchive.exportBytes();'));
        expect(mobileExportBlock, contains('await FilePicker.saveFile('));
        expect(mobileExportBlock, contains("SmartDialog.showToast('导出成功');"));
        expect(mobileExportBlock, contains("SmartDialog.showToast('导出失败：\$e');"));
      },
    );
  });

  group('Wave AY4: HarmonyOS Native C++ mpv_session & bilimpv (3 files)', () {
    test(
      'mpv_session.cpp ProcessProperty sets shouldNotify on Duration, Speed, and HwdecCurrent',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
        final procBlock = _extractBlock(
          src,
          'void ProcessProperty(Session &s, const mpv_event_property &property, uint64_t cookie = 0)',
          'const mpv_node *MapValue(',
        );
        final durationBlock = _extractBlock(
          procBlock,
          'case PropertyId::Duration:',
          'case PropertyId::Speed:',
        );
        expect(durationBlock, contains('shouldNotify = true;'));

        final speedBlock = _extractBlock(
          procBlock,
          'case PropertyId::Speed:',
          'case PropertyId::Volume:',
        );
        expect(speedBlock, contains('shouldNotify = true;'));

        final hwdecBlock = _extractBlock(
          procBlock,
          'case PropertyId::HwdecCurrent:',
          'case PropertyId::Unknown:',
        );
        expect(hwdecBlock, contains('shouldNotify = true;'));
        expect(procBlock, contains('if (shouldNotify) {\n        NotifySession(s);\n    }'));
      },
    );

    test(
      'bilimpv.cpp calls StartEventLoop strictly AFTER sessions.emplace',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/bilimpv.cpp');
        final createBlock = _extractBlock(
          src,
          'bool emplaced = false;',
          '} else if (work.kind == WorkKind::Open) {',
        );
        final emplaceIdx = createBlock.indexOf(
          'work.runtime->sessions.emplace(work.id, work.session);',
        );
        final startIdx = createBlock.indexOf('StartEventLoop(work.session);');
        expect(emplaceIdx, isNonNegative);
        expect(startIdx, greaterThan(emplaceIdx));
      },
    );

    test(
      'mpv_session.cpp OpenNative resets notifyPending before loading media',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
        final openBlock = _extractBlock(
          src,
          'void OpenNative(',
          'bool EnqueueControl(',
        );
        expect(
          openBlock,
          contains('session->notifyPending.store(false, std::memory_order_release);'),
        );
      },
    );

    test(
      'mpv_session.h and bilimpv.cpp enforce adoptQueued concurrent guard',
      () {
        final hdr = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.h');
        expect(hdr, contains('bool adoptQueued = false;'));

        final cpp = _readRepoFile('ohos/entry/src/main/cpp/bilimpv.cpp');
        expect(
          cpp,
          contains('if (!work->session->preloading || work->session->adoptQueued) return Invalid(env);'),
        );
        expect(cpp, contains('work->session->adoptQueued = true;'));
        expect(cpp, contains('work->session->adoptQueued = false;'));
      },
    );

    test(
      'mpv_session.cpp ApplyCacheProfile("local") resets stream-lavf-o to empty string',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
        final localBlock = _extractBlock(
          src,
          'if (profile == "local") {',
          '} else if (profile == "live") {',
        );
        expect(
          localBlock,
          contains('SetPropertyBestEffort(s.handle, "stream-lavf-o", "");'),
        );
      },
    );
  });

  group('Wave AY5: HarmonyOS ArkTS Plugins (5 files)', () {
    test(
      'BiliPlayerPlugin.ets expands needsPolling and calls clearPreloader() on mismatch',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );
        final pollBlock = _extractBlock(
          src,
          'private needsPolling(session: OhosPlayerSession, nowMs: number): boolean {',
          'private computeDesiredTickerIntervalMs(',
        );
        expect(pollBlock, contains('session.pendingSeekRequestId > 0'));
        expect(pollBlock, contains('session.pendingPauseTarget !== null'));
        expect(pollBlock, contains('nowMs < session.pollUntilMs'));

        final adoptBlock = _extractBlock(
          src,
          'private async tryAdoptPreloader(',
          'if (!entry.opened && entry.openPromise !== null)',
        );
        expect(adoptBlock, contains('entry.videoUrl !== primaryVideo'));
        expect(adoptBlock, contains('entry.cacheProfile !== req.cacheProfile'));
        expect(adoptBlock, contains('this.clearPreloader();'));
      },
    );

    test(
      'BiliPlayerPlugin.ets assigns mpvSent* fields synchronously BEFORE await bilimpv.adopt',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );
        final adoptBlock = _extractBlock(
          src,
          'session.mpvSentAudioOnly = targetAudioOnly;',
          'await bilimpv.adopt(handle, session.surfaceId, effectiveAutoPlay);',
        );
        expect(adoptBlock, contains('session.mpvSentLavfiComplex = targetLavfi;'));
        expect(adoptBlock, contains('session.mpvSentAudioFilter = session.audioFilter;'));
        expect(adoptBlock, contains('session.mpvSentHwdecOption = entry.hwdecOption;'));
        expect(adoptBlock, contains('session.mpvSentRate = session.rate;'));
        expect(adoptBlock, contains('session.mpvSentVolume = session.volume;'));
      },
    );

    test(
      'BiliPlayerPlugin.ets probeCodecCapabilitiesAsync falls back to probeAvPlayerCodecCapabilities',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );
        final probeBlock = _extractBlock(
          src,
          'private async probeCodecCapabilitiesAsync(',
          'private probeCodecCapabilities(',
        );
        expect(
          probeBlock,
          contains('await bilimpv.codecCapabilitiesAsync(w, h, fps)'),
        );
        expect(
          probeBlock,
          contains('return this.probeAvPlayerCodecCapabilities(width, height, frameRate);'),
        );
      },
    );

    test(
      'BiliPlayerPlugin.ets bindAudioPlayer checks avAudioPendingSeek and closes videoFd/audioFd separately',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );
        final bindAudioBlock = _extractBlock(
          src,
          'private bindAudioPlayer(',
          'if (infoType === media.BufferingInfoType.BUFFERING_END)',
        );
        expect(bindAudioBlock, contains('this.clearStaleAvAudioPendingSeek(session);'));
        expect(bindAudioBlock, contains('if (session.avAudioPendingSeek) return;'));

        final fdBlock = _extractBlock(
          src,
          'if (player === session.videoPlayer) {',
          'throw err instanceof Error ? err : new Error(String(err));',
        );
        expect(fdBlock, contains('if (session.videoFd >= 0)'));
        expect(fdBlock, contains('fs.closeSync(session.videoFd)'));
        expect(fdBlock, contains('if (session.audioFd >= 0)'));
        expect(fdBlock, contains('fs.closeSync(session.audioFd)'));
      },
    );

    test(
      'BiliAvSessionPlugin.ets tracks failedMetadataCount/failedMetadataUntilMs with 30s backoff and updateSession returns Promise<boolean>',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
        );
        expect(src, contains('const METADATA_RETRY_BACKOFF_MS: number = 30000;'));
        expect(src, contains('private failedMetadataCount: number = 0;'));
        expect(src, contains('private failedMetadataUntilMs: number = 0;'));
        expect(
          src,
          contains('this.failedMetadataUntilMs = Date.now() + METADATA_RETRY_BACKOFF_MS;'),
        );
        final updateSig = _extractBlock(
          src,
          'private async updateSession(',
          'const reqGen: number = ++this.updateGen;',
        );
        expect(updateSig, contains('): Promise<boolean> {'));
      },
    );

    test(
      'BiliDevicePlugin.ets applies system bar immediately with pendingSystemColorModeSync; BiliMediaExportPlugin & BiliHarmonyNativePlugin use zero-copy toArrayBuffer, clearPickedTempFiles, and 7 lazy kit imports',
      () {
        final deviceSrc = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        );
        expect(
          deviceSrc,
          contains('private pendingSystemColorModeSync: boolean = false;'),
        );
        final colorBlock = _extractBlock(
          deviceSrc,
          'const returningToSystemFromOverride: boolean =',
          'if (method === \'moveToBackground\')',
        );
        expect(
          colorBlock,
          contains('this.applySystemBarForCurrentMode(ctx?.config.colorMode);'),
        );
        expect(
          colorBlock,
          contains('this.pendingSystemColorModeSync = returningToSystemFromOverride;'),
        );

        final exportSrc = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliMediaExportPlugin.ets',
        );
        expect(exportSrc, contains('this.toArrayBuffer(bytes)'));
        expect(exportSrc, contains("if (call.method === 'clearPickedTempFiles')"));
        expect(exportSrc, contains('private clearPickedTempFiles(): void'));

        final nativeSrc = _readRepoFile(
          'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets',
        );
        final lazyImports = RegExp(r'^import lazy \{', multiLine: true)
            .allMatches(nativeSrc)
            .length;
        expect(lazyImports, 7);
        expect(nativeSrc, contains('private toArrayBuffer(bytes: Uint8Array): ArrayBuffer'));
        expect(
          nativeSrc,
          contains('if (bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength)'),
        );
      },
    );
  });

  group('Wave AY6: HarmonyOS Dart Bridge & Plugins (4 files)', () {
    testWidgets(
      'OhosPlayerChannel.create() releases leaked session when create resolves after 5s timeout (behavioral)',
      (WidgetTester tester) async {
        const playerChannel = MethodChannel('com.piliplus.harmony/player');
        final createCompleter = Completer<Map<Object?, Object?>>();
        final releasedIds = <int>[];

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              if (call.method == 'create') {
                return createCompleter.future;
              }
              if (call.method == 'release') {
                final args = call.arguments as Map<Object?, Object?>;
                releasedIds.add((args['sessionId'] as num).toInt());
                return null;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(playerChannel, null);
        });

        final future = OhosPlayerChannel.create();
        await tester.pump(const Duration(seconds: 6));
        final handle = await future;
        expect(handle, isNull);

        // Native create finishes late: must release the leaked sessionId!
        createCompleter.complete(const <Object?, Object?>{
          'sessionId': 77,
          'textureId': 3,
        });
        await tester.pump();
        expect(releasedIds, <int>[77]);
      },
    );

    test(
      'OhosPlayerChannel.events enforces bounded EventChannel reconnect backoff (max 3 attempts) and skips retry on MissingPluginException',
      () {
        final src = _readRepoFile(
          'ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart',
        );
        expect(src, contains('static const int _maxEventRetryAttempts = 3;'));
        final retryBlock = _extractBlock(
          src,
          'static void _scheduleNativeEventsRetry() {',
          'static void _ensureNativeEventsSubscription() {',
        );
        expect(
          retryBlock,
          contains('if (_eventsRetryAttempts >= _maxEventRetryAttempts) return;'),
        );
        expect(
          retryBlock,
          contains('final delayMs = _initialEventRetryDelayMs << _eventsRetryAttempts;'),
        );
        final ensureBlock = _extractBlock(
          src,
          'static void _ensureNativeEventsSubscription() {',
          'static void _stopNativeEventsSubscription() {',
        );
        expect(ensureBlock, contains('if (error is! MissingPluginException)'));
        expect(ensureBlock, contains('_scheduleNativeEventsRetry();'));
      },
    );

    test(
      'OhosAvSessionHelper enforces bounded EventChannel reconnect backoff and cancels retry timer on cancelCommands',
      () {
        final src = _readRepoFile('lib/utils/ohos/avsession_helper.dart');
        expect(src, contains('static const int _maxCommandRetryAttempts = 3;'));
        final retryBlock = _extractBlock(
          src,
          'static void _scheduleCommandRetry() {',
          'static void _subscribeCommands() {',
        );
        expect(
          retryBlock,
          contains('if (_commandRetryAttempts >= _maxCommandRetryAttempts) return;'),
        );
        expect(
          retryBlock,
          contains('final delayMs = _initialCommandRetryDelayMs << _commandRetryAttempts;'),
        );
        final cancelBlock = _extractBlock(
          src,
          'static Future<void> cancelCommands() async {',
          'static Future<bool> updateSession({',
        );
        expect(cancelBlock, contains('_commandRetryTimer?.cancel();'));
        expect(cancelBlock, contains('_commandRetryAttempts = 0;'));
      },
    );

    test(
      'OhosAvMuxHelper defines 5s cancel guard timer, 120s stall watchdog, and 10m overall timeout',
      () {
        final src = _readRepoFile('lib/utils/ohos/avmux_helper.dart');
        expect(
          src,
          contains('static const _cancelGuardTimeout = Duration(seconds: 5);'),
        );
        expect(
          src,
          contains('static const _stallWatchdogTimeout = Duration(seconds: 120);'),
        );
        expect(
          src,
          contains('static const _overallMuxTimeout = Duration(minutes: 10);'),
        );
        final cancelTimersBlock = _extractBlock(
          src,
          'void cancelMuxTimers() {',
          'void updateProgress(',
        );
        expect(cancelTimersBlock, contains('cancelGuardTimer?.cancel();'));
        expect(cancelTimersBlock, contains('stallWatchdogTimer?.cancel();'));
        expect(cancelTimersBlock, contains('overallTimeoutTimer?.cancel();'));
      },
    );

    test(
      'FilePicker.clearTemporaryFiles() invokes clearPickedTempFiles on media_export channel (behavioral)',
      () async {
        const channel = MethodChannel('com.piliplus.harmony/media_export');
        final invoked = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (MethodCall call) async {
              invoked.add(call.method);
              if (call.method == 'clearPickedTempFiles') {
                return true;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final cleared = await FilePicker.clearTemporaryFiles();
        expect(cleared, isTrue);
        expect(invoked, <String>['clearPickedTempFiles']);
      },
    );
  });

  group('Wave AY7: Danmaku, LiveRoom & Comments (10 files)', () {
    test(
      'live_room/controller.dart clears danmakuController on disable and live_room/view.dart pauses created DanmakuController when !isPlaying',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/live_room/controller.dart');
        expect(
          ctrlSrc,
          contains('if (!newVal) {\n      danmakuController?.clear();\n    }'),
        );

        final viewSrc = _readRepoFile('lib/pages/live_room/view.dart');
        final createdBlock = _extractBlock(
          viewSrc,
          'createdController: (e) {',
          'option: option,',
        );
        expect(
          createdBlock,
          contains('if (!plPlayerController.playerStatus.isPlaying) {\n          e.pause();\n        }'),
        );
      },
    );

    test(
      'live_room/widgets/chat_panel.dart invokes refreshMsgIfNeeded() before scrollToBottom() when autoScroll resumes',
      () {
        final src = _readRepoFile('lib/pages/live_room/widgets/chat_panel.dart');
        final autoScrollBlock = _extractBlock(
          src,
          'if (autoScroll && !liveRoomController.isClosed) {',
          '});',
        );
        final refreshIdx = autoScrollBlock.indexOf('..refreshMsgIfNeeded()');
        final scrollIdx = autoScrollBlock.indexOf('..scrollToBottom()');
        expect(refreshIdx, isNonNegative);
        expect(scrollIdx, greaterThan(refreshIdx));
      },
    );

    test(
      'video/widgets/header_mixin.dart resolves plPlayerController/isFullScreen dynamically, uses divisions: 20, and early-returns on unchanged slider values',
      () {
        final src = _readRepoFile('lib/pages/video/widgets/header_mixin.dart');
        final setOptionsBlock = _extractBlock(
          src,
          'void setOptions() => plPlayerController.danmakuController?.updateOption(',
          'const EdgeInsets sliderPadding',
        );
        expect(setOptionsBlock, contains('notFullscreen: !isFullScreen,'));
        expect(
          src,
          contains('if (DanmakuOptions.danmakuLineHeight == next) return;'),
        );
        expect(
          src,
          contains('if (DanmakuOptions.danmakuDuration == next) return;'),
        );
        expect(
          src,
          contains('if (plPlayerController.danmakuOpacity.value == next) return;'),
        );
        expect(
          src,
          contains('min: 1.0,\n                        max: 3.0,\n                        divisions: 20,'),
        );
      },
    );

    test(
      'danmaku/controller.dart prefetches next segment within 15s (15000ms) lookahead window',
      () {
        final src = _readRepoFile('lib/pages/danmaku/controller.dart');
        expect(
          src,
          contains('progress % DmUtils.segLength >= DmUtils.segLength - 15000'),
        );
        final prefetchBlock = _extractBlock(
          src,
          'progress % DmUtils.segLength >= DmUtils.segLength - 15000',
          'queryDanmaku(nextSeg);',
        );
        expect(prefetchBlock, contains('final nextSeg = segmentIndex + 1;'));
        expect(
          prefetchBlock,
          contains('!_segMap.containsKey(nextSeg) && !_requestedSeg.contains(nextSeg)'),
        );
      },
    );

    test(
      'CommonListController tracks requestGen & loadMoreError (behavioral) and reply_fold_mixin.dart guards loadFoldList with requestGen',
      () async {
        final firstReq = Completer<LoadingState<List<String>>>();
        var calls = 0;
        final controller = _TestListController((int p) async {
          calls++;
          if (calls == 1) {
            return firstReq.future;
          }
          if (calls == 2) {
            return const Success<List<String>>(<String>['fresh-1']);
          }
          return const Error('network boom');
        });
        addTearDown(controller.onClose);

        // Start initial request, then reload before it settles -> stale response discarded.
        final initialFuture = controller.queryData(true);
        final genBeforeReload = controller.requestGen;
        final reloadFuture = controller.onReload();
        expect(controller.requestGen, genBeforeReload + 1);

        firstReq.complete(const Success<List<String>>(<String>['stale-0']));
        await Future.wait(<Future<void>>[initialFuture, reloadFuture]);
        expect(
          (controller.loadingState.value as Success<List<String>?>).response,
          <String>['fresh-1'],
        );
        expect(controller.loadMoreError.value, isFalse);

        // Load more failure flips loadMoreError to true without clobbering existing data.
        await controller.onLoadMore();
        expect(controller.loadMoreError.value, isTrue);
        expect(
          (controller.loadingState.value as Success<List<String>?>).response,
          <String>['fresh-1'],
        );

        final foldSrc = _readRepoFile(
          'lib/pages/common/reply/fold/reply_fold_mixin.dart',
        );
        final foldBlock = _extractBlock(
          foldSrc,
          'Future<void> loadFoldList({bool toast = true}) async {',
          'Future<void> onRefresh()',
        );
        expect(foldBlock, contains('final gen = requestGen;'));
        expect(foldBlock, contains('if (isClosed || gen != requestGen) return;'));
        expect(foldBlock, contains('if (gen == requestGen) {\n        isLoading = false;\n      }'));
      },
    );

    test(
      'reply_footer_mixin.dart provides tappable retry footer, common_dyn_page.dart keys replies with ValueKey(item.id), and reply_reply/view.dart isolates highlight per item',
      () {
        final footerSrc = _readRepoFile(
          'lib/pages/common/reply/reply_footer_mixin.dart',
        );
        final buildFooterBlock = _extractBlock(
          footerSrc,
          'Widget _buildFooter(bool isEnd, {bool hasError = false}) {',
          'Widget emptyWidget()',
        );
        expect(buildFooterBlock, contains('if (!isEnd && hasError)'));
        expect(buildFooterBlock, contains("controller.loadMoreError.value = false;"));
        expect(buildFooterBlock, contains('controller.onLoadMore();'));
        expect(buildFooterBlock, contains("'加载失败，点击重试'"));

        final dynSrc = _readRepoFile('lib/pages/common/dyn/common_dyn_page.dart');
        final buildReplyBlock = _extractBlock(
          dynSrc,
          'Widget buildReply(BuildContext context, int index, ReplyInfo item) {',
          'replyLevel: 1,',
        );
        expect(buildReplyBlock, contains('key: ValueKey(item.id),'));

        final replyReplySrc = _readRepoFile('lib/pages/video/reply_reply/view.dart');
        final highlightBlock = _extractBlock(
          replyReplySrc,
          'Widget _highlightItem(',
          'Widget _buildBody(',
        );
        expect(highlightBlock, contains('key: ValueKey(id),'));
        expect(highlightBlock, contains('controller.index.value == index'));
        expect(highlightBlock, contains('controller.colorAnimWrapper(colorScheme, child)'));
      },
    );
  });

  group('Wave AY8: Dynamics, Route Safety, Controllers & Layout (15 files)', () {
    test(
      'dynamics_tab/controller.dart & member_dynamics/controller.dart stop infinite duplicate pagination on hasMore == false, null/empty offset, or repeated offset',
      () {
        for (final path in const <String>[
          'lib/pages/dynamics_tab/controller.dart',
          'lib/pages/member_dynamics/controller.dart',
        ]) {
          final src = _readRepoFile(path);
          final block = _extractBlock(
            src,
            'List<DynamicItemModel>? getDataList(DynamicsDataModel response) {',
            'return response.items;',
          );
          expect(block, contains('response.hasMore == false ||'), reason: path);
          expect(block, contains('nextOffset == null ||'), reason: path);
          expect(block, contains('nextOffset.isEmpty ||'), reason: path);
          expect(block, contains('nextOffset == offset'), reason: path);
          expect(block, contains('isEnd = true;'), reason: path);
        }
      },
    );

    test(
      'reply_new/view.dart, search_result/view.dart, and follow_type/{followed,follow_same}/view.dart safely guard Get.arguments is Map',
      () {
        for (final path in const <String>[
          'lib/pages/video/reply_new/view.dart',
          'lib/pages/search_result/view.dart',
          'lib/pages/follow_type/followed/view.dart',
          'lib/pages/follow_type/follow_same/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : null;'),
            reason: path,
          );
        }
      },
    );

    test(
      'author_panel.dart guards null moduleAuthor and additional_panel.dart wraps full reserve Row in Builder with null guards',
      () {
        final authorSrc = _readRepoFile(
          'lib/pages/dynamics/widgets/author_panel.dart',
        );
        expect(
          authorSrc,
          contains('final moduleAuthor = item.modules.moduleAuthor;\n    if (moduleAuthor == null) {\n      return const SizedBox.shrink();\n    }'),
        );
        expect(authorSrc, contains("moduleAuthor.name ?? ''"));

        final addSrc = _readRepoFile(
          'lib/pages/dynamics/widgets/additional_panel.dart',
        );
        final reserveBlock = _extractBlock(
          addSrc,
          "case 'ADDITIONAL_TYPE_RESERVE' when (additional.reserve != null):",
          'reserve.title!,',
        );
        final builderIdx = reserveBlock.indexOf('child: Builder(');
        final rowIdx = reserveBlock.indexOf('return Row(');
        expect(builderIdx, isNonNegative);
        expect(rowIdx, greaterThan(builderIdx));
        expect(reserveBlock, contains('final btn = reserve.button;'));
      },
    );

    test(
      'dynamics_create/view.dart null-safely guards reserveCard.livePlanStartTime',
      () {
        final src = _readRepoFile('lib/pages/dynamics_create/view.dart');
        final reserveBlock = _extractBlock(
          src,
          'Widget _buildReserveItem() {',
          'Future<void> _onReserve() async {',
        );
        expect(
          reserveBlock,
          contains('if (reserveCard.livePlanStartTime case final startTime?)'),
        );
        expect(
          reserveBlock,
          contains('DateTime.fromMillisecondsSinceEpoch(startTime * 1000)'),
        );
      },
    );

    test(
      'rcmd/controller.dart guards onRefresh with if (isLoading) and search/view.dart computes mainAxisExtent in didChangeDependencies',
      () {
        final rcmdSrc = _readRepoFile('lib/pages/rcmd/controller.dart');
        final refreshBlock = _extractBlock(
          rcmdSrc,
          'Future<void> onRefresh() {',
          'void toTopAndRefresh()',
        );
        expect(
          refreshBlock,
          contains('if (isLoading) return Future.syncValue(null);'),
        );

        final searchSrc = _readRepoFile('lib/pages/search/view.dart');
        final depsBlock = _extractBlock(
          searchSrc,
          'void didChangeDependencies() {',
          'Widget build(BuildContext context)',
        );
        expect(
          depsBlock,
          contains('mainAxisExtent = 16 + MediaQuery.textScalerOf(context).scale(14);'),
        );
      },
    );

    test(
      'later/* & history/* delete child controllers on dispose and dismiss SmartStatus.loading in finally',
      () {
        final laterView = _readRepoFile('lib/pages/later/view.dart');
        expect(laterView, contains('Get.delete<LaterController>(tag: tag);'));
        expect(laterView, contains('Get.delete<LaterBaseController>();'));

        final historyView = _readRepoFile('lib/pages/history/view.dart');
        expect(historyView, contains('Get.delete<HistoryController>(tag: tag);'));
        expect(historyView, contains("Get.delete<HistoryController>(tag: 'all');"));
        expect(historyView, contains('Get.delete<HistoryBaseController>();'));

        final laterCtrl = _readRepoFile('lib/pages/later/controller.dart');
        expect(
          laterCtrl,
          contains(
            '} finally {\n'
            '          SmartDialog.dismiss(status: SmartStatus.loading);\n'
            '          _isRemoving = false;\n'
            '        }',
          ),
        );

        final historyCtrl = _readRepoFile('lib/pages/history/controller.dart');
        expect(
          historyCtrl,
          contains('} finally {\n        SmartDialog.dismiss(status: SmartStatus.loading);\n      }'),
        );
      },
    );
  });

  group('Wave AY8B: Gallery, Video Lifecycle & LiveRoom Volume (4 files)', () {
    test(
      'gallery_viewer.dart updates _padding on isFirstInit || !_hideSystemBar before locking padding',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        );
        final depsBlock = _extractBlock(
          src,
          'void didChangeDependencies() {',
          'Matrix4 _onTransform(',
        );
        expect(depsBlock, contains('final isFirstInit = _padding == null;'));
        expect(
          depsBlock,
          contains(
            'if (isFirstInit ||\n        !_hideSystemBar ||\n        (_lastOrientation != null && orientation != _lastOrientation)) {\n      _padding = padding;\n    }',
          ),
        );
      },
    );

    test(
      'video/view.dart checks iOS/OHOS PiP before .paused, Android PiP after .paused, and resets Android brightness when PlPlayerController.instance == null',
      () {
        final src = _readRepoFile('lib/pages/video/view.dart');
        final lifecycleBlock = _extractBlock(
          src,
          'void didChangeAppLifecycleState(AppLifecycleState state) {',
          'void _setPlayCallBack() {',
        );
        final iosOhosIdx = lifecycleBlock.indexOf(
          'if ((Platform.isIOS && IOSPipHelper.isActive) ||\n        (PlatformUtils.isOhos && OhosPipHelper.isActive))',
        );
        final pausedIdx = lifecycleBlock.indexOf('if (state == .paused) {');
        final androidPipIdx = lifecycleBlock.indexOf(
          'if (Platform.isAndroid && AndroidHelper.isPipMode) {',
        );
        expect(iosOhosIdx, isNonNegative);
        expect(pausedIdx, greaterThan(iosOhosIdx));
        expect(androidPipIdx, greaterThan(pausedIdx));

        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'void didPushNext() {',
        );
        expect(
          disposeBlock,
          contains('if (shouldResetAndroidBrightness && PlPlayerController.instance == null) {\n      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();\n    }'),
        );
      },
    );

    test(
      'video/controller.dart defaults missing heroTag to "" and live_room/widgets/header_control.dart uses setVolumeCapped',
      () {
        final videoCtrl = _readRepoFile('lib/pages/video/controller.dart');
        expect(
          videoCtrl,
          contains("heroTag = args['heroTag'] is String ? args['heroTag'] as String : '';"),
        );

        final liveHeader = _readRepoFile(
          'lib/pages/live_room/widgets/header_control.dart',
        );
        expect(
          liveHeader,
          contains('plPlayerController.setVolumeCapped(player, v / 100)'),
        );
      },
    );
  });
}
