import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/common/widgets/sliver_wrap.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/setting/pages/font_layout.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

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

class _UnserializableHiveDummy {
  const _UnserializableHiveDummy();
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-bd-regression-',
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
  // Wave BD1: Playback State Machine Core, Native OHOS & BC Adversarial (9 tests)
  // =========================================================================
  group(
    'Wave BD1: Playback State Machine Core, Native OHOS & BC Adversarial (9 tests)',
    () {
      test(
        '1. pl_player/controller.dart Android mid-playback failover uses (buffered.value - position.value) <= 1',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          final errBlock = _extractBlock(
            src,
            'stream.error.listen((String event) {',
            "else if (event.startsWith('Could not open codec'))",
          );
          expect(
            errBlock,
            contains('(isBuffering.value &&\n                      (buffered.value - position.value) <= 1)'),
          );
          expect(errBlock, contains('BiliStreamEngine.failoverAndRefresh('));
        },
      );

      test(
        '2. pl_player/controller.dart bounds _triggerSourceRefresh() to max 3 attempts with exponential backoff and invokes onRefreshSource',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          expect(src, contains('Future<void>? Function()? onRefreshSource;'));
          expect(src, contains('static const int _maxSourceRefreshAttempts = 3;'));
          final refreshBlock = _extractBlock(
            src,
            'Future<void>? _triggerSourceRefresh() {',
            'Future<void> _initializePlayer() async {',
          );
          expect(
            refreshBlock,
            contains('if (_inSourceRefresh || _sourceRefreshAttempts >= _maxSourceRefreshAttempts)'),
          );
          expect(
            refreshBlock,
            contains('final backoffMs = 1000 << _sourceRefreshAttempts;'),
          );
          expect(refreshBlock, contains('final refreshFn = onRefreshSource;'));
          expect(refreshBlock, contains('if (refreshFn != null) {'));
          expect(refreshBlock, contains('final token = ++_sourceRefreshToken;'));
          expect(refreshBlock, contains('_inSourceRefresh = true;'));
          expect(refreshBlock, contains('return refreshPlayer();'));
        },
      );

      test(
        '3. pl_player/controller.dart guards play()/pause() with _sourceGen and pauses active/OHOS player on granted == false',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          final playBlock = _extractBlock(
            src,
            'Future<void> play({bool repeat = false, bool hideControls = true}) async {',
            'Future<void> pause({bool notify = true, bool isInterrupt = false}) async {',
          );
          expect(playBlock, contains('final gen = _sourceGen;'));
          expect(playBlock, contains('if (_playerCount == 0 || gen != _sourceGen) return;'));
          expect(playBlock, contains('if (PlatformUtils.isMobile && granted == false) {'));
          expect(
            playBlock,
            contains(
              'if (skipRedundantPlay ||\n'
              '          (_videoPlayerController?.state.playing ?? false)) {\n'
              '        await _videoPlayerController?.pause();\n'
              '      }',
            ),
          );
          expect(playBlock, contains('playerStatus = playerStatusRx.value = .paused;'));

          final pauseBlock = _extractBlock(
            src,
            'Future<void> pause({bool notify = true, bool isInterrupt = false}) async {',
            'bool tripling = false;',
          );
          expect(pauseBlock, contains('final gen = _sourceGen;'));
          expect(pauseBlock, contains('if (gen != _sourceGen) return;'));
        },
      );

      test(
        '4. pl_player/controller.dart invokes onReapplySubtitles after refreshPlayer() and failoverAndRefresh()',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          expect(src, contains('VoidCallback? onReapplySubtitles;'));

          final refreshBlock = _extractBlock(
            src,
            'Future<void>? refreshPlayer() {',
            'Future<void>? _triggerSourceRefresh() {',
          );
          expect(refreshBlock, contains('final gen = _sourceGen;'));
          expect(refreshBlock, contains('onReapplySubtitles?.call();'));

          final failoverBlock = _extractBlock(
            src,
            'final refreshFuture = BiliStreamEngine.failoverAndRefresh(',
            "else if (event.startsWith('Could not open codec'))",
          );
          expect(failoverBlock, contains('if (!delegatedToFallback &&'));
          expect(failoverBlock, contains('gen == _sourceGen &&'));
          expect(failoverBlock, contains('onReapplySubtitles?.call();'));
        },
      );

      test(
        '5. pl_player/controller.dart defers orientation reset during PiP via _pendingOrientationResetAfterPip and flushPendingOrientationResetAfterPip()',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          expect(src, contains('bool _pendingOrientationResetAfterPip = false;'));

          final flushBlock = _extractBlock(
            src,
            'void flushPendingOrientationResetAfterPip() {',
            'Future<void> triggerFullScreen({',
          );
          expect(
            flushBlock,
            contains('if (!_pendingOrientationResetAfterPip || isPipMode) return;'),
          );
          expect(flushBlock, contains('_pendingOrientationResetAfterPip = false;'));
          expect(flushBlock, contains('resetScreenRotation(force: true);'));

          final fsBlock = _extractBlock(
            src,
            'Future<void> triggerFullScreen({',
            'void addPositionListener(',
          );
          expect(
            fsBlock,
            contains(
              'if (isPipMode) {\n'
              '            _pendingOrientationResetAfterPip = true;',
            ),
          );
        },
      );

      test(
        '6. pl_player/controller.dart computes enableHeart dynamically, tracks _heartSeekDirty with .abs() >= 2, and has zero background vid=no',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
          expect(
            src,
            contains(
              'bool get enableHeart =>\n'
              '      !isLive && !isFileSource && Accounts.heartbeat.isLogin && !Pref.historyPause;',
            ),
          );
          expect(src, contains('bool _heartSeekDirty = false;'));

          final seekBlock = _extractBlock(
            src,
            'Future<void> seekTo(Duration position, {bool precise = true}) async {',
            'void _syncDanmakuSpeed(',
          );
          expect(seekBlock, contains('_heartSeekDirty = true;'));

          final hbBlock = _extractBlock(
            src,
            'Future<void>? makeHeartBeat(',
            'void setPlayRepeat(',
          );
          expect(
            hbBlock,
            contains('if (_heartSeekDirty || (progress - _heartDuration).abs() >= 2) {'),
          );
          expect(hbBlock, contains('_heartSeekDirty = false;'));

          // Zero background vid=no (only explicit onlyPlayAudio sets vid=no).
          expect(src, isNot(contains('onlyPlayAudio.value || isBackgroundAudioOnly')));
          expect(src, isNot(contains("isBackgroundAudioOnly ? 'no'")));
        },
      );

      test(
        '7. mpv_session.h/.cpp & BiliPlayerPlugin.ets surface HTTP 403/410 via Event.request, pause on audio-error, and simplify tryAdoptPreloader',
        () {
          final hSrc = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.h');
          expect(hSrc, contains('int lastHttpStatus = 0;'));
          expect(hSrc, contains('double request = -1;'));

          final cppSrc = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
          expect(cppSrc, contains('void EmitFatalAudioError(Session &s)'));
          expect(
            cppSrc,
            contains('if (failure.status == 403 || failure.status == 410)'),
          );
          expect(cppSrc, contains('s.lastHttpStatus = failure.status;'));
          expect(
            cppSrc,
            contains('PushEvent(s, {"audio-error", httpStatus > 0 ? static_cast<double>(httpStatus) : -1, -1, MPV_ERROR_LOADING_FAILED});'),
          );
          expect(
            cppSrc,
            contains('PushEvent(s, {"error", httpStatus > 0 ? static_cast<double>(httpStatus) : -1, -1, end->error});'),
          );

          final etsSrc = _readRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
          );
          final errBlock = _extractBlock(
            etsSrc,
            "} else if (ev.kind === 'audio-error' || ev.kind === 'error') {",
            'if (this.handleMpvError(session, ev.errorCode, msg)) {',
          );
          expect(errBlock, contains('bilimpv.pause(handle);'));
          expect(errBlock, contains('(ev.request === 403 || ev.request === 410)'));
          expect(
            errBlock,
            contains("baseMsg + ' (HTTP ' + String(httpStatus) + ')'"),
          );

          final adoptBlock = _extractBlock(
            etsSrc,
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
              '    }',
            ),
          );
        },
      );

      testWidgets(
        '8. sliver_wrap.dart guards isFinite before ~/ rowHeight, collects trailing garbage on partial shrink, and calls setDidUnderflow(true)',
        (WidgetTester tester) async {
          final src = _readRepoFile('lib/common/widgets/sliver_wrap.dart');
          final layoutBlock = _extractBlock(
            src,
            'void performLayout() {',
            'void dispose() {',
          );
          expect(
            layoutBlock,
            contains('} else if (lastChild != null &&\n        indexOf(lastChild!) >= childManager.childCount) {'),
          );
          expect(
            layoutBlock,
            contains('calculateTrailingGarbage(lastIndex: childManager.childCount - 1)'),
          );
          expect(layoutBlock, contains('firstCacheOffset.isFinite'));
          expect(layoutBlock, contains('lastCacheOffset.isFinite'));
          expect(layoutBlock, contains('..setDidUnderflow(true)'));

          // Behavioral check: shrink childCount 6 -> 2 -> 0 cleanly without crash.
          final countNotifier = ValueNotifier<int>(6);
          addTearDown(countNotifier.dispose);

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ValueListenableBuilder<int>(
                  valueListenable: countNotifier,
                  builder: (_, count, _) => CustomScrollView(
                    slivers: [
                      SliverFixedWrap(
                        mainAxisExtent: 32,
                        spacing: 8,
                        runSpacing: 8,
                        delegate: SliverChildBuilderDelegate(
                          (_, i) => SizedBox(width: 90, child: Text('Tag $i')),
                          childCount: count,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          expect(find.text('Tag 5'), findsOneWidget);

          countNotifier.value = 2;
          await tester.pump();
          expect(find.text('Tag 1'), findsOneWidget);
          expect(find.text('Tag 5'), findsNothing);

          countNotifier.value = 0;
          await tester.pump();
          expect(find.text('Tag 0'), findsNothing);
        },
      );

      test(
        '9. reply_search_item/child/controller.dart tracks _seenCursors with next==0 -> page+1 and fav_search/controller.dart reuses submittedKeyword',
        () {
          final replySrc = _readRepoFile(
            'lib/pages/video/reply_search_item/child/controller.dart',
          );
          expect(replySrc, contains('final Set<int> _seenCursors = {1};'));
          final getDataBlock = _extractBlock(
            replySrc,
            'List<SearchItem>? getDataList(SearchItemReply response) {',
            'Future<LoadingState<SearchItemReply>> customGetData()',
          );
          expect(getDataBlock, contains('} else if (next == 0) {'));
          expect(getDataBlock, contains('_nextCursor = page + 1;'));
          expect(getDataBlock, contains('_seenCursors.add(_nextCursor);'));
          expect(
            getDataBlock,
            contains('} else if (next == _nextCursor || !_seenCursors.add(next)) {'),
          );

          final favSrc = _readRepoFile('lib/pages/fav_search/controller.dart');
          expect(favSrc, contains('keyword: submittedKeyword,'));
          expect(favSrc, isNot(contains('_submittedKeyword')));
        },
      );
    },
  );

  // =========================================================================
  // Wave BD2: Video/Live Transitions, OHOS 4K HEVC, Subtitles, Progress & Live WS Recovery (9 tests)
  // =========================================================================
  group(
    'Wave BD2: Video/Live Transitions, OHOS 4K HEVC, Subtitles, Progress & Live WS Recovery (9 tests)',
    () {
      test(
        '10. video/controller.dart binds onRefreshSource & onReapplySubtitles in playerInit() and clears them in onClose()',
        () {
          final src = _readRepoFile('lib/pages/video/controller.dart');
          final initBlock = _extractBlock(
            src,
            'Future<void> playerInit({',
            'bool isQuerying = false;',
          );
          expect(initBlock, contains('..onRefreshSource = _onRefreshSource'));
          expect(initBlock, contains('..onReapplySubtitles = _onReapplySubtitles'));

          final closeBlock = _extractBlock(
            src,
            'void onClose() {',
            'void onReset({bool isStein = false}) {',
          );
          expect(
            closeBlock,
            contains(
              'if (plPlayerController.onRefreshSource == _onRefreshSource) {\n'
              '      plPlayerController.onRefreshSource = null;\n'
              '    }',
            ),
          );
          expect(
            closeBlock,
            contains(
              'if (plPlayerController.onReapplySubtitles == _onReapplySubtitles) {\n'
              '      plPlayerController.onReapplySubtitles = null;\n'
              '    }',
            ),
          );
        },
      );

      test(
        '11. video/controller.dart guards playerInit() with _playerInitGen + reqCid and tracks _desiredSubtitleIndex',
        () {
          final src = _readRepoFile('lib/pages/video/controller.dart');
          expect(src, contains('int _playerInitGen = 0;'));
          expect(src, contains('int _desiredSubtitleIndex = 0;'));

          final initBlock = _extractBlock(
            src,
            'Future<void> playerInit({',
            'bool isQuerying = false;',
          );
          expect(initBlock, contains('final initGen = ++_playerInitGen;'));
          expect(initBlock, contains('final reqCid = cid.value;'));
          expect(
            initBlock,
            contains('if (isClosed || initGen != _playerInitGen || cid.value != reqCid)'),
          );
          expect(initBlock, contains('setSubtitle(_desiredSubtitleIndex);'));

          final subBlock = _extractBlock(
            src,
            'Future<void> setSubtitle(int index) async {',
            'Future<void> _setSub(',
          );
          expect(subBlock, contains('_desiredSubtitleIndex = 0;'));
          expect(subBlock, contains('_desiredSubtitleIndex = index;'));
        },
      );

      test(
        '12. video/controller.dart updatePlayer() preserves playedTime during processing & pause state, and _queryVideoUrl(fromReset: true) keeps active playback on error',
        () {
          final src = _readRepoFile('lib/pages/video/controller.dart');
          final updateBlock = _extractBlock(
            src,
            'void updatePlayer() {',
            'Future<void>? initPlayerIfNeeded(',
          );
          expect(
            updateBlock,
            contains('final wasPlaying = plPlayerController.playerStatus.isPlaying;'),
          );
          expect(
            updateBlock,
            contains('if (!plPlayerController.processing && pos != null && pos > Duration.zero)'),
          );
          expect(updateBlock, contains('playerInit(autoplay: wasPlaying);'));

          final queryBlock = _extractBlock(
            src,
            'Future<void> _queryVideoUrl(',
            'late final List<PostSegmentModel> postList',
          );
          expect(
            RegExp(r'final hasActivePlayer =\s*fromReset &&\s*videoState\.value &&\s*plPlayerController\.videoPlayerController != null;')
                .allMatches(queryBlock)
                .length,
            greaterThanOrEqualTo(2),
          );
          expect(queryBlock, contains('if (!hasActivePlayer) {'));
        },
      );

      test(
        '13. video/controller.dart resolves OHOS codecs in findVideoByQa(), checks isGrpcStreamUrl in toAudioPage(), and calls cacheLocalProgress() before cid.close()',
        () {
          final src = _readRepoFile('lib/pages/video/controller.dart');

          final findBlock = _extractBlock(
            src,
            'VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {',
            'void updatePlayer() {',
          );
          expect(findBlock, contains('OhosCodecCapability.resolvePreferredCodecs('));

          final toAudioBlock = _extractBlock(
            src,
            'void toAudioPage() {',
            'Future<void> onDownload(',
          );
          expect(
            toAudioBlock,
            contains('grpc: audioUrl != null && BiliStreamEngine.isGrpcStreamUrl(audioUrl),'),
          );

          final closeBlock = _extractBlock(
            src,
            'void onClose() {',
            'void onReset({bool isStein = false}) {',
          );
          final cacheIdx = closeBlock.indexOf('cacheLocalProgress();');
          final cidCloseIdx = closeBlock.indexOf('cid.close();');
          expect(cacheIdx, isNonNegative);
          expect(cidCloseIdx, greaterThan(cacheIdx));
        },
      );

      test(
        '14. video/view.dart flushes progress & heartbeat on pause/didPushNext, exits fullscreen on didPushNext(), and calls flushPendingOrientationResetAfterPip() on resume',
        () {
          final src = _readRepoFile('lib/pages/video/view.dart');

          final lifecycleBlock = _extractBlock(
            src,
            'void didChangeAppLifecycleState(AppLifecycleState state) {',
            'void _setPlayCallBack() {',
          );
          expect(lifecycleBlock, contains('videoDetailController.cacheLocalProgress();'));
          expect(
            lifecycleBlock,
            contains('ctr.makeHeartBeat(ctr.position.value, type: .status, isManual: true);'),
          );
          expect(lifecycleBlock, contains('ctr.flushPendingOrientationResetAfterPip();'));

          final listenerBlock = _extractBlock(
            src,
            'Future<void> playerListener(PlayerStatus status) async {',
            'PlPlayerController _attachPlayerController()',
          );
          expect(
            listenerBlock,
            contains(
              'if (status.isPaused) {\n'
              '      videoDetailController.cacheLocalProgress();',
            ),
          );
          expect(listenerBlock, contains('plPlayerController?.makeHeartBeat('));

          final pushNextBlock = _extractBlock(
            src,
            'void didPushNext() {',
            'void didPopNext() {',
          );
          expect(pushNextBlock, contains('..exitFullScreenForRoutePush()'));
          expect(pushNextBlock, contains('..cacheLocalProgress()'));
          expect(pushNextBlock, contains('videoDetailController.makeHeartBeat();'));
        },
      );

      test(
        '15. video/widgets/header_control.dart always renders "听视频" when onlyPlayAudio.value == true and preserves pause state on toggle off',
        () {
          final src = _readRepoFile('lib/pages/video/widgets/header_control.dart');
          final audioToggleBlock = _extractBlock(
            src,
            'if (plPlayerController.onlyPlayAudio.value ||',
            'text: " 后台播放 ",',
          );
          expect(audioToggleBlock, contains('text: " 听视频 ",'));
          expect(
            audioToggleBlock,
            contains('final wasPlaying =\n                                    plPlayerController.playerStatus.isPlaying;'),
          );
          expect(
            audioToggleBlock,
            contains('autoplay: wasPlaying,'),
          );
        },
      );

      test(
        '16. live_room/{controller,dm_stream,view}.dart wire onRefreshSource = queryLiveUrl, Connectivity reconnect, and didPushNext() fullscreen exit',
        () {
          final ctrlSrc = _readRepoFile('lib/pages/live_room/controller.dart');
          expect(
            ctrlSrc,
            contains('Future<void> _refreshLiveUrl() => queryLiveUrl(silent: true);'),
          );
          expect(ctrlSrc, contains('plPlayerController.onRefreshSource = _refreshLiveUrl;'));

          final dmStreamSrc = _readRepoFile(
            'lib/pages/live_room/controller_mixin/dm_stream.dart',
          );
          expect(
            dmStreamSrc,
            contains('_connectivitySub = Connectivity().onConnectivityChanged.listen('),
          );
          expect(
            dmStreamSrc,
            contains('if (results.any((r) => r != ConnectivityResult.none))'),
          );
          expect(dmStreamSrc, contains('startLiveMsgStream();'));

          final viewSrc = _readRepoFile('lib/pages/live_room/view.dart');
          final pushNextBlock = _extractBlock(
            viewSrc,
            'void didPushNext() {',
            'void playerListener(',
          );
          expect(pushNextBlock, contains('plPlayerController.exitFullScreenForRoutePush();'));
        },
      );

      test(
        '17. live_room/widgets/chat_panel.dart _resolveEmotePattern uses descending length with lexicographic tie-breaker',
        () {
          final src = _readRepoFile('lib/pages/live_room/widgets/chat_panel.dart');
          final emoteBlock = _extractBlock(
            src,
            'static RegExp? _resolveEmotePattern(Iterable<String> keys) {',
            '@override\n  State<_DanmakuChatItem>',
          );
          expect(
            emoteBlock,
            contains(
              'sortedKeys.sort((a, b) {\n'
              '        final cmp = b.length.compareTo(a.length);\n'
              '        return cmp != 0 ? cmp : a.compareTo(b);\n'
              '      });',
            ),
          );

          // Behavioral check: permutation-invariant cache key order for equal-length emotes.
          List<String> sortKeys(Iterable<String> keys) {
            final sorted = keys.where((k) => k.isNotEmpty).toList()
              ..sort((a, b) {
                final cmp = b.length.compareTo(a.length);
                return cmp != 0 ? cmp : a.compareTo(b);
              });
            return sorted;
          }

          final orderA = sortKeys(['[bbb]', '[aaa]', '[long_emote]']).join('|');
          final orderB = sortKeys(['[aaa]', '[long_emote]', '[bbb]']).join('|');
          expect(orderA, '[long_emote]|[aaa]|[bbb]');
          expect(orderB, orderA);
        },
      );

      test(
        '18. ugc/controller.dart & pgc/controller.dart pause(isInterrupt: true), guard currIndex == -1 & 1-item listCycle, compute coin delta, and clear hasDislike',
        () {
          final ugcSrc = _readRepoFile(
            'lib/pages/video/introduction/ugc/controller.dart',
          );
          expect(ugcSrc, contains('..plPlayerController.pause(isInterrupt: true)'));
          expect(ugcSrc, contains('if (currIndex == -1) return false;'));
          expect(
            ugcSrc,
            contains('} else if (playRepeat == PlayRepeat.listCycle) {\n      videoDetailCtr.plPlayerController.play(repeat: true);'),
          );
          expect(ugcSrc, contains('bool _isTripling = false;'));
          expect(ugcSrc, contains('bool _isLiking = false;'));
          expect(ugcSrc, contains('bool _isDisliking = false;'));
          expect(ugcSrc, contains('final maxCoins = isHasCopyright(copyright) ? 2 : 1;'));
          expect(ugcSrc, contains('final delta = (maxCoins - coinNum.value).clamp(0, maxCoins).toInt();'));
          expect(ugcSrc, contains('hasDislike.value = false;'));

          final pgcSrc = _readRepoFile(
            'lib/pages/video/introduction/pgc/controller.dart',
          );
          expect(pgcSrc, contains('..plPlayerController.pause(isInterrupt: true)'));
          expect(pgcSrc, contains('if (currIndex == -1) return false;'));
          expect(
            pgcSrc,
            contains('} else if (playRepeat == PlayRepeat.listCycle) {\n      videoDetailCtr.plPlayerController.play(repeat: true);'),
          );
          expect(pgcSrc, contains('bool _isLiking = false;'));
          expect(pgcSrc, contains('bool _isTripling = false;'));
          expect(pgcSrc, contains('final maxCoins = isHasCopyright(copyright) ? 2 : 1;'));
          expect(pgcSrc, contains('final delta = (maxCoins - coinNum.value).clamp(0, maxCoins).toInt();'));
        },
      );
    },
  );

  // =========================================================================
  // Wave BD3: Audio/Podcast Mode (6 tests)
  // =========================================================================
  group('Wave BD3: Audio/Podcast Mode (6 tests)', () {
    test(
      '19. audio/base_controller.dart attaches bounded stream.error listener (max 3 attempts) -> onPlaybackError and sets non-OHOS stream-lavf-o + network-timeout',
      () {
        final src = _readRepoFile('lib/pages/audio/base_controller.dart');
        expect(src, contains('static const int _maxErrorRecoveryAttempts = 3;'));
        expect(src, contains('Future<bool> onPlaybackError(String error) async => false;'));

        final initBlock = _extractBlock(
          src,
          'Future<void> _initPlayer() async {',
          'bool playPrev();',
        );
        expect(
          initBlock,
          contains("if (!PlatformUtils.isOhos && !isFileSource) ...const {"),
        );
        expect(
          initBlock,
          contains("'stream-lavf-o':\n                'reconnect=1,reconnect_streamed=1,reconnect_delay_max=3',"),
        );
        expect(initBlock, contains("'network-timeout': '10',"));
        expect(initBlock, contains('stream.error.listen((String error) {'));
        expect(
          initBlock,
          contains('if (_errorRecoveryAttempts >= _maxErrorRecoveryAttempts) return;'),
        );
        expect(initBlock, contains('onPlaybackError(error)'));
      },
    );

    test(
      '20. audio/base_controller.dart updates playedTime inside if (completed), replays via _replayCurrent() seek(Duration.zero), and preserves audio focus in onClose() when video is playing',
      () {
        final src = _readRepoFile('lib/pages/audio/base_controller.dart');

        final replayBlock = _extractBlock(
          src,
          'Future<void> _replayCurrent() async {',
          'Future<void> onOpenMedia(',
        );
        expect(replayBlock, contains('await player?.seek(Duration.zero);'));
        expect(replayBlock, contains('await onPlay();'));

        final completedBlock = _extractBlock(
          src,
          'stream.completed.listen((completed) {',
          'bool playPrev();',
        );
        expect(
          completedBlock,
          contains(
            'if (completed) {\n'
            '          videoDetailController?.playedTime = player!.state.duration;',
          ),
        );
        expect(completedBlock, contains('unawaited(_replayCurrent());'));

        final closeBlock = _extractBlock(
          src,
          'void onClose() {',
          'super.onClose();\n  }',
        );
        expect(
          closeBlock,
          contains(
            'if (pl?.playerStatus.isPlaying != true &&\n'
            '        !(pl?.isStartingPlayback ?? false)) {\n'
            '      audioSessionHandler?.setActive(false);\n'
            '    }',
          ),
        );
      },
    );

    test(
      '21. audio/online_controller.dart attaches OHOS bili-video-backups and recovers onPlaybackError via CDN host failure + re-sign',
      () {
        final src = _readRepoFile('lib/pages/audio/online_controller.dart');

        final backupBlock = _extractBlock(
          src,
          'Map<String, String>? _buildOhosBackupExtras(',
          '(String url, List<String> allUrls)? _extractPlayUrl(',
        );
        expect(backupBlock, contains("return {'bili-video-backups': backups.join('\\n')};"));
        expect(backupBlock, contains("return {'bili-video-backups': fallback.join('\\n')};"));

        final errBlock = _extractBlock(
          src,
          'Future<bool> onPlaybackError(String error) {',
          'Future<void> actionLikeVideo()',
        );
        expect(
          errBlock,
          contains('CdnAccelerator.instance.recordHostFailure(failedUrl);'),
        );
        expect(errBlock, contains('return _queryPlayUrl(isRecovery: true);'));
      },
    );

    test(
      '22. audio/online_controller.dart guards stale playlist responses via _playlistSeq and defers state commit in playIndex() onSuccess',
      () {
        final src = _readRepoFile('lib/pages/audio/online_controller.dart');
        expect(src, contains('int _playlistSeq = 0;'));

        final listBlock = _extractBlock(
          src,
          'Future<void> _queryPlayList({',
          'void _querySponsorBlock()',
        );
        expect(listBlock, contains('initSeq = ++_playlistSeq;'));
        expect(listBlock, contains('if (isClosed || initSeq != _playlistSeq) return;'));

        final playIdxBlock = _extractBlock(
          src,
          'void playIndex(int index, {List<Int64>? subId}) {',
          '(Object, int) get getFavRidType',
        );
        expect(playIdxBlock, contains('onSuccess: () {'));
        expect(playIdxBlock, contains('this.index = resolvedIdx ?? index;'));
        expect(playIdxBlock, contains('oid = nextOid;'));
        expect(playIdxBlock, contains('updateCurrItem(audioItem);'));
      },
    );

    test(
      '23. audio/online_controller.dart traverses multi-part item.parts backwards in playPrev()',
      () {
        final src = _readRepoFile('lib/pages/audio/online_controller.dart');
        final prevBlock = _extractBlock(
          src,
          'bool playPrev() {',
          'bool playNext() {',
        );
        expect(prevBlock, contains('final parts = item.parts;'));
        expect(prevBlock, contains('if (parts.length > 1) {'));
        expect(
          prevBlock,
          contains('final prevIndex = parts.indexWhere((e) => e.subId == currentSubId) - 1;'),
        );
        expect(prevBlock, contains('if (prevIndex >= 0) {'));
        expect(prevBlock, contains('final prevPart = parts[prevIndex];'));
      },
    );

    test(
      '24. audio/offline_controller.dart bounds-checks playIndex + guards SponsorBlock and audio/view.dart wraps scaffold in PopScope pausing on pop',
      () {
        final offlineSrc = _readRepoFile('lib/pages/audio/offline_controller.dart');
        final playIdxBlock = _extractBlock(
          offlineSrc,
          'void playIndex(int index) {',
          'void _initLocalSkipIfNeeded(',
        );
        expect(
          playIdxBlock,
          contains('if (playlist == null || index < 0 || index >= playlist!.length) return;'),
        );
        expect(
          playIdxBlock,
          contains('if (!isClosed && this.index == index && audioItem.rawValue == entry)'),
        );

        final viewSrc = _readRepoFile('lib/pages/audio/view.dart');
        final buildBlock = _extractBlock(
          viewSrc,
          'Widget build(BuildContext context) {',
          'Widget _buildAppBar() {',
        );
        expect(buildBlock, contains('return PopScope('));
        expect(
          buildBlock,
          contains(
            'onPopInvokedWithResult: (didPop, _) {\n'
            '        if (didPop) {\n'
            '          _controller.onPause(isInterrupt: true);\n'
            '        }\n'
            '      },',
          ),
        );
      },
    );
  });

  // =========================================================================
  // Wave BD4: P0 Hive Recovery, Export Set<int>, Accounts & ConfigArchive (7 tests)
  // =========================================================================
  group(
    'Wave BD4: P0 Hive Recovery, Export Set<int>, Accounts & ConfigArchive (7 tests)',
    () {
      test(
        '25. [Behavioral] GStorage.openBoxWithRecovery recovers corrupted Hive box on disk, creates .corrupt backup, and honors deleteOnCorrupt: false',
        () async {
          const boxName = 'bd_corrupt_recovery_test';
          final hiveDir = path.join(tempDir.path, 'hive');

          // Seed a 2-entry box on disk; fail on initial load via keyComparator
          // throwing HiveError to deterministically exercise openBoxWithRecovery.
          final seedBox = await Hive.openBox<dynamic>(boxName);
          await seedBox.put('corrupt_a', 1);
          await seedBox.put('corrupt_b', 2);
          await seedBox.close();

          int corruptComparator(dynamic k1, dynamic k2) {
            if (k1 == 'corrupt_a' || k2 == 'corrupt_a') {
              throw HiveError('Corrupted frame on disk');
            }
            return k1.toString().compareTo(k2.toString());
          }

          await expectLater(
            GStorage.openBoxWithRecovery<dynamic>(
              boxName,
              keyComparator: corruptComparator,
              deleteOnCorrupt: false,
            ),
            throwsA(isA<HiveError>()),
          );

          final recovered = await GStorage.openBoxWithRecovery<dynamic>(
            boxName,
            keyComparator: corruptComparator,
            backupCorrupt: true,
          );
          addTearDown(() async {
            if (recovered.isOpen) {
              await recovered.close();
            }
          });

          expect(recovered.isOpen, isTrue);
          expect(recovered.isEmpty, isTrue);
          await recovered.put('recoveredKey', 123);
          expect(recovered.get('recoveredKey'), 123);

          final backupFile = File(path.join(hiveDir, '$boxName.hive.corrupt'));
          expect(backupFile.existsSync(), isTrue);
        },
      );

      test(
        '26. [Behavioral] GStorage.exportAllSettings encodes Set<int> cleanly as JSON List without JsonUnsupportedObjectError',
        () async {
          await GStorage.ensureVideoBox();
          await GStorage.setting.clear();
          await GStorage.video.clear();

          final blockTypes = <int>{1, 4, 5};
          await GStorage.setting.put(SettingBoxKey.danmakuBlockType, blockTypes);

          final exportedJson = GStorage.exportAllSettings();
          final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
          final settingMap = decoded[GStorage.setting.name] as Map<String, dynamic>;
          expect(settingMap[SettingBoxKey.danmakuBlockType], equals(<int>[1, 4, 5]));
        },
      );

      test(
        '27. [Behavioral] GStorage.importAllJsonSettings rolls back both setting & video boxes atomically on write failure, and ensureReplyBox(force: true) opens even when saveReply is false',
        () async {
          await GStorage.ensureVideoBox();
          await GStorage.setting.clear();
          await GStorage.video.clear();

          await GStorage.setting.put('sentinelSetting', 'original_setting');
          await GStorage.video.put('sentinelVideo', 'original_video');

          await expectLater(
            GStorage.importAllJsonSettings(<String, dynamic>{
              GStorage.setting.name: <String, dynamic>{
                'sentinelSetting': 'mutated_setting',
              },
              GStorage.video.name: <String, dynamic>{
                'badObject': const _UnserializableHiveDummy(),
              },
            }),
            throwsA(anything),
          );

          expect(GStorage.setting.get('sentinelSetting'), 'original_setting');
          expect(GStorage.video.get('sentinelVideo'), 'original_video');

          // ensureReplyBox respects saveReply unless force: true is passed.
          await GStorage.setting.put(SettingBoxKey.saveReply, false);
          expect(Pref.saveReply, isFalse);
          expect(await GStorage.ensureReplyBox(), isNull);

          final replyBox = await GStorage.ensureReplyBox(force: true);
          expect(replyBox, isNotNull);
          expect(replyBox!.isOpen, isTrue);
        },
      );

      test(
        '28. accounts.dart uses GStorage.openBoxWithRecovery in Accounts.init() and keys importJsonAccount() by imported.mid.toString() skipping mid <= 0',
        () {
          final src = _readRepoFile('lib/utils/accounts.dart');
          final initBlock = _extractBlock(
            src,
            'static Future<void> init() async {',
            'static Future<void> refresh(',
          );
          expect(
            initBlock,
            contains("account = await GStorage.openBoxWithRecovery<LoginAccount>("),
          );
          expect(initBlock, contains('backupCorrupt: true,'));

          final importBlock = _extractBlock(
            src,
            'static Future<void> importJsonAccount(Map<String, dynamic> json) async {',
            'await Accounts.account.putAll(res);',
          );
          expect(
            importBlock,
            contains("if (value is! Map || value['cookies'] is! Map) continue;"),
          );
          expect(importBlock, contains('if (imported.mid <= 0) continue;'));
          expect(importBlock, contains('final key = imported.mid.toString();'));
          expect(importBlock, contains('res[key] = imported;'));
        },
      );

      test(
        '29. [Behavioral] BiliCookieJar.fromJson safely handles null, non-Map, empty keys, non-String values, and nested maps without throwing',
        () {
          final fromNull = BiliCookieJar.fromJson(null);
          expect(fromNull.toJson(), isEmpty);

          final fromString = BiliCookieJar.fromJson('corrupt_payload');
          expect(fromString.toJson(), isEmpty);

          final fromMixed = BiliCookieJar.fromJson(<Object?, Object?>{
            '': 'ignored_empty_key',
            123: 'ignored_int_key',
            'DedeUserID': 424242,
            'boolCookie': true,
            'bili_jct': 'csrf_valid',
            'nested': <String, Object>{'bad': 1},
            'listVal': <int>[1, 2],
          });
          final exported = fromMixed.toJson();
          expect(exported['DedeUserID'], '424242');
          expect(exported['boolCookie'], 'true');
          expect(exported['bili_jct'], 'csrf_valid');
          expect(exported.containsKey(''), isFalse);
          expect(exported.containsKey('nested'), isFalse);
          expect(exported.containsKey('listVal'), isFalse);
        },
      );

      test(
        '30. config_archive.dart calls ensureReplyBox(force: true) on export & import with snapshot clear + rollback',
        () {
          final src = _readRepoFile('lib/utils/config_archive.dart');

          final exportBlock = _extractBlock(
            src,
            'static Future<_ExportArchivePayload> _buildExportPayload() async {',
            'static Future<Uint8List> exportBytes()',
          );
          expect(exportBlock, contains('GStorage.ensureReplyBox(force: true),'));

          final importReplyBlock = _extractBlock(
            src,
            'static Future<void> _importReply(List<dynamic> list) async {',
            'static Future<void> _importSearch(',
          );
          expect(
            importReplyBlock,
            contains('final box = await GStorage.ensureReplyBox(force: true);'),
          );
          expect(
            importReplyBlock,
            contains('final snapshot = Map<dynamic, Uint8List>.of(box.toMap());'),
          );
          expect(importReplyBlock, contains('await box.clear();'));
          expect(importReplyBlock, contains('await box.putAll(snapshot);'));
          expect(importReplyBlock, contains('rethrow;'));
        },
      );

      test(
        '31. [Behavioral] ohos_plugins/file_picker FilePicker.saveFile() rethrows PlatformException on host failure instead of returning null cancel',
        () async {
          const hostChannel = MethodChannel('com.piliplus.harmony/media_export');
          addTearDown(() {
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(hostChannel, null);
          });

          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(hostChannel, (MethodCall call) async {
                if (call.method == 'saveBytesWithPicker') {
                  throw PlatformException(
                    code: 'SAVE_FAILED',
                    message: 'Disk full',
                  );
                }
                return null;
              });

          await expectLater(
            FilePicker.saveFile(
              fileName: 'config.zip',
              bytes: Uint8List.fromList(<int>[1, 2, 3]),
            ),
            throwsA(
              isA<PlatformException>().having(
                (e) => e.code,
                'code',
                'SAVE_FAILED',
              ),
            ),
          );

          // Genuine user cancel still returns null.
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(hostChannel, (_) async => null);
          final cancelled = await FilePicker.saveFile(
            fileName: 'config.zip',
            bytes: Uint8List.fromList(<int>[1, 2, 3]),
          );
          expect(cancelled, isNull);
        },
      );
    },
  );

  // =========================================================================
  // Wave BD5: Download Safety, DASH Audio Size & WebDAV (6 tests)
  // =========================================================================
  group('Wave BD5: Download Safety, DASH Audio Size & WebDAV (6 tests)', () {
    test(
      '32. download_service.dart deleteDownload() deletes entryDirPath FIRST then removes pageDirPath ONLY if !lengthGte(1)',
      () {
        final src = _readRepoFile('lib/services/download/download_service.dart');
        final deleteBlock = _extractBlock(
          src,
          'Future<void> deleteDownload({',
          'Future<void> deletePage({',
        );
        final entryDelIdx = deleteBlock.indexOf('await entryDir.tryDel(recursive: true);');
        final pageDelIdx = deleteBlock.indexOf(
          'if (await downloadDir.exists() && !await downloadDir.lengthGte(1)) {\n'
          '      await downloadDir.tryDel();',
        );
        expect(entryDelIdx, isNonNegative);
        expect(pageDelIdx, greaterThan(entryDelIdx));
      },
    );

    test(
      '33. download_service.dart guards stale initDownloadList() scans with _initGen and calls flagNotifier.refresh() in finally',
      () {
        final src = _readRepoFile('lib/services/download/download_service.dart');
        expect(src, contains('int _initGen = 0;'));
        final readBlock = _extractBlock(
          src,
          'Future<void> _readDownloadList(int gen) async {',
          'Future<void> _readDownloadDirectory(',
        );
        expect(readBlock, contains('if (gen != _initGen) {'));
        expect(readBlock, contains('if (gen == _initGen) {'));
        expect(readBlock, contains('flagNotifier.refresh();'));
      },
    );

    test(
      '34. download_service.dart _atomicWriteString defaults createParent = false, guards with entryDirPath, and deletes .tmp on error',
      () {
        final src = _readRepoFile('lib/services/download/download_service.dart');
        final atomicStrBlock = _extractBlock(
          src,
          'static Future<bool> _atomicWriteString(',
          'static Future<String> _getDownloadPath()',
        );
        expect(atomicStrBlock, contains('bool createParent = false,'));
        expect(atomicStrBlock, contains('String? entryDirPath,'));
        expect(
          atomicStrBlock,
          contains('final guardDir = entryDirPath != null ? Directory(entryDirPath) : null;'),
        );
        expect(atomicStrBlock, contains('if (!createParent) {\n        return false;\n      }'));
        expect(atomicStrBlock, contains('await tmpFile.tryDel();'));
      },
    );

    test(
      '35. download_service.dart wires Type2 DASH onTotalBytes -> _onType2MediaTotalBytes -> _indexJsonLock and preserves expectedTotalBytes',
      () {
        final src = _readRepoFile('lib/services/download/download_service.dart');
        expect(src, contains('final _indexJsonLock = Lock();'));

        final type2Block = _extractBlock(
          src,
          'case Type2 mediaFileInfo:',
          'void _onType2MediaTotalBytes({',
        );
        expect(
          RegExp(r'onTotalBytes:\s*\(totalBytes\)\s*=>\s*_onType2MediaTotalBytes\(')
              .allMatches(type2Block)
              .length,
          2,
        );
        expect(
          type2Block,
          contains('expectedTotalBytes: firstAudio.size > 0 ? firstAudio.size : null,'),
        );

        final totalBlock = _extractBlock(
          src,
          'void _onType2MediaTotalBytes({',
          'Future<void> _updateBiliDownloadEntryJson(',
        );
        expect(totalBlock, contains('mediaFile.size = totalBytes;'));
        expect(totalBlock, contains('_indexJsonLock.synchronized('));
      },
    );

    test(
      '36. [Behavioral] DownloadManager onTotalBytes fires once per distinct total size (deduplicated) across streamed and 416 resume completions',
      () async {
        final dmDir = await Directory.systemTemp.createTemp('bd5_dm_total_');
        addTearDown(() async {
          if (dmDir.existsSync()) {
            await dmDir.delete(recursive: true);
          }
        });

        final filePath = path.join(dmDir.path, 'audio.m4s');
        final reportedTotals = <int>[];
        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody(
              Stream<Uint8List>.fromIterable(<Uint8List>[
                Uint8List.fromList(<int>[1, 2, 3]),
                Uint8List.fromList(<int>[4, 5, 6]),
              ]),
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['6'],
              },
            );
          });

        Object? doneErr = 'unset';
        final dm = DownloadManager(
          url: 'https://example.com/audio.m4s',
          path: filePath,
          onReceiveProgress: null,
          onTotalBytes: reportedTotals.add,
          onDone: ([err]) => doneErr = err,
          client: dio,
        );
        await dm.task;

        expect(dm.status, DownloadStatus.completed);
        expect(doneErr, isNull);
        expect(reportedTotals, equals(<int>[6]));

        // Resume check on already-complete file via 416 also reports total once.
        final reported416 = <int>[];
        final dio416 = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody.fromString(
              '',
              416,
              headers: <String, List<String>>{
                'content-range': <String>['bytes */6'],
              },
            );
          });
        final dm2 = DownloadManager(
          url: 'https://example.com/audio.m4s',
          path: filePath,
          expectedTotalBytes: 6,
          onReceiveProgress: null,
          onTotalBytes: reported416.add,
          onDone: ([_]) {},
          client: dio416,
        );
        await dm2.task;

        expect(dm2.status, DownloadStatus.completed);
        expect(reported416, equals(<int>[6]));
      },
    );

    test(
      '37. webdav.dart preserves working local credentials on empty remote webdavUri and copies remote .bak before overwrite',
      () {
        final src = _readRepoFile('lib/pages/webdav/webdav.dart');

        final backupBlock = _extractBlock(
          src,
          'Future<void> backup() async {',
          'Future<bool> restore() async {',
        );
        final copyIdx = backupBlock.indexOf("await client.copy(path, '\$path.bak', true);");
        final writeIdx = backupBlock.indexOf('await client.write(path, utf8.encode(data));');
        expect(copyIdx, isNonNegative);
        expect(writeIdx, greaterThan(copyIdx));

        final restoreBlock = _extractBlock(
          src,
          'Future<bool> restore() async {',
          'SettingBoxKey.webdavPassword: localWebdavPassword,',
        );
        expect(restoreBlock, contains('final localWebdavUri = Pref.webdavUri;'));
        expect(
          restoreBlock,
          contains(
            'if (Pref.webdavUri.trim().isEmpty &&\n'
            '            localWebdavUri.trim().isNotEmpty) {',
          ),
        );
        expect(restoreBlock, contains('SettingBoxKey.webdavUri: localWebdavUri,'));
      },
    );
  });

  // =========================================================================
  // Wave BD6: Fav/Intro/Later/History Sync & Sort (7 tests)
  // =========================================================================
  group('Wave BD6: Fav/Intro/Later/History Sync & Sort (7 tests)', () {
    test(
      '38. common_intro_controller.dart guards onPayCoin, actionFavVideo, and viewLater with _isPayingCoin, _isFavPending, favTargetKey, and reqBvid',
      () {
        final src = _readRepoFile('lib/pages/common/common_intro_controller.dart');
        expect(src, contains('Object get favTargetKey => (bvid, getFavRidType);'));
        expect(src, contains('bool _isPayingCoin = false;'));
        expect(src, contains('bool _isFavPending = false;'));
        expect(src, contains('bool _isViewLaterPending = false;'));

        final coinBlock = _extractBlock(
          src,
          'Future<void> onPayCoin(int coin, bool coinWithLike) async {',
          'Future<void> queryVideoTags()',
        );
        expect(coinBlock, contains('if (_isPayingCoin) return;'));
        expect(coinBlock, contains('final reqBvid = bvid;'));
        expect(coinBlock, contains('if (bvid != reqBvid) return;'));
        expect(coinBlock, contains('_isPayingCoin = false;'));

        final favBlock = _extractBlock(
          src,
          'Future<void> actionFavVideo({bool isQuick = false}) async {',
          '_isFavPending = false;',
        );
        expect(favBlock, contains('if (_isFavPending) return;'));
        expect(favBlock, contains('final reqTarget = favTargetKey;'));
        expect(favBlock, contains('if (isClosed || favTargetKey != reqTarget) return;'));
        expect(favBlock, contains('if (favTargetKey == reqTarget)'));
      },
    );

    test(
      '39. fav_panel/view.dart guards submit with _isSubmitting and disables close/cancel/submit buttons during submission',
      () {
        final src = _readRepoFile('lib/pages/fav_panel/view.dart');
        expect(src, contains('bool _isSubmitting = false;'));
        expect(src, contains('onPressed: _isSubmitting ? null : Get.back,'));
        expect(
          src,
          contains('onPressed: loadingState is Success && !_isSubmitting'),
        );
        expect(src, contains('if (_isSubmitting) return;'));
        expect(src, contains('setState(() => _isSubmitting = true);'));
        expect(
          src,
          contains(
            '} finally {\n'
            '                          if (mounted) {\n'
            '                            setState(() => _isSubmitting = false);\n'
            '                          }\n'
            '                        }',
          ),
        );
      },
    );

    test(
      '40. fav_sort/view.dart blocks non-canonical order (order != mtime || pageDesc), guards !isClosed, and keys items with ValueKey(id:type)',
      () {
        final src = _readRepoFile('lib/pages/fav_sort/view.dart');
        expect(
          src,
          contains(
            'bool get _isCanonicalOrder =>\n'
            '      _favDetailController.order.value == FavOrderType.mtime &&\n'
            '      !_favDetailController.pageDesc;',
          ),
        );
        expect(src, contains('if (_isSubmitting || !_isCanonicalOrder) return;'));
        expect(src, contains('if (!_favDetailController.isClosed) {'));
        expect(src, contains("key: ValueKey('\${item.id}:\${item.type}'),"));
      },
    );

    test(
      '41. fav_folder_sort/view.dart fetches all folders via FavHttp.allFavFolders when !_favController.isEnd before allowing sort',
      () {
        final src = _readRepoFile('lib/pages/fav_folder_sort/view.dart');
        expect(src, contains('late bool _allLoaded = _favController.isEnd;'));
        expect(
          src,
          contains('final res = await FavHttp.allFavFolders(_favController.account.mid);'),
        );
        expect(src, contains('onPressed: _allLoaded && !_isSubmitting'));
        expect(src, contains('if (_isSubmitting || !_allLoaded) return;'));
        expect(src, contains('if (!_allLoaded) return;'));
      },
    );

    test(
      '42. request_utils.dart updates BaseLaterController count and syncs sibling later tabs after move/copy',
      () {
        final src = _readRepoFile('lib/utils/request_utils.dart');
        expect(
          src,
          contains(
            "import 'package:PiliPlus/pages/later/controller.dart' show BaseLaterController;",
          ),
        );
        expect(src, contains('} else if (ctr case final BaseLaterController'));
        expect(src, contains('laterCtr.updateCount?.call(removeList.length);'));
        expect(
          src,
          contains(
            'laterCtr.syncSiblingLaterTabs(\n'
            '                                removeList.whereType<LaterItemModel>(),\n'
            '                              );',
          ),
        );
      },
    );

    test(
      '43. later/controller.dart BaseLaterController.syncSiblingLaterTabs removes aids across sibling LaterViewType tabs and adjusts counts',
      () {
        final src = _readRepoFile('lib/pages/later/controller.dart');
        final syncBlock = _extractBlock(
          src,
          'void syncSiblingLaterTabs(',
          'void onRemove() {',
        );
        expect(syncBlock, contains('for (final viewType in LaterViewType.values) {'));
        expect(syncBlock, contains('if (viewType == selfType) continue;'));
        expect(
          syncBlock,
          contains('if (!Get.isRegistered<LaterController>(tag: tag)) continue;'),
        );
        expect(
          syncBlock,
          contains('(e) => e.aid != null && removedAids.contains(e.aid),'),
        );
        expect(syncBlock, contains('otherCtr.updateCount?.call(countDelta);'));
      },
    );

    test(
      '44. history/controller.dart _syncSiblingDeletion removes deleted business_kid entries across all & per-tab HistoryController siblings',
      () {
        final src = _readRepoFile('lib/pages/history/controller.dart');
        expect(src, contains('bool _isDeleting = false;'));
        expect(src, contains('_syncSiblingDeletion(removeList);'));

        final syncBlock = _extractBlock(
          src,
          'void _syncSiblingDeletion(Set<HistoryItemModel> removeList) {',
          'void onRemove() {',
        );
        expect(syncBlock, contains("'\${item.history.business}_\${item.kid}'"));
        expect(syncBlock, contains("Get.isRegistered<HistoryController>(tag: 'all')"));
        expect(syncBlock, contains('for (final tab in rootCtr.tabs) {'));
        expect(syncBlock, contains('removeFrom(Get.find<HistoryController>(tag: tag));'));
      },
    );
  });

  // =========================================================================
  // Wave BD7: Settings Crashes, Validation & OLED (7 tests)
  // =========================================================================
  group('Wave BD7: Settings Crashes, Validation & OLED (7 tests)', () {
    test(
      '45. style_settings.dart uses (_) builder + context.mounted in _showReduceColorDialog and null-safe Get.context in list width subtitle',
      () {
        final src = _readRepoFile('lib/pages/setting/models/style_settings.dart');
        expect(src, contains('final ctx = Get.context;'));
        expect(
          src,
          contains("final widthStr = ctx != null\n          ? '\${MediaQuery.widthOf(ctx).toPrecision(2)}dp'\n          : '--';"),
        );

        final reduceBlock = _extractBlock(
          src,
          'void _showReduceColorDialog(',
          'Future<void> _showToastDialog(',
        );
        expect(reduceBlock, contains('builder: (_) => AlertDialog('));
        expect(reduceBlock, contains('if (!context.mounted) return;'));
      },
    );

    testWidgets(
      '46. font_layout.dart clamps pane extents with math.max(0.0, ...) and lays out cleanly under sub-1px constraints',
      (WidgetTester tester) async {
        final src = _readRepoFile('lib/pages/setting/pages/font_layout.dart');
        final layoutBlock = _extractBlock(
          src,
          'void performLayout() {',
          'void paint(',
        );
        expect(layoutBlock, contains('final leftHeight = math.max(0.0, maxHeight / 2);'));
        expect(
          layoutBlock,
          contains('maxHeight - leftHeight - _kDividerExtent,'),
        );
        expect(layoutBlock, contains('final leftWidth = math.max(0.0, maxWidth * 0.65);'));
        expect(
          layoutBlock,
          contains('maxWidth - leftWidth - _kDividerExtent,'),
        );

        // Behavioral layout test under sub-divider portrait & landscape bounds.
        await tester.pumpWidget(
          const MaterialApp(
            home: Column(
              children: [
                SizedBox(
                  width: 0.4,
                  height: 0.6,
                  child: FontLayout(
                    left: SizedBox.shrink(),
                    right: SizedBox.shrink(),
                    dividerColor: Colors.grey,
                  ),
                ),
                SizedBox(
                  width: 0.6,
                  height: 0.4,
                  child: FontLayout(
                    left: SizedBox.shrink(),
                    right: SizedBox.shrink(),
                    dividerColor: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      '47. popup_item.dart checks obj is RenderBox && obj.hasSize and ordered_multi_select_dialog.dart sanitizes initValues + null-checks remove',
      () {
        final popupSrc = _readRepoFile('lib/pages/setting/widgets/popup_item.dart');
        expect(popupSrc, contains('if (obj is RenderBox && obj.hasSize) {'));

        final dialogSrc = _readRepoFile(
          'lib/pages/setting/widgets/ordered_multi_select_dialog.dart',
        );
        expect(
          dialogSrc,
          contains('final valid = widget.initValues.where(widget.values.containsKey).toSet();'),
        );
        expect(dialogSrc, contains('final pos = _tempValues.remove(i.key);'));
        expect(dialogSrc, contains('if (pos == null) return;'));
      },
    );

    test(
      '48. play_settings.dart uses lazy Get.to(() => const FullScreenSc()) and logs.dart tracks _isLoading + guards empty copyLogs()',
      () {
        final playSrc = _readRepoFile('lib/pages/setting/models/play_settings.dart');
        expect(playSrc, contains('Get.to(() => const FullScreenSc())'));

        final logsSrc = _readRepoFile('lib/pages/setting/pages/logs.dart');
        expect(logsSrc, contains('bool _isLoading = true;'));
        expect(logsSrc, contains('body: _isLoading\n          ? m3eLoading'));
        final copyBlock = _extractBlock(
          logsSrc,
          'void copyLogs() {',
          'Future<void> clearLogs() async {',
        );
        expect(copyBlock, contains('if (logsContent.isEmpty) {'));
        expect(copyBlock, contains("SmartDialog.showToast('暂无日志可复制');"));
      },
    );

    test(
      '49. extra_settings.dart, switch_item.dart & color_select.dart enforce in-flight guards and OLED avatar hairline border',
      () {
        final extraSrc = _readRepoFile('lib/pages/setting/models/extra_settings.dart');
        expect(extraSrc, contains('bool _isLoadingFavFolders = false;'));
        expect(extraSrc, contains('if (!Accounts.main.isLogin || _isLoadingFavFolders) return;'));

        final switchSrc = _readRepoFile('lib/pages/setting/widgets/switch_item.dart');
        expect(switchSrc, contains('bool _isChanging = false;'));
        expect(switchSrc, contains('if (_isChanging) return;'));

        final colorSrc = _readRepoFile('lib/pages/setting/pages/color_select.dart');
        expect(colorSrc, contains('bool _isChangingDynamicColor = false;'));
        expect(colorSrc, contains('if (_isChangingDynamicColor) return;'));
        expect(
          colorSrc,
          contains(
            'side: isPureBlack\n'
            '                      ? BorderSide(\n'
            '                          color: colorScheme.outlineVariant.withValues(\n'
            '                            alpha: 0.22,\n'
            '                          ),\n'
            '                          width: 0.5,\n'
            '                        )\n'
            '                      : null,',
          ),
        );
      },
    );

    test(
      '50. setting/view.dart closes _noAccount, dm_settings.dart validates 1.0 <= val <= 5.0, and font_setting.dart null-guards .split("/")',
      () {
        final viewSrc = _readRepoFile('lib/pages/setting/view.dart');
        final disposeBlock = _extractBlock(
          viewSrc,
          'void dispose() {',
          'Widget build(BuildContext context) {',
        );
        expect(disposeBlock, contains('_noAccount.close();'));

        final dmSrc = _readRepoFile('lib/pages/setting/models/dm_settings.dart');
        expect(
          dmSrc,
          contains(
            'if (parsed == null ||\n'
            '                !parsed.isFinite ||\n'
            '                parsed < 1.0 ||\n'
            '                parsed > 5.0)',
          ),
        );

        final fontSrc = _readRepoFile('lib/pages/setting/pages/font_setting.dart');
        expect(fontSrc, contains("(_selectedFont ?? '').split('/').last"));
      },
    );

    test(
      '51. zero haptics (HapticFeedback / feedBack) across all files in lib/pages/setting/',
      () {
        final root = _resolveRepoRoot();
        final settingDir = Directory(
          path.join(root.path, 'lib', 'pages', 'setting'),
        );
        expect(settingDir.existsSync(), isTrue);
        final offending = <String>[];
        for (final entity in settingDir.listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('.dart')) {
            final content = entity.readAsStringSync();
            if (content.contains('HapticFeedback') ||
                content.contains('feedBack(') ||
                content.contains('feedBackSelection(')) {
              offending.add(path.relative(entity.path, from: root.path));
            }
          }
        }
        expect(
          offending,
          isEmpty,
          reason: 'Unexpected haptics in setting pages: $offending',
        );
      },
    );
  });

  // =========================================================================
  // Wave BD8: Secondary Page Crashes, Eager Get.to & ScrollControllers (7 tests)
  // =========================================================================
  group(
    'Wave BD8: Secondary Page Crashes, Eager Get.to & ScrollControllers (7 tests)',
    () {
      test(
        '52. live_area_detail/view.dart & live_area/view.dart use unique _tag + Get.delete, lazy Get.to(() => ...), and m3eLoading',
        () {
          final detailSrc = _readRepoFile('lib/pages/live_area_detail/view.dart');
          expect(detailSrc, contains('late final String _tag = Utils.generateRandomString(8);'));
          expect(detailSrc, contains('tag: _tag,'));
          expect(detailSrc, contains('Get.delete<LiveAreaDetailController>(tag: _tag);'));
          expect(detailSrc, contains('Get.to(() => const LiveSearchPage())'));
          expect(detailSrc, contains('Loading() => m3eLoading,'));

          final areaSrc = _readRepoFile('lib/pages/live_area/view.dart');
          expect(areaSrc, contains('Loading() => m3eLoading,'));
          expect(areaSrc, contains('Get.to(\n          () => LiveAreaDetailPage('));
        },
      );

      test(
        '53. video/pay_coins/view.dart guards _controller!.positions.length == 1 and clamps factor to [0.0, 1.0]',
        () {
          final src = _readRepoFile('lib/pages/video/pay_coins/view.dart');
          final pageViewBlock = _extractBlock(
            src,
            'ListenableBuilder(',
            'return _buildCoinWidget(index, factor);',
          );
          expect(
            pageViewBlock,
            contains(
              '_controller!.positions.length == 1 &&\n'
              '                                    _controller!.position.hasContentDimensions',
            ),
          );
          expect(
            pageViewBlock,
            contains(
              'factor = (1 - (page - index).abs()).clamp(\n'
              '                                0.0,\n'
              '                                1.0,\n'
              '                              );',
            ),
          );
        },
      );

      test(
        '54. pgc/view.dart uses lazy Get.to(() => ...) and pgc_index/controller.dart guards getPgcIndexCondition() with _isLoadingCondition',
        () {
          final pgcViewSrc = _readRepoFile('lib/pages/pgc/view.dart');
          expect(pgcViewSrc, contains('Get.to(() => const PgcIndexPage());'));
          expect(pgcViewSrc, contains('Get.to(\n                  () => SimpleScaffold('));
          expect(pgcViewSrc, isNot(contains('Get.to(const PgcIndexPage())')));

          final indexCtrlSrc = _readRepoFile('lib/pages/pgc_index/controller.dart');
          expect(indexCtrlSrc, contains('bool _isLoadingCondition = false;'));
          final condBlock = _extractBlock(
            indexCtrlSrc,
            'Future<void> getPgcIndexCondition() async {',
            'Future<LoadingState<PgcIndexResult>> customGetData()',
          );
          expect(condBlock, contains('if (_isLoadingCondition) return;'));
          expect(condBlock, contains('_isLoadingCondition = true;'));
          expect(condBlock, contains('_isLoadingCondition = false;'));
        },
      );

      test(
        '55. member_dynamics/controller.dart guards mutations via _pendingRemoveIds/_pendingTopIds + indexWhere, and member_coin_arc/widgets/item.dart guards _isOpening',
        () {
          final dynSrc = _readRepoFile('lib/pages/member_dynamics/controller.dart');
          expect(dynSrc, contains('final Set<String> _pendingRemoveIds = {};'));
          expect(dynSrc, contains('final Set<String> _pendingTopIds = {};'));
          expect(dynSrc, contains('if (id == null || !_pendingRemoveIds.add(id)) return;'));
          expect(dynSrc, contains('if (!_pendingTopIds.add(id)) return;'));
          expect(dynSrc, contains('final idx = list.indexWhere((e) => e.idStr == dynamicId);'));
          expect(dynSrc, contains('final idx = list.indexWhere((item) => item.idStr == dynamicId);'));

          final itemSrc = _readRepoFile('lib/pages/member_coin_arc/widgets/item.dart');
          expect(itemSrc, contains('class MemberCoinLikeItem extends StatefulWidget'));
          expect(itemSrc, contains('bool _isOpening = false;'));
          expect(itemSrc, contains('if (aid == null || _isOpening) return;'));
          expect(itemSrc, contains('if (!mounted) return;'));
          expect(itemSrc, contains('_isOpening = false;'));
        },
      );

      test(
        '56. member_cheese/view.dart sets scrollCacheExtent and preloads at index >= response.length - 4',
        () {
          final src = _readRepoFile('lib/pages/member_cheese/view.dart');
          expect(
            src,
            contains('scrollCacheExtent: const ScrollCacheExtent.pixels(600),'),
          );
          expect(src, contains('if (index >= response.length - 4) {'));
        },
      );

      test(
        '57. all 3 pgc_card_v* cards enforce TextOverflow.ellipsis on title and subtitle text',
        () {
          for (final file in const <String>[
            'lib/pages/pgc/widgets/pgc_card_v.dart',
            'lib/pages/pgc/widgets/pgc_card_v_timeline.dart',
            'lib/pages/pgc_index/widgets/pgc_card_v_pgc_index.dart',
          ]) {
            final src = _readRepoFile(file);
            expect(
              RegExp(r'overflow:\s*TextOverflow\.ellipsis').allMatches(src).length,
              greaterThanOrEqualTo(2),
              reason: '$file must apply TextOverflow.ellipsis to title & subtitle',
            );
          }
        },
      );

      test(
        '58. all 5 secondary CustomScrollView pages attach scrollController',
        () {
          final targets = <String, String>{
            'lib/pages/live_follow/view.dart': 'controller: _controller.scrollController,',
            'lib/pages/member_coin_arc/view.dart': 'controller: _ctr.scrollController,',
            'lib/pages/member_like_arc/view.dart': 'controller: _ctr.scrollController,',
            'lib/pages/popular_precious/view.dart': 'controller: _controller.scrollController,',
            'lib/pages/popular_series/view.dart': 'controller: _controller.scrollController,',
          };
          for (final entry in targets.entries) {
            final src = _readRepoFile(entry.key);
            final scrollBlock = _extractBlock(
              src,
              'child: CustomScrollView(',
              'slivers: [',
            );
            expect(
              scrollBlock,
              contains(entry.value),
              reason: '${entry.key} CustomScrollView missing ${entry.value}',
            );
          }
        },
      );
    },
  );
}
