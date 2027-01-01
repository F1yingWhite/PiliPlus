import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/common/widgets/expandable.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-be-regression-',
    );
    appSupportDirPath = tempDir.path;
    await GStorage.init();
  });

  tearDownAll(() async {
    await GStorage.close();
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  // =========================================================================
  // Wave BE1: Android Native PiP/Config/Shortcuts & AudioService (8 tests)
  // =========================================================================
  group(
    'Wave BE1: Android Native PiP/Config/Shortcuts & AudioService (8 tests)',
    () {
      test(
        '1. MainActivity.kt runs onConfigurationChanged callback before super and onPictureInPictureModeChanged after updating isPipMode and calling super',
        () {
          final src = _readRepoFile(
            'android/app/src/main/kotlin/com/example/piliplus/MainActivity.kt',
          );

          final cfgBlock = _extractBlock(
            src,
            'override fun onConfigurationChanged(newConfig: Configuration) {',
            'override fun onCreate(',
          );
          final cbIdx = cfgBlock.indexOf(
            'AndroidHelper.ToDart.onConfigurationChanged?.run()',
          );
          final superCfgIdx = cfgBlock.indexOf(
            'super.onConfigurationChanged(newConfig)',
          );
          expect(cbIdx, isNonNegative);
          expect(superCfgIdx, greaterThan(cbIdx));

          final pipBlock = _extractBlock(
            src,
            'override fun onPictureInPictureModeChanged(',
            '}\n}',
          );
          final setFlagIdx = pipBlock.indexOf(
            'AndroidHelper.isPipMode = isInPictureInPictureMode',
          );
          final superPipIdx = pipBlock.indexOf(
            'super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)',
          );
          final pipCbIdx = pipBlock.indexOf(
            'AndroidHelper.ToDart.onPictureInPictureModeChanged?.run()',
          );
          expect(setFlagIdx, isNonNegative);
          expect(superPipIdx, greaterThan(setFlagIdx));
          expect(pipCbIdx, greaterThan(superPipIdx));
        },
      );

      test(
        '2. AndroidHelper.java exposes ToDart.onPictureInPictureModeChanged, updatePipAspectRatio, and resets lastPipIsPlaying = false in disableAutoEnterPip',
        () {
          final src = _readRepoFile(
            'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
          );

          final toDartBlock = _extractBlock(
            src,
            'public static final class ToDart {',
            'private ToDart() {',
          );
          expect(
            toDartBlock,
            contains('public static volatile Runnable onPictureInPictureModeChanged;'),
          );

          final updateArBlock = _extractBlock(
            src,
            'public static void updatePipAspectRatio(long engineId, int width, int height) {',
            'public static void updatePipActions(',
          );
          expect(
            updateArBlock,
            contains('lastPipAspectRatio = clampPipAspectRatio(width, height);'),
          );
          expect(
            updateArBlock,
            contains('setPipActions(activity, builder, lastPipIsLive, lastPipIsPlaying);'),
          );
          expect(
            updateArBlock,
            contains('activity.setPictureInPictureParams(builder.build());'),
          );

          final disableBlock = _extractBlock(
            src,
            'public static void disableAutoEnterPip(long engineId) {',
            'public static int[] maxScreenSize()',
          );
          expect(disableBlock, contains('lastPipAutoEnter = false;'));
          expect(disableBlock, contains('lastPipIsPlaying = false;'));
        },
      );

      test(
        '3. bindings.g.dart exposes AndroidHelper\$ToDart.onPictureInPictureModeChanged and AndroidHelper.updatePipAspectRatio',
        () {
          final src = _readRepoFile('lib/utils/android/bindings.g.dart');
          expect(src, contains("r'updatePipAspectRatio'"));
          expect(src, contains('static void updatePipAspectRatio('));
          expect(src, contains("r'onPictureInPictureModeChanged'"));
          expect(
            src,
            contains('static Runnable? get onPictureInPictureModeChanged =>'),
          );
          expect(
            src,
            contains(
              'static set onPictureInPictureModeChanged(Runnable? value) =>',
            ),
          );
        },
      );

      test(
        '4. android_helper.dart and max_screen_size.dart wire pipModeNotifier, initPipModeListener(), and updatePipAspectRatio()',
        () {
          final helperSrc = _readRepoFile(
            'lib/utils/android/android_helper.dart',
          );
          expect(
            helperSrc,
            contains(
              'static final ValueNotifier<bool> pipModeNotifier = ValueNotifier<bool>(false);',
            ),
          );
          final initPipBlock = _extractBlock(
            helperSrc,
            'static void initPipModeListener() {',
            'static void biliSendCommAntifraud(',
          );
          expect(
            initPipBlock,
            contains('pipModeNotifier.value = AndroidHelper.isPipMode;'),
          );
          expect(
            initPipBlock,
            contains('AndroidHelper\$ToDart.onPictureInPictureModeChanged = func;'),
          );
          final updateArBlock = _extractBlock(
            helperSrc,
            'static void updatePipAspectRatio(int width, int height) {',
            'static void disableAutoEnterPip()',
          );
          expect(
            updateArBlock,
            contains('AndroidHelper.updatePipAspectRatio(engineId, width, height);'),
          );

          final maxSizeSrc = _readRepoFile('lib/utils/max_screen_size.dart');
          final initBlock = _extractBlock(
            maxSizeSrc,
            'static void init() {',
            'static void _onConfigurationChanged()',
          );
          expect(
            initBlock,
            contains('PiliAndroidHelper.initPipModeListener();'),
          );
        },
      );

      test(
        '5. AndroidManifest.xml, build.gradle.kts, and shortcuts.xml parameterize shortcut_action/shortcut_package across default/dev/debug flavors',
        () {
          final manifestSrc = _readRepoFile(
            'android/app/src/main/AndroidManifest.xml',
          );
          expect(
            manifestSrc,
            contains('<action android:name="\${applicationId}.SHORTCUT" />'),
          );

          final gradleSrc = _readRepoFile('android/app/build.gradle.kts');
          expect(gradleSrc, contains('resValues = true'));
          expect(
            gradleSrc,
            contains(
              'resValue("string", "shortcut_action", "com.example.piliplus.SHORTCUT")',
            ),
          );
          expect(
            gradleSrc,
            contains(
              'resValue("string", "shortcut_package", "com.example.piliplus")',
            ),
          );
          expect(
            gradleSrc,
            contains(
              'resValue("string", "shortcut_action", "com.example.piliplus.dev.SHORTCUT")',
            ),
          );
          expect(
            gradleSrc,
            contains(
              'resValue("string", "shortcut_package", "com.example.piliplus.dev")',
            ),
          );
          expect(
            gradleSrc,
            contains(
              'resValue("string", "shortcut_action", "com.example.piliplus.debug.SHORTCUT")',
            ),
          );
          expect(
            gradleSrc,
            contains(
              'resValue("string", "shortcut_package", "com.example.piliplus.debug")',
            ),
          );

          final shortcutsSrc = _readRepoFile(
            'android/app/src/main/res/xml-v25/shortcuts.xml',
          );
          expect(
            shortcutsSrc,
            contains('android:action="@string/shortcut_action"'),
          );
          expect(
            shortcutsSrc,
            contains('android:targetPackage="@string/shortcut_package"'),
          );
          expect(
            shortcutsSrc,
            contains('android:targetClass="com.example.piliplus.MainActivity"'),
          );
        },
      );

      test(
        '6. display_mode.dart coalesces concurrent applySavedMode() requests with _pendingReapply do-while loop',
        () {
          final src = _readRepoFile(
            'lib/pages/setting/pages/display_mode.dart',
          );
          expect(src, contains('static bool _pendingReapply = false;'));
          final applyBlock = _extractBlock(
            src,
            'static Future<void> applySavedMode() async {',
            'class SetDisplayMode extends StatefulWidget',
          );
          expect(applyBlock, contains('if (_isApplying) {'));
          expect(applyBlock, contains('_pendingReapply = true;'));
          expect(applyBlock, contains('do {'));
          expect(applyBlock, contains('_pendingReapply = false;'));
          expect(applyBlock, contains('} while (_pendingReapply);'));
        },
      );

      test(
        '7. audio_handler.dart maintains _stopped guard across stop(), onUpdateState(), onVideoDetailChange(), onVideoDetailDispose(), and clear()',
        () {
          final src = _readRepoFile('lib/services/audio_handler.dart');
          expect(src, contains('bool _stopped = false;'));

          final stopBlock = _extractBlock(
            src,
            'Future<void> stop() async {',
            'Future<void> seek(Duration position)',
          );
          expect(stopBlock, contains('_stopped = true;'));

          final updateBlock = _extractBlock(
            src,
            'void onUpdateState(',
            'bool get _hasEpisodes',
          );
          expect(updateBlock, contains('if (status == PlayerStatus.playing) {'));
          expect(updateBlock, contains('_stopped = false;'));
          expect(updateBlock, contains('} else if (_stopped) {'));

          final changeBlock = _extractBlock(
            src,
            'void onVideoDetailChange(',
            'bool get _hasActiveSession',
          );
          expect(changeBlock, contains('_stopped = false;'));

          final disposeBlock = _extractBlock(
            src,
            'void onVideoDetailDispose(String herotag) {',
            'void clearIfNeeded()',
          );
          expect(
            disposeBlock,
            contains('if (!_stopped && !playbackState.isClosed) {'),
          );

          final clearBlock = _extractBlock(
            src,
            'void clear() {',
            'const _refresh = MediaControl(',
          );
          expect(clearBlock, contains('_stopped = false;'));
        },
      );

      test(
        '8. audio_handler.dart re-emits mediaItem on Android 13-17 notification permission grant when session is active',
        () {
          final src = _readRepoFile('lib/services/audio_handler.dart');
          final permBlock = _extractBlock(
            src,
            'void _ensureAndroidNotificationPermission() {',
            'Future<void> play()',
          );
          expect(permBlock, contains('DeviceUtils.sdkInt < 33'));
          expect(permBlock, contains('final req = await Permission.notification.request();'));
          expect(permBlock, contains('req.isGranted'));
          expect(permBlock, contains('!mediaItem.isClosed'));
          expect(permBlock, contains('mediaItem.valueOrNull != null'));
          expect(permBlock, contains('AudioProcessingState.idle'));
          expect(permBlock, contains('mediaItem.add(mediaItem.valueOrNull);'));
        },
      );
    },
  );

  // =========================================================================
  // Wave BE2: HarmonyOS C++ & ArkTS Player/AVSession/Gallery Export (10 tests)
  // =========================================================================
  group(
    'Wave BE2: HarmonyOS C++ & ArkTS Player/AVSession/Gallery Export (10 tests)',
    () {
      test(
        '9. mpv_session.cpp clears s.lastHttpStatus = 0 on non-HTTP failure.status == 0 and on dash.cdnSwitch',
        () {
          final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
          final logBlock = _extractBlock(
            src,
            'case MPV_EVENT_LOG_MESSAGE: {',
            'case MPV_EVENT_PROPERTY_CHANGE:',
          );
          expect(logBlock, contains('if (failure.status == 403 || failure.status == 410) {'));
          expect(logBlock, contains('} else if (failure.status == 0) {'));
          expect(logBlock, contains('s.lastHttpStatus = 0;'));

          final cdnBlock = _extractBlock(
            logBlock,
            'if (std::sscanf(message->text, "Bili DASH CDN %7s index=%d offset=%lld"',
            '"dash.cdnSwitch track=%{public}s route=%{public}d offset=%{public}lld"',
          );
          expect(cdnBlock, contains('s.lastHttpStatus = 0;'));
        },
      );

      test(
        '10. mpv_session.cpp stays at the exact 20 mpv_* C API symbol ceiling',
        () {
          final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
          final symbols = RegExp(r'\b(mpv_[a-z0-9_]+)\s*\(')
              .allMatches(src)
              .map((m) => m.group(1)!)
              .toSet();
          expect(
            symbols.length,
            equals(20),
            reason: 'Expected exactly 20 mpv_* C API symbols, got ${symbols.length}: $symbols',
          );
        },
      );

      test(
        '11. BiliPlayerPlugin.ets audio-mode handler does NOT overwrite mpvSentAudioOnly and onAppBackground has zero vid=no',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );
          final audioModeBlock = _extractBlock(
            src,
            "} else if (ev.kind === 'audio-mode') {",
            "} else if (ev.kind === 'end-file') {",
          );
          expect(
            audioModeBlock,
            contains('session.mpvAudioOnlyActive = ev.request === 1;'),
          );
          expect(
            audioModeBlock,
            isNot(contains('mpvSentAudioOnly')),
          );

          final bgBlock = _extractBlock(
            src,
            'public onAppBackground(): void {',
            'public onAppForeground(): void {',
          );
          expect(bgBlock, isNot(contains('vid=no')));
          expect(bgBlock, isNot(contains("'vid'")));
          expect(bgBlock, isNot(contains('audioOnly')));
        },
      );

      test(
        '12. BiliPlayerPlugin.ets openMedia resets pendingSeek* and avPendingSeek synchronously BEFORE first await',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );
          final openBlock = _extractBlock(
            src,
            'private async openMedia(',
            'private async openMediaMpv(',
          );
          final firstAwait = openBlock.indexOf('await ');
          expect(firstAwait, greaterThan(0));
          final syncPrefix = openBlock.substring(0, firstAwait);
          expect(syncPrefix, contains('session.pendingSeekRequestId = 0;'));
          expect(syncPrefix, contains('session.pendingSeekTargetMs = 0;'));
          expect(syncPrefix, contains('session.pendingSeekAtMs = 0;'));
          expect(syncPrefix, contains('session.pendingSeekPrecise = false;'));
          expect(syncPrefix, contains('session.avPendingSeek = false;'));
        },
      );

      test(
        '13. BiliPlayerPlugin.ets openMediaMpvSerialized, tryAdoptPreloader, and prepareCurrentCandidate preserve in-flight seeks and call disposePlayers(session, true)',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );

          final serializedBlock = _extractBlock(
            src,
            'private async openMediaMpvSerialized(',
            'private normalizeHwdecOption(',
          );
          expect(
            serializedBlock,
            isNot(contains('session.pendingSeekRequestId = 0;')),
          );
          expect(
            serializedBlock,
            contains('const effectiveStart: number = session.pendingSeekAtMs > 0'),
          );

          final adoptBlock = _extractBlock(
            src,
            'private async tryAdoptPreloader(',
            'private onMpvNotify(',
          );
          expect(
            adoptBlock,
            isNot(contains('session.pendingSeekRequestId = 0;')),
          );
          expect(
            adoptBlock,
            isNot(contains('session.pendingSeekAtMs = 0;')),
          );

          final prepareBlock = _extractBlock(
            src,
            'private async prepareCurrentCandidate(',
            'const videoUrl: string =',
          );
          expect(prepareBlock, contains('await this.disposePlayers(session, true);'));
          expect(
            prepareBlock,
            contains('if (session.pendingSeekRequestId > 0 || session.pendingSeekAtMs > 0) {'),
          );
          expect(prepareBlock, contains('session.avPendingSeek = true;'));

          final disposePlayersBlock = _extractBlock(
            src,
            'private async disposePlayers(',
            'const releases: Array<Promise<void>> = [];',
          );
          expect(disposePlayersBlock, contains('preservePendingSeek: boolean = false'));
          expect(disposePlayersBlock, contains('if (!preservePendingSeek) {'));
        },
      );

      test(
        '14. BiliPlayerPlugin.ets fallbackSessionToAvPlayer wraps prepareCurrentCandidate in try/catch and emits emitTerminalAvVideoError',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );
          final fbBlock = _extractBlock(
            src,
            'private async fallbackSessionToAvPlayer(',
            'private pollMpvSession(',
          );
          expect(fbBlock, contains('try {'));
          expect(fbBlock, contains('await this.prepareCurrentCandidate(session, version);'));
          expect(fbBlock, contains('} catch (err) {'));
          expect(
            fbBlock,
            contains('this.emitTerminalAvVideoError(session, -4, String(err));'),
          );
        },
      );

      test(
        '15. BiliPlayerPlugin.ets AVPlayer vp paused handler skips marking session paused when appBackgrounded with active audioPlayer',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );
          final pausedBlock = _extractBlock(
            src,
            "} else if (state === 'paused') {",
            "} else if (state === 'completed') {",
          );
          expect(
            pausedBlock,
            contains(
              "!(this.appBackgrounded && session.audioPlayer !== null && session.audioPlayerState === 'playing')",
            ),
          );
        },
      );

      test(
        '16. BiliPlayerPlugin.ets captureSurfaceFrame rotates pixelMap via pixelMap.rotate(session.rotation) for 90/180/270',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );
          final capBlock = _extractBlock(
            src,
            'private async captureSurfaceFrame(',
            'private async disposePlayers(',
          );
          expect(
            capBlock,
            contains('if (session.rotation === 90 || session.rotation === 180 || session.rotation === 270) {'),
          );
          expect(capBlock, contains('await pixelMap.rotate(session.rotation);'));
        },
      );

      test(
        '17. BiliAvSessionPlugin.ets gates trailing setBackgroundAudio in updateSession with bgGen counter',
        () {
          final src = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
          );
          expect(src, contains('private bgGen: number = 0;'));

          final detachBlock = _extractBlock(
            src,
            'onDetachedFromAbility(): void {',
            'onMethodCall(',
          );
          expect(detachBlock, contains('this.bgGen++;'));

          final methodBlock = _extractBlock(
            src,
            "if (call.method === 'setBackgroundAudio') {",
            "if (call.method === 'release') {",
          );
          expect(methodBlock, contains('this.bgGen++;'));

          final updateBlock = _extractBlock(
            src,
            'private async updateSession(',
            'private async syncMetadata(',
          );
          expect(updateBlock, contains('const bgReqGen: number = ++this.bgGen;'));
          expect(updateBlock, contains('if (bgReqGen === this.bgGen) {'));
          expect(
            updateBlock,
            contains('await this.setBackgroundAudio(keepBackground && playing);'),
          );
        },
      );

      test(
        '18. HarmonyOS gallery export applies sanitizeGalleryTitle in requestGalleryCreationUri and has ZERO bare 14000011 cancel matching across all 4 files',
        () {
          const mediaExportPath =
              'ohos/entry/src/main/ets/bili_plugins/BiliMediaExportPlugin.ets';
          const nativePluginPath =
              'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets';
          const saverGalleryPath =
              'ohos_plugins/saver_gallery/lib/src/saver_gallery_ohos.dart';
          const avMuxPath = 'lib/utils/ohos/avmux_helper.dart';

          final mediaExportSrc = _readRepoFile(mediaExportPath);
          final nativePluginSrc = _readRepoFile(nativePluginPath);
          final saverGallerySrc = _readRepoFile(saverGalleryPath);
          final avMuxSrc = _readRepoFile(avMuxPath);

          for (final entry in {
            mediaExportPath: mediaExportSrc,
            nativePluginPath: nativePluginSrc,
          }.entries) {
            final reqBlock = _extractBlock(
              entry.value,
              'private async requestGalleryCreationUri(',
              'return uris.length > 0 ? uris[0] : \'\';',
            );
            expect(
              reqBlock,
              contains('const safeTitle: string = this.sanitizeGalleryTitle(title);'),
              reason: '${entry.key} must sanitize gallery title before dialog creation',
            );
            expect(
              reqBlock,
              contains('title: safeTitle,'),
              reason: '${entry.key} must pass safeTitle to dialog config',
            );
          }

          for (final entry in {
            mediaExportPath: mediaExportSrc,
            nativePluginPath: nativePluginSrc,
            saverGalleryPath: saverGallerySrc,
            avMuxPath: avMuxSrc,
          }.entries) {
            expect(
              entry.value,
              isNot(contains('14000011')),
              reason: '${entry.key} must not match bare 14000011 error code as user cancel',
            );
          }
        },
      );
    },
  );

  // =========================================================================
  // Wave BE3: PlPlayerController, PLVideoPlayer, BottomControl (8 tests)
  // =========================================================================
  group(
    'Wave BE3: PlPlayerController, PLVideoPlayer, BottomControl (8 tests)',
    () {
      test(
        '19. pl_player/controller.dart stacked dispose() cancels _errorRetryTimer and resets _errorRetryIsExternalAudio, _lastErrorRetryAt, and _lastPipAspectRatio',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          final stackedBlock = _extractBlock(
            src,
            'if (!_isCloseAll && _playerCount > 1) {',
            '_playerCount -= 1;',
          );
          expect(stackedBlock, contains('_errorRetryTimer?.cancel();'));
          expect(stackedBlock, contains('_errorRetryTimer = null;'));
          expect(stackedBlock, contains('_errorRetryIsExternalAudio = false;'));
          expect(stackedBlock, contains('_lastErrorRetryAt = null;'));
          expect(stackedBlock, contains('_lastPipAspectRatio = null;'));
        },
      );

      test(
        '20. pl_player/controller.dart clears _inSourceRefresh = false before player.open and exposes isStartingPlayback',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          expect(
            src,
            contains('bool get isStartingPlayback => _processing && _autoPlay;'),
          );
          final openBlock = _extractBlock(
            src,
            'BiliStreamEngine.applyMediaHeaders(player, dataSource);',
            'Future<void>? refreshPlayer()',
          );
          final resetIdx = openBlock.indexOf('_inSourceRefresh = false;');
          final openIdx = openBlock.indexOf('await player.open(');
          expect(resetIdx, isNonNegative);
          expect(openIdx, greaterThan(resetIdx));
        },
      );

      test(
        '21. pl_player/controller.dart provides synchronous exitFullScreenForRoutePush()',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          final exitBlock = _extractBlock(
            src,
            'void exitFullScreenForRoutePush() {',
            'Future<void> triggerFullScreen({',
          );
          expect(exitBlock, isNot(contains('async')));
          expect(exitBlock, contains('if (isPipMode) {'));
          expect(exitBlock, contains('_pendingOrientationResetAfterPip = true;'));
          expect(exitBlock, contains('_setFullScreen(false);'));
        },
      );

      test(
        '22. pl_player/controller.dart syncs Android pause state with zero lag before _disableAutoEnterPip()',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          final playingBlock = _extractBlock(
            src,
            'stream.playing.listen((bool playing) {',
            '///completed',
          );
          final pauseBranch = _extractBlock(
            playingBlock,
            'playerStatus = playerStatusRx.value = .paused;',
            '_updateIOSPip();',
          );
          final syncIdx = pauseBranch.indexOf(
            "if (Platform.isAndroid && (isPipMode || !isSeeking.value)) {",
          );
          final updateIdx = pauseBranch.indexOf(
            "_updatePlaybackState(debugLabel: 'onVideoPaused');",
          );
          final disableIdx = pauseBranch.indexOf('_disableAutoEnterPip();');
          expect(syncIdx, isNonNegative);
          expect(updateIdx, greaterThan(syncIdx));
          expect(disableIdx, greaterThan(updateIdx));
        },
      );

      test(
        '23. pl_player/controller.dart listens to stream.size on Android and calls PiliAndroidHelper.updatePipAspectRatio with deduplication',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          final sizeBlock = _extractBlock(
            src,
            'stream.size.listen(((int, int) size) {',
            'if (kDebugMode)',
          );
          expect(sizeBlock, contains('if (_lastPipAspectRatio != size) {'));
          expect(sizeBlock, contains('_lastPipAspectRatio = size;'));
          expect(
            sizeBlock,
            contains('PiliAndroidHelper.updatePipAspectRatio(w, h);'),
          );
        },
      );

      test(
        '24. pl_player/view/view.dart closes _brightnessValue, _brightnessIndicator, showRestoreScaleBtn, _dmOffset in dispose() and closes _convertWebp progress in finally',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
          final disposeBlock = _extractBlock(
            src,
            '    _brightnessValue.close();',
            '    super.dispose();',
          );
          expect(disposeBlock, contains('_brightnessValue.close();'));
          expect(disposeBlock, contains('_brightnessIndicator.close();'));
          expect(disposeBlock, contains('showRestoreScaleBtn.close();'));
          expect(disposeBlock, contains('_dmOffset.close();'));

          final webpFinallyBlock = _extractBlock(
            src,
            '        } finally {\n          mpv.dispose();',
            'if (isPlay && mounted) ctr.play();',
          );
          expect(webpFinallyBlock, contains('progress.close();'));
        },
      );

      test(
        '25. pl_player/view/view.dart hides controls on Android PiP enter via pipModeNotifier and preserves vertical frosted-glass OSD capsules',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
          expect(
            src,
            contains('PiliAndroidHelper.pipModeNotifier.addListener(_onAndroidPipModeChanged);'),
          );
          expect(
            src,
            contains('PiliAndroidHelper.pipModeNotifier.removeListener('),
          );
          final pipCbBlock = _extractBlock(
            src,
            'void _onAndroidPipModeChanged() {',
            '@override\n  void initState()',
          );
          expect(pipCbBlock, contains('if (PiliAndroidHelper.pipModeNotifier.value) {'));
          expect(pipCbBlock, contains('plPlayerController.controls = false;'));

          final osdBlock = _extractBlock(
            src,
            'Widget _buildOsdPill({',
            'Icon(icon, color: Colors.white, size: 17.0),',
          );
          expect(osdBlock, contains('color: _kOsdSurfaceColor,'));
          expect(osdBlock, contains('borderRadius: const BorderRadius.all(Radius.circular(21)),'));
          expect(osdBlock, contains('FractionallySizedBox('));
          expect(osdBlock, contains('alignment: Alignment.bottomCenter,'));
        },
      );

      test(
        '26. pl_player/view/view.dart and bottom_control.dart isolate ProgressBar inside its own RepaintBoundary',
        () {
          final viewSrc = _readRepoFile('lib/plugin/pl_player/view/view.dart');
          final viewProgBlock = _extractBlock(
            viewSrc,
            'return RepaintBoundary(\n                  child: Stack(',
            'if (plPlayerController.enableBlock)',
          );
          expect(
            viewProgBlock,
            contains('RepaintBoundary(\n                        child: Obx(\n                          () => ProgressBar('),
          );

          final bottomSrc = _readRepoFile(
            'lib/plugin/pl_player/widgets/bottom_control.dart',
          );
          final bottomProgBlock = _extractBlock(
            bottomSrc,
            'child: RepaintBoundary(\n                child: Stack(',
            'if (controller.enableBlock)',
          );
          expect(
            bottomProgBlock,
            contains('RepaintBoundary(\n                      child: Obx(\n                        () => ProgressBar('),
          );
        },
      );
    },
  );

  // =========================================================================
  // Wave BE4: Video/Live PiP, Brightness Fallback & Danmaku (7 tests)
  // =========================================================================
  group(
    'Wave BE4: Video/Live PiP, Brightness Fallback & Danmaku (7 tests)',
    () {
      test(
        '27. video/view.dart calls exitFullScreenForRoutePush() in didPushNext, listens to pipModeNotifier, and passes Object.hash(theme, _isPipMode)',
        () {
          final src = _readRepoFile('lib/pages/video/view.dart');
          expect(
            src,
            contains('PiliAndroidHelper.pipModeNotifier.addListener(_onAndroidPipModeChanged);'),
          );
          expect(
            src,
            contains('PiliAndroidHelper.pipModeNotifier.removeListener('),
          );
          final pushNextBlock = _extractBlock(
            src,
            'void didPushNext() {',
            'void didPopNext() {',
          );
          expect(pushNextBlock, contains('..exitFullScreenForRoutePush()'));
          expect(src, contains('theme: Object.hash(theme, _isPipMode),'));
        },
      );

      test(
        '28. video/view.dart pauses danmaku unconditionally on .paused, uses dividerBorderColor, sets height: 40 on back buttons, and snaps opacity >= 0.999 to 1.0',
        () {
          final src = _readRepoFile('lib/pages/video/view.dart');
          final pausedBlock = _extractBlock(
            src,
            'if (state == .paused) {',
            'introController.cancelTimer();',
          );
          expect(pausedBlock, contains('ctr.danmakuController?.pause();'));
          expect(src, contains('color: colorScheme.dividerBorderColor,'));
          expect(
            src,
            contains('rawOpacity >= 0.999 ? 1.0 : rawOpacity'),
          );
          final backBtnBlock = _extractBlock(
            src,
            'leading: Row(',
            'content: playBtn,',
          );
          expect(
            RegExp(r'height:\s*40').allMatches(backBtnBlock).length,
            greaterThanOrEqualTo(2),
          );
        },
      );

      test(
        '29. live_room/view.dart calls exitFullScreenForRoutePush() in didPushNext, wires pipModeNotifier, and flushes pending orientation reset across metrics/lifecycle/PiP exit',
        () {
          final src = _readRepoFile('lib/pages/live_room/view.dart');
          expect(
            src,
            contains('PiliAndroidHelper.pipModeNotifier.addListener(_onAndroidPipModeChanged);'),
          );
          expect(
            src,
            contains('PiliAndroidHelper.pipModeNotifier.removeListener('),
          );
          final pipCbBlock = _extractBlock(
            src,
            'void _onAndroidPipModeChanged() {',
            'void _setPlayCallBack()',
          );
          expect(
            pipCbBlock,
            contains('plPlayerController.flushPendingOrientationResetAfterPip();'),
          );

          final pushNextBlock = _extractBlock(
            src,
            'void didPushNext() {',
            'super.didPushNext();',
          );
          expect(
            pushNextBlock,
            contains('plPlayerController.exitFullScreenForRoutePush();'),
          );

          final metricsBlock = _extractBlock(
            src,
            'void didChangeMetrics() {',
            'void didChangeAppLifecycleState(',
          );
          expect(
            metricsBlock,
            contains('plPlayerController.flushPendingOrientationResetAfterPip();'),
          );

          final lifecycleBlock = _extractBlock(
            src,
            'void didChangeAppLifecycleState(AppLifecycleState state) {',
            'Widget build(BuildContext context)',
          );
          expect(
            lifecycleBlock,
            contains('plPlayerController.flushPendingOrientationResetAfterPip();'),
          );
        },
      );

      test(
        '30. live_room/view.dart preserves danmaku stream during desktop PiP via stopDM: !plPlayerController.isDesktopPip',
        () {
          final src = _readRepoFile('lib/pages/live_room/view.dart');
          final lifecycleBlock = _extractBlock(
            src,
            'void didChangeAppLifecycleState(AppLifecycleState state) {',
            'Widget build(BuildContext context)',
          );
          expect(
            lifecycleBlock,
            contains('stopDM: !plPlayerController.isDesktopPip,'),
          );
        },
      );

      test(
        '31. live_room/view.dart handles usedAppBrightnessFallback across didPopNext, didPushNext, and dispose',
        () {
          final src = _readRepoFile('lib/pages/live_room/view.dart');
          final popNextBlock = _extractBlock(
            src,
            'void didPopNext() {',
            'super.didPopNext();',
          );
          expect(popNextBlock, contains('plPlayerController.usedAppBrightnessFallback'));
          expect(popNextBlock, contains('plPlayerController.usedAppBrightnessFallback = false;'));

          final pushNextBlock = _extractBlock(
            src,
            'void didPushNext() {',
            'super.didPushNext();',
          );
          expect(pushNextBlock, contains('plPlayerController.usedAppBrightnessFallback'));

          final disposeBlock = _extractBlock(
            src,
            'void dispose() {',
            'super.dispose();',
          );
          expect(disposeBlock, contains('plPlayerController.usedAppBrightnessFallback'));
        },
      );

      test(
        '32. live_room/controller.dart adds silent parameter to queryLiveUrl and binds _refreshLiveUrl tear-off',
        () {
          final src = _readRepoFile('lib/pages/live_room/controller.dart');
          expect(
            src,
            contains('Future<void> _refreshLiveUrl() => queryLiveUrl(silent: true);'),
          );
          expect(
            src,
            contains('plPlayerController.onRefreshSource = _refreshLiveUrl;'),
          );
          expect(
            src,
            contains('if (plPlayerController.onRefreshSource == _refreshLiveUrl) {'),
          );
          final queryBlock = _extractBlock(
            src,
            'Future<void> queryLiveUrl({',
            'if (playurl == null) {',
          );
          expect(queryBlock, contains('bool silent = false,'));
          expect(queryBlock, contains("if (!silent) _showDialog('当前直播间未开播');"));
        },
      );

      test(
        '33. live_room/widgets/chat_panel.dart checks pc.hasClients and live_room/controller_mixin/dm.dart uses positions.lastOrNull',
        () {
          final chatSrc = _readRepoFile(
            'lib/pages/live_room/widgets/chat_panel.dart',
          );
          expect(chatSrc, contains('if (pc != null && pc.hasClients) {'));

          final dmSrc = _readRepoFile(
            'lib/pages/live_room/controller_mixin/dm.dart',
          );
          expect(
            RegExp(r'scrollController\.positions\.lastOrNull')
                .allMatches(dmSrc)
                .length,
            greaterThanOrEqualTo(3),
          );
        },
      );
    },
  );

  // =========================================================================
  // Wave BE5: Audio Concurrency & Hive Storage (5 tests)
  // =========================================================================
  group('Wave BE5: Audio Concurrency & Hive Storage (5 tests)', () {
    test(
      '34. audio/base_controller.dart implements cancelPendingErrorRecovery, _errorRecoveryGen, start = null on unhandled error, and isStartingPlayback guard',
      () {
        final src = _readRepoFile('lib/pages/audio/base_controller.dart');
        expect(src, contains('int _errorRecoveryGen = 0;'));
        final cancelBlock = _extractBlock(
          src,
          'void cancelPendingErrorRecovery({bool clearStart = true}) {',
          'Future<bool> onPlaybackError(',
        );
        expect(cancelBlock, contains('_errorRecoveryGen++;'));
        expect(cancelBlock, contains('_errorRecoveryTimer?.cancel();'));
        expect(cancelBlock, contains('if (clearStart) {\n      start = null;'));

        final errBlock = _extractBlock(
          src,
          'stream.error.listen((String error) {',
          'stream.completed.listen(',
        );
        expect(errBlock, contains('final gen = _errorRecoveryGen;'));
        expect(errBlock, contains('if (!handled && gen == _errorRecoveryGen) {'));
        expect(
          errBlock,
          contains('if (!handled && seq == _openSeq && gen == _errorRecoveryGen) {'),
        );
        expect(errBlock, contains('start = null;'));

        expect(
          RegExp(r'!\(pl\?\.isStartingPlayback \?\? false\)')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '35. audio/online_controller.dart cancels pending error recovery on track switches and resets _isLoadingPrev/_isLoadingNext in _queryPlayList try/finally with _prevSeq/_nextSeq',
      () {
        final src = _readRepoFile('lib/pages/audio/online_controller.dart');
        expect(src, contains('int _prevSeq = 0;'));
        expect(src, contains('int _nextSeq = 0;'));
        expect(
          RegExp(r'cancelPendingErrorRecovery\(\)')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(5),
        );
        final queryBlock = _extractBlock(
          src,
          'Future<void> _queryPlayList({',
          'void _querySponsorBlock()',
        );
        expect(queryBlock, contains('prevSeq = ++_prevSeq;'));
        expect(queryBlock, contains('nextSeq = ++_nextSeq;'));
        expect(queryBlock, contains('if (isLoadPrev && prevSeq != _prevSeq) return;'));
        expect(queryBlock, contains('if (isLoadNext && nextSeq != _nextSeq) return;'));
        expect(queryBlock, contains('} finally {'));
        expect(queryBlock, contains('if (isLoadPrev && prevSeq == _prevSeq) {'));
        expect(queryBlock, contains('_isLoadingPrev = false;'));
        expect(queryBlock, contains('} else if (isLoadNext && nextSeq == _nextSeq) {'));
        expect(queryBlock, contains('_isLoadingNext = false;'));
      },
    );

    test(
      '36. audio/offline_controller.dart cancels pending error recovery on track switches and audio/view.dart uses dividerBorderColor',
      () {
        final offSrc = _readRepoFile('lib/pages/audio/offline_controller.dart');
        expect(
          RegExp(r'cancelPendingErrorRecovery\(')
              .allMatches(offSrc)
              .length,
          greaterThanOrEqualTo(3),
        );

        final viewSrc = _readRepoFile('lib/pages/audio/view.dart');
        expect(
          RegExp(r'colorScheme\.dividerBorderColor')
              .allMatches(viewSrc)
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '37. Behavioral: GStorage.exportAllSettings() recursively normalizes Map<int, dynamic> nested inside Lists and Sets',
      () async {
        const listKey = '__wave_be_nested_list_map__';
        const setKey = '__wave_be_nested_set_map__';
        try {
          await GStorage.setting.put(listKey, <Object?>[
            <int, Object?>{
              1: 'one',
              2: <int, Object?>{3: 'three'},
            },
            <int, String>{42: 'answer'},
          ]);
          await GStorage.setting.put(setKey, <Object?>{
            <int, String>{7: 'seven'},
          });

          final exported = GStorage.exportAllSettings();
          final decoded = jsonDecode(exported) as Map<String, dynamic>;
          final settingMap = decoded[GStorage.setting.name] as Map<String, dynamic>;

          expect(settingMap[listKey], equals([
            {
              '1': 'one',
              '2': {'3': 'three'},
            },
            {'42': 'answer'},
          ]));
          expect(settingMap[setKey], equals([
            {'7': 'seven'},
          ]));
        } finally {
          await GStorage.setting.delete(listKey);
          await GStorage.setting.delete(setKey);
        }
      },
    );

    test(
      '38. utils/storage.dart _normalizeMapKeys recursively handles Map and Iterable and _toEncodable removes dead Map branch',
      () {
        final src = _readRepoFile('lib/utils/storage.dart');
        final encodableBlock = _extractBlock(
          src,
          'static Object? _toEncodable(dynamic object) {',
          'static Object? _normalizeMapKeys(Object? value) {',
        );
        expect(encodableBlock, isNot(contains('if (object is Map)')));

        final normalizeBlock = _extractBlock(
          src,
          'static Object? _normalizeMapKeys(Object? value) {',
          'static Map<String, Object?> _exportBoxMap(',
        );
        expect(normalizeBlock, contains('if (value is Map) {'));
        expect(normalizeBlock, contains('if (value is Iterable) {'));
        expect(normalizeBlock, contains('return value.map(_normalizeMapKeys).toList();'));
      },
    );
  });

  // =========================================================================
  // Wave BE6: Rx Lifecycle Leaks & Download Safety (6 tests)
  // =========================================================================
  group('Wave BE6: Rx Lifecycle Leaks & Download Safety (6 tests)', () {
    test(
      '39. common_publish_page, common_rich_text_pub_page, and multi_select/base close Rx fields and expose disposeMultiSelect()',
      () {
        final pubSrc = _readRepoFile(
          'lib/pages/common/publish/common_publish_page.dart',
        );
        expect(pubSrc, contains('panelType.close();'));
        expect(pubSrc, contains('enablePublish.close();'));

        final richSrc = _readRepoFile(
          'lib/pages/common/publish/common_rich_text_pub_page.dart',
        );
        expect(richSrc, contains('imageList.close();'));

        final multiSrc = _readRepoFile(
          'lib/pages/common/multi_select/base.dart',
        );
        final disposeMultiBlock = _extractBlock(
          multiSrc,
          'void disposeMultiSelect() {',
          '}',
        );
        expect(disposeMultiBlock, contains('rxCount.close();'));
        expect(disposeMultiBlock, contains('enableMultiSelect.close();'));
      },
    );

    test(
      '40. video/send_danmaku/view.dart and video/reply_new/view.dart close local Rx fields in dispose()',
      () {
        final dmSrc = _readRepoFile('lib/pages/video/send_danmaku/view.dart');
        final dmDispose = _extractBlock(dmSrc, 'void dispose() {', 'super.dispose();');
        expect(dmDispose, contains('_mode.close();'));
        expect(dmDispose, contains('_fontSize.close();'));
        expect(dmDispose, contains('_color.close();'));

        final replySrc = _readRepoFile('lib/pages/video/reply_new/view.dart');
        final replyDispose = _extractBlock(replySrc, 'void dispose() {', 'super.dispose();');
        expect(replyDispose, contains('_syncToDynamic.close();'));
        expect(replyDispose, contains('_latexOn.close();'));
      },
    );

    test(
      '41. dynamics_create, dynamics_detail, and dynamics_repost close all local Rx fields in dispose()',
      () {
        final createSrc = _readRepoFile('lib/pages/dynamics_create/view.dart');
        final createDispose = _extractBlock(createSrc, 'void dispose() {', 'super.dispose();');
        expect(createDispose, contains('_isPrivate.close();'));
        expect(createDispose, contains('_topic.close();'));
        expect(createDispose, contains('_replyOption.close();'));
        expect(createDispose, contains('_publishTime.close();'));
        expect(createDispose, contains('_reserveCard.close();'));

        final detailSrc = _readRepoFile('lib/pages/dynamics_detail/view.dart');
        final detailDispose = _extractBlock(detailSrc, 'void dispose() {', 'super.dispose();');
        expect(detailDispose, contains('_isRefreshing.close();'));

        final repostSrc = _readRepoFile('lib/pages/dynamics_repost/view.dart');
        final repostDispose = _extractBlock(repostSrc, 'void dispose() {', 'super.dispose();');
        expect(repostDispose, contains('_reply.close();'));
      },
    );

    test(
      '42. group_panel/view.dart and webview/view.dart close showDefaultBtn, _title, and _progress in dispose()',
      () {
        final groupSrc = _readRepoFile('lib/pages/group_panel/view.dart');
        final groupDispose = _extractBlock(groupSrc, 'void dispose() {', 'super.dispose();');
        expect(groupDispose, contains('showDefaultBtn.close();'));

        final webSrc = _readRepoFile('lib/pages/webview/view.dart');
        final webDispose = _extractBlock(webSrc, 'void dispose() {', 'super.dispose();');
        expect(webDispose, contains('_title.close();'));
        expect(webDispose, contains('_progress.close();'));
      },
    );

    test(
      '43. download/page/view.dart and download/detail/view.dart close Rx observables, call disposeMultiSelect(), and sort with .firstOrNull',
      () {
        final pageSrc = _readRepoFile('lib/pages/download/page/view.dart');
        final pageDispose = _extractBlock(pageSrc, 'void dispose() {', 'super.dispose();');
        expect(pageDispose, contains('_pages.close();'));
        expect(pageDispose, contains('disposeMultiSelect();'));
        expect(pageSrc, contains('(b.entries.firstOrNull?.avid ?? 0).compareTo('));
        expect(pageSrc, contains('a.entries.firstOrNull?.avid ?? 0,'));

        final detailSrc = _readRepoFile('lib/pages/download/detail/view.dart');
        final detailDispose = _extractBlock(detailSrc, 'void dispose() {', 'super.dispose();');
        expect(detailDispose, contains('_downloadItems.close();'));
        expect(detailDispose, contains('disposeMultiSelect();'));
      },
    );

    test(
      '44. shutdown_timer_service.dart guards countdownText reads/writes/close with countdownText.subject.isClosed',
      () {
        final src = _readRepoFile('lib/services/shutdown_timer_service.dart');
        expect(
          RegExp(r'countdownText\.subject\.isClosed')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(4),
        );
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'super.dispose();',
        );
        expect(disposeBlock, contains('if (!countdownText.subject.isClosed) {'));
        expect(disposeBlock, contains('countdownText.close();'));
      },
    );
  });

  // =========================================================================
  // Wave BE7: Crash Vectors & Accessibility (7 tests)
  // =========================================================================
  group('Wave BE7: Crash Vectors & Accessibility (7 tests)', () {
    test(
      '45. main/controller.dart checks controller.hasClients and pay_coins/view.dart checks ctr.hasClients',
      () {
        final mainSrc = _readRepoFile('lib/pages/main/controller.dart');
        expect(mainSrc, contains('} else if (controller.hasClients) {'));

        final paySrc = _readRepoFile('lib/pages/video/pay_coins/view.dart');
        expect(
          paySrc,
          contains('if (_controller case final ctr? when ctr.hasClients) {'),
        );
      },
    );

    test(
      '46. gallery_viewer.dart guards !_pageController.hasClients while preserving lockTmpPadding/unlockTmpPadding',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        );
        expect(src, contains('if (!_pageController.hasClients) return;'));
        expect(src, contains('lockTmpPadding(padding, orientation);'));
        expect(src, contains('unlockTmpPadding();'));
      },
    );

    test(
      '47. episode_panel/view.dart uses _scrollController.positions.lastOrNull and dividerBorderColor',
      () {
        final src = _readRepoFile('lib/pages/episode_panel/view.dart');
        expect(src, contains('final pos = _scrollController.positions.lastOrNull;'));
        expect(
          RegExp(r'colorScheme\.dividerBorderColor')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '48. log_table/view.dart checks args is LogController<dynamic, T> and sets addAutomaticKeepAlives: false',
      () {
        final src = _readRepoFile('lib/pages/log_table/view.dart');
        expect(src, contains('_controller = args is LogController<dynamic, T>'));
        expect(src, contains('addAutomaticKeepAlives: false,'));
      },
    );

    test(
      '49. download/download/widgets/page.dart accesses pageInfo.entries.firstOrNull safely',
      () {
        final src = _readRepoFile(
          'lib/pages/download/download/widgets/page.dart',
        );
        expect(src, contains('final firstEntry = pageInfo.entries.firstOrNull;'));
      },
    );

    test(
      '50. video/introduction/local/controller.dart uses nestedPositions.firstOrNull and does not rethrow',
      () {
        final src = _readRepoFile(
          'lib/pages/video/introduction/local/controller.dart',
        );
        expect(src, contains('.nestedPositions'));
        expect(src, contains('.firstOrNull;'));
        expect(src, isNot(contains('rethrow')));
      },
    );

    testWidgets(
      '51. Behavioral widget test: ExpandablePanel excludes hidden child from semantics and exposes visible child',
      (WidgetTester tester) async {
        const collapsedKey = ValueKey<String>('collapsed_child');
        const expandedKey = ValueKey<String>('expanded_child');

        Widget buildHarness({required bool expand}) {
          return Directionality(
            textDirection: TextDirection.ltr,
            child: ExpandablePanel(
              expand: expand,
              collapsed: const SizedBox(
                key: collapsedKey,
                height: 24,
                child: Text('Collapsed View'),
              ),
              expanded: const SizedBox(
                key: expandedKey,
                height: 80,
                child: Text('Expanded View'),
              ),
            ),
          );
        }

        // Initially collapsed: collapsed child visible (excluding: false),
        // expanded child hidden (excluding: true).
        await tester.pumpWidget(buildHarness(expand: false));

        final collapsedExcludeInit = tester.widget<ExcludeSemantics>(
          find.ancestor(
            of: find.byKey(collapsedKey),
            matching: find.byType(ExcludeSemantics),
          ).first,
        );
        final expandedExcludeInit = tester.widget<ExcludeSemantics>(
          find.ancestor(
            of: find.byKey(expandedKey),
            matching: find.byType(ExcludeSemantics),
          ).first,
        );
        expect(collapsedExcludeInit.excluding, isFalse);
        expect(expandedExcludeInit.excluding, isTrue);

        // Expand: expanded child becomes visible (excluding: false),
        // collapsed child becomes hidden (excluding: true).
        await tester.pumpWidget(buildHarness(expand: true));
        await tester.pumpAndSettle();

        final collapsedExcludeExpanded = tester.widget<ExcludeSemantics>(
          find.ancestor(
            of: find.byKey(collapsedKey),
            matching: find.byType(ExcludeSemantics),
          ).first,
        );
        final expandedExcludeExpanded = tester.widget<ExcludeSemantics>(
          find.ancestor(
            of: find.byKey(expandedKey),
            matching: find.byType(ExcludeSemantics),
          ).first,
        );
        expect(collapsedExcludeExpanded.excluding, isTrue);
        expect(expandedExcludeExpanded.excluding, isFalse);

        // Collapse again and settle: collapsed child visible again.
        await tester.pumpWidget(buildHarness(expand: false));
        await tester.pumpAndSettle();

        final collapsedExcludeBack = tester.widget<ExcludeSemantics>(
          find.ancestor(
            of: find.byKey(collapsedKey),
            matching: find.byType(ExcludeSemantics),
          ).first,
        );
        final expandedExcludeBack = tester.widget<ExcludeSemantics>(
          find.ancestor(
            of: find.byKey(expandedKey),
            matching: find.byType(ExcludeSemantics),
          ).first,
        );
        expect(collapsedExcludeBack.excluding, isFalse);
        expect(expandedExcludeBack.excluding, isTrue);
      },
    );
  });

  // =========================================================================
  // Wave BE8: OLED Dividers & 120Hz addAutomaticKeepAlives: false (8 tests)
  // =========================================================================
  group(
    'Wave BE8: OLED Dividers & 120Hz addAutomaticKeepAlives: false (8 tests)',
    () {
      test(
        '52. Behavioral: ColorSchemeExt.dividerBorderColor returns outlineVariant.withValues(alpha: 0.22) for pure-black OLED surface',
        () {
          final oledScheme = ColorScheme.fromSeed(
            seedColor: Colors.pink,
            brightness: Brightness.dark,
          ).copyWith(surface: Colors.black);

          expect(
            oledScheme.dividerBorderColor,
            equals(oledScheme.outlineVariant.withValues(alpha: 0.22)),
          );
        },
      );

      test(
        '53. Behavioral: ColorSchemeExt.dividerBorderColor returns outline.withValues(alpha: 0.1) for non-black dark and light surfaces',
        () {
          final darkScheme = ColorScheme.fromSeed(
            seedColor: Colors.pink,
            brightness: Brightness.dark,
          );
          expect(darkScheme.surface, isNot(equals(Colors.black)));
          expect(
            darkScheme.dividerBorderColor,
            equals(darkScheme.outline.withValues(alpha: 0.1)),
          );

          final lightScheme = ColorScheme.fromSeed(
            seedColor: Colors.pink,
            brightness: Brightness.light,
          );
          expect(
            lightScheme.dividerBorderColor,
            equals(lightScheme.outline.withValues(alpha: 0.1)),
          );
        },
      );

      test(
        '54. reply_item_grpc.dart and main/view.dart use dividerBorderColor',
        () {
          final replySrc = _readRepoFile(
            'lib/pages/video/reply/widgets/reply_item_grpc.dart',
          );
          expect(
            RegExp(r'colorScheme\.dividerBorderColor')
                .allMatches(replySrc)
                .length,
            greaterThanOrEqualTo(2),
          );

          final mainSrc = _readRepoFile('lib/pages/main/view.dart');
          expect(mainSrc, contains('_colorScheme.dividerBorderColor'));
        },
      );

      test(
        '55. article/view.dart, search/view.dart, and search_result/view.dart use dividerBorderColor',
        () {
          expect(
            _readRepoFile('lib/pages/article/view.dart'),
            contains('colorScheme.dividerBorderColor'),
          );
          expect(
            _readRepoFile('lib/pages/search/view.dart'),
            contains('theme.colorScheme.dividerBorderColor'),
          );
          expect(
            _readRepoFile('lib/pages/search_result/view.dart'),
            contains('theme.colorScheme.dividerBorderColor'),
          );
        },
      );

      test(
        '56. setting/view.dart, mine/view.dart, and fav_panel/view.dart use dividerBorderColor',
        () {
          expect(
            _readRepoFile('lib/pages/setting/view.dart'),
            contains('theme.colorScheme.dividerBorderColor'),
          );
          expect(
            _readRepoFile('lib/pages/mine/view.dart'),
            contains('colorScheme.dividerBorderColor'),
          );
          expect(
            _readRepoFile('lib/pages/fav_panel/view.dart'),
            contains('colorScheme.dividerBorderColor'),
          );
        },
      );

      test(
        '57. superchat_panel, pgc/widgets/section, and dynamics/widgets/vote disable automatic keep-alives',
        () {
          expect(
            _readRepoFile(
              'lib/pages/live_room/superchat/superchat_panel.dart',
            ),
            contains('addAutomaticKeepAlives: false,'),
          );
          expect(
            RegExp(r'addAutomaticKeepAlives:\s*false')
                .allMatches(
                  _readRepoFile(
                    'lib/pages/video/introduction/pgc/widgets/section.dart',
                  ),
                )
                .length,
            greaterThanOrEqualTo(2),
          );
          expect(
            RegExp(r'addAutomaticKeepAlives:\s*false')
                .allMatches(
                  _readRepoFile('lib/pages/dynamics/widgets/vote.dart'),
                )
                .length,
            greaterThanOrEqualTo(2),
          );
        },
      );

      test(
        '58. login_devices/view.dart and space_setting/view.dart disable automatic keep-alives',
        () {
          expect(
            _readRepoFile('lib/pages/login_devices/view.dart'),
            contains('addAutomaticKeepAlives: false,'),
          );
          expect(
            RegExp(r'addAutomaticKeepAlives:\s*false')
                .allMatches(_readRepoFile('lib/pages/space_setting/view.dart'))
                .length,
            greaterThanOrEqualTo(3),
          );
        },
      );

      test(
        '59. sponsor_block/view.dart and whisper_settings/view.dart disable automatic keep-alives',
        () {
          expect(
            _readRepoFile('lib/pages/sponsor_block/view.dart'),
            contains('addAutomaticKeepAlives: false,'),
          );
          expect(
            _readRepoFile('lib/pages/whisper_settings/view.dart'),
            contains('addAutomaticKeepAlives: false,'),
          );
        },
      );
    },
  );
}
