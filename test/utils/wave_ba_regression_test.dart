import 'dart:io';

import 'package:PiliPlus/common/widgets/animated_multi_height.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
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

  // =========================================================================
  // Wave BA1: Wave AZ Adversarial & Cold-Start/Cache (8 tests)
  // =========================================================================
  group('Wave BA1: Wave AZ Adversarial & Cold-Start/Cache (8 tests)', () {
    test(
      '1. http/init.dart ensures Request() in http11Dio, resets _http11Dio in setCookie(), and skips Android 2s timer when !needsLazyWebViewInit',
      () {
        final src = _readRepoFile('lib/http/init.dart');

        final getterBlock = _extractBlock(
          src,
          'static Dio get http11Dio {',
          'factory Request() => _instance;',
        );
        expect(getterBlock, contains('Request();'));
        expect(
          getterBlock,
          contains('return _http11Dio ??= _enableHttp2 ? _cloneHttp11Dio() : dio;'),
        );

        final setCookieBlock = _extractBlock(
          src,
          'static void setCookie({bool deferWebCookie = false}) {',
          'static Timer? _webCookieSyncTimer;',
        );
        final addInterceptorIdx = setCookieBlock.indexOf(
          'dio.interceptors.add(accountManager);',
        );
        final resetIdx = setCookieBlock.indexOf('_http11Dio = null;');
        expect(addInterceptorIdx, isNonNegative);
        expect(resetIdx, greaterThan(addInterceptorIdx));

        final syncBlock = _extractBlock(
          src,
          'static void syncPostFrameAuth() {',
          'static Future<void> setCoin() async {',
        );
        expect(
          syncBlock,
          contains(
            'if (!LoginUtils.needsLazyWebViewInit &&\n          (Platform.isAndroid || LoginUtils.isWebViewActivated))',
          ),
        );
      },
    );

    test(
      '2. login/controller.dart normalizes commas to %2C and validates Cookie BEFORE /x/member/web/account',
      () {
        // Behavioral: validateCookie preserves commas/equals while stripping control chars.
        final validated = LoginPageController.validateCookie(
          'SESSDATA=abc,def=1\r\n; bili_jct=tok123; DedeUserID=10001',
        );
        expect(validated, 'SESSDATA=abc,def=1; bili_jct=tok123; DedeUserID=10001');

        final src = _readRepoFile('lib/pages/login/controller.dart');
        final loginBlock = _extractBlock(
          src,
          'Future<void> loginByCookie() async {',
          'Future<void> _saveCookieAccount(',
        );

        final commaNormIdx = loginBlock.indexOf("value = value.replaceAll(',', '%2C');");
        final cookieCtorIdx = loginBlock.indexOf('Cookie(key, value);');
        final accountGetIdx = loginBlock.indexOf('"/x/member/web/account"');
        expect(commaNormIdx, isNonNegative);
        expect(cookieCtorIdx, greaterThan(commaNormIdx));
        expect(accountGetIdx, greaterThan(cookieCtorIdx));
        expect(loginBlock, contains("validCookies['DedeUserID'] = respMid;"));
        expect(loginBlock, contains('BiliCookieJar.fromJson(validCookies)'));
      },
    );

    test(
      '3. webview/view.dart removes transparentBackground: true and preserves ForceDark.AUTO + algorithmicDarkeningAllowed: true',
      () {
        final src = _readRepoFile('lib/pages/webview/view.dart');
        final settingsBlock = _extractBlock(
          src,
          'initialSettings: InAppWebViewSettings(',
          'initialUrlRequest:',
        );
        expect(settingsBlock, isNot(contains('transparentBackground: true')));
        expect(settingsBlock, contains('forceDark: ForceDark.AUTO,'));
        expect(settingsBlock, contains('algorithmicDarkeningAllowed: true,'));
      },
    );

    test(
      '4. app_scheme.dart converts 0-indexed bilibili://video/{aid}?page=N to 1-indexed part = \'\${parsedPage + 1}\' while prioritizing p',
      () {
        final src = _readRepoFile('lib/utils/app_scheme.dart');
        final videoBlock = _extractBlock(
          src,
          "case 'video':",
          "case 'live':",
        );
        expect(videoBlock, contains("final pageParam = queryParameters['page'];"));
        expect(
          videoBlock,
          contains(
            'final parsedPage =\n                    pageParam != null ? int.tryParse(pageParam) : null;',
          ),
        );
        expect(
          videoBlock,
          contains(
            "final part =\n                    queryParameters['p'] ??\n                    (parsedPage != null && parsedPage >= 0\n                        ? '\${parsedPage + 1}'\n                        : null);",
          ),
        );
      },
    );

    test(
      '5. account.dart uses null-safe (domainCookies[\'bilibili.com\'] ??= {})[\'/\'] ??= {} in _doRefreshTokenIfNeeded',
      () {
        final src = _readRepoFile('lib/utils/accounts/account.dart');
        final doRefreshBlock = _extractBlock(
          src,
          'Future<bool> _doRefreshTokenIfNeeded({required bool force}) async {',
          'int get hashCode => mid.hashCode;',
        );
        expect(
          doRefreshBlock,
          contains(
            "final domainCookies =\n              (cookieJar.domainCookies['bilibili.com'] ??= {})['/'] ??= {};",
          ),
        );
        expect(doRefreshBlock, isNot(contains("domainCookies['bilibili.com']!['/']!")));

        // Behavioral: empty DefaultCookieJar safely initializes nested domain map via BiliCookieJar.setBuvid3().
        final jar = DefaultCookieJar();
        expect(jar.domainCookies['bilibili.com'], isNull);
        jar.setBuvid3();
        expect(jar.domainCookies['bilibili.com']?['/']?['buvid3'], isNotNull);
      },
    );

    test(
      '6. article/view.dart preserves MediaQuery context via copyWith(devicePixelRatio: _kOhosMaxImageDpr) and OLED 0.22 bottom border',
      () {
        final src = _readRepoFile('lib/pages/article/view.dart');

        expect(src, contains('static const double _kOhosMaxImageDpr = 2.25;'));
        final galleryBlock = _extractBlock(
          src,
          'Widget _buildImageGallery(List<Pic> pics) {',
          'Widget? _buildAuthor()',
        );
        expect(
          galleryBlock,
          contains(
            'MediaQuery.of(\n                  context,\n                ).copyWith(devicePixelRatio: _kOhosMaxImageDpr)',
          ),
        );

        final bottomBlock = _extractBlock(
          src,
          'Widget _buildBottom() {',
          'void _onRepost(',
        );
        expect(
          bottomBlock,
          contains(
            'colorScheme.surface == Colors.black\n                            ? colorScheme.outlineVariant.withValues(alpha: 0.22)',
          ),
        );
      },
    );

    test(
      '7. main.dart avoids eager ensureServiceLocator(), defers unused brightness theme via ensureDeferredTheme(), and preserves lockTmpPadding/unlockTmpPadding',
      () {
        final src = _readRepoFile('lib/main.dart');
        expect(src, isNot(contains('ensureServiceLocator()')));
        expect(src, contains('static void ensureDeferredTheme() {'));
        expect(src, contains('static void _scheduleDeferredTheme() {'));
        expect(src, contains('_deferredBrightness = Brightness.dark;'));
        expect(src, contains('_deferredBrightness = Brightness.light;'));
        expect(src, contains('void lockTmpPadding(EdgeInsets viewPadding, Orientation orientation)'));
        expect(src, contains('void unlockTmpPadding()'));
      },
    );

    test(
      '8. cache_manager.dart uses async await file.stat() with zero statSync in clearLibraryCache, and login/view.dart hoists _noWhitespaceFormatters',
      () {
        final cacheSrc = _readRepoFile('lib/utils/cache_manager.dart');
        final clearBlock = _extractBlock(
          cacheSrc,
          'static Future<void> clearLibraryCache() async {',
          'await file.delete(recursive: true);',
        );
        expect(clearBlock, contains('final stat = await file.stat();'));
        expect(clearBlock, isNot(contains('statSync')));

        final loginViewSrc = _readRepoFile('lib/pages/login/view.dart');
        expect(
          loginViewSrc,
          contains(
            "static final List<TextInputFormatter> _noWhitespaceFormatters = [\n    FilteringTextInputFormatter.deny(RegExp(r'\\s')),\n  ];",
          ),
        );
        expect(
          loginViewSrc,
          contains(
            'static final List<TextInputFormatter> _digitsOnlyFormatters = [\n    FilteringTextInputFormatter.digitsOnly,\n  ];',
          ),
        );
        expect(
          RegExp(r'inputFormatters:\s*_noWhitespaceFormatters')
              .allMatches(loginViewSrc)
              .length,
          greaterThanOrEqualTo(3),
        );
      },
    );
  });

  // =========================================================================
  // Wave BA2: OHOS Background 1Hz Polling + LiveRoom GPU Leak & DM Stop (6 tests)
  // =========================================================================
  group('Wave BA2: OHOS Background 1Hz Polling + LiveRoom GPU Leak & DM Stop (6 tests)', () {
    test(
      '9. EntryAbility.ets calls playerPlugin?.onAppBackground() in onBackground() and onAppForeground() in onForeground()',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/entryability/EntryAbility.ets',
        );

        final fgBlock = _extractBlock(
          src,
          'onForeground(): void {',
          'onBackground(): void {',
        );
        expect(fgBlock, contains('this.playerPlugin?.onAppForeground();'));

        final bgBlock = _extractBlock(
          src,
          'onBackground(): void {',
          'onWindowStageDestroy(): void {',
        );
        expect(bgBlock, contains('this.playerPlugin?.onAppBackground();'));
      },
    );

    test(
      '10. BiliPlayerPlugin.ets floors ticker interval to 1000ms when appBackgrounded and NEVER toggles vid on background',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );

        final bgBlock = _extractBlock(
          src,
          'public onAppBackground(): void {',
          'public onAppForeground(): void {',
        );
        expect(bgBlock, contains('this.appBackgrounded = true;'));
        expect(bgBlock, contains('this.ensureTicker();'));
        expect(bgBlock, isNot(contains('vid')));
        expect(bgBlock, isNot(contains('setAudioOnly')));

        final intervalBlock = _extractBlock(
          src,
          'private computeDesiredTickerIntervalMs(nowMs: number): number {',
          'private ensureTicker(): void {',
        );
        expect(
          intervalBlock,
          contains('if (this.appBackgrounded || allAudioOnly) return 1000;'),
        );
        expect(intervalBlock, contains('return 250;'));
      },
    );

    test(
      '11. BiliPlayerPlugin.ets emitState compares primitive fields (hasEmittedState/lastEmittedPosMs/etc.) with zero lastStateKey',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );
        expect(src, isNot(contains('lastStateKey')));

        final emitBlock = _extractBlock(
          src,
          'private emitState(session: OhosPlayerSession): void {',
          'private emitDiscrete(',
        );
        expect(emitBlock, contains('session.hasEmittedState &&'));
        expect(
          emitBlock,
          contains('session.lastEmittedSourceVersion === session.sourceVersion &&'),
        );
        expect(
          emitBlock,
          contains('session.lastEmittedPosMs === session.positionMs &&'),
        );
        expect(
          emitBlock,
          contains('session.lastEmittedDurMs === session.durationMs &&'),
        );
        expect(
          emitBlock,
          contains('session.lastEmittedBufMs === bufferedMs &&'),
        );
        expect(emitBlock, contains('session.hasEmittedState = true;'));
      },
    );

    test(
      '12. live_room/view.dart drops maxWidthDiskCache, stops/resumes DM safely on lifecycle, and animates Danmaku opacity in 180ms easeInOutCubic',
      () {
        final src = _readRepoFile('lib/pages/live_room/view.dart');
        expect(src, isNot(contains('maxWidthDiskCache')));

        final lifecycleBlock = _extractBlock(
          src,
          'void didChangeAppLifecycleState(AppLifecycleState state) {',
          'Widget build(BuildContext context) {',
        );
        expect(
          lifecycleBlock,
          contains('startDM: plPlayerController.playerStatus.isPlaying,'),
        );
        expect(
          lifecycleBlock,
          contains('stopDM: !plPlayerController.isDesktopPip,'),
        );

        final playerBlock = _extractBlock(
          src,
          'Widget _playerBuilder(',
          'Widget videoPlayerPanel(',
        );
        expect(playerBlock, contains('AnimatedOpacity('));
        expect(
          playerBlock,
          contains('duration: const Duration(milliseconds: 180),'),
        );
        expect(playerBlock, contains('curve: Curves.easeInOutCubic,'));
      },
    );

    test(
      '13. live_room/controller_mixin/dm_trim.dart compacts messages at _trimDmIndex >= 4096 when auto-scrolling',
      () {
        final src = _readRepoFile(
          'lib/pages/live_room/controller_mixin/dm_trim.dart',
        );
        expect(src, contains('static const int _kCompactThreshold = 4096;'));
        expect(
          src,
          contains(
            'if (_trimDmIndex >= _kCompactThreshold &&\n        _trimDmIndex <= messages.length &&\n        autoScroll &&\n        !disableAutoScroll.value)',
          ),
        );
        expect(src, contains('messages.removeRange(0, removed);'));
        expect(
          src,
          contains('WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);'),
        );
      },
    );

    test(
      '14. chat_panel.dart keys items with ValueKey(item) + 180ms ExcludeSemantics/IgnorePointer SC pill, and superchat_card.dart shares _SuperChatClock with TickerMode pause',
      () {
        final chatSrc = _readRepoFile('lib/pages/live_room/widgets/chat_panel.dart');
        expect(
          RegExp(r'key:\s*ValueKey\(item\)').allMatches(chatSrc).length,
          greaterThanOrEqualTo(3),
        );
        final scPillBlock = _extractBlock(
          chatSrc,
          'final isEmpty = liveRoomController.superChatMsg.isEmpty;',
          'Obx(\n          () => liveRoomController.disableAutoScroll.value',
        );
        expect(scPillBlock, contains('ExcludeSemantics('));
        expect(scPillBlock, contains('excluding: isEmpty,'));
        expect(scPillBlock, contains('IgnorePointer('));
        expect(scPillBlock, contains('ignoring: isEmpty,'));
        expect(
          scPillBlock,
          contains('duration: const Duration(milliseconds: 180),'),
        );
        expect(scPillBlock, contains('curve: Curves.easeInOutCubic,'));

        final scCardSrc = _readRepoFile(
          'lib/pages/live_room/superchat/superchat_card.dart',
        );
        expect(scCardSrc, contains('class _SuperChatClock extends ValueNotifier<int>'));
        expect(
          scCardSrc,
          contains('static final _SuperChatClock _sharedClock = _SuperChatClock();'),
        );
        expect(
          scCardSrc,
          contains('final enabled = TickerMode.valuesOf(context).enabled;'),
        );
      },
    );
  });

  // =========================================================================
  // Wave BA3: Video Layout Overflow, Cutout-Safe OSD, Sensor & OnlineTotal Battery (6 tests)
  // =========================================================================
  group('Wave BA3: Video Layout Overflow, Cutout-Safe OSD, Sensor & OnlineTotal Battery (6 tests)', () {
    testWidgets(
      '15. VideoLayout .HLH clamps playerHeight to maxHeight - appBarSize.height - padding.bottom without overflow',
      (tester) async {
        final playerKey = GlobalKey();
        final introKey = GlobalKey();
        final bodyKey = GlobalKey();

        // Short landscape viewport (800x260) with top=24, bottom=20:
        // Without clamp, 16:9 playerHeight for ~440px width would exceed 216px!
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 800,
                height: 260,
                child: VideoLayout(
                  layoutType: VideoLayoutType.HLH,
                  appBar: const SizedBox.expand(),
                  player: SizedBox.expand(key: playerKey),
                  body: SizedBox.expand(key: bodyKey),
                  intro: SizedBox.expand(key: introKey),
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
                  isPortrait: false,
                  isFullScreen: false,
                ),
              ),
            ),
          ),
        );

        final playerSize = tester.getSize(find.byKey(playerKey));
        final introSize = tester.getSize(find.byKey(introKey));
        // Max available player height = 260 - 24 - 20 = 216.0
        expect(playerSize.height, lessThanOrEqualTo(216.0));
        expect(playerSize.height, closeTo(216.0, 0.01));
        expect(introSize.height, greaterThanOrEqualTo(0.0));

        final src = _readRepoFile('lib/pages/video/widgets/video_layout.dart');
        final hlhBlock = _extractBlock(src, 'case .HLH:', 'case .HS:');
        expect(
          hlhBlock,
          contains('math.max(0.0, maxHeight - appBarSize.height - padding.bottom),'),
        );
      },
    );

    testWidgets(
      '16. VideoLayout .SH caps playerWidth preserving minRightWidth = min(maxWidth * 0.32, 300 + padding.right)',
      (tester) async {
        final playerKey = GlobalKey();
        final bodyKey = GlobalKey();

        // Viewport 800x400 with left=20, top=24, right=30, bottom=16:
        // Uncapped playerWidth = 20 + 360 * (16/9) = 660 -> rightWidth would be 140,
        // but minRightWidth = min(800 * 0.32 = 256, 300 + 30 = 330) = 256!
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 800,
                height: 400,
                child: VideoLayout(
                  layoutType: VideoLayoutType.SH,
                  appBar: const SizedBox.expand(),
                  player: SizedBox.expand(key: playerKey),
                  body: SizedBox.expand(key: bodyKey),
                  intro: null,
                  padding: const EdgeInsets.fromLTRB(20, 24, 30, 16),
                  isPortrait: false,
                  isFullScreen: false,
                ),
              ),
            ),
          ),
        );

        final playerSize = tester.getSize(find.byKey(playerKey));
        final bodySize = tester.getSize(find.byKey(bodyKey));
        // playerWidth capped to 800 - 256 = 544; player content width = 544 - 20 = 524
        expect(playerSize.width, closeTo(524.0, 0.5));
        // body width = rightWidth (256) - padding.right (30) = 226
        expect(bodySize.width, closeTo(226.0, 0.5));

        final src = _readRepoFile('lib/pages/video/widgets/video_layout.dart');
        final shBlock = _extractBlock(src, 'case .SH || .SV:', 'void paint(');
        expect(
          shBlock,
          contains(
            'final minRightWidth = math.min(\n              maxWidth * 0.32,\n              300.0 + padding.right,\n            );',
          ),
        );
      },
    );

    test(
      '17. pl_player/view/view.dart preserves frosted charcoal OSD capsules and wraps OSD/Speed/Seek pills in cutout-safe ViewSafeArea.only',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');

        expect(src, contains('const Color _kOsdSurfaceColor = Color(0xCC141416);'));
        expect(src, contains('const Color _kOsdRimColor = Color(0x24FFFFFF);'));
        expect(src, contains('Radius.circular(2.5)'));

        final speedSeekBlock = _extractBlock(
          src,
          '/// 长按倍速 toast',
          '/// 音量🔊 控制条展示',
        );
        expect(
          RegExp(
            r'ViewSafeArea\.only\(\s*top:\s*isFullScreen &&\s*!plPlayerController\.removeSafeArea &&\s*MediaQuery\.orientationOf\(context\) == Orientation\.portrait,',
          ).allMatches(speedSeekBlock).length,
          2,
        );

        final volBrightBlock = _extractBlock(
          src,
          '/// 音量🔊 控制条展示',
          '// 头部、底部控制条',
        );
        expect(
          volBrightBlock,
          contains(
            'ViewSafeArea.only(\n              left: isFullScreen && !plPlayerController.removeSafeArea,',
          ),
        );
        expect(
          volBrightBlock,
          contains(
            'ViewSafeArea.only(\n              left: false,\n              right: isFullScreen && !plPlayerController.removeSafeArea,',
          ),
        );
      },
    );

    test(
      '18. pl_player/controller.dart pauses/resumes orientation listener on visible, caches _positionListenersSnapshot, caps _maxDmStateEntries=64, and never sets background vid=no',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');

        expect(src, contains('static const int _maxDmStateEntries = 64;'));
        final visibleBlock = _extractBlock(
          src,
          'set visible(bool value) {',
          'DeviceOrientation? _orientation;',
        );
        expect(visibleBlock, contains('_startOrientationListener();'));
        expect(visibleBlock, contains('_stopOrientationListener();'));

        expect(
          src,
          contains('List<ValueChanged<Duration>>? _positionListenersSnapshot;'),
        );
        expect(
          src,
          contains(
            'final snapshot = _positionListenersSnapshot ??= List.of(\n            _positionListeners,\n            growable: false,\n          );',
          ),
        );
        expect(
          RegExp(r'_positionListenersSnapshot = null;')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(3),
        );
        // Never set vid='no' on background (only legitimate audio-only mode / no background vid=no regression).
        expect(src, isNot(contains("setProperty('vid', 'no')")));
      },
    );

    test(
      '19. common_intro_controller.dart skips 30s onlineTotal poll when fullscreen or not playing',
      () {
        final src = _readRepoFile(
          'lib/pages/common/common_intro_controller.dart',
        );
        final timerBlock = _extractBlock(
          src,
          'void startTimer() {',
          'void cancelTimer() {',
        );
        expect(
          timerBlock,
          contains('const Duration(seconds: 30)'),
        );
        expect(
          timerBlock,
          contains(
            'if (player?.isFullScreen.value == true ||\n            player?.playerStatus.isPlaying != true) {\n          return;\n        }',
          ),
        );
      },
    );

    test(
      '20. video/view.dart pauses/resumes danmakuController on app lifecycle and animates Danmaku opacity in 180ms easeInOutCubic',
      () {
        final src = _readRepoFile('lib/pages/video/view.dart');

        final lifecycleBlock = _extractBlock(
          src,
          'void didChangeAppLifecycleState(AppLifecycleState state) {',
          'void _setPlayCallBack()',
        );
        expect(lifecycleBlock, contains('ctr.danmakuController?.pause();'));
        expect(lifecycleBlock, contains('ctr.danmakuController?.resume();'));

        final dmOpacityIdx = src.indexOf('opacity: plPlayerController!.enableShowDanmaku.value');
        expect(dmOpacityIdx, isNonNegative);
        final dmSnippet = src.substring(dmOpacityIdx, dmOpacityIdx + 240);
        expect(dmSnippet, contains('duration: const Duration(milliseconds: 180),'));
        expect(dmSnippet, contains('curve: Curves.easeInOutCubic,'));
      },
    );
  });

  // =========================================================================
  // Wave BA4: Image Decode Caps & Frame-0 Banners (6 tests)
  // =========================================================================
  group('Wave BA4: Image Decode Caps & Frame-0 Banners (6 tests)', () {
    test(
      '21. gallery_viewer.dart enforces 8192px / 16M pixel ceiling in _wrapImageProvider and wraps resized placeholder + evict',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        );
        expect(src, contains('static const int _kMaxLongPicHeight = 8192;'));
        expect(
          src,
          contains('static const int _kMaxLongPicPixels = 16 * 1024 * 1024;'),
        );

        final wrapBlock = _extractBlock(
          src,
          'ImageProvider _wrapImageProvider(SourceModel item, ImageProvider provider) {',
          'String _getActualUrl(String url)',
        );
        expect(wrapBlock, contains('math.sqrt(_kMaxLongPicPixels / pixels)'));
        expect(wrapBlock, contains('policy: ResizeImagePolicy.fit,'));

        final netBlock = _extractBlock(
          src,
          'case SourceType.networkImage:',
          'case SourceType.livePhoto:',
        );
        expect(
          netBlock,
          contains('placeholder: widget.quality == _quality\n              ? null\n              : _wrapImageProvider('),
        );
        expect(src, contains('_wrapImageProvider(item, provider).evict();'));
      },
    );

    test(
      '22. gallery_viewer.dart clamps OHOS 2.25x DPR + _maxDecodeWidth on livePhoto while preserving lockTmpPadding/unlockTmpPadding & _lastOrientation',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        );
        expect(src, contains('static const double _kOhosMaxImageDpr = 2.25;'));

        final livePhotoBlock = _extractBlock(
          src,
          'case SourceType.livePhoto:',
          'static const Duration _kTapDiff',
        );
        expect(
          livePhotoBlock,
          contains('rawDpr.clamp(1.0, _kOhosMaxImageDpr)'),
        );
        expect(
          livePhotoBlock,
          contains('ResizeImage.resizeIfNeeded(\n          liveCoverDecodeWidth,'),
        );
        expect(livePhotoBlock, contains('_maxDecodeWidth'));

        expect(src, contains('Orientation? _lastOrientation;'));
        expect(src, contains('lockTmpPadding(padding, orientation);'));
        expect(src, contains('unlockTmpPadding();'));
      },
    );

    test(
      '23. html_render.dart caps un-dimensioned images and cut-off banners with height: 2048 and ResizeImagePolicy.fit',
      () {
        final src = _readRepoFile('lib/pages/article/widgets/html_render.dart');
        expect(src, contains('const int _kMaxUnboundedImageHeight = 2048;'));
        expect(src, contains('const double _kOhosMaxImageDpr = 2.25;'));
        expect(
          RegExp(r'height:\s*_kMaxUnboundedImageHeight,\s*policy:\s*ResizeImagePolicy\.fit,')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '24. opus_content.dart and chat_item.dart cap un-dimensioned/tall images with height: 2048 and ResizeImagePolicy.fit',
      () {
        final opusSrc = _readRepoFile(
          'lib/pages/article/widgets/opus_content.dart',
        );
        expect(opusSrc, contains('static const int _kMaxUnboundedImageHeight = 2048;'));
        expect(
          RegExp(r'height:\s*_kMaxUnboundedImageHeight,\s*policy:\s*ResizeImagePolicy\.fit,')
              .allMatches(opusSrc)
              .length,
          greaterThanOrEqualTo(2),
        );

        final chatSrc = _readRepoFile(
          'lib/pages/whisper_detail/widget/chat_item.dart',
        );
        expect(chatSrc, contains('static const int _kMaxUnboundedImageHeight = 2048;'));
        final picBlock = _extractBlock(
          chatSrc,
          'Widget msgTypePic_2(BuildContext context, Map content) {',
          'Widget msgTypeTipMessage_18(',
        );
        expect(picBlock, contains('height: _kMaxUnboundedImageHeight,'));
        expect(picBlock, contains('policy: ResizeImagePolicy.fit,'));
      },
    );

    test(
      '25. user_info_card.dart passes explicit screen width on space header banners and caps OHOS DPR at 2.25',
      () {
        final src = _readRepoFile(
          'lib/pages/member/widget/user_info_card.dart',
        );
        expect(src, contains('static const double _kOhosMaxImageDpr = 2.25;'));

        final collectionBlock = _extractBlock(
          src,
          'Widget _buildCollectionHeader(',
          'static const double _kOhosMaxImageDpr',
        );
        expect(
          collectionBlock,
          contains('final headerWidth = MediaQuery.sizeOf(context).width;'),
        );
        expect(collectionBlock, contains('width: headerWidth,'));

        final commonBlock = _extractBlock(
          src,
          'Widget _buildCommonHeader(',
          'Widget buildPrInfo(',
        );
        expect(
          commonBlock,
          contains('width: MediaQuery.sizeOf(context).width,'),
        );
      },
    );

    test(
      '26. hot_keyword.dart and common_rich_text_pub_page.dart apply OHOS 2.25 DPR clamp',
      () {
        final hotSrc = _readRepoFile(
          'lib/pages/search/widgets/hot_keyword.dart',
        );
        expect(hotSrc, contains('static const double _kOhosMaxImageDpr = 2.25;'));
        expect(hotSrc, contains('rawDpr.clamp(1.0, _kOhosMaxImageDpr)'));
        expect(
          hotSrc,
          contains('MediaQuery.of(context).copyWith(devicePixelRatio: effectiveDpr)'),
        );

        final pubSrc = _readRepoFile(
          'lib/pages/common/publish/common_rich_text_pub_page.dart',
        );
        expect(pubSrc, contains('rawDpr.clamp(1.0, 2.25)'));
        expect(
          pubSrc,
          contains('devicePixelRatio: effectiveDpr,'),
        );
      },
    );
  });

  // =========================================================================
  // Wave BA5: Secondary Page Crashes & Tag Collisions (8 tests)
  // =========================================================================
  group('Wave BA5: Secondary Page Crashes & Tag Collisions (8 tests)', () {
    test(
      '27. live_area_detail/controller.dart guards parentAreaId == null & e.id?.toString(), and child/controller.dart guards if (!isClosed)',
      () {
        final detailSrc = _readRepoFile(
          'lib/pages/live_area_detail/controller.dart',
        );
        expect(detailSrc, contains('e.id?.toString() == areaId.toString()'));
        final getDataBlock = _extractBlock(
          detailSrc,
          'Future<LoadingState<List<AreaItem>?>> customGetData() {',
          'void onClose() {',
        );
        expect(getDataBlock, contains('if (parentId == null)'));
        expect(getDataBlock, contains('return Future.syncValue(const Success(null));'));

        final childSrc = _readRepoFile(
          'lib/pages/live_area_detail/child/controller.dart',
        );
        final selectTagBlock = _extractBlock(
          childSrc,
          'void onSelectTag(',
          '}',
        );
        expect(
          childSrc.substring(childSrc.indexOf('void onSelectTag(')),
          contains('if (!isClosed) {\n        scrollController.jumpToTop();\n      }'),
        );
        expect(selectTagBlock, isNotEmpty);
      },
    );

    test(
      '28. live/controller.dart resets stale area selection via else if (areaIndex.value != 0) even when idx is null',
      () {
        final src = _readRepoFile('lib/pages/live/controller.dart');
        final queryTopBlock = _extractBlock(
          src,
          'Future<void> queryTop() async {',
          'void onSelectArea(',
        );
        expect(queryTopBlock, contains('if (idx != null && idx >= 0)'));
        expect(queryTopBlock, contains('} else if (areaIndex.value != 0) {'));
        expect(queryTopBlock, isNot(contains('&& idx == -1')));
        expect(queryTopBlock, contains('onReload();'));
      },
    );

    test(
      '29. pgc_review/child/controller.dart types _pendingVotes as Set<int>, accepts int? reviewId, and guards reviewId == null || mediaId == null',
      () {
        final src = _readRepoFile('lib/pages/pgc_review/child/controller.dart');
        expect(src, contains('final Set<int> _pendingVotes = {};'));
        expect(
          RegExp(r'int\? reviewId,').allMatches(src).length,
          greaterThanOrEqualTo(2),
        );
        expect(
          RegExp(r'if \(reviewId == null \|\| mediaId == null\) return;')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '30. pgc_review/post/view.dart guards widget.mediaId == null before submitting',
      () {
        final src = _readRepoFile('lib/pages/pgc_review/post/view.dart');
        final postBlock = _extractBlock(
          src,
          'Future<void> _onPost() async {',
          '_isPosting = true;',
        );
        expect(postBlock, contains('if (widget.mediaId == null) return;'));
      },
    );

    test(
      '31. video/member/{controller,view}.dart removes assert(hasPrev), guards _loadPrevious with requestGen, and closes _isRefreshing in dispose()',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/video/member/controller.dart');
        expect(ctrlSrc, isNot(contains('assert(hasPrev)')));
        final loadPrevBlock = _extractBlock(
          ctrlSrc,
          'Future<void> _loadPrevious() async {',
          'Future<void> onReload()',
        );
        expect(loadPrevBlock, contains('if (!hasPrev || isLoading) return;'));
        expect(loadPrevBlock, contains('final gen = requestGen;'));
        expect(loadPrevBlock, contains('if (gen == requestGen)'));

        final viewSrc = _readRepoFile('lib/pages/video/member/view.dart');
        final disposeBlock = _extractBlock(
          viewSrc,
          'void dispose() {',
          'Widget build(BuildContext context)',
        );
        expect(disposeBlock, contains('_isRefreshing.close();'));
      },
    );

    test(
      '32. music/{controller,view}.dart enforces _isFetching & oid == 0 guards, attaches scrollController, and uses OLED 0.22 bottom border',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/music/controller.dart');
        expect(ctrlSrc, contains('bool _isFetching = false;'));
        expect(ctrlSrc, contains('if (_isFetching) return;'));
        expect(
          RegExp(r'if \(oid == 0\)').allMatches(ctrlSrc).length,
          greaterThanOrEqualTo(2),
        );

        final viewSrc = _readRepoFile('lib/pages/music/view.dart');
        expect(
          RegExp(r'controller:\s*controller\.scrollController,')
              .allMatches(viewSrc)
              .length,
          greaterThanOrEqualTo(2),
        );
        expect(
          viewSrc,
          contains(
            'theme.colorScheme.surface == Colors.black\n                      ? theme.colorScheme.outlineVariant.withValues(\n                          alpha: 0.22,\n                        )',
          ),
        );
      },
    );

    test(
      '33. bubble/view.dart and member_upower_rank/view.dart gate _isChild on scopeTag/routeTag and include tab index in child tags',
      () {
        final bubbleSrc = _readRepoFile('lib/pages/bubble/view.dart');
        expect(bubbleSrc, contains('late final bool _isChild = widget.scopeTag != null;'));
        expect(
          bubbleSrc,
          contains("String _childTag(int? index, String? categoryId) =>\n      '\$_scopeTag:tab:\$index:\${categoryId ?? 'all'}';"),
        );
        expect(bubbleSrc, contains('tabIndex: i,'));

        final rankSrc = _readRepoFile('lib/pages/member_upower_rank/view.dart');
        expect(rankSrc, contains('late final bool _isChild = widget.routeTag != null;'));
        expect(
          rankSrc,
          contains("String _childTag(int? index, int? privilegeType) =>\n      '\${_routeTag}_tab_\${index}_\$privilegeType';"),
        );
        expect(rankSrc, contains('tabIndex: i,'));
      },
    );

    test(
      '34. about/view.dart closes cacheSize RxString in dispose()',
      () {
        final src = _readRepoFile('lib/pages/about/view.dart');
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'void getCacheSize()',
        );
        expect(disposeBlock, contains('cacheSize.close();'));
      },
    );
  });

  // =========================================================================
  // Wave BA6: Pure-Black OLED Cards/Panels & Secondary Polish (8 tests)
  // =========================================================================
  group('Wave BA6: Pure-Black OLED Cards/Panels & Secondary Polish (8 tests)', () {
    test(
      '35. danmaku_block/controller.dart guards _isQuerying/_isAdding/_deletingIds and sizes rules/tabs from DmBlockType.values.length',
      () {
        final src = _readRepoFile('lib/pages/danmaku_block/controller.dart');
        expect(src, contains('bool _isQuerying = false;'));
        expect(src, contains('bool _isAdding = false;'));
        expect(src, contains('final Set<int> _deletingIds = {};'));
        expect(src, contains('if (_isQuerying) return;'));
        expect(src, contains('if (!_deletingIds.add(id)) return false;'));
        expect(src, contains('if (_isAdding) return false;'));
        expect(
          RegExp(r'DmBlockType\.values\.length').allMatches(src).length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '36. ai_conclusion/view.dart accepts explicit heroTag, adds bottom ViewSliverSafeArea when !hasOutline, and sets addAutomaticKeepAlives: false',
      () {
        final src = _readRepoFile('lib/pages/video/ai_conclusion/view.dart');
        expect(src, contains('final String? heroTag;'));
        expect(src, contains('String? heroTag,'));
        expect(src, contains('addAutomaticKeepAlives: false,'));
        expect(
          src,
          contains('else if (tap)\n            const ViewSliverSafeArea.bottom(),'),
        );
        expect(src, contains('heroTag: widget.heroTag,'));
      },
    );

    test(
      '37. member_home/view.dart removes placeholder \'view \$param\' toast and hides more button when unhandled',
      () {
        final src = _readRepoFile('lib/pages/member_home/view.dart');
        expect(src, isNot(contains(r'view $param')));
        expect(src, contains('onMoreTap = null;'));
        expect(src, contains('if (onMoreTap != null)'));
      },
    );

    test(
      '38. blacklist/view.dart guards success toast & setState with if (added)',
      () {
        final src = _readRepoFile('lib/pages/blacklist/view.dart');
        final addBlock = _extractBlock(
          src,
          'void _onAddMid(String text) {',
          'void _showAddMidDialog()',
        );
        expect(addBlock, contains('var added = false;'));
        expect(addBlock, contains('added = true;'));
        expect(
          addBlock,
          contains("if (added) {\n      SmartDialog.showToast('屏蔽成功');\n      setState(() {});\n    }"),
        );
      },
    );

    test(
      '39. OLED 0.5px card borders in vote.dart (+ addAutomaticKeepAlives: false), collection_item.dart, space_opus_item.dart, and space_opus_item_grpc.dart',
      () {
        final voteSrc = _readRepoFile('lib/pages/dynamics/widgets/vote.dart');
        expect(voteSrc, contains('addAutomaticKeepAlives: false,'));

        for (final path in const <String>[
          'lib/pages/dynamics/widgets/vote.dart',
          'lib/pages/member_opus/widgets/collection_item.dart',
          'lib/pages/member_opus/widgets/space_opus_item.dart',
          'lib/pages/member_opus/widgets/space_opus_item_grpc.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('colorScheme.surface == Colors.black'),
            reason: 'Expected pure-black check in $path',
          );
          expect(
            src,
            contains('colorScheme.outlineVariant.withValues(alpha: 0.16)'),
            reason: 'Expected OLED 0.16 outlineVariant border in $path',
          );
          expect(
            src,
            contains('width: 0.5,'),
            reason: 'Expected 0.5px border width in $path',
          );
        }
      },
    );

    test(
      '40. dynamics_repost/view.dart omits hardcoded Card.shape so OLED CardThemeData border applies',
      () {
        final src = _readRepoFile('lib/pages/dynamics_repost/view.dart');
        final refBlock = _extractBlock(
          src,
          'Widget _buildRefWidget() => Card(',
          'Widget _buildEditPlaceHolder()',
        );
        expect(refBlock, isNot(contains('shape:')));
      },
    );

    test(
      '41. additional_panel.dart and module_panel.dart elevate OLED embedded cards with surfaceContainerHigh and 0.5px outlineVariant border',
      () {
        for (final path in const <String>[
          'lib/pages/dynamics/widgets/additional_panel.dart',
          'lib/pages/dynamics/widgets/module_panel.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('theme.colorScheme.surfaceContainerHigh'),
            reason: 'Expected surfaceContainerHigh in $path',
          );
          expect(
            src,
            contains('width: 0.5,'),
            reason: 'Expected 0.5px border width in $path',
          );
          expect(
            src,
            matches(
              RegExp(
                r'theme\.colorScheme\.outlineVariant\.withValues\(\s*alpha:\s*0\.18,',
              ),
            ),
            reason: 'Expected 0.18 outlineVariant border in $path',
          );
        }
      },
    );

    test(
      '42. whisper_detail/view.dart uses surfaceContainerHigh OLED input bar and dynamics_detail/view.dart uses 0.22 OLED bottom border',
      () {
        final whisperSrc = _readRepoFile('lib/pages/whisper_detail/view.dart');
        expect(
          whisperSrc,
          contains(
            'late final containerColor = isPureBlack\n        ? theme.colorScheme.surfaceContainerHigh',
          ),
        );
        expect(whisperSrc, contains('width: 0.5,'));
        expect(
          whisperSrc,
          contains('theme.colorScheme.outlineVariant.withValues(alpha: 0.2)'),
        );

        final dynDetailSrc = _readRepoFile('lib/pages/dynamics_detail/view.dart');
        expect(
          dynDetailSrc,
          contains(
            'color: colorScheme.surface == Colors.black\n                          ? colorScheme.outlineVariant.withValues(alpha: 0.22)',
          ),
        );
      },
    );
  });

  // =========================================================================
  // Wave BA7: SafeArea NavigationRail, OLED Footers & Narrow Obx (7 tests)
  // =========================================================================
  group('Wave BA7: SafeArea NavigationRail, OLED Footers & Narrow Obx (7 tests)', () {
    test(
      '43. main/view.dart pads NavigationRail bottom with _padding.bottom for gesture-bar SafeArea',
      () {
        final src = _readRepoFile('lib/pages/main/view.dart');
        final railBlock = _extractBlock(
          src,
          'padding: EdgeInsets.only(\n          top: _padding.top,\n          left: _padding.left,',
          'NavigationRail(',
        );
        expect(railBlock, contains('bottom: _padding.bottom,'));
      },
    );

    test(
      '44. download_panel/view.dart styles OLED footer with surfaceContainerHigh + 0.5px border and sets addAutomaticKeepAlives: false',
      () {
        final src = _readRepoFile('lib/pages/video/download_panel/view.dart');
        expect(src, contains('addAutomaticKeepAlives: false,'));

        final footerBlock = _extractBlock(
          src,
          'Widget _buildFooter(Color dividerColor) {',
          'Widget _buildBottomBtn(',
        );
        expect(footerBlock, contains('final isPureBlack = colorScheme.surface == Colors.black;'));
        expect(footerBlock, contains('? colorScheme.surfaceContainerHigh'));
        expect(footerBlock, contains('width: 0.5,'));
        expect(footerBlock, contains('alpha: isPureBlack ? 0.22 : 0.12'));
      },
    );

    test(
      '45. audio/volume_button.dart applies pure-black OLED surfaceContainerHigh and outlineVariant 0.22 border',
      () {
        final src = _readRepoFile('lib/pages/audio/volume_button.dart');
        final sliderBlock = _extractBlock(
          src,
          'Widget _volumeSlider(Offset offset) {',
          'void _onTapUp(',
        );
        expect(sliderBlock, contains('final isPureBlack = theme.surface == Colors.black;'));
        expect(sliderBlock, contains('? theme.surfaceContainerHigh'));
        expect(sliderBlock, contains('theme.outlineVariant.withValues(alpha: 0.22)'));
        expect(sliderBlock, contains('width: 0.6,'));
      },
    );

    test(
      '46. video/note/view.dart uses pure-black OLED surfaceContainerHigh footer with 0.22 top border and minBottom: 6',
      () {
        final src = _readRepoFile('lib/pages/video/note/view.dart');
        final listBlock = _extractBlock(
          src,
          'Widget buildList() {',
          'Widget _buildBody(',
        );
        expect(listBlock, contains('final isPureBlack = theme.colorScheme.surface == Colors.black;'));
        expect(listBlock, contains('? theme.colorScheme.surfaceContainerHigh'));
        expect(listBlock, contains('theme.colorScheme.outlineVariant.withValues(alpha: 0.22)'));
        expect(listBlock, contains('minBottom: 6,'));
      },
    );

    test(
      '47. download/detail and download/downloading hoist SimpleScaffold out of popScope Obx and key DetailItem with ValueKey(entry.entryDirPath)',
      () {
        for (final path in const <String>[
          'lib/pages/download/detail/view.dart',
          'lib/pages/download/downloading/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final child = SimpleScaffold('),
            reason: 'Expected hoisted SimpleScaffold in $path',
          );
          expect(
            src,
            contains('key: ValueKey(entry.entryDirPath),'),
            reason: 'Expected ValueKey(entry.entryDirPath) in $path',
          );
          expect(
            src,
            contains('child: child,'),
            reason: 'Expected hoisted child inside popScope Obx in $path',
          );
        }
      },
    );

    test(
      '48. download/download and download/page hoist SimpleScaffold out of popScope Obx with narrow MultiSelectAppBarWidget Obx',
      () {
        for (final path in const <String>[
          'lib/pages/download/download/view.dart',
          'lib/pages/download/page/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final child = SimpleScaffold('),
            reason: 'Expected hoisted SimpleScaffold in $path',
          );
          expect(
            src,
            contains('appBar: Obx(\n        () => MultiSelectAppBarWidget('),
            reason: 'Expected narrow appBar Obx in $path',
          );
          expect(
            src,
            contains('child: child,'),
            reason: 'Expected hoisted child in popScope Obx in $path',
          );
        }
      },
    );

    test(
      '49. fav_detail, history, later, and common_search_page hoist SimpleScaffold out of outer popScope Obx',
      () {
        for (final entry in const <String, String>{
          'lib/pages/fav_detail/view.dart': 'final child = SimpleScaffold(',
          'lib/pages/history/view.dart': 'final scaffold = SimpleScaffold(',
          'lib/pages/later/view.dart': 'final child = SimpleScaffold(',
          'lib/pages/common/search/common_search_page.dart':
              'final child = _build(multiCtr);',
        }.entries) {
          final src = _readRepoFile(entry.key);
          expect(
            src,
            contains(entry.value),
            reason: 'Expected hoisted scaffold in ${entry.key}',
          );
          expect(
            src,
            contains('return popScope('),
            reason: 'Expected popScope in ${entry.key}',
          );
        }
      },
    );
  });

  // =========================================================================
  // Wave BA8: 120Hz Curves, KeepAlives & Hoisted RegExp (7 tests)
  // =========================================================================
  group('Wave BA8: 120Hz Curves, KeepAlives & Hoisted RegExp (7 tests)', () {
    test(
      '50. play_all_btn_mixin.dart uses 200ms Curves.easeOutCubic on AnimatedSlide',
      () {
        final src = _readRepoFile('lib/pages/common/play_all_btn_mixin.dart');
        expect(src, contains('duration: const Duration(milliseconds: 200),'));
        expect(src, contains('curve: Curves.easeOutCubic,'));
      },
    );

    test(
      '51. dynamics_mention/view.dart wraps FAB AnimatedSlide in ExcludeSemantics/IgnorePointer with 200ms Curves.easeOutCubic',
      () {
        final src = _readRepoFile('lib/pages/dynamics_mention/view.dart');
        final fabBlock = _extractBlock(
          src,
          'final hidden = !_controller.showBtn.value;',
          'Widget _buildBody(',
        );
        expect(fabBlock, contains('ExcludeSemantics('));
        expect(fabBlock, contains('excluding: hidden,'));
        expect(fabBlock, contains('IgnorePointer('));
        expect(fabBlock, contains('ignoring: hidden,'));
        expect(fabBlock, contains('duration: const Duration(milliseconds: 200),'));
        expect(fabBlock, contains('curve: Curves.easeOutCubic,'));
      },
    );

    test(
      '52. fav/note/child_view.dart and fav/pgc/child_view.dart use 200ms Curves.easeOutCubic and hoist toolbarChild out of Obx',
      () {
        for (final path in const <String>[
          'lib/pages/fav/note/child_view.dart',
          'lib/pages/fav/pgc/child_view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final toolbarChild = DecoratedBox('),
            reason: 'Expected hoisted toolbarChild in $path',
          );
          expect(
            src,
            contains('duration: const Duration(milliseconds: 200),'),
            reason: 'Expected 200ms duration in $path',
          );
          expect(
            src,
            contains('curve: Curves.easeOutCubic,'),
            reason: 'Expected Curves.easeOutCubic in $path',
          );
          expect(
            src,
            contains('child: toolbarChild,'),
            reason: 'Expected hoisted toolbarChild in AnimatedSlide in $path',
          );
        }
      },
    );

    testWidgets(
      '53. AnimatedMultiHeight defaults curve to Curves.easeOutCubic (widget & render object)',
      (tester) async {
        const widget = AnimatedMultiHeight(
          duration: Duration(milliseconds: 200),
          expand: true,
          child: SizedBox(height: 40),
        );
        expect(widget.curve, Curves.easeOutCubic);

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: widget,
          ),
        );
        final renderObj = tester.renderObject<RenderAnimatedMultiHeight>(
          find.byType(AnimatedMultiHeight),
        );
        expect(renderObj.curve, Curves.easeOutCubic);

        final src = _readRepoFile(
          'lib/common/widgets/animated_multi_height.dart',
        );
        expect(
          RegExp(r'curve = Curves\.easeOutCubic').allMatches(src).length,
          greaterThanOrEqualTo(3),
        );
      },
    );

    test(
      '54. pgc/widgets/section.dart and setting/pages/display_mode.dart disable addAutomaticKeepAlives',
      () {
        final sectionSrc = _readRepoFile(
          'lib/pages/video/introduction/pgc/widgets/section.dart',
        );
        expect(sectionSrc, contains('addAutomaticKeepAlives: false,'));

        final displaySrc = _readRepoFile(
          'lib/pages/setting/pages/display_mode.dart',
        );
        expect(displaySrc, contains('addAutomaticKeepAlives: false,'));
      },
    );

    test(
      '55. dlna/view.dart and video/send_danmaku/view.dart disable addAutomaticKeepAlives',
      () {
        final dlnaSrc = _readRepoFile('lib/pages/dlna/view.dart');
        expect(dlnaSrc, contains('addAutomaticKeepAlives: false,'));

        final dmSrc = _readRepoFile('lib/pages/video/send_danmaku/view.dart');
        expect(dmSrc, contains('addAutomaticKeepAlives: false,'));
      },
    );

    test(
      '56. save_panel/view.dart, video/post_panel/view.dart, and setting/slide_color_picker.dart hoist static final RegExps',
      () {
        final saveSrc = _readRepoFile('lib/pages/save_panel/view.dart');
        expect(saveSrc, contains("static final _whitespaceRe = RegExp(r'\\s+');"));
        expect(saveSrc, contains('replaceAll(_whitespaceRe, \' \')'));

        final postSrc = _readRepoFile('lib/pages/video/post_panel/view.dart');
        expect(
          postSrc,
          contains("static final _durationRegExp = RegExp(r'[\\d:.]+');"),
        );
        expect(postSrc, contains('static final _durationInputFormatters = ['));
        expect(postSrc, contains('inputFormatters: _durationInputFormatters,'));

        final pickerSrc = _readRepoFile(
          'lib/pages/setting/slide_color_picker.dart',
        );
        expect(
          pickerSrc,
          contains("static final _hexRegExp = RegExp('[0-9a-fA-F]');"),
        );
        expect(pickerSrc, contains('static final _hexInputFormatters = ['));
        expect(pickerSrc, contains('inputFormatters: _hexInputFormatters,'));
      },
    );
  });
}
