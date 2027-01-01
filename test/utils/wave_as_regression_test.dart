import 'dart:io';

import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-wave-as-test-');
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

  group('Wave AS1: Adversarial Fixes, OHOS media_kit & C++ MPV', () {
    test(
      'BiliAvSessionPlugin.ets handles file://localhost, decodeURIComponent, imageSource !== undefined, and fastForward/rewind unit heuristic',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
        ).readAsStringSync();

        final syncMetaBlock = _extractBlock(
          src,
          'private async syncMetadata(',
          'private async setBackgroundAudio(',
        );
        expect(syncMetaBlock, contains("lowerUri.startsWith('file://localhost/')"));
        expect(syncMetaBlock, contains("lowerUri === 'file://localhost'"));
        expect(syncMetaBlock, contains('localPath = decodeURIComponent(localPath);'));
        expect(
          RegExp(r'imageSource !== null && imageSource !== undefined')
              .allMatches(syncMetaBlock)
              .length,
          greaterThanOrEqualTo(2),
        );

        final capBlock = _extractBlock(
          src,
          'private syncCapabilities(',
          'private detachSessionListeners(',
        );
        expect(
          RegExp(
            r'time <= 600 \? Math\.round\(time \* 1000\) : Math\.round\(time\)',
          ).allMatches(capBlock).length,
          2,
        );
      },
    );

    test(
      'BiliPlayerPlugin.ets early-returns on avAudioPendingSeek in ap.on(bufferingUpdate) and resets avAudioBuffering in ap.on(seekDone)',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        final seekDoneBlock = _extractBlock(
          src,
          "ap.on('seekDone'",
          "ap.on('timeUpdate'",
        );
        expect(seekDoneBlock, contains('const wasAudioBuffering: boolean = session.avAudioBuffering;'));
        expect(seekDoneBlock, contains('session.avAudioBuffering = false;'));
        expect(seekDoneBlock, contains('if (wasAudioBuffering && session.videoPrepared)'));

        final bufBlock = _extractBlock(
          src,
          "ap.on('bufferingUpdate'",
          "ap.on('error'",
        );
        expect(bufBlock, contains('this.clearStaleAvAudioPendingSeek(session);'));
        expect(bufBlock, contains('if (session.avAudioPendingSeek) return;'));
      },
    );

    test(
      'audio_handler.dart syncOhosBackgroundAudio uses current != null && current.playing',
      () {
        final src = _resolveRepoFile(
          'lib/services/audio_handler.dart',
        ).readAsStringSync();

        final block = _extractBlock(
          src,
          'void syncOhosBackgroundAudio()',
          'void _releaseOhosAvSession()',
        );
        expect(
          block,
          contains('final isActivePlayback = current != null && current.playing;'),
        );
        expect(
          block,
          contains('_ohosKeepBackground && isActivePlayback'),
        );
      },
    );

    test(
      'geetest_webview_dialog.dart ignores CANCELLED and fallback carrier errors in onReceivedError',
      () {
        final src = _resolveRepoFile(
          'lib/pages/login/geetest/geetest_webview_dialog.dart',
        ).readAsStringSync();

        final block = _extractBlock(
          src,
          'onReceivedError: (controller, request, error) {',
          'onWebViewCreated: (ctr) {',
        );
        expect(block, contains('error.type == WebResourceErrorType.CANCELLED'));
        expect(
          block,
          contains('(_fallbackTriggered && request.url.toString() == _carrierUri)'),
        );
      },
    );

    test(
      'BiliDocumentsProvider.kt validates exact . and .. plus path separators without overly broad contains("..")',
      () {
        final src = _resolveRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
        ).readAsStringSync();

        final validateBlock = _extractBlock(
          src,
          'private fun validateDisplayName(displayName: String)',
          'private fun isWithinRoot(',
        );
        expect(validateBlock, contains('displayName == "."'));
        expect(validateBlock, contains('displayName == ".."'));
        expect(validateBlock, isNot(contains('displayName.contains("..")')));
        expect(validateBlock, contains("displayName.contains('/')"));
        expect(validateBlock, contains("displayName.contains('\\\\')"));
        expect(validateBlock, contains('displayName.contains(File.separatorChar)'));
        expect(validateBlock, contains(r"displayName.contains('\u0000')"));
      },
    );

    test(
      'OHOS media_kit real.dart supports forceAudioOnly/resetAudio in _buildActiveTrack and UTF-16LE/BE + UTF-8 fallback in setSubtitleTrack',
      () {
        final src = _resolveRepoFile(
          'ohos_plugins/media_kit/lib/src/player/native/player/real.dart',
        ).readAsStringSync();

        final openBlock = _extractBlock(
          src,
          'final newTrack = _buildActiveTrack(',
          '_pendingSeekRequestId = 0;',
        );
        expect(openBlock, contains('forceAudioOnly: explicitAudioOnly,'));
        expect(openBlock, contains('resetAudio: true,'));

        final buildTrackBlock = _extractBlock(
          src,
          'Track _buildActiveTrack(',
          'void _updateSubtitleForPosition(',
        );
        expect(buildTrackBlock, contains('bool? forceAudioOnly,'));
        expect(buildTrackBlock, contains('bool resetAudio = false,'));
        expect(
          buildTrackBlock,
          contains("final isAudioOnly = forceAudioOnly ?? (currentVideo.id == 'no');"),
        );
        expect(
          buildTrackBlock,
          contains('final audio = (!resetAudio && currentAudio.uri)'),
        );

        final subBlock = _extractBlock(
          src,
          'Future<void> setSubtitleTrack(SubtitleTrack track) async {',
          'Future<void> setAudioDevice(',
        );
        expect(subBlock, contains('bytes[0] == 0xFF && bytes[1] == 0xFE'));
        expect(subBlock, contains('bytes[0] == 0xFE && bytes[1] == 0xFF'));
        expect(subBlock, contains('utf8.decode(bytes, allowMalformed: true)'));
      },
    );

    test(
      'mpv_session.h/.cpp enforce configMutex, Reload autoPlay/userPaused under queueMutex, Event::position = -1 guard, ApplyAudioOnly guard, and <= 20 mpv_* C API symbols',
      () {
        final header = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.h',
        ).readAsStringSync();
        expect(header, contains('double position = -1;'));
        expect(header, contains('std::mutex configMutex;'));

        final cpp = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        final pushBlock = _extractBlock(
          cpp,
          'void PushEvent(Session &s, Event event)',
          'double QueryDisplayFps()',
        );
        expect(pushBlock, contains('if (event.position < 0)'));

        final audioOnlyBlock = _extractBlock(
          cpp,
          'int ApplyAudioOnly(Session &s)',
          'void ProcessEvent(Session &s, const mpv_event &event)',
        );
        expect(
          audioOnlyBlock,
          contains(
            'if (s.requiresExternalAudio.load() && s.seekable && s.activeSeek < 0 && !atEof)',
          ),
        );

        final enqueueBlock = _extractBlock(
          cpp,
          'else if (control.kind == ControlKind::Reload)',
          'else if (control.kind == ControlKind::Stop)',
        );
        expect(enqueueBlock, contains('session->autoPlay.store(control.autoPlay);'));
        expect(enqueueBlock, contains('session->userPaused.store(!control.autoPlay);'));

        final symbols = RegExp(r'\b(mpv_[a-z0-9_]+)\s*\(')
            .allMatches(cpp)
            .map((m) => m.group(1)!)
            .toSet();
        expect(symbols.length, lessThanOrEqualTo(20));
      },
    );
  });

  group('Wave AS2: Cold-Start Hive, PlPlayer, ImageCache, Skeleton & CacheManager', () {
    test(
      'GStorage defers video box until ensureDeferredBoxes and protects box opens with _openBoxWithRecovery',
      () async {
        final src = _resolveRepoFile('lib/utils/storage.dart').readAsStringSync();
        expect(src, contains('static bool get isVideoReady => _video != null;'));
        expect(src, contains('static Future<Box<T>> openBoxWithRecovery<T>('));
        expect(src, contains('if (!_isCorruptionError(e))'));
        expect(src, contains('static Future<void> ensureDeferredBoxes()'));

        expect(GStorage.isVideoReady, isFalse);
        await GStorage.ensureDeferredBoxes();
        expect(GStorage.isVideoReady, isTrue);
        expect(GStorage.isHistoryWordReady, isTrue);
      },
    );

    test(
      'main.dart calls GStorage.ensureDeferredBoxes post-frame, guards CacheManager.ensureInitialized in try/catch, and caps Android imageCache at 250 / 64MiB',
      () {
        final src = _resolveRepoFile('lib/main.dart').readAsStringSync();

        final cacheBlock = _extractBlock(
          src,
          'else if (Platform.isAndroid) {',
          'await Future.wait([',
        );
        expect(cacheBlock, contains('..maximumSize = 250'));
        expect(cacheBlock, contains('..maximumSizeBytes = 64 << 20'));

        final cmBlock = _extractBlock(
          src,
          'await CacheManager.ensureInitialized();',
          '?FontUtils.init(),',
        );
        expect(cmBlock, contains('catch (e)'));
        expect(src, contains('unawaited(GStorage.ensureDeferredBoxes());'));
      },
    );

    test(
      'pl_player/controller.dart re-hydrates video box, caps Android playback imageCache at 120 / 36MiB, passes isManual: !playing, rewinds on double-tap at EOF, and syncs danmaku speed',
      () {
        final src = _resolveRepoFile(
          'lib/plugin/pl_player/controller.dart',
        ).readAsStringSync();

        final initBlock = _extractBlock(
          src,
          'Future<Player> _initPlayer() async {',
          'final player = await Player.create(',
        );
        expect(initBlock, contains('if (!GStorage.isVideoReady)'));
        expect(initBlock, contains('await GStorage.ensureVideoBox();'));
        expect(initBlock, contains('if (!_hydratedVideoPrefs && GStorage.isVideoReady)'));
        expect(initBlock, contains('..maximumSize = 120'));
        expect(initBlock, contains('..maximumSizeBytes = 36 << 20'));

        expect(
          src,
          contains('makeHeartBeat(seconds, type: .status, isManual: !playing);'),
        );

        final doubleTapBlock = _extractBlock(
          src,
          'Future<void> onDoubleTapCenter() async {',
          'final RxBool mountSeekBackwardButton',
        );
        expect(doubleTapBlock, contains('await seekTo(Duration.zero);'));
        expect(doubleTapBlock, contains('await play(hideControls: false);'));

        final speedBlock = _extractBlock(
          src,
          'void _syncDanmakuSpeed(double speed) {',
          'Future<void> play({',
        );
        expect(
          RegExp(r'_syncDanmakuSpeed\(speed\);').allMatches(speedBlock).length,
          2,
        );
      },
    );

    test(
      'network_img_layer.dart uses fixed placeholder cacheWidth 96/120 and MediaQuery.of(context).copyWith',
      () {
        final src = _resolveRepoFile(
          'lib/common/widgets/image/network_img_layer.dart',
        ).readAsStringSync();

        expect(src, contains('cacheWidth: type == ImageType.avatar ? 96 : 120,'));
        expect(
          src,
          contains('data: MediaQuery.of(context).copyWith('),
        );
      },
    );

    test(
      'skeleton.dart throttles shared pulse with 33ms _minStep and quantized _lastAlpha',
      () {
        final src = _resolveRepoFile(
          'lib/common/skeleton/skeleton.dart',
        ).readAsStringSync();

        expect(src, contains('static const Duration _minStep = Duration(milliseconds: 33);'));
        expect(src, contains('int _lastAlpha = 255;'));
        expect(src, contains('if (nextAlpha == _lastAlpha)'));
      },
    );

    test(
      'cache_manager.dart scans cache directory via Isolate.run and protects active pili-avmux- files',
      () {
        final src = _resolveRepoFile(
          'lib/utils/cache_manager.dart',
        ).readAsStringSync();

        expect(src, contains('Isolate.run('));
        expect(src, contains('_scanDirSizeSync(rootPath, cacheDir)'));
        expect(src, contains("path.basename(file.path).startsWith('pili-avmux-')"));
        expect(src, contains('stat.modified.isAfter(activeCutoff)'));
      },
    );
  });

  group('Wave AS3: HTTP/H2 Mobile Resilience, Auth Races, 412 Recovery & WBI', () {
    test(
      'accounts.dart supports deferred network activation via activateNetwork and activatePendingAccounts',
      () {
        final src = _resolveRepoFile('lib/utils/accounts.dart').readAsStringSync();

        final refreshBlock = _extractBlock(
          src,
          'static Future<void> refresh({bool activateNetwork = true})',
          'static Future<void> clear() async {',
        );
        expect(refreshBlock, contains('if (!activateNetwork)'));
        expect(refreshBlock, contains('return activatePendingAccounts();'));
        expect(refreshBlock, contains('static Future<void> activatePendingAccounts()'));
      },
    );

    test(
      'account.dart clears type in delete(), guards _hasDelete across _doRefreshTokenIfNeeded(), and exposes refreshBuvid()',
      () {
        final src = _resolveRepoFile(
          'lib/utils/accounts/account.dart',
        ).readAsStringSync();

        final deleteBlock = _extractBlock(
          src,
          'Future<void> delete() {',
          'Future<void>? onChange()',
        );
        expect(deleteBlock, contains('_hasDelete = true;'));
        expect(deleteBlock, contains('type.clear();'));

        final refreshBlock = _extractBlock(
          src,
          'Future<bool> _doRefreshTokenIfNeeded({required bool force}) async {',
          'int get hashCode => mid.hashCode;',
        );
        expect(
          RegExp(r'if \(_hasDelete\) return false;').allMatches(refreshBlock).length,
          greaterThanOrEqualTo(6),
        );

        final buvidBlock = _extractBlock(
          src,
          'Future<void> refreshBuvid() {',
          'Future<void> delete() {',
        );
        expect(buvidBlock, contains('_buvidInitialized = false;'));
        expect(buvidBlock, contains('_lastBuvidAttempt = null;'));
        expect(buvidBlock, contains('ensureBuvidInitialized();'));
      },
    );

    test(
      'login_utils.dart guards onLoginMain against account switches and syncs web cookies only when isLogin == true',
      () {
        final src = _resolveRepoFile(
          'lib/utils/login_utils.dart',
        ).readAsStringSync();

        final loginBlock = _extractBlock(
          src,
          'static Future<void> onLoginMain() async {',
          'static Future<void> _clearWebCookies() async {',
        );
        expect(loginBlock, contains('if (!identical(Accounts.main, account)) return;'));

        final isLoginBlock = _extractBlock(
          loginBlock,
          'if (response.isLogin == true) {',
          'SmartDialog.showToast(',
        );
        expect(isLoginBlock, contains('setWebCookie('));
        expect(isLoginBlock, contains('account: account,'));
        expect(isLoginBlock, contains('clearBeforeSet: true,'));
      },
    );

    test(
      'http/init.dart and retry_interceptor.dart enable mobile H2 recovery, strip auth headers cross-origin, and propagate cancelToken.cancelError',
      () {
        final initSrc = _resolveRepoFile('lib/http/init.dart').readAsStringSync();
        expect(initSrc, contains('static void resetAdaptersOnConnectionFailure()'));
        expect(initSrc, contains('if (!PlatformUtils.isMobile) return;'));
        expect(initSrc, contains('onResetConnection: PlatformUtils.isMobile'));
        expect(initSrc, contains('? resetAdaptersOnConnectionFailure'));
        final watchBlock = _extractBlock(
          initSrc,
          'if (PlatformUtils.isMobile) {',
          'Future<Response> get<T>(',
        );
        expect(watchBlock, contains('_watchConnectivity();'));

        final retrySrc = _resolveRepoFile(
          'lib/http/retry_interceptor.dart',
        ).readAsStringSync();
        expect(retrySrc, contains("lower == 'x-bili-mid'"));
        expect(retrySrc, contains("lower == 'x-bili-aurora-eid'"));
        expect(retrySrc, contains('if (!_isBilibiliDomain(uri.host))'));
        expect(retrySrc, contains("options.extra['account'] = const NoAccount();"));
        expect(retrySrc, contains('(PlatformUtils.isMobile && isIdempotent)'));
        expect(
          RegExp(r'cancelToken!?\s*\.cancelError').allMatches(retrySrc).length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      'account_mgr.dart skips CDN/non-Bilibili hosts, triggers 412 recovery with WbiSign.invalidate(), and returns clear 412 message',
      () {
        final src = _resolveRepoFile(
          'lib/utils/accounts/account_manager/account_mgr.dart',
        ).readAsStringSync();

        final skipBlock = _extractBlock(
          src,
          'static bool _skipCookie(Uri uri) {',
          'static Account _findAccount(',
        );
        expect(skipBlock, contains("_matchesDomain(host, 'bilivideo.com')"));
        expect(skipBlock, contains("_matchesDomain(host, 'akamaized.net')"));
        expect(skipBlock, contains('return !isBilibiliHost;'));

        final recoveryBlock = _extractBlock(
          src,
          'static void _trigger412Recovery(Account account) {',
          'void onError(DioException err, ErrorInterceptorHandler handler)',
        );
        expect(recoveryBlock, contains('WbiSign.invalidate();'));
        expect(recoveryBlock, contains('account.refreshBuvid()'));

        final dioErrBlock = _extractBlock(
          src,
          'static Future<String> dioError(DioException error) async {',
          'extension _ConnectivityResultExt',
        );
        expect(dioErrBlock, contains('if (error.response?.statusCode == 412)'));
        expect(dioErrBlock, contains('请求被风控拦截(412)，请稍后重试'));
      },
    );

    test(
      'WbiSign strips stale w_rid on re-signing, invalidates cached timestamp, and enforces safe timestamp + 15s failure cooldown',
      () async {
        const mixinKey = 'ea1db124af3c7062474693fa704f4ff8';
        final clean = <String, Object>{'foo': '114', 'bar': '514'};
        final stale = <String, Object>{
          'foo': '114',
          'bar': '514',
          'w_rid': 'stale_signature_must_be_removed',
        };
        WbiSign.encWbi(clean, mixinKey);
        WbiSign.encWbi(stale, mixinKey);
        expect(clean['w_rid'], isNotEmpty);
        expect(stale['w_rid'], isNot('stale_signature_must_be_removed'));
        if (clean['wts'] == stale['wts']) {
          expect(stale['w_rid'], clean['w_rid']);
        }

        await GStorage.localCache.put(LocalCacheKey.timeStamp, 1700000000000);
        WbiSign.invalidate();
        await Future<void>.delayed(Duration.zero);
        expect(GStorage.localCache.get(LocalCacheKey.timeStamp), isNull);

        final src = _resolveRepoFile('lib/utils/wbi_sign.dart').readAsStringSync();
        expect(src, contains('static const _failureCooldown = Duration(seconds: 15);'));
        expect(src, contains('final ts = rawTs is int ? rawTs : 0;'));
        expect(src, contains("..remove('w_rid')"));
        expect(src, contains("return _cachedMixinKey() ?? '';"));
      },
    );
  });

  group('Wave AS4: Video Detail, HeaderControl, SponsorBlock & PGC/UGC', () {
    test(
      'header_control.dart uses live videoInfo getter + setVolumeCapped and header_mixin.dart uses 1.0 speed for live',
      () {
        final headerSrc = _resolveRepoFile(
          'lib/pages/video/widgets/header_control.dart',
        ).readAsStringSync();
        expect(headerSrc, contains('PlayUrlModel get videoInfo => videoDetailCtr.data;'));
        expect(headerSrc, contains('plPlayerController.setVolumeCapped('));

        final mixinSrc = _resolveRepoFile(
          'lib/pages/video/widgets/header_mixin.dart',
        ).readAsStringSync();
        expect(
          mixinSrc,
          contains('speed: isLive ? 1.0 : plPlayerController.playbackSpeed,'),
        );
      },
    );

    test(
      'block_mixin.dart defers segments via _pendingSBList, guards initSkip timeout/isFileSource, deduplicates alwaysSkip, and honors isSkip in onSkip',
      () {
        final src = _resolveRepoFile(
          'lib/pages/sponsor_block/block_mixin.dart',
        ).readAsStringSync();

        expect(src, contains('List<SegmentModel>? _pendingSBList;'));
        expect(src, contains('bool _isSkipping = false;'));
        expect(src, contains('String? _lastSkipUuid;'));

        final initSkipBlock = _extractBlock(
          src,
          'Future<void> initSkip() async {',
          'void _onPosChanged(Duration position)',
        );
        expect(initSkipBlock, contains('if (!isFileSource &&'));
        expect(initSkipBlock, contains('const Duration(seconds: 2),'));

        final posBlock = _extractBlock(
          src,
          'case SkipType.alwaysSkip:',
          'case SkipType.skipOnce:',
        );
        expect(posBlock, contains('if (!_isSkipping &&'));
        expect(posBlock, contains('_lastSkipUuid != item.uuid'));
        expect(posBlock, contains('const Duration(seconds: 2)'));

        final onSkipBlock = _extractBlock(
          src,
          'Future<void> onSkip(SegmentModel item, {bool isSkip = true}) async {',
          'void _showBlockToast(',
        );
        expect(
          onSkipBlock,
          contains('Duration(milliseconds: isSkip ? item.segment.\$2 : item.segment.\$1)'),
        );
      },
    );

    test(
      'video/controller.dart resets currentAudioQa, guards updatePlayer/findVideoByQa, hardens loadFileSubtitle, and honors subtitlePreferenceV2',
      () {
        final src = _resolveRepoFile(
          'lib/pages/video/controller.dart',
        ).readAsStringSync();

        final fileSourceBlock = _extractBlock(
          src,
          'void initFileSource(BiliDownloadEntryInfo entry) {',
          'void onInit() {',
        );
        expect(fileSourceBlock, contains('final pref = Pref.subtitlePreferenceV2;'));

        final findBlock = _extractBlock(
          src,
          'VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {',
          'void updatePlayer() {',
        );
        expect(findBlock, contains('if (videoList.isEmpty)'));

        final updateBlock = _extractBlock(
          src,
          'void updatePlayer() {',
          'Future<void>? initPlayerIfNeeded(',
        );
        expect(updateBlock, contains('if (!_hasData ||'));
        expect(updateBlock, contains('if (currentVideoQa == null) return;'));

        final subBlock = _extractBlock(
          src,
          'Future<SubtitleData?> loadFileSubtitle({',
          'Future<void> setSubtitle(int index) async {',
        );
        expect(subBlock, contains('if (!await file.exists())'));
        expect(subBlock, contains('catch (e)'));

        final resetBlock = _extractBlock(
          src,
          'void onReset({bool isStein = false}) {',
          '// danmaku',
        );
        expect(resetBlock, contains('currentAudioQa = null;'));
      },
    );

    test(
      'pgc/controller.dart syncs seasonId and pgcType to videoDetailCtr on episode change',
      () {
        final src = _resolveRepoFile(
          'lib/pages/video/introduction/pgc/controller.dart',
        ).readAsStringSync().replaceAll('\r\n', '\n');

        final block = _extractBlock(
          src,
          'videoDetailCtr\n        ..plPlayerController.pause(isInterrupt: true)',
          '..queryVideoUrl();',
        );
        expect(block, contains('..seasonId = seasonId'));
        expect(block, contains('..pgcType = pgcItem.type'));
      },
    );

    test(
      'ugc/controller.dart guards playRelated async callback against stale bvid/cid and non-completed state',
      () {
        final src = _resolveRepoFile(
          'lib/pages/video/introduction/ugc/controller.dart',
        ).readAsStringSync();

        final block = _extractBlock(
          src,
          'bool playRelated() {',
          'if (!playRelated() &&',
        );
        expect(block, contains('final reqBvid = bvid;'));
        expect(block, contains('final reqCid = cid.value;'));
        expect(block, contains('bvid == reqBvid'));
        expect(block, contains('cid.value == reqCid'));
        expect(block, contains('plPlayerCtr.playerStatus.isCompleted'));
      },
    );
  });

  group('Wave AS5: Live Chat/Marquee & Danmaku', () {
    test(
      'live_list_view.dart updates initialIndex in updateRenderObject and live header_control passes effectiveProvider to MarqueeText',
      () {
        final listSrc = _resolveRepoFile(
          'lib/common/widgets/flutter/live_list_view.dart',
        ).readAsStringSync();
        final updateBlock = _extractBlock(
          listSrc,
          'void updateRenderObject(',
          'class RenderLiveSliverList',
        );
        expect(updateBlock, contains('if (renderObject.initialIndex != initialIndex)'));
        expect(updateBlock, contains('..initialIndex = initialIndex'));
        expect(updateBlock, contains('..markNeedsLayout();'));

        final headerSrc = _resolveRepoFile(
          'lib/pages/live_room/widgets/header_control.dart',
        ).readAsStringSync();
        final titleBlock = _extractBlock(
          headerSrc,
          'Widget _titleBuilder() {',
          'Widget _backBtn() {',
        );
        expect(titleBlock, contains('provider: effectiveProvider,'));
      },
    );

    test(
      'dm_stream.dart and dm.dart batch chat updates at 120ms via messages.addOnly and rate-limit live danmaku per 100ms window',
      () {
        final streamSrc = _resolveRepoFile(
          'lib/pages/live_room/controller_mixin/dm_stream.dart',
        ).readAsStringSync();
        expect(streamSrc, contains('static const int _kLiveDmWindowMs = 100;'));
        expect(streamSrc, contains('static const int _kMaxLiveDmPerWindow = 16;'));
        expect(streamSrc, contains('bool _allowLiveDanmaku()'));
        expect(streamSrc, contains('messages.addOnly(msg);'));
        expect(streamSrc, contains('_scheduleDmRefresh();'));

        final dmSrc = _resolveRepoFile(
          'lib/pages/live_room/controller_mixin/dm.dart',
        ).readAsStringSync();
        expect(
          dmSrc,
          contains('static const Duration _dmRefreshInterval = Duration(milliseconds: 120);'),
        );
        expect(dmSrc, contains('void _scheduleDmRefresh()'));
        expect(dmSrc, contains('void _flushDmRefresh()'));
      },
    );

    test(
      'PlDanmakuController maintains collision-free per-segment storage, isSegmentLoaded, and LRU eviction',
      () {
        final playerCtr = PlPlayerController.getInstance();
        final dmCtr = PlDanmakuController(10001, playerCtr, false);
        addTearDown(dmCtr.dispose);

        expect(dmCtr.isSegmentLoaded(5000), isFalse);

        // Segment 0 and segment 1 both hold an entry at progress == 5000 ms
        // (same progress ~/ 100 bucket) to verify segments never collide.
        dmCtr
          ..handleDanmaku(
            <DanmakuElem>[DanmakuElem(progress: 5000, content: 'seg0')],
            segmentIndex: 0,
          )
          ..handleDanmaku(
            <DanmakuElem>[DanmakuElem(progress: 5000, content: 'seg1')],
            segmentIndex: 1,
          )
          ..handleDanmaku(
            <DanmakuElem>[
              DanmakuElem(progress: 2 * DmUtils.segLength + 100, content: 'seg2'),
            ],
            segmentIndex: 2,
          )
          ..handleDanmaku(
            <DanmakuElem>[
              DanmakuElem(progress: 3 * DmUtils.segLength + 100, content: 'seg3'),
            ],
            segmentIndex: 3,
          );

        expect(dmCtr.isSegmentLoaded(5000), isTrue);
        expect(dmCtr.isSegmentLoaded(DmUtils.segLength + 5000), isTrue);
        final seg0List = dmCtr.getCurrentDanmaku(5000);
        expect(seg0List, isNotNull);
        expect(seg0List!.single.content, 'seg0');

        // Touching segment 0 above promoted it to MRU; inserting segment 4
        // must evict segment 1 (the LRU segment) while keeping segment 0.
        dmCtr.handleDanmaku(
          <DanmakuElem>[DanmakuElem(progress: 4 * DmUtils.segLength + 100, content: 'seg4')],
          segmentIndex: 4,
        );
        expect(dmCtr.isSegmentLoaded(5000), isTrue);
        expect(dmCtr.isSegmentLoaded(DmUtils.segLength + 100), isFalse);
        expect(dmCtr.isSegmentLoaded(4 * DmUtils.segLength + 100), isTrue);

        dmCtr.reset(20002);
        expect(dmCtr.isSegmentLoaded(5000), isFalse);

        final fileCtr = PlDanmakuController(10002, playerCtr, true);
        addTearDown(fileCtr.dispose);
        expect(fileCtr.isSegmentLoaded(0), isTrue);
      },
    );

    test(
      'danmaku/view.dart prefetches in didUpdateWidget and both danmaku/view.dart and live_room/view.dart use MediaQuery.of(context).copyWith',
      () {
        final dmViewSrc = _resolveRepoFile(
          'lib/pages/danmaku/view.dart',
        ).readAsStringSync();

        final updateBlock = _extractBlock(
          dmViewSrc,
          'void didUpdateWidget(PlDanmaku oldWidget) {',
          'void playerListener(',
        );
        expect(
          RegExp(r'_plDanmakuController\.queryDanmaku\(')
              .allMatches(updateBlock)
              .length,
          2,
        );
        expect(
          dmViewSrc,
          contains('data: MediaQuery.of(context).copyWith(devicePixelRatio: 2.0),'),
        );

        final liveViewSrc = _resolveRepoFile(
          'lib/pages/live_room/view.dart',
        ).readAsStringSync();
        expect(
          liveViewSrc,
          contains('data: MediaQuery.of(context).copyWith(devicePixelRatio: 2.0),'),
        );
      },
    );
  });

  group('Wave AS6: Offline Downloads', () {
    test(
      'download_manager.dart wires expectedTotalBytes, backupUrls, NoAccount, 30s receiveTimeout, playerHeaders, and Content-Range mismatch restart',
      () {
        final src = _resolveRepoFile(
          'lib/services/download/download_manager.dart',
        ).readAsStringSync();

        expect(src, contains('static const Duration _receiveTimeout = Duration(seconds: 30);'));
        expect(src, contains('final int? expectedTotalBytes;'));
        expect(src, contains('final List<String> backupUrls;'));
        expect(src, contains('final (userAgent, referer) = playerHeaders(isGrpc);'));
        expect(src, contains("extra: const {'account': NoAccount(), 'silent': true},"));
        expect(src, contains('receiveTimeout: _receiveTimeout,'));
        expect(src, contains('if (badRangeStart || mismatchedTotal)'));
        expect(src, contains('if (!restartedFromZero)'));
      },
    );

    test(
      'download_service.dart cleans stale files on codec/audio mismatch, guards _readDownloadList with try/catch, and guards _atomicWriteBytes with isUpdate',
      () {
        final src = _resolveRepoFile(
          'lib/services/download/download_service.dart',
        ).readAsStringSync();

        final readBlock = _extractBlock(
          src,
          'Future<void> _readDownloadList(int gen) async {',
          'Future<void> _readDownloadDirectory(',
        );
        expect(readBlock, contains('try {'));
        expect(readBlock, contains('catch (e, s)'));

        final atomicBlock = _extractBlock(
          src,
          'static Future<bool> _atomicWriteBytes(',
          'static Future<bool> _atomicWriteString(',
        );
        expect(atomicBlock, contains('bool isUpdate = false,'));
        expect(atomicBlock, contains('if (!await guardDir.exists())'));

        final mismatchBlock = _extractBlock(
          src,
          'if (existingMediaInfo != null) {',
          'await Future.wait([',
        );
        expect(mismatchBlock, contains('oldVideo.codecid != newVideo.codecid'));
        expect(mismatchBlock, contains('oldAudio?.id != newAudio?.id'));
        expect(mismatchBlock, contains('await deleteStaleMediaFile(PathUtils.videoNameType2);'));
        expect(mismatchBlock, contains('await deleteStaleMediaFile(PathUtils.audioNameType2);'));
      },
    );

    test(
      'download/detail/view.dart deletes selected downloads sequentially in a for loop',
      () {
        final src = _resolveRepoFile(
          'lib/pages/download/detail/view.dart',
        ).readAsStringSync();

        final removeBlock = _extractBlock(
          src,
          'void onRemove() {',
          'if (shouldPop && mounted)',
        );
        expect(removeBlock, contains('for (final entry in allChecked) {'));
        expect(removeBlock, contains('await downloadService.deleteDownload('));
        expect(removeBlock, isNot(contains('Future.wait')));
      },
    );
  });

  group('Wave AS7 & AS8: ImageGrid, Cards, Comments & Dynamics', () {
    test(
      'ImageModel.isWidePic and isLongPic classify panoramic, square, and thin-strip images accurately',
      () {
        final wide = ImageModel(width: 6000, height: 400, url: 'https://i.example/wide.jpg');
        expect(wide.isWidePic, isTrue);
        expect(wide.isLongPic, isFalse);

        final square = ImageModel(width: 400, height: 400, url: 'https://i.example/sq.jpg');
        expect(square.isWidePic, isFalse);
        expect(square.isLongPic, isFalse);

        final thinStrip = ImageModel(width: 6000, height: 50, url: 'https://i.example/strip.jpg');
        expect(thinStrip.isWidePic, isFalse);
        expect(thinStrip.isLongPic, isFalse);

        final tall = ImageModel(width: 400, height: 6000, url: 'https://i.example/tall.jpg');
        expect(tall.isLongPic, isTrue);
        expect(tall.isWidePic, isFalse);
      },
    );

    test(
      'image_grid_view.dart uses stable _heroTag + _buildCappedImage and image_grid_builder.dart captures oldWidget for updateShouldRebuild',
      () {
        final viewSrc = _resolveRepoFile(
          'lib/common/widgets/image_grid/image_grid_view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains('String get _heroTag =>'));
        expect(viewSrc, contains('static Widget _buildCappedImage('));
        expect(viewSrc, contains('if ((item.isLongPic || item.isWidePic) &&'));

        final builderSrc = _resolveRepoFile(
          'lib/common/widgets/image_grid/image_grid_builder.dart',
        ).readAsStringSync();
        expect(builderSrc, contains('bool updateShouldRebuild(ImageGridBuilder oldWidget) =>'));
        final updateBlock = _extractBlock(
          builderSrc,
          'void update(ImageGridBuilder newWidget) {',
          'void markNeedsBuild()',
        );
        expect(updateBlock, contains('final oldWidget = widget as ImageGridBuilder;'));
        expect(updateBlock, contains('if (newWidget.updateShouldRebuild(oldWidget))'));
      },
    );

    test(
      'rcmd/view.dart and search_panel/live/view.dart use SliverLayoutBuilder while video_card_v videoStat and video_card_h avoid FittedBox',
      () {
        final rcmdSrc = _resolveRepoFile('lib/pages/rcmd/view.dart').readAsStringSync();
        expect(rcmdSrc, contains('return SliverLayoutBuilder('));
        expect(rcmdSrc, contains('width: itemWidth,'));

        final searchLiveSrc = _resolveRepoFile(
          'lib/pages/search_panel/live/view.dart',
        ).readAsStringSync();
        expect(searchLiveSrc, contains('sliver: SliverLayoutBuilder('));
        expect(searchLiveSrc, contains('width: itemWidth,'));

        final cardVSrc = _resolveRepoFile(
          'lib/common/widgets/video_card/video_card_v.dart',
        ).readAsStringSync();
        final videoStatBlock = _extractBlock(
          cardVSrc,
          'Widget videoStat(ThemeData theme) {',
          'return Row(',
        );
        expect(videoStatBlock, isNot(contains('FittedBox')));

        final cardHSrc = _resolveRepoFile(
          'lib/common/widgets/video_card/video_card_h.dart',
        ).readAsStringSync();
        expect(cardHSrc, isNot(contains('FittedBox')));
      },
    );

    test(
      'reply_item_grpc.dart memoizes body layout + resolves video info lazily, content_panel.dart uses _DynamicContentPanel, and up_panel.dart uses SliverFixedExtentList.builder',
      () {
        final replySrc = _resolveRepoFile(
          'lib/pages/video/reply/widgets/reply_item_grpc.dart',
        ).readAsStringSync();
        expect(replySrc, contains('class _MemoizedReplyBodyLayout extends StatefulWidget'));
        expect(
          replySrc,
          contains('static (String?, int?) _resolveVideoInfo(ValueGetter<String>? getTag)'),
        );
        final timeMatchBlock = _extractBlock(
          replySrc,
          'else if (_timeRegExp.hasMatch(matchStr)) {',
          "matchStr = matchStr.replaceAll('：', ':');",
        );
        expect(timeMatchBlock, contains('(videoTag, videoTimeLength) = _resolveVideoInfo(getTag);'));

        final contentSrc = _resolveRepoFile(
          'lib/pages/dynamics/widgets/content_panel.dart',
        ).readAsStringSync();
        expect(contentSrc, contains('class _DynamicContentPanel extends StatefulWidget'));
        expect(contentSrc, contains('TextSpan? _cachedRichNodes;'));
        expect(contentSrc, contains('List<ImageModel>? _cachedPicArr;'));

        final upSrc = _resolveRepoFile(
          'lib/pages/dynamics/widgets/up_panel.dart',
        ).readAsStringSync();
        expect(
          RegExp(r'SliverFixedExtentList\.builder\(').allMatches(upSrc).length,
          2,
        );
      },
    );
  });
}
