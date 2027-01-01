import 'dart:io';

import 'package:PiliPlus/common/widgets/gesture/mouse_interactive_viewer.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero_dialog_route.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/pages/save_panel/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/app_bar_ani.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/reply_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter/gestures.dart'
    show ScaleGestureRecognizer, TapGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/file_picker/lib/src/file_picker_ohos.dart';
import '../../ohos_plugins/saver_gallery/lib/src/saver_gallery_ohos.dart';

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

  group('Wave AX1: Wave AW Adversarial P0/P1/P2 Fixes', () {
    test(
      'pl_player/controller.dart checks _playerCount > 1 BEFORE tearing down fullscreen/controls/audio and hideTaskControls guards _playerCount == 0',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          '_playerCount = 0;',
        );
        final stackedIdx = disposeBlock.indexOf(
          'if (!_isCloseAll && _playerCount > 1) {',
        );
        final audioOnlyResetIdx = disposeBlock.indexOf('onlyPlayAudio.value = false;');
        final fullTeardownIdx = disposeBlock.indexOf('final wasFullScreen = isFullScreen.value;');
        expect(stackedIdx, isNonNegative);
        expect(fullTeardownIdx, greaterThan(stackedIdx));
        expect(audioOnlyResetIdx, greaterThan(stackedIdx));

        final stackedBranch = _extractBlock(
          disposeBlock,
          'if (!_isCloseAll && _playerCount > 1) {',
          'return;\n    }',
        );
        expect(stackedBranch, contains('_playerCount -= 1;'));
        expect(stackedBranch, contains('controlsLock.value = false;'));
        expect(stackedBranch, contains('showControls.value = false;'));
        expect(stackedBranch, isNot(contains('onlyPlayAudio.value = false')));
        expect(stackedBranch, isNot(contains('danmakuController = null')));

        final hideBlock = _extractBlock(
          src,
          'void hideTaskControls() {',
          'void onSeekStart(',
        );
        expect(
          hideBlock,
          contains('if (_playerCount == 0) {\n      _timer = null;\n      return;\n    }'),
        );
      },
    );

    testWidgets(
      'ProgressBar schedules onDragCancel via scheduleMicrotask on drag-disable and dispose',
      (WidgetTester tester) async {
        final src = _readRepoFile(
          'lib/common/widgets/progress_bar/audio_video_progress_bar.dart',
        );
        final disposeBlock = _extractBlock(
          src,
          '@override\n  void dispose() {',
          'final Paint _baseBarPaint;',
        );
        expect(disposeBlock, contains('scheduleMicrotask(cancel);'));

        final setterBlock = _extractBlock(
          src,
          'set onDragStart(ThumbDragStartCallback? value) {',
          'ThumbDragUpdateCallback? get onDragUpdate',
        );
        expect(setterBlock, contains('scheduleMicrotask(cancel);'));

        var dragCancels = 0;
        Widget buildBar({bool allowDrag = true}) {
          return Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 280,
                height: 40,
                child: ProgressBar(
                  progress: 20,
                  total: 100,
                  buffered: 50,
                  barHeight: 4,
                  baseBarColor: Colors.grey,
                  progressBarColor: Colors.blue,
                  bufferedBarColor: Colors.lightBlue,
                  thumbColor: Colors.blue,
                  thumbGlowColor: Colors.blueAccent,
                  thumbRadius: 8,
                  thumbGlowRadius: 16,
                  onDragStart: allowDrag ? (_) {} : null,
                  onDragCancel: () => dragCancels++,
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildBar());
        final g = await tester.startGesture(
          tester.getCenter(find.byType(ProgressBar)),
        );
        await g.moveBy(const Offset(35, 0));
        await tester.pump();

        // Unmount mid-drag: deferred microtask fires cleanly during pump without re-entrancy.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(dragCancels, 1);
        await g.up();
      },
    );

    test(
      'player_focus.dart unmutes via setVolumeCapped on both desktop and mobile/OHOS',
      () {
        final src = _readRepoFile('lib/pages/video/widgets/player_focus.dart');
        final volBlock = _extractBlock(
          src,
          'void _setVolume({required bool isIncrease}) {',
          'void _stepPlaybackSpeed(',
        );
        expect(volBlock, contains('if (wasMuted && volume > 0) {'));
        expect(volBlock, contains('if (PlatformUtils.isDesktop) {'));
        expect(
          volBlock,
          contains(
            'plPlayerController.setVolumeCapped(\n          plPlayerController.videoPlayerController,\n          Pref.playerVolume / 100,\n        );',
          ),
        );
      },
    );

    test(
      'emote/view.dart ref-counts EmotePanelController lifecycle while whisper_detail/view.dart avoids premature deletion',
      () {
        final emoteSrc = _readRepoFile('lib/pages/emote/view.dart');
        expect(emoteSrc, contains('static int _refCount = 0;'));
        final initBlock = _extractBlock(
          emoteSrc,
          'void initState() {',
          '@override\n  void dispose() {',
        );
        expect(initBlock, contains('_refCount++;'));
        expect(initBlock, contains('Get.put(EmotePanelController())'));

        final disposeBlock = _extractBlock(
          emoteSrc,
          '@override\n  void dispose() {',
          '@override\n  bool get wantKeepAlive',
        );
        expect(disposeBlock, contains('_refCount--;'));
        expect(disposeBlock, contains('if (_refCount <= 0) {'));
        expect(disposeBlock, contains('_refCount = 0;'));
        expect(disposeBlock, contains('Get.delete<EmotePanelController>();'));

        final whisperSrc = _readRepoFile('lib/pages/whisper_detail/view.dart');
        final whisperDispose = _extractBlock(
          whisperSrc,
          '@override\n  void dispose() {',
          'super.dispose();\n  }',
        );
        expect(whisperDispose, isNot(contains('EmotePanelController')));
      },
    );

    testWidgets(
      'SavePanel defers onDirectShareFinished via scheduleMicrotask in dispose() and guards entry.mounted',
      (WidgetTester tester) async {
        final src = _readRepoFile('lib/pages/save_panel/view.dart');
        final shareBlock = _extractBlock(
          src,
          'static void shareDirect({dynamic upMid, dynamic item}) {',
          'static void toSavePanel(',
        );
        expect(
          shareBlock,
          contains(
            'if (entry.mounted) {\n        entry.remove();\n      }\n      entry.dispose();',
          ),
        );

        final disposeBlock = _extractBlock(
          src,
          '@override\n  void dispose() {',
          'String _resolveShareTitle()',
        );
        expect(
          disposeBlock,
          contains('scheduleMicrotask(() => widget.onDirectShareFinished?.call());'),
        );

        var finishedCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: SavePanel(
              item: const <ReplyInfo>[],
              directShare: false,
              onDirectShareFinished: () => finishedCount++,
            ),
          ),
        );

        // Removing the widget disposes SavePanel and invokes callback on microtask.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(finishedCount, 1);
      },
    );

    testWidgets(
      'MouseInteractiveViewer tracks Set<int> _activePointerIds and clears state on AppLifecycleState.paused',
      (WidgetTester tester) async {
        final src = _readRepoFile(
          'lib/common/widgets/gesture/mouse_interactive_viewer.dart',
        );
        expect(src, contains('WidgetsBindingObserver'));
        expect(src, contains('final Set<int> _activePointerIds = <int>{};'));
        expect(src, contains('WidgetsBinding.instance.addObserver(this);'));
        expect(src, contains('WidgetsBinding.instance.removeObserver(this);'));

        final lifecycleBlock = _extractBlock(
          src,
          'void didChangeAppLifecycleState(AppLifecycleState state) {',
          'void _onScaleStart(',
        );
        expect(lifecycleBlock, contains('_activePointerIds.clear();'));
        expect(lifecycleBlock, contains('_hadMultiPointer = false;'));
        expect(lifecycleBlock, contains('_ignoreSinglePointer = false;'));

        final recognizer = ScaleGestureRecognizer();
        final tapRecognizer = TapGestureRecognizer()..onTap = () {};
        final transformer = TransformationController();
        final childKey = GlobalKey();
        addTearDown(() {
          recognizer.dispose();
          tapRecognizer.dispose();
          transformer.dispose();
        });

        var panStarts = 0;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 300,
                height: 200,
                child: MouseInteractiveViewer(
                  childKey: childKey,
                  transformationController: transformer,
                  scaleGestureRecognizer: recognizer,
                  onPointerDown: (event) {
                    tapRecognizer.addPointer(event);
                    recognizer.addPointer(event);
                  },
                  onPanStart: (_) => panStarts++,
                  onPanUpdate: (_) {},
                  onPanEnd: (_) {},
                  onScaleUpdate: (_) {},
                  child: SizedBox(key: childKey, width: 300, height: 200),
                ),
              ),
            ),
          ),
        );

        final rect = tester.getRect(find.byType(MouseInteractiveViewer));
        // Simulate multi-touch down interrupted by app pause.
        final p1 = await tester.startGesture(rect.center - const Offset(20, 0));
        final p2 = await tester.startGesture(rect.center + const Offset(20, 0));
        await tester.pump();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await p1.cancel();
        await p2.cancel();
        await tester.pump();

        // After lifecycle pause cleared stuck pointer IDs, a fresh single-finger pan works!
        final panStartsBeforeP3 = panStarts;
        final p3 = await tester.startGesture(rect.center);
        await p3.moveBy(const Offset(30, 0));
        await tester.pump();
        await p3.up();
        await tester.pump();

        expect(panStarts, panStartsBeforeP3 + 1);
      },
    );

    test(
      'file_picker_ohos and saver_gallery_ohos normalize POSIX paths with toFilePath(windows: false) and guard Windows drive URIs',
      () async {
        for (final path in const <String>[
          'ohos_plugins/file_picker/lib/src/file_picker_ohos.dart',
          'ohos_plugins/saver_gallery/lib/src/saver_gallery_ohos.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains(
              "static final RegExp _windowsDriveUriPathPattern = RegExp(r'^/[A-Za-z]:/');",
            ),
            reason: path,
          );
          expect(
            src,
            contains(
              'Uri.file(decodedPath, windows: false).toFilePath(windows: false)',
            ),
            reason: path,
          );
        }

        const mediaExportChannel = MethodChannel(
          'com.piliplus.harmony/media_export',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(mediaExportChannel, (
              MethodCall call,
            ) async {
              if (call.method == 'pickFiles') {
                return <Object?>[
                  'file://docs/storage/Users/currentUser/video%201.mp4',
                  'file:///C:/Users/test/clip%202.mp4',
                ];
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(mediaExportChannel, null);
        });

        final picked = await FilePicker.pickFiles();
        expect(picked, hasLength(2));
        expect(picked[0].path, '/storage/Users/currentUser/video 1.mp4');
        if (Platform.isWindows) {
          expect(picked[1].path, r'C:\Users\test\clip 2.mp4');
        } else {
          expect(picked[1].path, '/C:/Users/test/clip 2.mp4');
        }

        final saveRes = await SaverGallery.saveFile(
          filePath: 'file://docs/tmp/sample%20photo.png',
          fileName: 'sample.png',
        );
        expect(saveRes.isSuccess, isFalse);
        expect(saveRes.errorMessage, 'File does not exist: /tmp/sample photo.png');
      },
    );
  });

  group(
    'Wave AX2: Android Native PiP/Fonts/OpenUrl/Provider + Player/LiveRoom 120Hz',
    () {
      test(
        'AndroidHelper.java clamps PiP aspect ratios to [100/239, 239/100] and caches PiP state across enterPip/updatePipActions/disableAutoEnterPip',
        () {
          final src = _readRepoFile(
            'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
          );
          final clampBlock = _extractBlock(
            src,
            'private static Rational clampPipAspectRatio(int width, int height) {',
            'public static void enterPip(',
          );
          expect(clampBlock, contains('return new Rational(16, 9);'));
          expect(clampBlock, contains('return new Rational(100, 239);'));
          expect(clampBlock, contains('return new Rational(239, 100);'));

          expect(src, contains('private static volatile Rational lastPipAspectRatio'));
          expect(src, contains('private static volatile boolean lastPipAutoEnter'));
          expect(src, contains('private static volatile boolean lastPipIsLive'));
          expect(src, contains('private static volatile boolean lastPipIsPlaying'));

          final updateBlock = _extractBlock(
            src,
            'public static void updatePipActions(',
            'private static void setPipActions(',
          );
          expect(updateBlock, contains('.setAspectRatio(lastPipAspectRatio)'));
          expect(updateBlock, contains('builder.setAutoEnterEnabled(lastPipAutoEnter);'));

          final disableBlock = _extractBlock(
            src,
            'public static void disableAutoEnterPip(',
            'public static int[] maxScreenSize(',
          );
          expect(disableBlock, contains('lastPipAutoEnter = false;'));
          expect(disableBlock, contains('.setAspectRatio(lastPipAspectRatio)'));
          expect(disableBlock, contains('.setAutoEnterEnabled(false)'));
          expect(
            disableBlock,
            contains('setPipActions(activity, builder, lastPipIsLive, lastPipIsPlaying);'),
          );
        },
      );

      test(
        'AndroidHelper.java uses Xml.newPullParser() fallback in fontFamilies() and API 34 WindowMetrics.getDensity() in maxScreenSize()',
        () {
          final src = _readRepoFile(
            'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
          );
          final maxBlock = _extractBlock(
            src,
            'public static int[] maxScreenSize() {',
            'public static void createShortcut(',
          );
          expect(
            maxBlock,
            contains('Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE'),
          );
          expect(maxBlock, contains('metrics.getDensity()'));

          final fontBlock = _extractBlock(
            src,
            'private static void parseFontFamiliesFromXml(',
            'public static void updateDocProvider(',
          );
          expect(fontBlock, contains('XmlPullParser parser = Xml.newPullParser();'));
          expect(fontBlock, contains('"/system/etc/fonts.xml"'));
          expect(fontBlock, contains('"/product/etc/fonts_customization.xml"'));
          expect(fontBlock, contains('"/system_ext/etc/fonts_customization.xml"'));
        },
      );

      test(
        'AndroidHelper.java openUrl uses CATEGORY_BROWSABLE + MATCH_ALL + EXTRA_EXCLUDE_COMPONENTS, back() uses moveTaskToBack(false), and createShortcut runs off main thread',
        () {
          final src = _readRepoFile(
            'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
          );
          final backBlock = _extractBlock(
            src,
            'public static void back() {',
            'public static void biliSendCommAntifraud(',
          );
          expect(backBlock, contains('activity.moveTaskToBack(false)'));

          final shortcutBlock = _extractBlock(
            src,
            'public static void createShortcut(',
            'private static void parseFontFamiliesFromXml(',
          );
          expect(shortcutBlock, contains('new Thread(() -> {'));
          expect(shortcutBlock, contains('"piliplus-shortcut"'));

          final openUrlBlock = _extractBlock(
            src,
            'public static String openUrl(',
            'public static String manufacturer(',
          );
          expect(openUrlBlock, contains('Intent.CATEGORY_BROWSABLE'));
          expect(openUrlBlock, contains('PackageManager.MATCH_ALL'));
          expect(openUrlBlock, contains('Intent.EXTRA_EXCLUDE_COMPONENTS'));
        },
      );

      test(
        'MainActivity.kt syncs AndroidHelper.isPipMode in onCreate & onPictureInPictureModeChanged and resets it in onDestroy',
        () {
          final src = _readRepoFile(
            'android/app/src/main/kotlin/com/example/piliplus/MainActivity.kt',
          );
          final onCreateBlock = _extractBlock(
            src,
            'override fun onCreate(',
            'override fun onDestroy(',
          );
          expect(
            onCreateBlock,
            contains(
              'AndroidHelper.isPipMode =\n            Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && isInPictureInPictureMode',
            ),
          );

          final onDestroyBlock = _extractBlock(
            src,
            'override fun onDestroy() {',
            'override fun onUserLeaveHint()',
          );
          expect(onDestroyBlock, contains('AndroidHelper.isPipMode = false'));

          final onPipBlock = _extractBlock(
            src,
            'override fun onPictureInPictureModeChanged(',
            'super.onPictureInPictureModeChanged(',
          );
          expect(
            onPipBlock,
            contains('AndroidHelper.isPipMode = isInPictureInPictureMode'),
          );
        },
      );

      test(
        'Android styles.xml and values-night/styles.xml configure Ucrop.CropTheme with DayNight and dark NoActionBar parents',
        () {
          final lightStyles = _readRepoFile(
            'android/app/src/main/res/values/styles.xml',
          );
          expect(
            lightStyles,
            contains(
              '<style name="Ucrop.CropTheme" parent="Theme.AppCompat.DayNight.NoActionBar"/>',
            ),
          );

          final nightStyles = _readRepoFile(
            'android/app/src/main/res/values-night/styles.xml',
          );
          expect(
            nightStyles,
            contains(
              '<style name="Ucrop.CropTheme" parent="Theme.AppCompat.NoActionBar"/>',
            ),
          );
        },
      );

      test(
        'BiliDocumentsProvider.kt guards root directory deletion, gates destructive flags on extraInfo, and rejects rename overwrite',
        () {
          final src = _readRepoFile(
            'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
          );
          final deleteBlock = _extractBlock(
            src,
            'override fun deleteDocument(documentId: String) {',
            'override fun moveDocument(',
          );
          expect(deleteBlock, contains('if (parent == null || !isWithinRoot(rootDir, parent))'));
          expect(deleteBlock, contains('Cannot delete root directory'));

          final renameBlock = _extractBlock(
            src,
            'override fun renameDocument(',
            'override fun getDocumentType(',
          );
          expect(
            renameBlock,
            contains('if (targetFile != file && existsOrSymlink(targetFile))'),
          );
          expect(renameBlock, contains('already exists'));

          final infoBlock = _extractBlock(
            src,
            'private fun MatrixCursor.appendFileInfo(',
            'companion object {',
          );
          expect(
            infoBlock,
            contains(
              'if (extraInfo && finalFile.parentFile.let { it != null && it.canWrite() })',
            ),
          );
        },
      );

      test(
        'pl_player/view/view.dart preserves vertical frosted charcoal OSD capsules, OLED PopupMenuButtons, and _canWriteSystemBrightness guard',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
          expect(src, contains('const Color _kOsdSurfaceColor = Color(0xCC141416);'));
          expect(src, contains('const Color _kOsdRimColor = Color(0x24FFFFFF);'));
          expect(src, contains('_buildOsdPill('));
          expect(src, contains('final menuBgColor ='));
          expect(src, contains('final menuShape = RoundedRectangleBorder('));
          expect(
            RegExp(r'color: menuBgColor,\s+shape: menuShape,')
                .allMatches(src)
                .length,
            greaterThanOrEqualTo(6),
          );
          expect(src, contains('bool? _canWriteSystemBrightness;'));
          expect(
            src,
            contains('ScreenBrightnessPlatform.instance.canChangeSystemBrightness'),
          );
        },
      );

      testWidgets(
        'AppBarAni toggles ExcludeSemantics/IgnorePointer with _isDismissed; live_room/view.dart uses 180ms _toolbarAnimCtr, _lastPipMode + didChangeMetrics(), and stops service on paused',
        (WidgetTester tester) async {
          final animCtr = AnimationController(
            vsync: const TestVSync(),
            duration: const Duration(milliseconds: 180),
          );
          addTearDown(animCtr.dispose);

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: AppBarAni(
                toolbarAnimCtr: animCtr,
                isTop: true,
                isFullScreen: false,
                removeSafeArea: true,
                child: const SizedBox(width: 100, height: 48),
              ),
            ),
          );

          // Initially dismissed -> both ExcludeSemantics and IgnorePointer are active.
          expect(
            tester
                .widget<ExcludeSemantics>(find.byType(ExcludeSemantics))
                .excluding,
            isTrue,
          );
          expect(
            tester.widget<IgnorePointer>(find.byType(IgnorePointer)).ignoring,
            isTrue,
          );

          // Opening toolbar clears _isDismissed immediately.
          animCtr.forward();
          await tester.pump();
          expect(
            tester
                .widget<ExcludeSemantics>(find.byType(ExcludeSemantics))
                .excluding,
            isFalse,
          );
          expect(
            tester.widget<IgnorePointer>(find.byType(IgnorePointer)).ignoring,
            isFalse,
          );

          // Reversing back to dismissed re-enables ExcludeSemantics & IgnorePointer.
          animCtr.reverse();
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<ExcludeSemantics>(find.byType(ExcludeSemantics))
                .excluding,
            isTrue,
          );
          expect(
            tester.widget<IgnorePointer>(find.byType(IgnorePointer)).ignoring,
            isTrue,
          );

          // live_room/view.dart contract verification
          final liveSrc = _readRepoFile('lib/pages/live_room/view.dart');
          expect(
            liveSrc,
            contains(
              '_toolbarAnimCtr ??= AnimationController(\n        vsync: this,\n        duration: const Duration(milliseconds: 180),\n      );',
            ),
          );
          expect(liveSrc, contains('bool _lastPipMode = false;'));
          final metricsBlock = _extractBlock(
            liveSrc,
            'void didChangeMetrics() {',
            'void didChangeAppLifecycleState(',
          );
          expect(metricsBlock, contains('if (isPipMode != _lastPipMode) {'));
          expect(metricsBlock, contains('_lastPipMode = isPipMode;'));

          final lifecycleBlock = _extractBlock(
            liveSrc,
            'void didChangeAppLifecycleState(AppLifecycleState state) {',
            '@override\n  Widget build(',
          );
          expect(
            lifecycleBlock,
            contains(
              'if (Platform.isAndroid && AndroidHelper.isPipMode && state == .inactive)',
            ),
          );
          expect(
            lifecycleBlock,
            contains('else if (state == .paused) {\n      liveController.stopService('),
          );
        },
      );
    },
  );

  group(
    'Wave AX3: 120Hz Viewer/Gallery, Reverse Curves, FAB Cadence & OLED Theme',
    () {
      test(
        'HeroDialogRoute uses 300ms/220ms durations with easeOutCubic/easeInCubic CurvedAnimation and disposes it',
        () {
          final route = HeroDialogRoute<void>(
            pageBuilder: (_, _, _) => const SizedBox.shrink(),
          );
          expect(route.opaque, isFalse);
          expect(route.transitionDuration, const Duration(milliseconds: 300));
          expect(
            route.reverseTransitionDuration,
            const Duration(milliseconds: 220),
          );

          final src = _readRepoFile(
            'lib/common/widgets/image_viewer/hero_dialog_route.dart',
          );
          expect(src, contains('curve: Curves.easeOutCubic,'));
          expect(src, contains('reverseCurve: Curves.easeInCubic,'));
          expect(src, contains('_curvedAnimation?.dispose();'));
        },
      );

      test(
        'GalleryViewer preserves lockTmpPadding/unlockTmpPadding lifecycle and uses 220ms easeOutCubic animateBack with RepaintBoundary',
        () {
          final src = _readRepoFile(
            'lib/common/widgets/image_viewer/gallery_viewer.dart',
          );
          expect(src, contains('lockTmpPadding(padding, orientation);'));
          expect(src, contains('unlockTmpPadding();'));
          expect(
            src,
            contains(
              '_animateController.animateBack(\n          0,\n          duration: const Duration(milliseconds: 220),\n          curve: Curves.easeOutCubic,\n        );',
            ),
          );
          expect(src, contains('child: RepaintBoundary(\n                  child: PageView.builder('));
        },
      );

      test(
        'Viewer drives transforms via ValueNotifier _transformTick + AnimatedBuilder and wraps child in RepaintBoundary',
        () {
          final src = _readRepoFile(
            'lib/common/widgets/image_viewer/viewer.dart',
          );
          expect(
            src,
            contains('final ValueNotifier<int> _transformTick = ValueNotifier<int>(0);'),
          );
          expect(src, contains('_transformTick.dispose();'));
          expect(src, contains('animation: _transformTick,'));
          expect(src, contains('child: RepaintBoundary(child: widget.child),'));
        },
      );

      test(
        'fab_mixin.dart uses 220ms/180ms cadence with easeInCubic/easeOutCubic reverse curves and disposes CurvedAnimation',
        () {
          final src = _readRepoFile('lib/pages/common/fab_mixin.dart');
          expect(src, contains('duration: const Duration(milliseconds: 220),'));
          expect(
            src,
            contains('reverseDuration: const Duration(milliseconds: 180),'),
          );
          expect(src, contains('curve: Curves.easeInCubic,'));
          expect(src, contains('reverseCurve: Curves.easeOutCubic,'));
          expect(src, contains('_disposeCurvedAnimation();'));

          final physicsSrc = _readRepoFile(
            'lib/common/widgets/scroll_physics.dart',
          );
          expect(physicsSrc, contains('class BouncingScrollPhysicsExt'));
          expect(physicsSrc, contains('mixin ClampingBoundaryMixin'));
        },
      );

      test(
        'ThemeUtils.darkenTheme applies pure-black OLED snackBarTheme, tooltipTheme, drawerTheme, dialogTheme, and popupMenuTheme',
        () {
          final baseDark = ThemeData.dark(useMaterial3: true);
          final oled = ThemeUtils.darkenTheme(baseDark);

          expect(oled.scaffoldBackgroundColor, Colors.black);
          expect(oled.canvasColor, Colors.black);
          expect(oled.colorScheme.surface, Colors.black);
          expect(oled.colorScheme.surfaceContainerLowest, Colors.black);
          expect(oled.snackBarTheme.shape, isA<RoundedRectangleBorder>());
          expect(oled.tooltipTheme.decoration, isA<BoxDecoration>());
          expect(oled.drawerTheme.backgroundColor, isNotNull);
          expect(oled.dialogTheme.shape, isA<RoundedRectangleBorder>());
          expect(oled.popupMenuTheme.shape, isA<RoundedRectangleBorder>());
        },
      );

      test(
        'emote_tooltip.dart and emote_tooltip_builder.dart support OLED-aware borderColor and dispose gesture recognizers',
        () {
          final tooltipSrc = _readRepoFile(
            'lib/common/widgets/emote_tooltip.dart',
          );
          expect(tooltipSrc, contains('this.borderColor,'));
          expect(tooltipSrc, contains('_rrectBorderPaint = Paint()'));
          expect(tooltipSrc, contains('_longPressRecognizer'));
          expect(tooltipSrc, contains('_tapGestureRecognizer'));

          final builderSrc = _readRepoFile(
            'lib/common/widgets/emote_tooltip_builder.dart',
          );
          expect(
            builderSrc,
            contains(
              'borderColor: colorScheme.outlineVariant.withValues(\n        alpha: colorScheme.isDark ? 0.28 : 0.16,\n      ),',
            ),
          );
        },
      );
    },
  );

  group(
    'Wave AX4: Android Utils/PiP/MediaStore/Updater + Download/ReplyUtils',
    () {
      test(
        'PageUtils.enterPip clamps extreme ratios to (100, 239)/(239, 100) and findEpisode returns null safely on empty list',
        () {
          expect(PageUtils.findEpisode(const <EpisodeItem>[]), isNull);
          expect(
            PageUtils.findEpisode(const <EpisodeItem>[], epId: 12345),
            isNull,
          );

          final ep1 = EpisodeItem(epId: 101, id: 1);
          final ep2 = EpisodeItem(epId: 202, id: 2);
          expect(
            PageUtils.findEpisode(<EpisodeItem>[ep1, ep2], epId: 202),
            same(ep2),
          );
          expect(
            PageUtils.findEpisode(<EpisodeItem>[ep1, ep2], epId: 999),
            same(ep1),
          );

          final src = _readRepoFile('lib/utils/page_utils.dart');
          final enterPipBlock = _extractBlock(
            src,
            'static void enterPip({',
            'static Future<void> pushDynDetail(',
          );
          expect(enterPipBlock, contains('width = 100;\n        height = 239;'));
          expect(enterPipBlock, contains('width = 239;\n        height = 100;'));
        },
      );

      test(
        'PiliAndroidHelper.openUrl calls AndroidHelper.openUrl when sdkInt < 31 or isDomainVerified and releases JNI strings',
        () {
          final src = _readRepoFile('lib/utils/android/android_helper.dart');
          final verifyBlock = _extractBlock(
            src,
            'static bool _isAnyDomainVerified(Iterable<String> domains) {',
            'static bool openUrl(String url, {String? domain}) {',
          );
          expect(verifyBlock, contains('AndroidHelper.isDomainVerified('));
          expect(verifyBlock, contains('jDomain?.release();'));

          final openBlock = _extractBlock(
            src,
            'static bool openUrl(String url, {String? domain}) {',
            'jUrl?.release();\n    }\n  }',
          );
          expect(openBlock, contains('DeviceUtils.sdkInt < 31 ||'));
          expect(
            openBlock,
            contains('_isAnyDomainVerified(_domainCandidates(url, domain))'),
          );
          expect(openBlock, contains('AndroidHelper.openUrl(jUrl)'));
          expect(openBlock, contains('jStr?.release();'));
          expect(openBlock, contains('jUrl?.release();'));
        },
      );

      test(
        'MaxScreenSize.init unconditionally registers AndroidHelper\$ToDart.onConfigurationChanged on Android',
        () {
          final src = _readRepoFile('lib/utils/max_screen_size.dart');
          final initBlock = _extractBlock(
            src,
            'static void init() {',
            'static void _initScreenSize() {',
          );
          expect(initBlock, contains('if (!Platform.isAndroid) return;'));
          expect(initBlock, contains('_initScreenSize();'));
          expect(
            initBlock,
            contains('AndroidHelper\$ToDart.onConfigurationChanged = func;'),
          );
          expect(initBlock, isNot(contains('isFoldable')));
        },
      );

      test(
        'audio_handler.dart deduplicates PiP actions via _lastPipActionState and persists notification permission prompt after request()',
        () {
          final src = _readRepoFile('lib/services/audio_handler.dart');
          expect(src, contains('(bool, bool)? _lastPipActionState;'));

          final permBlock = _extractBlock(
            src,
            'void _ensureAndroidNotificationPermission() {',
            '@override\n  Future<void> play()',
          );
          final reqIdx = permBlock.indexOf('await Permission.notification.request();');
          final putIdx = permBlock.indexOf(
            'await GStorage.setting.put(_kAndroidNotifPermRequestedKey, true);',
          );
          expect(reqIdx, isNonNegative);
          expect(putIdx, greaterThan(reqIdx));

          final pipBlock = _extractBlock(
            src,
            'if (onPlay == null &&',
            'else if (PlatformUtils.isOhos && OhosPipHelper.isActive)',
          );
          expect(pipBlock, contains('AndroidHelper.isPipMode ||'));
          expect(pipBlock, contains('if (_lastPipActionState != pipActionState) {'));
          expect(pipBlock, contains('_lastPipActionState = pipActionState;'));
          expect(pipBlock, contains('_lastPipActionState = null;'));
        },
      );

      test(
        'image_utils.dart routes Android videos to Movies/ album path and passes isVideo: true in downloadLivePhoto',
        () {
          final src = _readRepoFile('lib/utils/image_utils.dart');
          expect(
            src,
            contains("static final _videoAlbumPath = Platform.isAndroid\n      ? 'Movies/\${Constants.appName}'"),
          );
          final livePhotoBlock = _extractBlock(
            src,
            'static Future<bool> downloadLivePhoto({',
            'static Future<bool> downloadImg(',
          );
          expect(livePhotoBlock, contains('isVideo: true,'));
        },
      );

      test(
        'play_settings.dart keeps setSystemBrightness defaultVal: false and checks canChangeSystemBrightness when toggled on',
        () {
          final src = _readRepoFile(
            'lib/pages/setting/models/play_settings.dart',
          );
          final switchBlock = _extractBlock(
            src,
            'setKey: SettingBoxKey.setSystemBrightness,',
            'setKey: SettingBoxKey.enableSlideFS,',
          );
          expect(switchBlock, contains('defaultVal: false,'));
          expect(switchBlock, contains('_ensureSystemBrightnessPermission()'));

          final ensureBlock = _extractBlock(
            src,
            'Future<void> _ensureSystemBrightnessPermission() async {',
            'Future<void> _showSubtitleDialog(',
          );
          expect(
            ensureBlock,
            contains(
              'await ScreenBrightnessPlatform.instance.canChangeSystemBrightness;',
            ),
          );
        },
      );

      test(
        'update.dart selects Android APK by supportedAbis priority (distinguishing x86 vs x86_64) with universal/ABI-agnostic fallback',
        () {
          final src = _readRepoFile('lib/utils/update.dart');
          final dlBlock = _extractBlock(
            src,
            'static Future<void> onDownload(Map data, {String? ext}) async {',
            'final plat = Platform.operatingSystem;',
          );
          expect(dlBlock, contains('for (final abi in androidInfo.supportedAbis)'));
          expect(
            dlBlock,
            contains("nameLower.replaceAll('x86_64', '').contains('x86')"),
          );
          expect(dlBlock, contains("if (nameLower.contains('universal'))"));
          expect(dlBlock, contains('!_abiTagRegex.hasMatch(nameLower)'));
        },
      );

      test(
        'download_service.dart guards corrupted/empty media info and ReplyUtils.replyCast defensively handles malformed/missing maps',
        () {
          final dlSrc = _readRepoFile(
            'lib/services/download/download_service.dart',
          );
          expect(
            dlSrc,
            contains(
              "existingMediaInfo = parsed.segmentList.isEmpty\n                  ? const None(message: 'corrupted')",
            ),
          );
          expect(
            dlSrc,
            contains(
              "existingMediaInfo = parsed.video.isEmpty\n                  ? const None(message: 'corrupted')",
            ),
          );
          expect(
            dlSrc,
            contains('if (mediaFileInfo.segmentList.isEmpty) {\n            throw DownloadStatus.failPlayUrl;'),
          );
          expect(
            dlSrc,
            contains('if (mediaFileInfo.video.isEmpty) {\n            throw DownloadStatus.failPlayUrl;'),
          );

          // Behavioral test: missing/malformed nested values in replyCast must not throw TypeError.
          final malformed = ReplyUtils.replyCast(<String, dynamic>{
            'rpid': 42,
            'content': <String, dynamic>{
              'message': 'safe',
              'emote': 'not_a_map',
            },
            'member': <String, dynamic>{
              'mid': '77',
              'uname': 'SafeUser',
              'level_info': 'not_a_map',
              'vip': 'not_a_map',
              'official_verify': 'not_a_map',
              'pendant': 'not_a_map',
              'user_sailing_v2': <String, dynamic>{'card_bg': 'not_a_map'},
              'fans_detail': 'not_a_map',
            },
          });
          expect(malformed.id.toInt(), 42);
          expect(malformed.content.message, 'safe');
          expect(malformed.memberV2.basic.name, 'SafeUser');

          final minimal = ReplyUtils.replyCast(<String, dynamic>{'rpid': 7});
          expect(minimal.id.toInt(), 7);

          // Behavioral test: valid nested emote/member structures map cleanly.
          final valid = ReplyUtils.replyCast(<String, dynamic>{
            'rpid': 99,
            'content': <String, dynamic>{
              'message': 'hello',
              'members': <dynamic>[],
              'emote': <String, dynamic>{
                '[doge]': <String, dynamic>{
                  'text': '[doge]',
                  'meta': <String, dynamic>{'size': 2},
                },
              },
            },
            'member': <String, dynamic>{
              'mid': '12345',
              'uname': 'Tester',
              'avatar': 'https://example.com/a.png',
              'level_info': <String, dynamic>{'current_level': 6},
              'fans_detail': <String, dynamic>{
                'medal_name': 'Star',
                'level': 10,
              },
            },
          });
          expect(valid.id.toInt(), 99);
          expect(valid.memberV2.basic.name, 'Tester');
          expect(valid.memberV2.basic.level.toInt(), 6);
        },
      );
    },
  );

  group('Wave AX5: Pure-Black OLED Dividers & Rating Stars', () {
    test(
      'msg_feed_top views (at_me, like_detail, like_me, reply_me, sys_msg) use theme.colorScheme.outlineVariant dividers',
      () {
        for (final path in const <String>[
          'lib/pages/msg_feed_top/at_me/view.dart',
          'lib/pages/msg_feed_top/like_detail/view.dart',
          'lib/pages/msg_feed_top/like_me/view.dart',
          'lib/pages/msg_feed_top/reply_me/view.dart',
          'lib/pages/msg_feed_top/sys_msg/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('theme.colorScheme.outlineVariant.withValues('),
            reason: path,
          );
          expect(src, isNot(contains('Colors.grey.withValues(')), reason: path);
        }
      },
    );

    test(
      'whisper and whisper_secondary views use theme.colorScheme.outlineVariant dividers',
      () {
        for (final path in const <String>[
          'lib/pages/whisper/view.dart',
          'lib/pages/whisper_secondary/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('theme.colorScheme.outlineVariant.withValues('),
            reason: path,
          );
        }
      },
    );

    test(
      'pgc_review child and post views use Color(0xFFFFAD35) active stars and theme.colorScheme.outlineVariant empty stars',
      () {
        for (final path in const <String>[
          'lib/pages/pgc_review/child/view.dart',
          'lib/pages/pgc_review/post/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(src, contains('Color(0xFFFFAD35)'), reason: path);
          expect(
            src,
            contains('color: theme.colorScheme.outlineVariant,'),
            reason: path,
          );
        }
      },
    );
  });

  group(
    'Wave AX6: Video Playback, Episode Panel, Intro Controllers & Android PiP Lifecycle',
    () {
      test(
        'video/controller.dart guards empty durl, null/empty codecs in findVideoByQa, and non-Map Get.arguments',
        () {
          final src = _readRepoFile('lib/pages/video/controller.dart');
          expect(
            src,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : {};'),
          );
          expect(
            src,
            contains('if (data.durl case final durl? when durl.isNotEmpty) {'),
          );

          final qaBlock = _extractBlock(
            src,
            'VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {',
            'return bestVideo ?? videoList.first;',
          );
          expect(qaBlock, contains('final codecs = video.codecs;'));
          expect(qaBlock, contains('if (codecs == null || codecs.isEmpty) continue;'));
          expect(
            qaBlock,
            contains('final firstCodecs = videoList.first.codecs;'),
          );
        },
      );

      test(
        'video/view.dart calls disableAutoEnterPip() in didPushNext(), handles paused before _isPipMode early return, and bounds-guards onReversePlay()',
        () {
          final src = _readRepoFile('lib/pages/video/view.dart');

          final lifecycleBlock = _extractBlock(
            src,
            'void didChangeAppLifecycleState(AppLifecycleState state) {',
            'void _setPlayCallBack() {',
          );
          final iosOhosPipIdx = lifecycleBlock.indexOf(
            'if ((Platform.isIOS && IOSPipHelper.isActive) ||',
          );
          final pausedIdx = lifecycleBlock.indexOf('if (state == .paused) {');
          final androidPipIdx = lifecycleBlock.indexOf(
            'if (Platform.isAndroid && AndroidHelper.isPipMode) {',
          );
          expect(iosOhosPipIdx, isNonNegative);
          expect(pausedIdx, greaterThan(iosOhosPipIdx));
          expect(androidPipIdx, greaterThan(pausedIdx));

          final pushNextBlock = _extractBlock(
            src,
            'void didPushNext() {',
            'removeObserverMobile(this);',
          );
          expect(
            pushNextBlock,
            contains('PiliAndroidHelper.disableAutoEnterPip();'),
          );

          final reverseBlock = _extractBlock(
            src,
            'void onReversePlay({required bool isSeason}) {',
            'final reversed = pages.reversed.toList();',
          );
          expect(
            reverseBlock,
            contains(
              'if (sections == null ||\n          sectionIndex < 0 ||\n          sectionIndex >= sections.length)',
            ),
          );
          expect(
            reverseBlock,
            contains('if (episodes == null || episodes.isEmpty) return;'),
          );
          expect(
            reverseBlock,
            contains('if (pages == null || pages.isEmpty) return;'),
          );
        },
      );

      test(
        'video/widgets/header_control.dart guards showSetVideoQa() against missing hasData, empty dash video, and null supportFormats',
        () {
          final src = _readRepoFile(
            'lib/pages/video/widgets/header_control.dart',
          );
          final qaBlock = _extractBlock(
            src,
            'void showSetVideoQa() {',
            'final VideoQuality? currentVideoQa',
          );
          expect(qaBlock, contains('!videoDetailCtr.hasData ||'));
          expect(qaBlock, contains('videoInfo.dash == null ||'));
          expect(qaBlock, contains('videoInfo.dash!.video == null ||'));
          expect(qaBlock, contains('videoInfo.dash!.video!.isEmpty ||'));
          expect(qaBlock, contains('videoInfo.supportFormats == null'));
        },
      );

      test(
        'ugc/controller.dart resets _sectionIndex/_seasonIndex before scanning sections and safely unpacks Get.arguments',
        () {
          final src = _readRepoFile(
            'lib/pages/video/introduction/ugc/controller.dart',
          );
          expect(
            src,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
          );
          final updateBlock = _extractBlock(
            src,
            'void updateIndex({',
            'indexNotifier.notifyListeners();',
          );
          expect(
            updateBlock,
            contains('_partIndex = math.max(0, pages.indexWhere((e) => e.cid == cid));'),
          );
          expect(
            updateBlock,
            contains(
              'else {\n        _sectionIndex = 0;\n        _seasonIndex = 0;\n        outer:',
            ),
          );
        },
      );

      test(
        'pgc/controller.dart, local/view.dart, and common_intro_controller.dart guard empty episodes, clamp indices, and safely unpack Get.arguments',
        () {
          final pgcSrc = _readRepoFile(
            'lib/pages/video/introduction/pgc/controller.dart',
          );
          expect(
            pgcSrc,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
          );
          expect(pgcSrc, contains('if (episodes.isEmpty) return false;'));
          expect(
            pgcSrc,
            contains('sectionIndex >= 0 &&\n          sectionIndex < sections.length'),
          );

          final localSrc = _readRepoFile(
            'lib/pages/video/introduction/local/view.dart',
          );
          expect(
            localSrc,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
          );

          final commonSrc = _readRepoFile(
            'lib/pages/common/common_intro_controller.dart',
          );
          expect(
            commonSrc,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
          );
          expect(commonSrc, contains('if (list == null || list.isEmpty) {'));
          expect(
            commonSrc,
            contains('list.firstWhereOrNull((e) => e.id == quickFavId)'),
          );
        },
      );

      test(
        'episode_panel/view.dart clamps sectionIndex, guards _isFavPending || seasonId == null, and bounds-checks _sections/_posList',
        () {
          final src = _readRepoFile('lib/pages/episode_panel/view.dart');
          expect(
            src,
            contains(
              '_tabIndex = () => _sections.isEmpty\n            ? 0\n            : _ugcController.sectionIndex.clamp(0, _sections.length - 1);',
            ),
          );
          expect(src, contains('if (tabIndex < 0 || tabIndex >= _sections.length)'));
          expect(src, contains('if (tabIndex >= _posList.length)'));
          expect(src, contains('if (_isFavPending || seasonId == null) return;'));
        },
      );
    },
  );

  group('Wave AX7: Deep-Link & Route Entry Crash Guards (Batch 1)', () {
    test(
      'article_list/{controller,view}.dart and dynamics_topic/{controller,view}.dart default missing params and emit Error(\'参数错误\')',
      () {
        final alCtrl = _readRepoFile('lib/pages/article_list/controller.dart');
        expect(alCtrl, contains("final id = Get.parameters['id'] ?? '';"));
        expect(alCtrl, contains("const Error('参数错误')"));

        final alView = _readRepoFile('lib/pages/article_list/view.dart');
        expect(alView, contains("tag: Get.parameters['id'] ?? '',"));

        final dtCtrl = _readRepoFile(
          'lib/pages/dynamics_topic/controller.dart',
        );
        expect(dtCtrl, contains("final topicId = Get.parameters['id'] ?? '';"));
        expect(dtCtrl, contains("String topicName = Get.parameters['name'] ?? '';"));
        expect(dtCtrl, contains("const Error('参数错误')"));

        final dtView = _readRepoFile('lib/pages/dynamics_topic/view.dart');
        expect(dtView, contains('int.tryParse(_controller.topicId)'));
      },
    );

    test(
      'live_room/controller.dart safely parses roomId across int, String, Map, and Get.parameters without throwing',
      () {
        final src = _readRepoFile('lib/pages/live_room/controller.dart');
        final parseBlock = _extractBlock(
          src,
          'int roomId = switch (Get.arguments) {',
          '};',
        );
        expect(parseBlock, contains('String s => int.tryParse(s) ?? 0,'));
        expect(parseBlock, contains("Map m => safeToInt(m['roomId']) ?? 0,"));
        expect(
          parseBlock,
          contains("_ => int.tryParse(Get.parameters['roomId'] ?? '') ?? 0,"),
        );
      },
    );

    test(
      'audio/{online_controller,offline_controller,view}.dart safely unpack Get.arguments with safeToInt and nonNulls',
      () {
        final onlineSrc = _readRepoFile('lib/pages/audio/online_controller.dart');
        expect(
          onlineSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(onlineSrc, contains("final parsedOid = safeToInt(args['oid']) ?? 0;"));
        expect(onlineSrc, contains("itemType = safeToInt(args['itemType']) ?? 1;"));
        expect(onlineSrc, contains('rawSubId.map(safeToInt).nonNulls'));

        final offlineSrc = _readRepoFile(
          'lib/pages/audio/offline_controller.dart',
        );
        expect(
          offlineSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(offlineSrc, contains("safeToInt(args['index'])"));
        expect(offlineSrc, contains("safeToInt(args['cid'])"));

        final viewSrc = _readRepoFile('lib/pages/audio/view.dart');
        expect(
          viewSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
      },
    );

    test(
      'member_contribute/controller.dart, dynamics_detail/{controller,view}.dart, and whisper_detail/controller.dart use firstWhereOrNull and invalid-arg Error guards',
      () {
        final mcSrc = _readRepoFile(
          'lib/pages/member_contribute/controller.dart',
        );
        expect(mcSrc, contains('_ctr.tab2?.firstWhereOrNull('));
        expect(mcSrc, contains('if (contribute == null) return;'));

        final ddCtrl = _readRepoFile(
          'lib/pages/dynamics_detail/controller.dart',
        );
        expect(ddCtrl, contains('final rawArgs = Get.arguments;'));
        expect(ddCtrl, contains("const Error('动态参数无效')"));
        expect(ddCtrl, contains('final parsedOid = int.tryParse(commentIdStr);'));
        expect(ddCtrl, contains("const Error('无效的评论ID')"));

        final ddView = _readRepoFile('lib/pages/dynamics_detail/view.dart');
        expect(ddView, contains('final args = Get.arguments;'));

        final wdCtrl = _readRepoFile(
          'lib/pages/whisper_detail/controller.dart',
        );
        expect(wdCtrl, contains('final parsedId = safeToInt(rawId) ?? 0;'));
        expect(wdCtrl, contains("mid = safeToInt(argsMap['mid']);"));
        expect(wdCtrl, contains("const Error('会话参数无效')"));
        expect(wdCtrl, contains('list.firstWhereOrNull('));
      },
    );
  });

  group('Wave AX8: Deep-Link & Route Entry Crash Guards (Batch 2)', () {
    test(
      'member_guard/{controller,view}.dart safely parse ruid/count with safeToInt and emit Error(\'舰队参数无效\')',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/member_guard/controller.dart');
        expect(
          ctrlSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(
          ctrlSrc,
          contains("return safeToInt(args['ruid']) ?? safeToInt(Get.parameters['ruid']) ?? 0;"),
        );
        expect(ctrlSrc, contains("const Error('舰队参数无效')"));

        final viewSrc = _readRepoFile('lib/pages/member_guard/view.dart');
        expect(
          viewSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(viewSrc, contains("_count = safeToInt(args['count']);"));
      },
    );

    test(
      'member_video_web/{archive,base,season_series} safely unpack Get.arguments/Get.parameters with safeToInt and emit invalid-param Error states',
      () {
        final archiveView = _readRepoFile(
          'lib/pages/member_video_web/archive/view.dart',
        );
        expect(
          archiveView,
          contains("final mid = safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid']) ?? 0;"),
        );

        final baseCtrl = _readRepoFile(
          'lib/pages/member_video_web/base/controller.dart',
        );
        expect(
          baseCtrl,
          contains("return safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid']) ?? 0;"),
        );
        expect(baseCtrl, contains("const Error('用户参数无效')"));

        final baseView = _readRepoFile(
          'lib/pages/member_video_web/base/view.dart',
        );
        expect(
          baseView,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );

        final ssCtrl = _readRepoFile(
          'lib/pages/member_video_web/season_series/controller.dart',
        );
        expect(ssCtrl, contains("_id = safeToInt(args['id']) ?? 0;"));
        expect(ssCtrl, contains("const Error('合集参数无效')"));

        final ssView = _readRepoFile(
          'lib/pages/member_video_web/season_series/view.dart',
        );
        expect(
          ssView,
          contains("final mid = safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid']) ?? 0;"),
        );
        expect(ssView, contains("final id = safeToInt(args['id']) ?? 0;"));
      },
    );

    test(
      'main_reply/controller.dart and setting/pages/bar_set.dart safely unpack Get.arguments/Get.parameters without unchecked casts',
      () {
        final mrCtrl = _readRepoFile('lib/pages/main_reply/controller.dart');
        expect(
          mrCtrl,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(
          mrCtrl,
          contains("oid = safeToInt(args['oid']) ?? safeToInt(Get.parameters['oid']) ?? 0;"),
        );
        expect(mrCtrl, contains("const Error('评论参数无效')"));

        final barSet = _readRepoFile('lib/pages/setting/pages/bar_set.dart');
        expect(
          barSet,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(
          barSet,
          contains("key = args['key'] is String ? args['key'] as String : '';"),
        );
        expect(
          barSet,
          contains("title = args['title'] is String ? args['title'] as String : '';"),
        );
        expect(barSet, contains('rawBars.whereType<EnumWithLabel>()'));
      },
    );

    test(
      'fan/controller.dart, follow/controller.dart, and follow_type/controller.dart safely parse mid from Get.arguments or Get.parameters',
      () {
        for (final path in const <String>[
          'lib/pages/fan/controller.dart',
          'lib/pages/follow/controller.dart',
          'lib/pages/follow_type/controller.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
            reason: path,
          );
          expect(
            src,
            contains("safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid'])"),
            reason: path,
          );
        }
      },
    );
  });
}
