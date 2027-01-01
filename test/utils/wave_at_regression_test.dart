import 'dart:io';

import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart' as pili_pop;
import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/common/widgets/simple_app_bar.dart';
import 'package:PiliPlus/pages/live_room/widgets/live_room_layout.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/setting_layout.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' hide PopScope;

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

class _DualImageGridHost extends StatefulWidget {
  const _DualImageGridHost({super.key, required this.picArr});

  final List<ImageModel> picArr;

  @override
  State<_DualImageGridHost> createState() => _DualImageGridHostState();
}

class _DualImageGridHostState extends State<_DualImageGridHost> {
  int _rebuilds = 0;

  void bump() => setState(() => _rebuilds++);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('rebuilds=$_rebuilds'),
        ImageGridView(picArr: widget.picArr),
        ImageGridView(picArr: widget.picArr),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-wave-at-test-');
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

  group('Wave AT1: Wave AS Adversarial Fixes', () {
    testWidgets(
      'ImageGridView assigns distinct stable Hero tags to two sibling mounts with identical picArr URLs across parent rebuilds',
      (WidgetTester tester) async {
        const sharedUrl = 'https://i0.hdslb.com/bfs/archive/same_hero_pic.jpg';
        final sharedPics = <ImageModel>[
          ImageModel(width: 200, height: 200, url: sharedUrl),
        ];
        final hostKey = GlobalKey<_DualImageGridHostState>();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                child: _DualImageGridHost(key: hostKey, picArr: sharedPics),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);

        final heroesBefore = tester.widgetList<Hero>(find.byType(Hero)).toList();
        expect(heroesBefore, hasLength(2));
        final tag1Before = heroesBefore[0].tag;
        final tag2Before = heroesBefore[1].tag;
        expect(tag1Before, isNot(equals(tag2Before)));
        expect(tag1Before.toString(), startsWith(sharedUrl));
        expect(tag2Before.toString(), startsWith(sharedUrl));

        // Rebuilding the parent must keep the exact same Hero tag per mount.
        hostKey.currentState!.bump();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('rebuilds=1'), findsOneWidget);

        final heroesAfter = tester.widgetList<Hero>(find.byType(Hero)).toList();
        expect(heroesAfter, hasLength(2));
        expect(heroesAfter[0].tag, equals(tag1Before));
        expect(heroesAfter[1].tag, equals(tag2Before));
      },
    );

    test(
      'mpv_session.cpp sets autoPlay/userPaused synchronously in EnqueueControl for Reload/Pause/Stop without stale overwrites in ProcessControl, keeping <= 20 mpv_* symbols',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        final enqueueBlock = _extractBlock(
          src,
          'bool EnqueueControl(',
          'PolledState TakeSnapshot(',
        );
        final reloadBranch = _extractBlock(
          enqueueBlock,
          'else if (control.kind == ControlKind::Reload)',
          'else if (control.kind == ControlKind::Stop)',
        );
        expect(reloadBranch, contains('session->autoPlay.store(control.autoPlay);'));
        expect(reloadBranch, contains('session->userPaused.store(!control.autoPlay);'));

        final pauseStopSync = _extractBlock(
          enqueueBlock,
          'if (control.kind == ControlKind::Pause)',
          'session->controls.push_back(control);',
        );
        expect(pauseStopSync, contains('session->userPaused.store(paused);'));
        expect(pauseStopSync, contains('session->autoPlay.store(!paused);'));
        expect(pauseStopSync, contains('else if (control.kind == ControlKind::Stop)'));
        expect(pauseStopSync, contains('session->autoPlay.store(false);'));
        expect(pauseStopSync, contains('session->userPaused.store(true);'));

        final processPause = _extractBlock(
          src,
          'case ControlKind::Pause:',
          'case ControlKind::Stop:',
        );
        expect(processPause, isNot(contains('userPaused.store')));
        expect(processPause, isNot(contains('autoPlay.store')));

        final processStop = _extractBlock(
          src,
          'case ControlKind::Stop:',
          'case ControlKind::Seek:',
        );
        expect(processStop, isNot(contains('userPaused.store')));
        expect(processStop, isNot(contains('autoPlay.store')));

        final symbols = RegExp(r'\b(mpv_[a-z0-9_]+)\s*\(')
            .allMatches(src)
            .map((m) => m.group(1)!)
            .toSet();
        expect(symbols.length, lessThanOrEqualTo(20));
      },
    );

    test(
      'WbiSign.clearFailureCooldown clears _lastFailedAt and http/init.dart _onConnectivityChanged invokes it on reconnect',
      () {
        // Behavioral check: clearFailureCooldown executes cleanly.
        expect(WbiSign.clearFailureCooldown, returnsNormally);

        final wbiSrc = _resolveRepoFile('lib/utils/wbi_sign.dart').readAsStringSync();
        final clearBlock = _extractBlock(
          wbiSrc,
          'static void clearFailureCooldown()',
          'static void invalidate()',
        );
        expect(clearBlock, contains('_lastFailedAt = null;'));

        final initSrc = _resolveRepoFile('lib/http/init.dart').readAsStringSync();
        final connBlock = _extractBlock(
          initSrc,
          'static void _onConnectivityChanged(',
          'static void _watchConnectivity()',
        );
        expect(
          connBlock,
          contains('listEquals(result, const [ConnectivityResult.none])'),
        );
        expect(connBlock, contains('WbiSign.clearFailureCooldown();'));
      },
    );

    test(
      'ugc/controller.dart playRelated captures wasCompleted and guards async callback with plPlayerCtr.bvid == reqBvid and !plPlayerCtr.isPipMode',
      () {
        final src = _resolveRepoFile(
          'lib/pages/video/introduction/ugc/controller.dart',
        ).readAsStringSync();

        final playRelatedBlock = _extractBlock(
          src,
          'bool playRelated() {',
          'if (relatedCtr.loadingState.value case Success(',
        );
        expect(
          playRelatedBlock,
          contains('final wasCompleted ='),
        );
        expect(
          playRelatedBlock,
          contains('videoDetailCtr.plPlayerController.playerStatus.isCompleted;'),
        );
        expect(playRelatedBlock, contains('plPlayerCtr.bvid == reqBvid'));
        expect(
          playRelatedBlock,
          contains('(!wasCompleted || plPlayerCtr.playerStatus.isCompleted)'),
        );
        expect(playRelatedBlock, contains('!plPlayerCtr.isPipMode'));
      },
    );

    test(
      'download_manager.dart guards premature stream EOF truncation with contentLength > 0 && received < contentLength',
      () {
        final src = _resolveRepoFile(
          'lib/services/download/download_manager.dart',
        ).readAsStringSync();

        final truncationBlock = _extractBlock(
          src,
          'if (contentLength > 0 && received < contentLength)',
          'final finalSink = sink!;',
        );
        expect(truncationBlock, contains('if (hasNextCandidate)'));
        expect(truncationBlock, contains('candidateIndex++;'));
        expect(
          truncationBlock,
          contains("StateError('incomplete download: \$received/\$contentLength')"),
        );
      },
    );

    test(
      'pl_player/controller.dart guards deferred video-pref hydration with _userSetPlaybackSpeed and _userSetPlayRepeat',
      () {
        final src = _resolveRepoFile(
          'lib/plugin/pl_player/controller.dart',
        ).readAsStringSync();

        expect(src, contains('bool _userSetPlaybackSpeed = false;'));
        expect(src, contains('bool _userSetPlayRepeat = false;'));

        final hydrateBlock = _extractBlock(
          src,
          'if (!_hydratedVideoPrefs && GStorage.isVideoReady)',
          '_prefFit =',
        );
        expect(hydrateBlock, contains('if (!_userSetPlaybackSpeed)'));
        expect(hydrateBlock, contains('_playbackSpeed.value = Pref.playSpeedDefault;'));
        expect(hydrateBlock, contains('if (!_userSetPlayRepeat)'));
        expect(hydrateBlock, contains('playRepeat = Pref.playRepeat;'));

        expect(src, contains('_userSetPlaybackSpeed = true;'));
        final setRepeatBlock = _extractBlock(
          src,
          'void setPlayRepeat(PlayRepeat type)',
          'playRepeat = type;',
        );
        expect(setRepeatBlock, contains('_userSetPlayRepeat = true;'));
      },
    );
  });

  group(
    'Wave AT2: Android Native JNI, TargetSDK 37 Edge-to-Edge, Predictive Back, R8 & Gradle',
    () {
      test(
        'AndroidHelper.java hardens biliSendCommAntifraud, getLiveActivity HostActivity fallback, PiP catch clauses, and createShortcut',
        () {
          final src = _resolveRepoFile(
            'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
          ).readAsStringSync();

          final getLiveBlock = _extractBlock(
            src,
            'private static Activity getLiveActivity(long engineId)',
            'public static int sdkInt()',
          );
          expect(getLiveBlock, contains('activity = HostActivity.get();'));

          final antifraudBlock = _extractBlock(
            src,
            'public static void biliSendCommAntifraud(',
            'public static void openLinkVerifySettings()',
          );
          expect(antifraudBlock, contains('Context context = getContext();'));
          expect(antifraudBlock, contains('if (context == null)'));
          expect(
            antifraudBlock,
            contains('catch (ActivityNotFoundException | SecurityException ignored)'),
          );

          const pipCatch =
              'catch (IllegalArgumentException | IllegalStateException | SecurityException | UnsupportedOperationException ignored)';
          final enterPipBlock = _extractBlock(
            src,
            'public static void enterPip(',
            'public static void updatePipActions(',
          );
          final updatePipBlock = _extractBlock(
            src,
            'public static void updatePipActions(',
            'private static void setPipActions(',
          );
          final disablePipBlock = _extractBlock(
            src,
            'public static void disableAutoEnterPip(',
            'public static int[] maxScreenSize()',
          );
          expect(enterPipBlock, contains(pipCatch));
          expect(updatePipBlock, contains(pipCatch));
          expect(disablePipBlock, contains(pipCatch));

          final shortcutBlock = _extractBlock(
            src,
            'public static void createShortcut(',
            'public static String[] fontFamilies()',
          );
          expect(shortcutBlock, contains('try {'));
          expect(shortcutBlock, contains('catch (Exception ignored)'));
        },
      );

      test(
        'MainActivity.kt configures LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS, assigns window.attributes, and disables navigation bar contrast enforcement',
        () {
          final src = _resolveRepoFile(
            'android/app/src/main/kotlin/com/example/piliplus/MainActivity.kt',
          ).readAsStringSync();

          final onCreateBlock = _extractBlock(
            src,
            'override fun onCreate(',
            'override fun onDestroy()',
          );
          expect(
            onCreateBlock,
            contains('LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS'),
          );
          expect(onCreateBlock, contains('window.attributes = attrs'));
          expect(
            onCreateBlock,
            contains('window.isNavigationBarContrastEnforced = false'),
          );
        },
      );

      test(
        'AndroidManifest.xml enables predictive back, removes deprecated package attribute, and preserves dataExtractionRules & bili2233.cn',
        () {
          final src = _resolveRepoFile(
            'android/app/src/main/AndroidManifest.xml',
          ).readAsStringSync();

          expect(src, contains('android:enableOnBackInvokedCallback="true"'));
          expect(src, isNot(contains('package="com.example.piliplus"')));
          expect(
            src,
            contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
          );
          expect(src, contains('android:host="bili2233.cn"'));
        },
      );

      test(
        'All 4 Android styles.xml enforce windowDrawsSystemBarBackgrounds=true, enforceNavigationBarContrast=false, and v31+ always cutout mode',
        () {
          const allStyles = <String>[
            'android/app/src/main/res/values/styles.xml',
            'android/app/src/main/res/values-night/styles.xml',
            'android/app/src/main/res/values-v31/styles.xml',
            'android/app/src/main/res/values-night-v31/styles.xml',
          ];

          for (final path in allStyles) {
            final src = _resolveRepoFile(path).readAsStringSync();
            expect(
              RegExp(
                r'<item name="android:windowDrawsSystemBarBackgrounds">true</item>',
              ).allMatches(src).length,
              2,
              reason: '$path should set windowDrawsSystemBarBackgrounds=true in LaunchTheme and NormalTheme',
            );
            expect(
              RegExp(
                r'<item name="android:enforceNavigationBarContrast"[^>]*>false</item>',
              ).allMatches(src).length,
              2,
              reason: '$path should set enforceNavigationBarContrast=false in LaunchTheme and NormalTheme',
            );

            if (path.contains('-v31')) {
              expect(
                RegExp(
                  r'<item name="android:windowLayoutInDisplayCutoutMode">always</item>',
                ).allMatches(src).length,
                2,
                reason: '$path should use always cutout mode in LaunchTheme and NormalTheme',
              );
            }
          }
        },
      );

      test(
        'proguard-rules.pro, android/app/build.gradle.kts, and android/gradle.properties enforce R8 JNI keep rules and modern Gradle config',
        () {
          final proguard = _resolveRepoFile(
            'android/app/proguard-rules.pro',
          ).readAsStringSync();
          expect(
            proguard,
            contains('-keepattributes InnerClasses,EnclosingMethod,Signature'),
          );
          expect(proguard, contains('-keep class com.github.dart_lang.jni.** { *; }'));

          final buildGradle = _resolveRepoFile(
            'android/app/build.gradle.kts',
          ).readAsStringSync();
          expect(buildGradle, contains('import java.util.Properties'));
          expect(buildGradle, contains('.use {'));
          expect(buildGradle, contains('packaging {'));
          expect(buildGradle, isNot(contains('applicationVariants')));

          final gradleProps = _resolveRepoFile(
            'android/gradle.properties',
          ).readAsStringSync();
          expect(gradleProps, contains('android.enableJetifier=false'));
        },
      );
    },
  );

  group('Wave AT3: HarmonyOS Native Plugins', () {
    test(
      'BiliDevicePlugin.ets restores brightness/keepScreenOn on outgoing window, bumps all 5 gen counters on detach, guards getLastWindow with this.detached, and syncs cutoutHandler.setMainWindow',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();

        final setMainWinBlock = _extractBlock(
          src,
          'setMainWindow(win: window.Window | null): void {',
          'onAppForeground(): void {',
        );
        expect(setMainWinBlock, contains('oldWin.setWindowBrightness(-1)'));
        expect(setMainWinBlock, contains('oldWin.setWindowKeepScreenOn(false)'));
        expect(setMainWinBlock, contains('this.cutoutHandler.setMainWindow(win);'));

        final detachBlock = _extractBlock(
          src,
          'onDetachedFromEngine(_binding: FlutterPluginBinding): void {',
          'private replySuccess(',
        );
        expect(detachBlock, contains('this.brightnessGen++;'));
        expect(detachBlock, contains('this.keepScreenOnGen++;'));
        expect(detachBlock, contains('this.orientationGen++;'));
        expect(detachBlock, contains('this.barsVisibleGen++;'));
        expect(detachBlock, contains('this.immersiveStyleGen++;'));

        final attachAbilityBlock = _extractBlock(
          src,
          'onAttachedToAbility(binding: AbilityPluginBinding): void {',
          'onDetachedFromAbility(): void {',
        );
        expect(attachAbilityBlock, contains('window.getLastWindow(ctx)'));
        expect(attachAbilityBlock, contains('if (this.detached)'));

        final getMainWinBlock = _extractBlock(
          src,
          'private async getMainWindow(): Promise<window.Window | null> {',
          'private async readBrightness()',
        );
        expect(getMainWinBlock, contains('await window.getLastWindow(ctx);'));
        expect(
          RegExp(r'if \(this\.detached\)').allMatches(getMainWinBlock).length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      'EntryAbility.ets & BiliDevicePlugin.ets wire isFollowingSystemColorMode, onAppForeground, and onAppBackground lifecycle hooks',
      () {
        final deviceSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();
        expect(deviceSrc, contains('isFollowingSystemColorMode(): boolean'));
        expect(deviceSrc, contains('onAppForeground(): void'));
        expect(deviceSrc, contains('onAppBackground(): void'));

        final entrySrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/entryability/EntryAbility.ets',
        ).readAsStringSync();
        final fgBlock = _extractBlock(entrySrc, 'onForeground(): void {', 'onBackground(): void {');
        expect(fgBlock, contains('this.devicePlugin?.onAppForeground();'));
        final bgBlock = _extractBlock(
          entrySrc,
          'onBackground(): void {',
          'onWindowStageDestroy(): void {',
        );
        expect(bgBlock, contains('this.devicePlugin?.onAppBackground();'));

        final configBlock = _extractBlock(
          entrySrc,
          'onConfigurationUpdate(newConfig: Configuration): void {',
          'configureFlutterEngine(',
        );
        expect(
          configBlock,
          contains('this.devicePlugin.isFollowingSystemColorMode()'),
        );
        expect(
          configBlock,
          contains('this.devicePlugin.consumePendingSystemColorModeSync()'),
        );
      },
    );

    test(
      'BiliMediaExportPlugin.ets enforces validateSourceFile, isUserCancelError in share flows, 64MB MAX_PICK_TOTAL_BYTES cap, and prunePickedTempFiles',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliMediaExportPlugin.ets',
        ).readAsStringSync();

        expect(src, contains('const MAX_PICK_TOTAL_BYTES: number = 64 * 1024 * 1024;'));

        final validateBlock = _extractBlock(
          src,
          'private async validateSourceFile(sourcePath: string): Promise<void> {',
          'private replySuccess(',
        );
        expect(validateBlock, contains('await fs.stat(srcFile.fd);'));
        expect(validateBlock, contains('await fs.stat(sourcePath);'));
        expect(validateBlock, contains('if (!st.isFile())'));

        final shareTextBlock = _extractBlock(
          src,
          'private async shareText(',
          'private async shareImageBytes(',
        );
        expect(shareTextBlock, contains('if (this.isUserCancelError(err))'));

        final shareImgBlock = _extractBlock(
          src,
          'private async shareImageBytes(',
          'private async shareFile(',
        );
        expect(shareImgBlock, contains('if (this.isUserCancelError(err))'));

        final shareFileBlock = _extractBlock(
          src,
          'private async shareFile(',
          'private async pickDirectory(',
        );
        expect(shareFileBlock, contains('await this.validateSourceFile(filePath);'));
        expect(shareFileBlock, contains('if (this.isUserCancelError(err))'));

        final pickFilesBlock = _extractBlock(
          src,
          'private async pickFiles(',
          'private async exportFile(',
        );
        expect(
          pickFilesBlock,
          contains('totalDataBytes + fileSize <= MAX_PICK_TOTAL_BYTES'),
        );
        expect(pickFilesBlock, contains('this.prunePickedTempFiles();'));
      },
    );

    test(
      'BiliAvMuxPlugin.ets guards replySuccess/replyError with this.detached and attaches nativeJob.completion before replySuccess(result, ack)',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliAvMuxPlugin.ets',
        ).readAsStringSync();

        final replySuccessBlock = _extractBlock(
          src,
          'private replySuccess(result: MethodResult, value: Object | null): void {',
          'private replyError(',
        );
        expect(replySuccessBlock, contains('if (this.detached)'));

        final replyErrorBlock = _extractBlock(
          src,
          'private replyError(result: MethodResult, code: string, msg: string): void {',
          'onMethodCall(',
        );
        expect(replyErrorBlock, contains('if (this.detached)'));

        final startMuxBlock = _extractBlock(
          src,
          "if (call.method === 'startMux')",
          'private clearActiveJob(',
        );
        final completionIdx = startMuxBlock.indexOf('nativeJob.completion.then(');
        final ackIdx = startMuxBlock.indexOf('this.replySuccess(result, ack);');
        expect(completionIdx, isNonNegative);
        expect(ackIdx, greaterThan(completionIdx));
      },
    );
  });

  group('Wave AT4: Settings Sync & PopScopeState', () {
    test(
      'dm_settings.dart syncs DanmakuOptions.danmakuLineHeight and reply_settings.dart formats null replyLengthLimit as 不折叠 with ?? 0 dialog default',
      () {
        final dmSrc = _resolveRepoFile(
          'lib/pages/setting/models/dm_settings.dart',
        ).readAsStringSync();
        expect(dmSrc, contains('DanmakuOptions.danmakuLineHeight = val;'));

        final replySrc = _resolveRepoFile(
          'lib/pages/setting/models/reply_settings.dart',
        ).readAsStringSync();
        expect(replySrc, contains("? '不折叠'"));
        expect(
          replySrc,
          contains('String replyLengthLimit = (ReplyItemGrpc.replyLengthLimit ?? 0).toString();'),
        );
      },
    );

    test(
      'style_settings.dart syncs NetworkImgLayer.reduce and updates MainController dynCount in _setDynBadge',
      () {
        final src = _resolveRepoFile(
          'lib/pages/setting/models/style_settings.dart',
        ).readAsStringSync();

        final dynBadgeBlock = _extractBlock(
          src,
          'void _setDynBadge(DynamicBadgeMode value, VoidCallback setState) {',
          'GStorage.setting',
        );
        expect(dynBadgeBlock, contains('mainController.setDynCount(0);'));
        expect(dynBadgeBlock, contains('..dynCount.refresh()'));

        final reduceBlock = _extractBlock(
          src,
          'void _showReduceColorDialog(',
          'if (color.computeLuminance() < 0.2)',
        );
        expect(reduceBlock, contains('NetworkImgLayer.reduce = false;'));
        expect(reduceBlock, contains('NetworkImgLayer.reduce = ThemeUtils.isDarkMode;'));
      },
    );

    test(
      'model.dart getVideoFilterSelectModel evaluates dynamic getSuffix and play_settings.dart wires it to Pref.useRelativeSlide',
      () {
        var suffix = 's';
        final model = getVideoFilterSelectModel(
          title: '滑动快进/快退时长',
          getSuffix: () => suffix,
          key: SettingBoxKey.sliderDuration,
          values: const [25, 50, 90],
          defaultValue: 90,
          isFilter: false,
        );
        expect(model.effectiveSubtitle, contains('90s'));

        suffix = '%';
        expect(model.effectiveSubtitle, contains('90%'));

        final playSrc = _resolveRepoFile(
          'lib/pages/setting/models/play_settings.dart',
        ).readAsStringSync();
        expect(
          playSrc,
          contains("getSuffix: () => Pref.useRelativeSlide ? '%' : 's',"),
        );
      },
    );

    testWidgets(
      'extra_settings.dart marks enableSystemProxy needReboot: true and setting_layout.dart updates _paint.color unconditionally',
      (WidgetTester tester) async {
        final extraSrc = _resolveRepoFile(
          'lib/pages/setting/models/extra_settings.dart',
        ).readAsStringSync();
        final proxyBlock = _extractBlock(
          extraSrc,
          "title: '设置代理'",
          "title: '最大缓存大小'",
        );
        expect(proxyBlock, contains('setKey: SettingBoxKey.enableSystemProxy,'));
        expect(proxyBlock, contains('needReboot: true,'));

        final layoutSrc = _resolveRepoFile(
          'lib/pages/setting/setting_layout.dart',
        ).readAsStringSync();
        final setterBlock = _extractBlock(
          layoutSrc,
          'set dividerColor(Color value) {',
          'void performLayout()',
        );
        expect(setterBlock, contains('_paint.color = value;'));
        final paintAssignIdx = setterBlock.indexOf('_paint.color = value;');
        final rightGuardIdx = setterBlock.indexOf('if (right != null)');
        expect(paintAssignIdx, greaterThan(-1));
        expect(rightGuardIdx, greaterThan(paintAssignIdx));

        // Behavioral check: updating dividerColor while right is null then adding right paints cleanly.
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: SettingLayout(
              left: SizedBox(),
              right: null,
              dividerColor: Colors.red,
            ),
          ),
        );
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: SettingLayout(
              left: SizedBox(),
              right: null,
              dividerColor: Colors.blue,
            ),
          ),
        );
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: SettingLayout(
              left: SizedBox(),
              right: SizedBox(),
              dividerColor: Colors.blue,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'pop_scope.dart registers with ModalRoute.of(context) in didChangeDependencies without Get.routing.route and intercepts maybePop',
      (WidgetTester tester) async {
        final src = _resolveRepoFile(
          'lib/common/widgets/flutter/pop_scope.dart',
        ).readAsStringSync();
        expect(src, contains('void didChangeDependencies()'));
        expect(src, contains('ModalRoute.of(context)'));
        expect(src, isNot(contains('Get.routing.route')));

        var interceptedCount = 0;
        bool? lastDidPop;
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navKey,
            home: const Scaffold(body: Text('root')),
          ),
        );

        navKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => pili_pop.PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                interceptedCount++;
                lastDidPop = didPop;
              },
              child: const Scaffold(body: Text('child')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('child'), findsOneWidget);

        final handled = await navKey.currentState!.maybePop();
        await tester.pumpAndSettle();

        expect(handled, isTrue);
        expect(interceptedCount, 1);
        expect(lastDidPop, isFalse);
        expect(find.text('child'), findsOneWidget);
      },
    );
  });

  group(
    'Wave AT5: Main Shell, Theme/OLED, System Bar Brightness & Video/LiveRoom Adaptive Layout',
    () {
      test(
        'main/controller.dart defines resetBars() on tab switch and main/view.dart guards dynamicBadgeMode, scrolls NavigationDrawer header, and disables nav bar contrast',
        () {
          final ctrlSrc = _resolveRepoFile(
            'lib/pages/main/controller.dart',
          ).readAsStringSync();
          expect(ctrlSrc, contains('void resetBars()'));
          final setIndexBlock = _extractBlock(
            ctrlSrc,
            'selectedIndex.value = value;',
            'if (currentNav == NavigationBarType.home)',
          );
          expect(setIndexBlock, contains('resetBars();'));

          final viewSrc = _resolveRepoFile(
            'lib/pages/main/view.dart',
          ).readAsStringSync();
          expect(
            viewSrc,
            contains('_mainController.dynamicBadgeMode != .hidden'),
          );
          final drawerHeaderBlock = _extractBlock(
            viewSrc,
            'header: Expanded(',
            'tilePadding:',
          );
          expect(drawerHeaderBlock, contains('SingleChildScrollView('));
          expect(
            viewSrc,
            contains('systemNavigationBarContrastEnforced: false,'),
          );
        },
      );

      test(
        'ThemeUtils.getThemeData sets AppBarTheme.systemOverlayStyle nav bar contrast/brightness and darkenTheme sets pure black surfaceContainerLowest + darker surfaceContainerLow',
        () {
          final darkScheme = ColorScheme.fromSeed(
            seedColor: Colors.blue,
            brightness: Brightness.dark,
          );
          final darkTheme = ThemeUtils.getThemeData(
            colorScheme: darkScheme,
            isDynamic: false,
            isDark: true,
          );
          final darkOverlay = darkTheme.appBarTheme.systemOverlayStyle;
          expect(darkOverlay, isNotNull);
          expect(darkOverlay!.systemNavigationBarIconBrightness, Brightness.light);
          expect(darkOverlay.systemNavigationBarContrastEnforced, isFalse);

          final lightScheme = ColorScheme.fromSeed(
            seedColor: Colors.blue,
            brightness: Brightness.light,
          );
          final lightTheme = ThemeUtils.getThemeData(
            colorScheme: lightScheme,
            isDynamic: false,
            isDark: false,
          );
          final lightOverlay = lightTheme.appBarTheme.systemOverlayStyle;
          expect(lightOverlay, isNotNull);
          expect(lightOverlay!.systemNavigationBarIconBrightness, Brightness.dark);
          expect(lightOverlay.systemNavigationBarContrastEnforced, isFalse);

          final baseDark = ThemeData(useMaterial3: true, colorScheme: darkScheme);
          final darkened = ThemeUtils.darkenTheme(baseDark);
          expect(darkened.colorScheme.surface, Colors.black);
          expect(darkened.colorScheme.surfaceContainerLowest, Colors.black);
          expect(
            darkened.colorScheme.surfaceContainerLow.computeLuminance(),
            lessThan(baseDark.colorScheme.surfaceContainerLow.computeLuminance()),
          );
        },
      );

      testWidgets(
        'simple_app_bar.dart & gallery_viewer.dart disable systemNavigationBarContrastEnforced while preserving lockTmpPadding',
        (WidgetTester tester) async {
          await tester.pumpWidget(
            const Directionality(
              textDirection: TextDirection.ltr,
              child: SimpleAppBar(height: 24, brightness: Brightness.dark),
            ),
          );
          final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          );
          expect(region.value.systemNavigationBarContrastEnforced, isFalse);
          expect(region.value.systemNavigationBarIconBrightness, Brightness.light);

          final gallerySrc = _resolveRepoFile(
            'lib/common/widgets/image_viewer/gallery_viewer.dart',
          ).readAsStringSync();
          expect(
            gallerySrc,
            contains('systemNavigationBarContrastEnforced: false,'),
          );
          expect(gallerySrc, contains('lockTmpPadding('));
          expect(gallerySrc, contains('unlockTmpPadding();'));
        },
      );

      test(
        'video/view.dart restores system bars when plPlayerController == null & wraps showEpisodes in darkVideoPage Theme, and shutdown_timer_service.dart honors darkVideoPage',
        () {
          final videoSrc = _resolveRepoFile(
            'lib/pages/video/view.dart',
          ).readAsStringSync();
          expect(
            videoSrc,
            contains(
              'if (!videoDetailController.removeSafeArea || plPlayerController == null)',
            ),
          );
          final disposeBarBlock = _extractBlock(
            videoSrc,
            'if (!videoDetailController.removeSafeArea || plPlayerController == null)',
            'if (!videoDetailController.plPlayerController.isCloseAll)',
          );
          expect(disposeBarBlock, contains('showSystemBar('));

          final episodesBlock = _extractBlock(
            videoSrc,
            'void showEpisodes(',
            'videoDetailController.childKey.currentState?.showBottomSheet(',
          );
          expect(
            episodesBlock,
            contains('videoDetailController.plPlayerController.darkVideoPage'),
          );
          expect(episodesBlock, contains('Theme(data: theme, child: child)'));

          final shutdownSrc = _resolveRepoFile(
            'lib/services/shutdown_timer_service.dart',
          ).readAsStringSync();
          final shutdownBlock = _extractBlock(
            shutdownSrc,
            'PageUtils.showVideoBottomSheet(',
            ');',
          );
          expect(
            shutdownBlock,
            contains('PlPlayerController.instance?.darkVideoPage ?? false'),
          );
          expect(
            shutdownBlock,
            contains('Theme(data: ThemeUtils.darkTheme, child: child)'),
          );
        },
      );

      testWidgets(
        'live_room_layout.dart derives __isPortrait from _isPortrait || size.isPortrait and applies horizontal cutout insets in landscape layout',
        (WidgetTester tester) async {
          final src = _resolveRepoFile(
            'lib/pages/live_room/widgets/live_room_layout.dart',
          ).readAsStringSync();
          expect(src, contains('final __isPortrait = _isPortrait || size.isPortrait;'));
          expect(src, contains('maxWidth - padding.horizontal'));
          expect(src, contains('rightWidth - padding.right'));

          final appBarKey = GlobalKey();
          final playerKey = GlobalKey();
          final chatKey = GlobalKey();
          const cutoutPadding = EdgeInsets.only(
            left: 44,
            top: 24,
            right: 20,
            bottom: 16,
          );

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: 720,
                  height: 400,
                  child: LiveRoomLayout(
                    padding: cutoutPadding,
                    isVertical: false,
                    isPortrait: false,
                    isFullScreen: false,
                    background: const SizedBox.expand(),
                    appBar: SizedBox(key: appBarKey),
                    player: SizedBox(key: playerKey),
                    chat: SizedBox(key: chatKey),
                    input: const SizedBox(),
                  ),
                ),
              ),
            ),
          );

          final containerTopLeft = tester.getTopLeft(find.byType(LiveRoomLayout));
          final appBarBox = tester.getRect(find.byKey(appBarKey));
          final playerBox = tester.getRect(find.byKey(playerKey));
          final chatBox = tester.getRect(find.byKey(chatKey));

          expect(appBarBox.left - containerTopLeft.dx, closeTo(44.0, 0.01));
          expect(appBarBox.width, closeTo(720.0 - 44.0 - 20.0, 0.01));
          expect(playerBox.left - containerTopLeft.dx, closeTo(44.0, 0.01));
          expect(
            (containerTopLeft.dx + 720.0) - chatBox.right,
            closeTo(20.0, 0.01),
          );
        },
      );
    },
  );

  group('Wave AT6, AT7 & AT8: Search, Member, Fav/History/Later & Whisper', () {
    test(
      'AT6 Search: search/controller.dart guards suggestions with _suggestGen and provides replaceHistory, search/view.dart filters whereType<String>(), and search_panel/all/view.dart scales PGC height',
      () {
        final ctrlSrc = _resolveRepoFile(
          'lib/pages/search/controller.dart',
        ).readAsStringSync();
        expect(ctrlSrc, contains('int _suggestGen = 0;'));
        expect(
          ctrlSrc,
          contains('if (isClosed || gen != _suggestGen || value != controller.text) return;'),
        );
        expect(ctrlSrc, contains('void replaceHistory(List<String> list)'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/search/view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains('json.whereType<String>().toList()'));
        expect(viewSrc, contains('_searchController.replaceHistory(list);'));

        final allSrc = _resolveRepoFile(
          'lib/pages/search_panel/all/view.dart',
        ).readAsStringSync();
        final pgcBlock = _extractBlock(
          allSrc,
          'static Widget _buildPgc(',
          'return SliverToBoxAdapter(',
        );
        expect(pgcBlock, contains('MediaQuery.textScalerOf(context).scale('));
      },
    );

    test(
      'AT6 Member: member_video/member_dynamics guard isLoading, locateLastViewed & onClose reset onlyInnerScroll, member/view.dart guards _isLoadingFollowTime, and user_info_card.dart uses MediaQuery.of(context).copyWith',
      () {
        final mvSrc = _resolveRepoFile(
          'lib/pages/member_video/controller.dart',
        ).readAsStringSync();
        final locateBlock = _extractBlock(
          mvSrc,
          'Future<void> locateLastViewed(String aid) async {',
          'void onInit()',
        );
        expect(locateBlock, contains('if (isLoading) return;'));
        final sortBlock = _extractBlock(
          mvSrc,
          'void queryBySort() {',
          'order =',
        );
        expect(sortBlock, contains('if (isLoading) return;'));
        final closeBlock = _extractBlock(
          mvSrc,
          'void onClose() {',
          'super.onClose();',
        );
        expect(closeBlock, contains('onlyInnerScroll = false;'));

        final mdSrc = _resolveRepoFile(
          'lib/pages/member_dynamics/controller.dart',
        ).readAsStringSync();
        final mdRefresh = _extractBlock(
          mdSrc,
          'Future<void> onRefresh() {',
          'return super.onRefresh();',
        );
        expect(mdRefresh, contains('if (isLoading) return Future.syncValue(null);'));

        final memberView = _resolveRepoFile(
          'lib/pages/member/view.dart',
        ).readAsStringSync();
        expect(memberView, contains('bool _isLoadingFollowTime = false;'));
        final followBlock = _extractBlock(
          memberView,
          'Future<void> _showFollowTime() async {',
          'MedalWallData?',
        );
        expect(followBlock, contains('if (_isLoadingFollowTime) return;'));
        expect(followBlock, contains('_isLoadingFollowTime = true;'));
        expect(followBlock, contains('_isLoadingFollowTime = false;'));

        final userCard = _resolveRepoFile(
          'lib/pages/member/widget/user_info_card.dart',
        ).readAsStringSync();
        expect(userCard, contains('MediaQuery.of(context).copyWith('));
      },
    );

    test(
      'AT7 Fav: fav/{pgc,note,topic} and fav_detail controllers guard isLoading and clear multi-select on onRefresh/onDisable',
      () {
        for (final path in const <String>[
          'lib/pages/fav/pgc/controller.dart',
          'lib/pages/fav/note/controller.dart',
        ]) {
          final src = _resolveRepoFile(path).readAsStringSync();
          final refreshBlock = _extractBlock(
            src,
            'Future<void> onRefresh() {',
            'return super.onRefresh();',
          );
          expect(refreshBlock, contains('if (isLoading) return Future.syncValue(null);'));
          expect(refreshBlock, contains('onDisable();'));
          final disableBlock = _extractBlock(
            src,
            'void onDisable() {',
            'enableMultiSelect.value = false;',
          );
          expect(disableBlock, contains('handleSelect();'));
          expect(disableBlock, contains('rxCount.value = 0;'));
        }

        final topicSrc = _resolveRepoFile(
          'lib/pages/fav/topic/controller.dart',
        ).readAsStringSync();
        final topicRefresh = _extractBlock(
          topicSrc,
          'Future<void> onRefresh() {',
          'return super.onRefresh();',
        );
        expect(topicRefresh, contains('if (isLoading) return Future.syncValue(null);'));

        final detailSrc = _resolveRepoFile(
          'lib/pages/fav_detail/controller.dart',
        ).readAsStringSync();
        final detailRefresh = _extractBlock(
          detailSrc,
          'Future<void> onRefresh() {',
          'return super.onRefresh();',
        );
        expect(detailRefresh, contains('if (isLoading) return Future.syncValue(null);'));
        expect(detailRefresh, contains('handleSelect();'));
        expect(detailRefresh, contains('rxCount.value = 0;'));
        expect(detailRefresh, contains('enableMultiSelect.value = false;'));
      },
    );

    test(
      'AT7 History & Later: history clears multi-select on refresh, guards _isDeleting, renders _buildPauseTip when tabs.isEmpty, and later clears multi-select + pads right: 32',
      () {
        final histCtrl = _resolveRepoFile(
          'lib/pages/history/controller.dart',
        ).readAsStringSync();
        final histRefresh = _extractBlock(
          histCtrl,
          'Future<void> onRefresh() {',
          'return super.onRefresh();',
        );
        expect(histRefresh, contains('if (isLoading) return Future.syncValue(null);'));
        expect(histRefresh, contains('enableMultiSelect.value = false;'));
        expect(histCtrl, contains('bool _isDeleting = false;'));
        final delBlock = _extractBlock(
          histCtrl,
          'Future<void> _onDelete(',
          'void onRemove()',
        );
        expect(delBlock, contains('if (_isDeleting || removeList.isEmpty) return;'));
        expect(delBlock, contains('_isDeleting = true;'));
        expect(delBlock, contains('_isDeleting = false;'));

        final histView = _resolveRepoFile(
          'lib/pages/history/view.dart',
        ).readAsStringSync();
        final emptyTabsBlock = _extractBlock(
          histView,
          'if (tabs.isEmpty) {',
          'return Column(',
        );
        final fullEmptyTabs = _extractBlock(
          histView,
          'if (tabs.isEmpty) {',
          'TabBar(',
        );
        expect(emptyTabsBlock, isNotEmpty);
        expect(fullEmptyTabs, contains('_buildPauseTip'));

        final laterCtrl = _resolveRepoFile(
          'lib/pages/later/controller.dart',
        ).readAsStringSync();
        final laterRefresh = _extractBlock(
          laterCtrl,
          'Future<void> onRefresh() {',
          'return super.onRefresh();',
        );
        expect(laterRefresh, contains('if (isLoading) return Future.syncValue(null);'));
        expect(laterRefresh, contains('enableMultiSelect.value = false;'));

        final laterCard = _resolveRepoFile(
          'lib/pages/later/widgets/video_card_h_later.dart',
        ).readAsStringSync();
        expect(
          RegExp(r'EdgeInsets\.only\(right: 32\)').allMatches(laterCard).length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      'AT8 Whisper Detail: controller sets endIfNullOrEmpty => false and skips empty e.text, view guards _isPickingImage + tryDel() in finally and closes panel via popScope',
      () {
        final ctrlSrc = _resolveRepoFile(
          'lib/pages/whisper_detail/controller.dart',
        ).readAsStringSync();
        expect(ctrlSrc, contains('bool get endIfNullOrEmpty => false;'));
        expect(ctrlSrc, contains('if (e.text.isEmpty) continue;'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/whisper_detail/view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains('_isPickingImage'));
        expect(viewSrc, contains('File(path).tryDel();'));
        final pickBlock = _extractBlock(
          viewSrc,
          '_isPickingImage = true;',
          'tooltip:',
        );
        expect(pickBlock, contains('finally {'));
        expect(pickBlock, contains('_isPickingImage = false;'));
        expect(pickBlock, contains('File(path).tryDel();'));

        final popBlock = _extractBlock(
          viewSrc,
          'popScope(',
          'child: child,',
        );
        expect(popBlock, contains('canPop: panelType.value == .none,'));
        expect(popBlock, contains('hidePanel();'));
      },
    );

    test(
      'AT8 Whisper ChatItem & List View: chat_item.dart enforces null/type guards and whisper/view.dart attaches _controller.scrollController',
      () {
        final chatSrc = _resolveRepoFile(
          'lib/pages/whisper_detail/widget/chat_item.dart',
        ).readAsStringSync();
        expect(chatSrc, contains('if (aid == null && bvid == null)'));
        final picBlock = _extractBlock(
          chatSrc,
          'Widget msgTypePic_2(BuildContext context, Map content) {',
          'Widget msgTypeTipMessage_18(',
        );
        expect(picBlock, contains('src: url is String ? url : null,'));
        expect(picBlock, contains('if (url is String && url.isNotEmpty)'));
        expect(picBlock, contains('final bool validSize = imgWidth > 0 && imgHeight > 0;'));

        final tipBlock = _extractBlock(
          chatSrc,
          'Widget msgTypeTipMessage_18(',
          'Widget msgTypeText_1(',
        );
        expect(tipBlock, contains("final raw = content is Map ? content['content'] : null;"));
        expect(tipBlock, contains('if (raw is String)'));
        expect(tipBlock, contains('else if (raw is List)'));

        final whisperView = _resolveRepoFile(
          'lib/pages/whisper/view.dart',
        ).readAsStringSync();
        expect(whisperView, contains('controller: _controller.scrollController,'));
      },
    );
  });
}
