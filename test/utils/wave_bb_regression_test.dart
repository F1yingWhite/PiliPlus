import 'dart:io';

import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/latex_to_unicode.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

// Directly import HarmonyOS plugin implementation under ohos_plugins/ so both
// root `flutter analyze` and `.ohos_ephemeral` `flutter test` target the OHOS
// implementation rather than upstream pub-cache packages.
// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/native_device_orientation/lib/src/native_device_orientation_ohos.dart';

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

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

Future<void> _emitEvent(String channelName, Object? payload) async {
  await _messenger.handlePlatformMessage(
    channelName,
    const StandardMethodCodec().encodeSuccessEnvelope(payload),
    (_) {},
  );
  await Future<void>.delayed(Duration.zero);
}

bool _hasUnpairedSurrogate(String text) {
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= text.length) return true;
      final next = text.codeUnitAt(i + 1);
      if (next < 0xDC00 || next > 0xDFFF) return true;
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveTempDir;

  setUpAll(() async {
    hiveTempDir = await Directory.systemTemp.createTemp('piliplus_wave_bb_');
    Hive.init(hiveTempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
  });

  tearDownAll(() async {
    await Hive.close();
    if (hiveTempDir.existsSync()) {
      await hiveTempDir.delete(recursive: true);
    }
  });

  // =========================================================================
  // Wave BB1: Wave BA Adversarial Fixes (8 tests)
  // =========================================================================
  group('Wave BB1: Wave BA Adversarial Fixes (8 tests)', () {
    test(
      '1. dm_trim.dart cancels dm refresh timer & EasyThrottle, compacts silently via rawValue when !showDanmaku, and corrects pixels before removeRange',
      () {
        final src = _readRepoFile(
          'lib/pages/live_room/controller_mixin/dm_trim.dart',
        );
        final compactBlock = _extractBlock(
          src,
          'if (_trimDmIndex >= _kCompactThreshold &&',
          'WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);',
        );

        expect(compactBlock, contains('_cancelDmRefreshTimer();'));
        expect(compactBlock, contains('EasyThrottle.cancel(_dmThrottleTag);'));
        expect(
          compactBlock,
          contains(
            'if (!plPlayerController.showDanmaku || !scrollController.hasClients) {\n'
            '        messages.rawValue.removeRange(0, removed);\n'
            '        builtLength = -1;',
          ),
        );

        final resetIdx = compactBlock.indexOf('_resetScrollPositions();');
        final removeIdx = compactBlock.indexOf('messages.removeRange(0, removed);');
        expect(resetIdx, isNonNegative);
        expect(removeIdx, greaterThan(resetIdx));

        final dmSrc = _readRepoFile(
          'lib/pages/live_room/controller_mixin/dm.dart',
        );
        expect(dmSrc, contains('pos.forcePixels(0);'));
      },
    );

    test(
      '2. volume_button.dart dispose() stops timer cleanly without calling _controller.hide()',
      () {
        final src = _readRepoFile('lib/pages/audio/volume_button.dart');
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'super.dispose();\n  }',
        );
        expect(disposeBlock, contains('_stopTimer();'));
        expect(disposeBlock, isNot(contains('_controller.hide()')));
      },
    );

    test(
      '3. html_render.dart & chat_item.dart add errorBuilder on ResizeImage Image, preserve MediaQuery.of(ctx).copyWith, and guard null/empty pic_url',
      () {
        final htmlSrc = _readRepoFile('lib/pages/article/widgets/html_render.dart');
        expect(
          htmlSrc,
          contains(
            'MediaQuery.of(ctx).copyWith(\n'
            '                  devicePixelRatio: _kOhosMaxImageDpr,',
          ),
        );
        expect(htmlSrc, isNot(contains('const MediaQueryData(devicePixelRatio:')));
        expect(
          RegExp(r'errorBuilder:\s*\(_, _, _\)').allMatches(htmlSrc).length,
          greaterThanOrEqualTo(2),
        );

        final chatSrc = _readRepoFile('lib/pages/whisper_detail/widget/chat_item.dart');
        final pic2Block = _extractBlock(
          chatSrc,
          'Widget msgTypePic_2(BuildContext context, Map content) {',
          'Widget msgTypeTipMessage_18(',
        );
        expect(pic2Block, contains('ResizeImage('));
        expect(pic2Block, contains('errorBuilder: (_, _, _) => const SizedBox.shrink(),'));

        final pic13Block = _extractBlock(
          chatSrc,
          'Widget msgTypePictureCard_13(BuildContext context, dynamic content) {',
          'Widget def(ThemeData theme, Color textColor, {err}) {',
        );
        expect(pic13Block, contains("final picUrl = content['pic_url'];"));
        expect(
          pic13Block,
          contains(
            'if (picUrl is! String || picUrl.isEmpty) {\n'
            '      return const SizedBox.shrink();\n'
            '    }',
          ),
        );
        expect(pic13Block, contains('errorBuilder: (_, _, _) => const SizedBox.shrink(),'));
      },
    );

    test(
      '4. opus_content.dart preserves MediaQuery.of(context).copyWith (zero bare MediaQueryData) and guards rich.emoji & formula?.latexContent',
      () {
        final src = _readRepoFile('lib/pages/article/widgets/opus_content.dart');
        expect(
          src,
          contains(
            'MediaQuery.of(context).copyWith(devicePixelRatio: _kOhosMaxImageDpr)',
          ),
        );
        expect(src, isNot(contains('const MediaQueryData(devicePixelRatio:')));

        final nodeBlock = _extractBlock(
          src,
          'static InlineSpan _node2Widget({',
          'static TextStyle _getStyle(',
        );
        expect(nodeBlock, contains('if (rich.emoji case final emoji?) {'));
        expect(
          nodeBlock,
          contains(
            'if (item.formula?.latexContent case final latex?\n'
            '            when latex.isNotEmpty) {',
          ),
        );
        expect(nodeBlock, isNot(contains('rich.emoji!')));
        expect(nodeBlock, isNot(contains('item.formula!.latexContent!')));
      },
    );

    test(
      '5. common_intro_controller.dart refreshes onlineTotal on isFullScreen true->false with 10s _lastOnlineTotalAt cooldown and cancels subscription',
      () {
        final src = _readRepoFile(
          'lib/pages/common/common_intro_controller.dart',
        );
        expect(
          src,
          contains(
            'static const Duration _kOnlineTotalCooldown = Duration(seconds: 10);',
          ),
        );
        expect(src, contains('DateTime? _lastOnlineTotalAt;'));

        final onInitBlock = _extractBlock(
          src,
          'void onInit() {',
          'void startTimer() {',
        );
        expect(onInitBlock, contains('final wasFullScreen = _wasFullScreen;'));
        expect(
          onInitBlock,
          contains(
            'if (wasFullScreen && !isFullScreen && !isClosed && timer != null) {',
          ),
        );
        expect(
          onInitBlock,
          contains(
            'if (_lastOnlineTotalAt == null ||\n'
            '              now.difference(_lastOnlineTotalAt!) >= _kOnlineTotalCooldown) {\n'
            '            queryOnlineTotal();\n'
            '          }',
          ),
        );

        final onCloseBlock = _extractBlock(
          src,
          'void onClose() {',
          'super.onClose();\n  }',
        );
        expect(onCloseBlock, contains('_fullScreenSub?.cancel();'));
      },
    );

    test(
      '6. video/view.dart records _pausedDanmakuPos on .paused and clears danmakuController on .resumed if drifted > 2s',
      () {
        final src = _readRepoFile('lib/pages/video/view.dart');
        expect(src, contains('Duration? _pausedDanmakuPos;'));

        final lifecycleBlock = _extractBlock(
          src,
          'void didChangeAppLifecycleState(AppLifecycleState state) {',
          'void _setPlayCallBack() {',
        );
        expect(
          lifecycleBlock,
          contains(
            '_pausedDanmakuPos = Duration(milliseconds: ctr.positionInMilliseconds);',
          ),
        );
        expect(lifecycleBlock, contains('final pausedPos = _pausedDanmakuPos;'));
        expect(lifecycleBlock, contains('_pausedDanmakuPos = null;'));
        expect(
          lifecycleBlock,
          contains(
            '(Duration(milliseconds: ctr.positionInMilliseconds) - pausedPos)\n'
            '                  .abs() >\n'
            '              const Duration(seconds: 2)) {\n'
            '        ctr.danmakuController?.clear();',
          ),
        );

        final pushNextBlock = _extractBlock(
          src,
          'void didPushNext() {',
          'removeObserverMobile(this);',
        );
        expect(pushNextBlock, contains('_pausedDanmakuPos = null;'));
      },
    );

    test(
      '7. superchat_card.dart calls _resyncRemainsOrRemove() in didChangeDependencies & _showMenu.whenComplete with identical(item, target) guard',
      () {
        final src = _readRepoFile(
          'lib/pages/live_room/superchat/superchat_card.dart',
        );
        final resyncBlock = _extractBlock(
          src,
          'bool _resyncRemainsOrRemove() {',
          'void didChangeDependencies() {',
        );
        expect(resyncBlock, contains('final target = item;'));
        expect(resyncBlock, contains('if (!mounted || !identical(item, target)) return;'));

        final depsBlock = _extractBlock(
          src,
          'void didChangeDependencies() {',
          'void didUpdateWidget(',
        );
        expect(
          depsBlock,
          contains('if (enabled && !wasEnabled && _resyncRemainsOrRemove()) {'),
        );

        final menuBlock = _extractBlock(
          src,
          'void _showMenu(Offset offset, SuperChatItem item) {',
          'Widget build(BuildContext context) {',
        );
        expect(menuBlock, contains(').whenComplete(() {'));
        expect(menuBlock, contains('if (_resyncRemainsOrRemove()) return;'));

        final removeBlock = _extractBlock(
          src,
          'void _remove() {',
          'void _onRemove() {',
        );
        expect(removeBlock, contains('if (!mounted || !identical(item, target)) return;'));
      },
    );

    test(
      '8. gallery_viewer.dart tracks and evicts _livePhotoCoverProviders in dispose() while preserving lockTmpPadding/_lastOrientation',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        );
        expect(
          src,
          contains(
            'final Map<(String, int?), ImageProvider> _livePhotoCoverProviders = {};',
          ),
        );

        final livePhotoBlock = _extractBlock(
          src,
          'case SourceType.livePhoto:',
          'static const Duration _kTapDiff',
        );
        expect(
          livePhotoBlock,
          contains(
            '_livePhotoCoverProviders[(coverUrl, liveCoverDecodeWidth)] =\n'
            '              coverProvider;',
          ),
        );

        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'void _onPointerDown(',
        );
        expect(
          disposeBlock,
          contains(
            'for (final provider in _livePhotoCoverProviders.values) {\n'
            '        provider.evict();\n'
            '      }',
          ),
        );
        expect(disposeBlock, contains('_livePhotoCoverProviders.clear();'));
        expect(disposeBlock, contains('unlockTmpPadding();'));

        expect(src, contains('Orientation? _lastOrientation;'));
        expect(src, contains('lockTmpPadding(padding, orientation);'));
      },
    );
  });

  // =========================================================================
  // Wave BB2: HarmonyOS Native C++ (5 tests)
  // =========================================================================
  group('Wave BB2: HarmonyOS Native C++ (5 tests)', () {
    test(
      '9. mpv_session.cpp IsConfigControl classifies configuration vs playback/lifecycle controls cleanly',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
        final fnBlock = _extractBlock(
          src,
          'bool IsConfigControl(ControlKind kind)',
          'void DrainConfigControls(Session &s)',
        );
        expect(fnBlock, contains('case ControlKind::AudioOnly:'));
        expect(fnBlock, contains('case ControlKind::SetProperty:'));
        expect(fnBlock, contains('case ControlKind::Rate:'));
        expect(fnBlock, contains('case ControlKind::Volume:'));
        expect(fnBlock, contains('case ControlKind::Resize:'));
        expect(fnBlock, contains('case ControlKind::VideoRotation:'));
        expect(fnBlock, contains('case ControlKind::Pause:'));
        expect(fnBlock, contains('case ControlKind::Stop:'));
        expect(fnBlock, contains('case ControlKind::Seek:'));
        expect(fnBlock, contains('case ControlKind::Reload:'));
      },
    );

    test(
      '10. mpv_session.cpp calls DrainConfigControls(*session) before loadfile in OpenNative and before mpv_hook_continue in AdoptNative',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');

        final adoptBlock = _extractBlock(
          src,
          'void AdoptNative(',
          'void OpenNative(',
        );
        final adoptDrainIdx = adoptBlock.indexOf('DrainConfigControls(*session);');
        final adoptHookIdx = adoptBlock.indexOf('mpv_hook_continue(session->handle, hook)');
        expect(adoptDrainIdx, isNonNegative);
        expect(adoptHookIdx, greaterThan(adoptDrainIdx));

        final openBlock = _extractBlock(
          src,
          'void OpenNative(',
          'bool EnqueueControl(',
        );
        final openDrainIdx = openBlock.indexOf('DrainConfigControls(*session);');
        final openLoadIdx = openBlock.indexOf('"loadfile"');
        expect(openDrainIdx, isNonNegative);
        expect(openLoadIdx, greaterThan(openDrainIdx));

        final drainBlock = _extractBlock(
          src,
          'void DrainConfigControls(Session &s)',
          'case ControlKind::AudioOnly:',
        );
        expect(
          drainBlock,
          contains('control.kind == ControlKind::Stop || control.kind == ControlKind::Reload'),
        );
        expect(drainBlock, contains('if (!hitBarrier && IsConfigControl(control.kind))'));
      },
    );

    test(
      '11. mpv_session.cpp guards audioOnlyRequested, lastSurfaceWidth, and lastSurfaceHeight with stateMutex',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');

        final audioOnlyBlock = _extractBlock(
          src,
          'case ControlKind::AudioOnly: {',
          'case ControlKind::SetProperty: {',
        );
        expect(audioOnlyBlock, contains('std::lock_guard<std::mutex> lock(s.stateMutex);'));
        expect(audioOnlyBlock, contains('s.audioOnlyRequested = control.value != 0;'));

        final readBlock = _extractBlock(
          src,
          'bool audioOnlyRequested = false;',
          'const SelectedTracks tracks = GetSelectedTracks(s.handle);',
        );
        expect(readBlock, contains('std::lock_guard<std::mutex> lock(s.stateMutex);'));
        expect(readBlock, contains('audioOnlyRequested = s.audioOnlyRequested;'));
        expect(readBlock, contains('surfaceWidth = s.lastSurfaceWidth;'));
        expect(readBlock, contains('surfaceHeight = s.lastSurfaceHeight;'));

        final resizeIdx = src.indexOf('s.lastSurfaceWidth = control.width;');
        expect(resizeIdx, isNonNegative);
        final resizeSnippet = src.substring(resizeIdx - 120, resizeIdx + 120);
        expect(resizeSnippet, contains('std::lock_guard<std::mutex> lock(s.stateMutex);'));
        expect(resizeSnippet, contains('s.lastSurfaceHeight = control.height;'));
      },
    );

    test(
      '12. mpv_session.cpp emits "seek-rejected" instead of "error" on failed ControlKind::Seek',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');

        final replyErrorBlock = _extractBlock(
          src,
          'if (value.kind == ControlKind::Seek) {\n'
          '                if (s.activeSeek == value.request) {',
          'PushEvent(s, {"error", value.request, -1, event.error});',
        );
        expect(replyErrorBlock, contains('s.activeSeek = -1;'));
        expect(replyErrorBlock, contains('s.activeSeekAccepted = false;'));
        expect(replyErrorBlock, contains('s.activeSeekStarted = false;'));
        expect(
          replyErrorBlock,
          contains('PushEvent(s, {"seek-rejected", value.request, -1, event.error});'),
        );
        expect(replyErrorBlock, contains('break;'));

        final dispatchSeekBlock = _extractBlock(
          src,
          'case ControlKind::Seek: {',
          'const std::string seconds = std::to_string(control.value);',
        );
        expect(
          dispatchSeekBlock,
          contains('PushEvent(s, {"seek-rejected", control.request});'),
        );
      },
    );

    test(
      '13. mpv_session.cpp moves SourceTransfer/TargetTransfer to kDiagnosticProperties and RefreshAudioState queries audio-pts directly when !s.diagnostics',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');

        final coreBlock = _extractBlock(
          src,
          'constexpr ObservedProperty kCoreProperties[] = {',
          'constexpr ObservedProperty kDiagnosticProperties[] = {',
        );
        expect(coreBlock, isNot(contains('PropertyId::SourceTransfer')));
        expect(coreBlock, isNot(contains('PropertyId::TargetTransfer')));

        final diagBlock = _extractBlock(
          src,
          'constexpr ObservedProperty kDiagnosticProperties[] = {',
          'PropertyId ResolvePropertyId(',
        );
        expect(diagBlock, contains('{PropertyId::SourceTransfer, "video-params/gamma", MPV_FORMAT_STRING}'));
        expect(diagBlock, contains('{PropertyId::TargetTransfer, "video-target-params/gamma", MPV_FORMAT_STRING}'));

        final refreshBlock = _extractBlock(
          src,
          'void RefreshAudioState(Session &s)',
          'struct SelectedTracks {',
        );
        expect(refreshBlock, contains('if (s.diagnostics) {'));
        expect(refreshBlock, contains('mpv_get_property(s.handle, "bili-audio-state"'));
        expect(
          refreshBlock,
          contains('mpv_get_property(s.handle, "audio-pts", MPV_FORMAT_DOUBLE, &pts)'),
        );
      },
    );
  });

  // =========================================================================
  // Wave BB3: HarmonyOS ArkTS & Local OHOS Plugins (8 tests)
  // =========================================================================
  group('Wave BB3: HarmonyOS ArkTS & Local OHOS Plugins (8 tests)', () {
    test(
      '14. EntryAbility.ets removes BiliVaultPlugin registration while preserving onBackground() and onForeground()',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/entryability/EntryAbility.ets',
        );
        expect(src, isNot(contains('BiliVaultPlugin')));
        expect(src, contains('onForeground(): void {'));
        expect(src, contains('this.playerPlugin?.onAppForeground();'));
        expect(src, contains('this.devicePlugin?.onAppForeground();'));
        expect(src, contains('onBackground(): void {'));
        expect(src, contains('this.playerPlugin?.onAppBackground();'));
        expect(src, contains('this.devicePlugin?.onAppBackground();'));
      },
    );

    test(
      '15. BiliPlayerPlugin.ets clears failed preloader, marks mpvLoadFailed on early end-file, and swaps surface cap on 90/270 rotation',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );

        final adoptBlock = _extractBlock(
          src,
          'private async tryAdoptPreloader(',
          'const nowMs: number = Date.now();',
        );
        expect(
          adoptBlock,
          contains(
            'if (entry === null) {\n'
            '      if (this.pendingPreloadUrl.length > 0) {\n'
            '        this.clearPreloader();\n'
            '      }\n'
            '      return false;\n'
            '    }\n'
            '    if (entry.failed) {\n'
            '      this.clearPreloader();\n'
            '      return false;\n'
            '    }',
          ),
        );

        final endFileBlock = _extractBlock(
          src,
          "} else if (ev.kind === 'end-file') {",
          'if (ev.errorCode < 0) {',
        );
        expect(endFileBlock, contains('session.loaded = false;'));
        expect(endFileBlock, contains('session.mpvLoadFailed = true;'));
        expect(endFileBlock, contains('session.pendingSeekRequestId = 0;'));
        expect(endFileBlock, contains('session.pendingSeekAtMs = 0;'));

        final syncSurfBlock = _extractBlock(
          src,
          'private syncSurfaceToVideoDimensions(',
          'capW = capH;',
        );
        expect(
          syncSurfBlock,
          contains('if (session.rotation === 90 || session.rotation === 270) {'),
        );

        final rotBlock = _extractBlock(
          src,
          "if (method === 'setVideoRotation') {",
          'result.success(null);',
        );
        expect(
          rotBlock,
          contains('this.syncSurfaceToVideoDimensions(session, session.width, session.height)'),
        );
      },
    );

    test(
      '16. BiliAvSessionPlugin.ets retries remote setAVMetadata once with mediaImage: undefined on failure',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
        );
        final remoteBlock = _extractBlock(
          src,
          'await session.setAVMetadata(targetMetadata);',
          'await session.setAVMetadata(fallbackMetadata);',
        );
        expect(remoteBlock, contains('} catch (remoteErr) {'));
        expect(remoteBlock, contains('targetMetadata.mediaImage !== undefined &&'));
        expect(remoteBlock, contains('gen === this.sessionGen &&'));
        expect(remoteBlock, contains('this.session === session'));
        expect(remoteBlock, contains('mediaImage: undefined,'));
      },
    );

    test(
      '17. BiliMediaExportPlugin.ets resolveFileTypeSuffixFilters() honors image/video/audio/media types',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliMediaExportPlugin.ets',
        );
        final filterBlock = _extractBlock(
          src,
          'private resolveFileTypeSuffixFilters(fileType: string): Array<string> {',
          'private async pickFiles(',
        );
        expect(filterBlock, contains("if (fileType === 'image') {"));
        expect(filterBlock, contains("if (fileType === 'video') {"));
        expect(filterBlock, contains("if (fileType === 'audio') {"));
        expect(filterBlock, contains("if (fileType === 'media') {"));
        expect(filterBlock, contains("'.png'"));
        expect(filterBlock, contains("'.mp4'"));
        expect(filterBlock, contains("'.mp3'"));

        final pickBlock = _extractBlock(
          src,
          'private async pickFiles(',
          'let uris: Array<string> = [];',
        );
        expect(
          pickBlock,
          contains('this.resolveFileTypeSuffixFilters(fileType)'),
        );
      },
    );

    test(
      '18. BiliDevicePlugin.ets & BiliHarmonyNativePlugin.ets map auto orientation to AUTO_ROTATION_RESTRICTED',
      () {
        final deviceSrc = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        );
        final deviceOriBlock = _extractBlock(
          deviceSrc,
          "if (method === 'setOrientation') {",
          "if (method === 'setSystemBarsVisible') {",
        );
        expect(
          deviceOriBlock,
          contains(': window.Orientation.AUTO_ROTATION_RESTRICTED;'),
        );
        expect(deviceOriBlock, isNot(contains('window.Orientation.AUTO_ROTATION;')));

        final nativeSrc = _readRepoFile(
          'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets',
        );
        final nativeOriBlock = _extractBlock(
          nativeSrc,
          "if (method === 'setOrientation') {",
          "if (method === 'setSystemBarsVisible') {",
        );
        expect(
          nativeOriBlock,
          contains(': window.Orientation.AUTO_ROTATION_RESTRICTED;'),
        );
        expect(nativeOriBlock, isNot(contains('window.Orientation.AUTO_ROTATION;')));
      },
    );

    test(
      '19. ohos_plugins/media_kit real.dart treats audio error with loaded != true as fatal (completing _firstFrameCompleter) and clears _activeAudioBackups in setAudioTrack',
      () {
        final src = _readRepoFile(
          'ohos_plugins/media_kit/lib/src/player/native/player/real.dart',
        );

        final errBlock = _extractBlock(
          src,
          "final isAudioError = rawMsg.contains('音轨');",
          '_addSafe(_errorController, msg);',
        );
        expect(
          errBlock,
          contains("final isFatalError = !isAudioError || payload['loaded'] != true;"),
        );
        expect(
          errBlock,
          contains(
            'if (isFatalError && !_firstFrameCompleter.isCompleted) {\n'
            '          _firstFrameCompleter.complete();\n'
            '        }',
          ),
        );

        final audioTrackBlock = _extractBlock(
          src,
          'Future<void> setAudioTrack(AudioTrack track) async {',
          "if (_opened && sid != null && _activeVideoUrl.isNotEmpty) {",
        );
        expect(
          audioTrackBlock,
          contains(
            'if (track.id != _activeAudioUrl) {\n'
            '        _activeAudioBackups = const <String>[];\n'
            '      }',
          ),
        );
      },
    );

    test(
      '20. native_device_orientation_ohos.dart gates cached-sensor shortcut on useSensor (behavioral + contract)',
      () async {
        final src = _readRepoFile(
          'ohos_plugins/native_device_orientation/lib/src/native_device_orientation_ohos.dart',
        );
        expect(
          src,
          contains(
            'if (useSensor && _nativeSubscription != null && _hasNativeOrientation) {',
          ),
        );

        const deviceChannel = MethodChannel('com.piliplus.harmony/device');
        const oriEventChannel = MethodChannel('com.piliplus.harmony/orientation');
        addTearDown(() {
          _messenger
            ..setMockMethodCallHandler(deviceChannel, null)
            ..setMockMethodCallHandler(oriEventChannel, null);
        });

        var hostQueryCount = 0;
        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) async {
            if (call.method == 'getOrientation') {
              hostQueryCount++;
              return 'portraitUp';
            }
            return null;
          })
          ..setMockMethodCallHandler(oriEventChannel, (_) async => null);

        final plugin = MethodChannelNativeDeviceOrientation();
        final sub = plugin.onOrientationChanged().listen((_) {});
        addTearDown(sub.cancel);

        await _emitEvent(oriEventChannel.name, const <String, Object?>{
          'orientation': 'landscapeRight',
          'isAutoRotate': true,
        });

        // useSensor: true uses cached sensor orientation without hitting host.
        expect(
          await plugin.orientation(useSensor: true),
          DeviceOrientation.landscapeRight,
        );
        expect(hostQueryCount, 0);

        // useSensor: false bypasses sensor cache and queries host display orientation.
        expect(
          await plugin.orientation(useSensor: false),
          DeviceOrientation.portraitUp,
        );
        expect(hostQueryCount, 1);
      },
    );

    test(
      '21. flutter_volume_controller_ohos.dart tightens programmatic echo suppression tolerance to 0.04 (not 0.08)',
      () {
        final src = _readRepoFile(
          'ohos_plugins/flutter_volume_controller/lib/src/flutter_volume_controller_ohos.dart',
        );
        final streamBlock = _extractBlock(
          src,
          'static void _ensureNativeVolumeStream() {',
          'static void _stopNativeVolumeStream() {',
        );
        expect(streamBlock, contains('(clamped - _lastVolume).abs() <= 0.04'));
        expect(streamBlock, isNot(contains('<= 0.08')));
      },
    );
  });

  // =========================================================================
  // Wave BB4: Android Manifest/Helper/Provider/Gradle & Deep-Link Loop Fix (7 tests)
  // =========================================================================
  group('Wave BB4: Android Manifest/Helper/Provider/Gradle & Deep-Link Loop Fix (7 tests)', () {
    test(
      '22. AndroidManifest.xml registers album/medialist, removes ACTION_SEARCH & READ_MEDIA_*, splits path-scoped filters, and drops unhandled hosts',
      () {
        final manifest = _readRepoFile('android/app/src/main/AndroidManifest.xml');

        expect(manifest, contains('<data android:host="album" />'));
        expect(manifest, contains('<data android:host="medialist" />'));
        expect(manifest, isNot(contains('ACTION_SEARCH')));
        expect(manifest, isNot(contains('READ_MEDIA_')));

        // Path-scoped bilibili:// intent-filters
        expect(manifest, contains('android:host="bangumi"'));
        expect(manifest, contains('android:pathPrefix="/season"'));
        expect(manifest, contains('android:host="comment"'));
        expect(manifest, contains('android:pathPrefix="/detail/"'));
        expect(manifest, contains('android:pathPrefix="/msg_fold/"'));
        expect(manifest, contains('android:host="main"'));
        expect(manifest, contains('android:pathPrefix="/favorite"'));
        expect(manifest, contains('android:host="m.bilibili.com"'));
        expect(manifest, contains('android:pathPrefix="/topic-detail"'));
        expect(manifest, contains('android:host="music"'));
        expect(manifest, contains('android:pathPrefix="/playlist/"'));

        // Unhandled hijacking hosts removed from bilibili:// filter
        expect(manifest, isNot(contains('android:host="blackboard"')));
        expect(manifest, isNot(contains('android:host="mall"')));
        expect(manifest, isNot(contains('android:host="im"')));
      },
    );

    test(
      '23. AndroidHelper.java openUrl() resolves default browser via https://example.com before chooser fallback',
      () {
        final src = _readRepoFile(
          'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
        );
        final openBlock = _extractBlock(
          src,
          'public static String openUrl(@NonNull String url) {',
          'public static String manufacturer() {',
        );
        expect(
          openBlock,
          contains('new Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com"))'),
        );
        expect(openBlock, contains('PackageManager.MATCH_DEFAULT_ONLY'));
        expect(openBlock, contains('!"android".equals(browserPkg)'));
        expect(openBlock, contains('!"com.android.intentresolver".equals(browserPkg)'));
        expect(openBlock, contains('Intent.EXTRA_EXCLUDE_COMPONENTS'));
      },
    );

    test(
      '24. AndroidHelper.java createShortcut() downsamples icons via decodeSampledBitmap(256), uses createWithAdaptiveBitmap, and calls updateShortcuts when pinned',
      () {
        final src = _readRepoFile(
          'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
        );
        final shortcutBlock = _extractBlock(
          src,
          'public static void createShortcut(',
          'private static void parseFontFamiliesFromXml(',
        );
        expect(shortcutBlock, contains('Bitmap bitmap = decodeSampledBitmap(icon, 256);'));
        expect(shortcutBlock, contains('Icon.createWithAdaptiveBitmap(bitmap)'));
        expect(
          shortcutBlock,
          contains('shortcutManager.updateShortcuts(Collections.singletonList(shortcut));'),
        );
        expect(shortcutBlock, contains('private static Bitmap decodeSampledBitmap('));
        expect(shortcutBlock, contains('bounds.inJustDecodeBounds = true;'));
      },
    );

    test(
      '25. BiliDocumentsProvider.kt normalizes file extension with Locale.ROOT lowercase before MimeTypeMap lookup',
      () {
        final src = _readRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
        );
        expect(src, contains('import java.util.Locale'));
        expect(
          src,
          contains(
            'MimeTypeMap.getSingleton().getMimeTypeFromExtension(it.lowercase(Locale.ROOT))',
          ),
        );
      },
    );

    test(
      '26. android/build.gradle.kts aligns Flutter plugin compileSdk floor to 37',
      () {
        final gradle = _readRepoFile('android/build.gradle.kts');
        expect(gradle, contains('if (pluginCompileSdk != null && pluginCompileSdk < 37) {'));
        expect(gradle, contains('androidExtension.setCompileSdkVersion(37)'));
      },
    );

    test(
      '27. app_scheme.dart adds _isSelfClaimedHost, _launchExternalOrWebview, and bilibili.cn support',
      () {
        final src = _readRepoFile('lib/utils/app_scheme.dart');
        expect(src, contains("static const bilibili_cn = 'bilibili.cn';"));
        expect(src, contains('static bool _isSelfClaimedHost(String host) =>'));
        expect(src, contains('_matchesHost(host, bilibili_tv)'));

        final launchBlock = _extractBlock(
          src,
          'static void _launchExternalOrWebview(',
          'static Future<bool> _fullPathPush(',
        );
        expect(launchBlock, contains('if (_isSelfClaimedHost(uri.host)) {'));
        expect(launchBlock, contains('jErr = AndroidHelper.openUrl(jUrl);'));
        expect(launchBlock, contains('if (!openedExternally) {\n          _toWebview(url, off, parameters);'));
        expect(launchBlock, contains('jErr?.release();'));
        expect(launchBlock, contains('jUrl?.release();'));
      },
    );

    test(
      '28. app_scheme.dart routes story -> videoPush preserving 0-indexed page=N -> N+1, and url_utils.dart allows bilibili.cn',
      () {
        final schemeSrc = _readRepoFile('lib/utils/app_scheme.dart');
        final storyBlock = _extractBlock(
          schemeSrc,
          "case 'story':",
          "case 'live':",
        );
        expect(storyBlock, contains("case 'story':\n          case 'video':"));
        expect(storyBlock, contains("final pageParam = queryParameters['page'];"));
        expect(
          storyBlock,
          contains(
            "final part =\n"
            "                    queryParameters['p'] ??\n"
            "                    (parsedPage != null && parsedPage >= 0\n"
            "                        ? '\${parsedPage + 1}'\n"
            "                        : null);",
          ),
        );
        expect(storyBlock, contains('videoPush('));

        final urlSrc = _readRepoFile('lib/utils/url_utils.dart');
        final domainsBlock = _extractBlock(
          urlSrc,
          'static const _allowedRedirectDomains = [',
          '];',
        );
        expect(domainsBlock, contains("'bilibili.cn',"));
      },
    );
  });

  // =========================================================================
  // Wave BB5: AudioFocus Serialization, Duck-Lock, Multi-Window & Keyboard Shortcuts (7 tests)
  // =========================================================================
  group('Wave BB5: AudioFocus Serialization, Duck-Lock, Multi-Window & Keyboard Shortcuts (7 tests)', () {
    test(
      '29. audio_session.dart serializes setActive via _activeSeq/_activeChain and cancels stale requests',
      () {
        final src = _readRepoFile('lib/services/audio_session.dart');
        expect(src, contains('int _activeSeq = 0;'));
        expect(src, contains('Future<void> _activeChain = Future<void>.value();'));

        final setActiveBlock = _extractBlock(
          src,
          'Future<bool> setActive(bool active) {',
          'AudioSessionHandler() {',
        );
        expect(setActiveBlock, contains('final seq = ++_activeSeq;'));
        expect(setActiveBlock, contains('_shouldResume = false;'));
        expect(setActiveBlock, contains('_restoreDuck();'));
        expect(setActiveBlock, contains('_activeChain = _activeChain.then((_) async {'));
        expect(setActiveBlock, contains('if (seq != _activeSeq) {'));
      },
    );

    test(
      '30. audio_session.dart invokes _restoreDuck() across pause/unknown/duck and blocks background auto-resume',
      () {
        final src = _readRepoFile('lib/services/audio_session.dart');
        final interruptBlock = _extractBlock(
          src,
          'void _onInterrupted(AudioInterruptionEvent event) {',
          'case .unknown:\n      }\n    }\n  }',
        );

        final pauseBeginBlock = _extractBlock(
          interruptBlock,
          'case .pause:',
          'case .unknown:',
        );
        expect(pauseBeginBlock, contains('_restoreDuck();'));

        final unknownBeginIdx = interruptBlock.indexOf('case .unknown:');
        expect(unknownBeginIdx, isNonNegative);
        expect(
          interruptBlock.substring(unknownBeginIdx, unknownBeginIdx + 120),
          contains('_restoreDuck();'),
        );

        final endBlock = _extractBlock(
          interruptBlock,
          '} else {',
          'case .unknown:\n      }',
        );
        expect(endBlock, contains('case .duck:\n          _restoreDuck();'));
        expect(
          endBlock,
          contains(
            '(player.visible ||\n'
            '                      player.continuePlayInBackground.value ||\n'
            '                      player.isPipMode)',
          ),
        );
      },
    );

    test(
      '31. pl_player/controller.dart checks setActive(true) == false in play() and has zero background vid=no',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final playBlock = _extractBlock(
          src,
          'Future<void> play({bool repeat = false, bool hideControls = true}) async {',
          'Future<void> pause(',
        );
        expect(playBlock, contains('final granted = await audioSessionHandler?.setActive(true);'));
        expect(playBlock, contains('if (PlatformUtils.isMobile && granted == false) {'));
        expect(playBlock, contains('playerStatus = playerStatusRx.value = .paused;\n      return;'));
        expect(src, isNot(contains('onlyPlayAudio.value || isBackgroundAudioOnly')));
      },
    );

    test(
      '32. pl_player/controller.dart _shouldSkipAndroidOrientationLock guards PiP, ChromeOS, multi-window, and Android 16+ sw >= 600',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final skipBlock = _extractBlock(
          src,
          'bool get _shouldSkipAndroidOrientationLock {',
          'void _startOrientationListener() {',
        );
        expect(skipBlock, contains('if (!Platform.isAndroid) return false;'));
        expect(skipBlock, contains('if (isPipMode || DeviceUtils.isChromeOS) return true;'));
        expect(
          skipBlock,
          contains('if (MaxScreenSize.isWindowMode(width: size.width, height: size.height))'),
        );
        expect(
          skipBlock,
          contains('return DeviceUtils.sdkInt >= 36 && _currentShortestSide >= 600;'),
        );

        final orientBlock = _extractBlock(
          src,
          'void _onOrientationChanged(OrientationParams param) {',
          'if (controlsLock.value || _fsProcessing) return;',
        );
        expect(orientBlock, contains('if (!visible || _shouldSkipAndroidOrientationLock) return;'));

        final resetBlock = _extractBlock(
          src,
          'Future<void>? resetScreenRotation({bool force = false}) {',
          'void onCloseAll() {',
        );
        expect(resetBlock, contains('if (_shouldSkipAndroidOrientationLock) {'));
      },
    );

    test(
      '33. audio_handler.dart guards the entire Android PiP action update block with onPlay == null && (...)',
      () {
        final src = _readRepoFile('lib/services/audio_handler.dart');
        final pipBlock = _extractBlock(
          src,
          'if (Platform.isAndroid) {\n      if (onPlay == null &&',
          'else if (PlatformUtils.isOhos && OhosPipHelper.isActive)',
        );
        expect(
          pipBlock,
          contains(
            'if (onPlay == null &&\n'
            '          (AndroidHelper.isPipMode ||\n'
            '              (PlPlayerController.instance?.isAutoEnterPip == true &&\n'
            '                  PlPlayerController.instance?.visible == true))) {',
          ),
        );
      },
    );

    test(
      '34. main/view.dart enables keyboard shortcuts on Android and player_focus.dart triggers Android PiP on keyP',
      () {
        final mainSrc = _readRepoFile('lib/pages/main/view.dart');
        final shortcutBlock = _extractBlock(
          mainSrc,
          'static bool get _enableKeyboardShortcuts =>',
          'void initState() {',
        );
        expect(shortcutBlock, contains('Platform.isAndroid'));
        expect(shortcutBlock, contains('PlatformUtils.isDesktop'));
        expect(shortcutBlock, contains('PlatformUtils.isOhos'));

        final focusSrc = _readRepoFile('lib/pages/video/widgets/player_focus.dart');
        final keyPBlock = _extractBlock(
          focusSrc,
          'case LogicalKeyboardKey.keyP:',
          'case LogicalKeyboardKey.keyM:',
        );
        expect(
          keyPBlock,
          contains('else if (Platform.isAndroid && PiliAndroidHelper.isPipAvailable) {'),
        );
        expect(keyPBlock, contains('..enterPip();'));
      },
    );

    test(
      '35. android_helper.dart openUrl returns bool and avoids self-loop on verified domain when no external handler exists',
      () {
        final src = _readRepoFile('lib/utils/android/android_helper.dart');
        final openBlock = _extractBlock(
          src,
          'static bool openUrl(String url, {String? domain}) {',
          'jUrl?.release();\n    }\n  }',
        );
        expect(openBlock, contains('if (isVerified) {'));
        expect(openBlock, contains("err == 'package not found' ? '未找到可打开此链接的外部应用' : err"));
        expect(openBlock, contains('return false;'));
        expect(openBlock, contains('jStr?.release();'));
        expect(openBlock, contains('jUrl?.release();'));
      },
    );
  });

  // =========================================================================
  // Wave BB6: WebDAV LAN Permission, Post-Import Sync, Archive RAM & Foldable GlobalData (5 tests)
  // =========================================================================
  group('Wave BB6: WebDAV LAN Permission, Post-Import Sync, Archive RAM & Foldable GlobalData (5 tests)', () {
    test(
      '36. webdav.dart detects LAN hosts and requests Permission.accessLocalNetwork on Android 17+',
      () {
        final src = _readRepoFile('lib/pages/webdav/webdav.dart');
        expect(src, contains('static bool _isPrivateIpv4(List<int> b) {'));
        expect(src, contains('static bool _isLocalNetworkHost(String host) {'));

        final connectBlock = _extractBlock(
          src,
          'Future<webdav.Client> _connect(',
          'final cachedClient = _client;',
        );
        expect(
          connectBlock,
          contains('if (Platform.isAndroid && DeviceUtils.sdkInt >= 37) {'),
        );
        expect(connectBlock, contains('if (host != null && _isLocalNetworkHost(host)) {'));
        expect(
          connectBlock,
          contains('final status = await Permission.accessLocalNetwork.request();'),
        );
      },
    );

    test(
      '37. webdav.dart uses stable _getPlatformSuffix(), falls back between phone/pad on restore, and calls ConfigArchive.syncAfterImport()',
      () {
        final src = _readRepoFile('lib/pages/webdav/webdav.dart');
        final suffixBlock = _extractBlock(
          src,
          'static String _getPlatformSuffix() {',
          'Future<webdav.Client> _connect(',
        );
        expect(suffixBlock, contains('PiliAndroidHelper.maxScreenSize()'));
        expect(suffixBlock, contains("return math.min(size.\$1, size.\$2) >= 600 ? 'pad' : 'phone';"));
        expect(suffixBlock, contains('view.display'));

        final restoreBlock = _extractBlock(
          src,
          'Future<bool> restore() async {',
          'SmartDialog.showToast(\'恢复成功\');',
        );
        expect(restoreBlock, contains("'phone' => 'pad',"));
        expect(restoreBlock, contains("'pad' => 'phone',"));
        expect(restoreBlock, contains('ConfigArchive.syncAfterImport();'));
      },
    );

    test(
      '38. config_archive.dart syncAfterImport() refreshes platform/runtime state and _encodeConfigArchive uses TransferableTypedData + exportBytes()',
      () {
        final src = _readRepoFile('lib/utils/config_archive.dart');
        final syncBlock = _extractBlock(
          src,
          'static void syncAfterImport() {',
          'static Future<_ExportArchivePayload> _buildExportPayload() async {',
        );
        expect(syncBlock, contains('AndroidHelper.updateDocProvider(Pref.enableDocProvider);'));
        expect(syncBlock, contains('DisplayModeHelper.applySavedMode()'));
        expect(
          syncBlock,
          contains('videoPlayerServiceHandler?.enableBackgroundPlay = Pref.enableBackgroundPlay;'),
        );
        expect(syncBlock, contains('binding.scaleFactor = Pref.uiScale;'));
        expect(syncBlock, contains('..refreshHorizontalScreen();'));

        expect(src, contains('TransferableTypedData _encodeConfigArchive('));
        expect(src, contains('return TransferableTypedData.fromList([bytes]);'));
        expect(src, contains('static Future<Uint8List> exportBytes() async {'));
        expect(src, contains('return transferable.materialize().asUint8List();'));
      },
    );

    test(
      '39. export_import.dart uses Android FileType.any SAF picking, ZIP PK header check, ConfigArchive.exportBytes(), and _syncIfSettingsImport',
      () {
        final src = _readRepoFile('lib/common/widgets/dialog/export_import.dart');
        expect(src, contains('void _syncIfSettingsImport(Object? json, Function onImport) {'));
        expect(src, contains('ConfigArchive.syncAfterImport();'));

        expect(
          RegExp(r'type:\s*Platform\.isAndroid \? \.any : \.custom,')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
        expect(
          src,
          contains('if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {'),
        );
        expect(src, contains('bytes = await ConfigArchive.exportBytes();'));
        expect(
          RegExp(r'_syncIfSettingsImport\(json, onImport\);')
              .allMatches(src)
              .length,
          3,
        );
      },
    );

    test(
      '40. global_data.dart refreshHorizontalScreen() honors stored bool and safely recomputes from viewport/display when unset (behavioral + contract)',
      () async {
        final src = _readRepoFile('lib/utils/global_data.dart');
        expect(src, contains('void refreshHorizontalScreen() {'));

        final gd = GlobalData();
        await GStorage.setting.put(SettingBoxKey.horizontalScreen, true);
        gd.refreshHorizontalScreen();
        expect(gd.horizontalScreen, isTrue);

        await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);
        gd.refreshHorizontalScreen();
        expect(gd.horizontalScreen, isFalse);

        await GStorage.setting.delete(SettingBoxKey.horizontalScreen);
        expect(gd.refreshHorizontalScreen, returnsNormally);
      },
    );
  });

  // =========================================================================
  // Wave BB7: Audio/Podcast Mode (6 tests)
  // =========================================================================
  group('Wave BB7: Audio/Podcast Mode (6 tests)', () {
    test(
      '41. audio/base_controller.dart guards onPlay on setActive(true) == false and reports live player.state.buffering',
      () {
        final src = _readRepoFile('lib/pages/audio/base_controller.dart');

        final onPlayBlock = _extractBlock(
          src,
          'Future<void> onPlay() async {',
          'Future<void> onPause(',
        );
        expect(onPlayBlock, contains('final granted = await audioSessionHandler?.setActive(true);'));
        expect(onPlayBlock, contains('if (PlatformUtils.isMobile && granted == false) return;'));

        final updateBlock = _extractBlock(
          src,
          'void updatePlaybackState({Duration? position, String? debugLabel}) {',
          'Future<void> _initPlayerIfNeeded() {',
        );
        expect(updateBlock, contains('player?.state.buffering ?? false,'));
        expect(src, contains('stream.buffering.listen((bool buffering) {'));
      },
    );

    test(
      '42. audio/base_controller.dart binds/clears onSetSpeed and handles PlayRepeat.autoPlayRelated fallback',
      () {
        final src = _readRepoFile('lib/pages/audio/base_controller.dart');

        final bindBlock = _extractBlock(
          src,
          'void _bindServiceHandler() {',
          'void onInit() {',
        );
        expect(bindBlock, contains('..onSetSpeed = setSpeed'));

        final closeBlock = _extractBlock(
          src,
          'void onClose() {',
          'super.onClose();\n  }',
        );
        expect(closeBlock, contains('..onSetSpeed = null'));

        expect(
          src,
          contains(
            'late final Rx<PlayRepeat> playMode = switch (Pref.audioPlayMode) {\n'
            '    .autoPlayRelated => PlayRepeat.listOrder,',
          ),
        );
        expect(src, contains('case .autoPlayRelated:\n                playNext();'));
      },
    );

    test(
      '43. audio/base_controller.dart uses tear-off equality on shutdownTimerService onPause/isPlaying in onClose()',
      () {
        final src = _readRepoFile('lib/pages/audio/base_controller.dart');
        expect(src, contains('..onPause = onPause'));
        expect(src, contains('..isPlaying = isPlaying'));

        final closeBlock = _extractBlock(
          src,
          'void onClose() {',
          'videoPlayerServiceHandler',
        );
        expect(
          closeBlock,
          contains('final ownsShutdownTimer = shutdownTimerService.onPause == onPause;'),
        );
        expect(
          closeBlock,
          contains('if (shutdownTimerService.isPlaying == isPlaying) {'),
        );
      },
    );

    test(
      '44. audio/online_controller.dart & offline_controller.dart bounds-check playIndex and guard offline SponsorBlock init',
      () {
        final onlineSrc = _readRepoFile('lib/pages/audio/online_controller.dart');
        final onlinePlayIdx = _extractBlock(
          onlineSrc,
          'void playIndex(int index, {List<Int64>? subId}) {',
          'this.index = resolvedIdx ?? index;',
        );
        expect(
          onlinePlayIdx,
          contains('if (playlist == null || index < 0 || index >= playlist!.length) return;'),
        );

        final offlineSrc = _readRepoFile('lib/pages/audio/offline_controller.dart');
        final offlinePlayIdx = _extractBlock(
          offlineSrc,
          'void playIndex(int index) {',
          'void _initLocalSkipIfNeeded(',
        );
        expect(
          offlinePlayIdx,
          contains('if (playlist == null || index < 0 || index >= playlist!.length) return;'),
        );
        expect(
          offlinePlayIdx,
          contains(
            'if (!isClosed && this.index == index && audioItem.rawValue == entry) {\n'
            '        _initLocalSkipIfNeeded(entry);',
          ),
        );
      },
    );

    test(
      '45. audio/view.dart bounds-checks currIndex and resolves live playlist.indexOf(item) in offline & online sheets',
      () {
        final src = _readRepoFile('lib/pages/audio/view.dart');

        final offlineSheet = _extractBlock(
          src,
          'void _showOfflinePlaylist() {',
          'void _showOnlinePlaylist() {',
        );
        expect(
          offlineSheet,
          contains('if (currIndex == null || currIndex < 0 || currIndex >= playlist.length)'),
        );
        expect(offlineSheet, contains('final tapIdx = playlist.indexOf(item);'));
        expect(offlineSheet, contains('final removeIdx = playlist.indexOf(item);'));

        final onlineSheet = _extractBlock(
          src,
          'void _showOnlinePlaylist() {',
          'void _showPlaySettings() {',
        );
        expect(
          onlineSheet,
          contains('if (currIndex == null || currIndex < 0 || currIndex >= playlist.length)'),
        );
        expect(onlineSheet, contains('final removeIdx = playlist.indexOf(item);'));
        expect(onlineSheet, contains('final tapIdx = playlist.indexOf(item);'));
      },
    );

    test(
      '46. audio/view.dart maps PlayRepeat.autoPlayRelated icon safely (no UnimplementedError) and uses double.tryParse for volume %',
      () {
        final src = _readRepoFile('lib/pages/audio/view.dart');
        expect(src, isNot(contains('UnimplementedError')));

        final iconExtBlock = _extractBlock(
          src,
          'extension on PlayRepeat {',
          '};\n}',
        );
        expect(
          iconExtBlock,
          contains('.autoPlayRelated => Icons.playlist_play_rounded,'),
        );

        final moreBlock = _extractBlock(
          src,
          'void _showMore() {',
          'Widget _buildActions(',
        );
        expect(
          moreBlock,
          contains(
            "double.tryParse(player.getProperty('volume'))?.round() ?? Pref.playerVolume.round()",
          ),
        );
      },
    );
  });

  // =========================================================================
  // Wave BB8: Composers, RichTextItem, Mentions, ReplyItemGrpc, Vote, Danmaku & LaTeX (10 tests)
  // =========================================================================
  group('Wave BB8: Composers, RichTextItem, Mentions, ReplyItemGrpc, Vote, Danmaku & LaTeX (10 tests)', () {
    test(
      '47. reply_new, dynamics_create, and dynamics_repost views never call delete<EmotePanelController>()',
      () {
        for (final path in const <String>[
          'lib/pages/video/reply_new/view.dart',
          'lib/pages/dynamics_create/view.dart',
          'lib/pages/dynamics_repost/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            isNot(contains('delete<EmotePanelController>()')),
            reason: '$path must not delete shared EmotePanelController',
          );
        }
      },
    );

    test(
      '48. text_field/controller.dart updates _rawText = config.rawText in all 3 isRich replacement branches (behavioral + contract)',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/flutter/text_field/controller.dart',
        );
        final replaceBlock = _extractBlock(
          src,
          '({bool remove, List<RichTextItem>? toAdd})? onReplace(',
          'String toString() {',
        );
        expect(
          RegExp(r'_rawText = config\.rawText;').allMatches(replaceBlock).length,
          greaterThanOrEqualTo(4),
        );

        // Behavioral: replacing a rich item with plain text clears stale _rawText.
        final richItem = RichTextItem(
          type: RichTextType.emoji,
          text: '\uFFFC',
          range: const TextRange(start: 0, end: 1),
        );
        final ctr = RichTextEditingController(
          items: [
            RichTextItem.fromStart(
              '@alice ',
              rawText: 'alice',
              type: RichTextType.at,
              id: '100',
            ),
          ],
        );
        expect(richItem.isRich, isTrue);
        expect(ctr.items.single.rawText, 'alice');

        // Replace middle of rich item (branch 1: start < replaced.start && end > replaced.end)
        const delta1 = TextEditingDeltaReplacement(
          oldText: '@alice ',
          replacementText: 'bob',
          replacedRange: TextRange(start: 1, end: 6),
          selection: TextSelection.collapsed(offset: 4),
          composing: TextRange.empty,
        );
        ctr.syncRichText(delta1);
        expect(ctr.items.single.type, RichTextType.text);
        expect(ctr.items.single.text, 'bob');
        expect(ctr.items.single.rawText, 'bob');

        // Replace prefix of rich item (branch 3: start == replaced.start && end > replaced.end)
        final ctr2 = RichTextEditingController(
          items: [
            RichTextItem.fromStart(
              '@alice ',
              rawText: 'alice',
              type: RichTextType.at,
              id: '100',
            ),
          ],
        )..syncRichText(
          const TextEditingDeltaReplacement(
            oldText: '@alice ',
            replacementText: 'hi',
            replacedRange: TextRange(start: 0, end: 3),
            selection: TextSelection.collapsed(offset: 2),
            composing: TextRange.empty,
          ),
        );
        expect(ctr2.items.single.rawText, 'hi');

        // Replace suffix of rich item (branch 2: start < replaced.start && end <= replaced.end)
        final ctr3 = RichTextEditingController(
          items: [
            RichTextItem.fromStart(
              '@alice ',
              rawText: 'alice',
              type: RichTextType.at,
              id: '100',
            ),
          ],
        )..syncRichText(
          const TextEditingDeltaReplacement(
            oldText: '@alice ',
            replacementText: 'bye',
            replacedRange: TextRange(start: 3, end: 7),
            selection: TextSelection.collapsed(offset: 6),
            composing: TextRange.empty,
          ),
        );
        expect(ctr3.items.single.rawText, 'bye');
      },
    );

    test(
      '49. dynamics_mention controller & view use null-safe mentionList?.remove and group.groupName ?? empty',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/dynamics_mention/controller.dart');
        final onCheckBlock = _extractBlock(
          ctrlSrc,
          'void onCheck(bool? value, MentionItem item) {',
          'updateBtn();',
        );
        expect(onCheckBlock, contains('mentionList?.remove(item);'));
        expect(onCheckBlock, isNot(contains('mentionList!.remove')));

        final viewSrc = _readRepoFile('lib/pages/dynamics_mention/view.dart');
        expect(viewSrc, contains("Text(group.groupName ?? '')"));
        expect(viewSrc, isNot(contains('Text(group.groupName!)')));
      },
    );

    test(
      '50. dynamics_mention/view.dart & dynamics_select_topic/view.dart use local context instead of Get.context!',
      () {
        for (final path in const <String>[
          'lib/pages/dynamics_mention/view.dart',
          'lib/pages/dynamics_select_topic/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            isNot(contains('Get.context!')),
            reason: '$path must use local BuildContext instead of Get.context!',
          );
          expect(src, contains('context: context,'));
        }
      },
    );

    test(
      '51. reply_item_grpc.dart filters empty keys via .where((e) => e.isNotEmpty) before building specialTokens',
      () {
        final src = _readRepoFile(
          'lib/pages/video/reply/widgets/reply_item_grpc.dart',
        );
        final tokensBlock = _extractBlock(
          src,
          'final List<String> specialTokens = [',
          'final RegExp pattern = _resolveMessagePattern(specialTokens);',
        );
        expect(
          tokensBlock,
          contains('...content.emotes.keys.where((e) => e.isNotEmpty),'),
        );
        expect(
          tokensBlock,
          contains("...content.topics.keys.where((e) => e.isNotEmpty).map((e) => '#\$e#'),"),
        );
        expect(
          tokensBlock,
          contains("...content.atNameToMid.keys.where((e) => e.isNotEmpty).map((e) => '@\$e'),"),
        );
        expect(
          tokensBlock,
          contains('...urlKeys.where((e) => e.isNotEmpty),'),
        );
      },
    );

    test(
      '52. common_rich_text_pub_page.dart wraps cropImage in try/catch and null-checks OpusPicModel e.url',
      () {
        final src = _readRepoFile(
          'lib/pages/common/publish/common_rich_text_pub_page.dart',
        );
        final cropBlock = _extractBlock(
          src,
          'Future<void> onCropImage(int index, PicModel image) async {',
          'void onPickImageThrottle(',
        );
        expect(cropBlock, contains('final url = e.url;'));
        expect(cropBlock, contains('if (url == null || url.isEmpty) return;'));
        expect(
          cropBlock,
          contains('try {\n      croppedFile = await ImageCropper.platform.cropImage('),
        );
        expect(cropBlock, contains('if (mounted) SmartDialog.showToast(e.toString());'));
        expect(src, contains("url: e.url ?? '',"));
        expect(src, contains("ImageUtils.thumbnailUrl(e.url ?? '')"));
      },
    );

    test(
      '53. dynamics_create_vote controller & view compute live duration from DateTime.now() (>= 300s) and resolve options.indexOf(option)',
      () {
        final ctrlSrc = _readRepoFile(
          'lib/pages/dynamics_create_vote/controller.dart',
        );
        final createBlock = _extractBlock(
          ctrlSrc,
          'Future<void> onCreate() async {',
          'Future<void> onUpload(',
        );
        expect(
          createBlock,
          contains('final duration = endtime.value.difference(DateTime.now()).inSeconds;'),
        );
        expect(createBlock, contains('if (duration < 300) {'));

        final uploadBlock = _extractBlock(
          ctrlSrc,
          'Future<void> onUpload(Option option, String path) async {',
          'res.toast();',
        );
        expect(uploadBlock, contains('final idx = options.indexOf(option);'));
        expect(uploadBlock, contains('if (idx < 0) return;'));

        final viewSrc = _readRepoFile(
          'lib/pages/dynamics_create_vote/view.dart',
        );
        expect(
          viewSrc,
          contains(
            'if (newEndtime.difference(DateTime.now()) >=\n'
            '                                const Duration(minutes: 5)) {',
          ),
        );
      },
    );

    test(
      '54. video/send_danmaku/view.dart wraps panel in popScope to hidePanel() on back press',
      () {
        final src = _readRepoFile('lib/pages/video/send_danmaku/view.dart');
        final buildBlock = _extractBlock(
          src,
          'Widget build(BuildContext context) {',
          'Widget? get customPanel =>',
        );
        expect(buildBlock, contains('popScope('));
        expect(buildBlock, contains('canPop: panelType.value == .none,'));
        expect(
          buildBlock,
          contains(
            'if (!didPop && panelType.value != .none) {\n'
            '            hidePanel();\n'
            '          }',
          ),
        );
      },
    );

    test(
      '55. live_room/send_danmaku/view.dart wraps panel in popScope to hidePanel() on back press',
      () {
        final src = _readRepoFile('lib/pages/live_room/send_danmaku/view.dart');
        final buildBlock = _extractBlock(
          src,
          'Widget build(BuildContext context) {',
          'Widget? get customPanel =>',
        );
        expect(buildBlock, contains('popScope('));
        expect(buildBlock, contains('canPop: panelType.value == .none,'));
        expect(
          buildBlock,
          contains(
            'if (!didPop && panelType.value != .none) {\n'
            '            hidePanel();\n'
            '          }',
          ),
        );
      },
    );

    test(
      '56. LatexToUnicode preserves supplementary Unicode surrogate pairs in scripts and bare args without broken UTF-16 surrogates (behavioral)',
      () {
        final supSingle = LatexToUnicode.convert('x^😀');
        expect(supSingle, contains('😀'));
        expect(_hasUnpairedSurrogate(supSingle), isFalse);

        final supWithTrail = LatexToUnicode.convert('x^😀y');
        expect(supWithTrail, contains('😀'));
        expect(supWithTrail, endsWith('y'));
        expect(_hasUnpairedSurrogate(supWithTrail), isFalse);

        final subWithTrail = LatexToUnicode.convert('a_😀b');
        expect(subWithTrail, contains('😀'));
        expect(subWithTrail, endsWith('b'));
        expect(_hasUnpairedSurrogate(subWithTrail), isFalse);

        final sqrtSingle = LatexToUnicode.convert(r'\sqrt 😀');
        expect(sqrtSingle, '√😀');
        expect(_hasUnpairedSurrogate(sqrtSingle), isFalse);

        final sqrtWithTrail = LatexToUnicode.convert(r'\sqrt 😀z');
        expect(sqrtWithTrail, '√😀z');
        expect(_hasUnpairedSurrogate(sqrtWithTrail), isFalse);
      },
    );
  });
}
