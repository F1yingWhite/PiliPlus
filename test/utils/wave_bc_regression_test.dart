import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/tcp/live.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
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

class _TestScrollOffsetWidget extends StatefulWidget {
  const _TestScrollOffsetWidget({
    super.key,
    required this.itemIndex,
    required this.itemCount,
    required this.scrollController,
    required this.onStateCreated,
  });

  final int itemIndex;
  final int itemCount;
  final ScrollController scrollController;
  final void Function(_TestScrollOffsetWidgetState state) onStateCreated;

  @override
  State<_TestScrollOffsetWidget> createState() =>
      _TestScrollOffsetWidgetState();
}

class _TestScrollOffsetWidgetState extends State<_TestScrollOffsetWidget>
    with ScrollOffsetMixin<_TestScrollOffsetWidget> {
  @override
  int get itemIndex => widget.itemIndex;

  @override
  int get itemCount => widget.itemCount;

  @override
  ScrollController get scrollController => widget.scrollController;

  @override
  void initState() {
    super.initState();
    widget.onStateCreated(this);
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: widget.scrollController,
      itemExtent: 112,
      itemCount: widget.itemCount < 0 ? 0 : widget.itemCount,
      itemBuilder: (_, i) => SizedBox(height: 112, child: Text('Item $i')),
    );
  }
}

void main() {
  // =========================================================================
  // Wave BC1: Wave BB Adversarial & LiveChat/OHOS Polish (8 tests)
  // =========================================================================
  group('Wave BC1: Wave BB Adversarial & LiveChat/OHOS Polish (8 tests)', () {
    test(
      '1. audio_session.dart keeps _initFuture nullable and resets it in _ensureInit() on null session for retry',
      () {
        final src = _readRepoFile('lib/services/audio_session.dart');
        expect(src, contains('Future<AudioSession?>? _initFuture;'));
        final ensureBlock = _extractBlock(
          src,
          'Future<AudioSession?> _ensureInit() {',
          'Future<AudioSession?> initSession() async {',
        );
        expect(ensureBlock, contains('if (_session != null)'));
        expect(
          ensureBlock,
          contains('return _initFuture ??= initSession().then((session) {'),
        );
        expect(ensureBlock, contains('if (session == null) {'));
        expect(ensureBlock, contains('_initFuture = null;'));
      },
    );

    test(
      '2. audio_session.dart setActive() fails open on null session or exception when seq == _activeSeq',
      () {
        final src = _readRepoFile('lib/services/audio_session.dart');
        final setActiveBlock = _extractBlock(
          src,
          'Future<bool> setActive(bool active) {',
          'AudioSessionHandler() {',
        );
        expect(
          setActiveBlock,
          contains('final session = _session ?? await _ensureInit();'),
        );
        expect(
          setActiveBlock,
          contains('if (session == null) {\n          completer.complete(true);'),
        );
        expect(
          setActiveBlock,
          contains('completer.complete(seq == _activeSeq);'),
        );
        expect(
          setActiveBlock,
          contains('if (seq != _activeSeq) {\n          completer.complete(false);'),
        );
      },
    );

    test(
      '3. dm_trim.dart & dm.dart track compactGen, isolate _dmThrottleTag per instance, forcePixels(0), and handle _needsScrollReset',
      () {
        final trimSrc = _readRepoFile(
          'lib/pages/live_room/controller_mixin/dm_trim.dart',
        );
        final dmSrc = _readRepoFile(
          'lib/pages/live_room/controller_mixin/dm.dart',
        );

        expect(trimSrc, contains('int compactGen = 0;'));
        expect(trimSrc, contains('compactGen++;'));
        expect(trimSrc, contains('EasyThrottle.cancel(_dmThrottleTag);'));
        expect(trimSrc, contains('_needsScrollReset = true;'));
        expect(trimSrc, contains('_needsScrollReset = false;'));
        expect(trimSrc, contains('_resetScrollPositions();'));

        expect(
          dmSrc,
          contains("late final String _dmThrottleTag = 'liveDm_\$hashCode';"),
        );
        expect(dmSrc, contains('pos.forcePixels(0);'));
        final refreshBlock = _extractBlock(
          dmSrc,
          'void refreshMsgIfNeeded() {',
          'void scrollToBottom() {',
        );
        expect(refreshBlock, contains('if (_needsScrollReset) {'));
        expect(refreshBlock, contains('_needsScrollReset = false;'));
        expect(refreshBlock, contains('_resetScrollPositions();'));
        expect(
          refreshBlock,
          contains('WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);'),
        );
      },
    );

    test(
      '4. chat_panel.dart & block.dart key LiveListView with compactGen PageStorageKey and addShieldUid immediately',
      () {
        final chatSrc = _readRepoFile(
          'lib/pages/live_room/widgets/chat_panel.dart',
        );
        final blockSrc = _readRepoFile(
          'lib/pages/live_room/controller_mixin/block.dart',
        );

        expect(
          chatSrc,
          contains('key: PageStorageKey(('),
        );
        expect(chatSrc, contains('LiveRoomChatPanel,'));
        expect(chatSrc, contains('liveRoomController.compactGen,'));
        expect(
          chatSrc,
          contains('liveRoomController.addShieldUid(item.extra.mid);'),
        );

        expect(blockSrc, contains('void addShieldUid(int uid) {'));
        expect(blockSrc, contains('_shieldUids.add(uid);'));
      },
    );

    test(
      '5. chat_panel.dart _resolveEmotePattern filters empty keys and sorts descending by length to prevent prefix shadowing',
      () {
        final chatSrc = _readRepoFile(
          'lib/pages/live_room/widgets/chat_panel.dart',
        );
        final emoteBlock = _extractBlock(
          chatSrc,
          'static RegExp? _resolveEmotePattern(Iterable<String> keys) {',
          '@override\n  State<_DanmakuChatItem>',
        );
        expect(
          emoteBlock,
          contains('final sortedKeys = keys.where((k) => k.isNotEmpty).toList();'),
        );
        expect(emoteBlock, contains('if (sortedKeys.isEmpty) {'));
        expect(
          emoteBlock,
          contains(
            'sortedKeys.sort((a, b) {\n'
            '        final cmp = b.length.compareTo(a.length);\n'
            '        return cmp != 0 ? cmp : a.compareTo(b);\n'
            '      });',
          ),
        );

        // Behavioral verification of the descending-length regex rule
        final keys = ['', '[doge]', '[doge_plus]', '[doge_plus_ultra]'];
        final filtered = keys.where((k) => k.isNotEmpty).toList()
          ..sort((a, b) => b.length.compareTo(a.length));
        final re = RegExp(filtered.map(RegExp.escape).join('|'));
        final matches = re
            .allMatches('hi [doge_plus_ultra] [doge_plus] [doge]')
            .map((m) => m[0])
            .toList();
        expect(matches, ['[doge_plus_ultra]', '[doge_plus]', '[doge]']);
      },
    );

    test(
      '6. BiliPlayerPlugin.ets resets retrySec=0 on EOF/live retry and preserves non-conflicting pendingPreloadUrl',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );
        expect(
          src,
          contains(
            "const retrySec: number = (wasEof || session.lastCacheProfile === 'live')",
          ),
        );
        expect(src, contains('? 0'));
        expect(src, contains("private pendingPreloadUrl: string = '';"));
        expect(src, contains('this.pendingPreloadUrl = primaryVideo;'));
        expect(
          src,
          contains(
            'if (this.pendingPreloadUrl.length > 0) {\n'
            '        this.clearPreloader();\n'
            '      }',
          ),
        );
      },
    );

    test(
      '7. dynamics_create_vote/view.dart stores controller _tag and deletes CreateVoteController in dispose()',
      () {
        final src = _readRepoFile('lib/pages/dynamics_create_vote/view.dart');
        final stateBlock = _extractBlock(
          src,
          'class _CreateVotePageState extends State<CreateVotePage> {',
          'Widget build(BuildContext context) {',
        );
        expect(
          stateBlock,
          contains('late final String _tag = Utils.generateRandomString(8);'),
        );
        expect(stateBlock, contains('tag: _tag,'));
        expect(
          stateBlock,
          contains('Get.delete<CreateVoteController>(tag: _tag);'),
        );
      },
    );

    test(
      '8. BiliHarmonyNativePlugin.ets normalizes volume via getMinVolume and tool/ohos_build.sh handles absolute --ephemeral-dir',
      () {
        final nativeSrc = _readRepoFile(
          'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets',
        );
        final volBlock = _extractBlock(
          nativeSrc,
          'private async readVolume(): Promise<number> {',
          'return 0.5;\n  }',
        );
        expect(
          volBlock,
          contains('const min: number = await group.getMinVolume(audio.AudioVolumeType.MEDIA);'),
        );
        expect(
          volBlock,
          contains('const max: number = await group.getMaxVolume(audio.AudioVolumeType.MEDIA);'),
        );
        expect(
          volBlock,
          contains('Math.max(0, Math.min(1, (cur - min) / (max - min)))'),
        );

        final buildSh = _readRepoFile('tool/ohos_build.sh');
        expect(buildSh, contains('if [[ "\$EPHEMERAL_DIR" == /* ]]; then'));
        expect(buildSh, contains('WORK_DIR="\$EPHEMERAL_DIR"'));
        expect(buildSh, contains('WORK_DIR="\$REPO_ROOT/\$EPHEMERAL_DIR"'));
        expect(buildSh, contains('python3 - "\$WORK_DIR" "\$REPO_ROOT"'));
        expect(
          buildSh,
          contains("raw.replace(f'{work_norm}/ohos_plugins/', f'{repo_norm}/ohos_plugins/')"),
        );
      },
    );
  });

  // =========================================================================
  // Wave BC2: Live TCP/Trace/Room & Reply Report/Thread Concurrency (8 tests)
  // =========================================================================
  group('Wave BC2: Live TCP/Trace/Room & Reply Report/Thread Concurrency (8 tests)', () {
    test(
      '9. http/live.dart does not mutate seqId++ and trace.dart gates _traceInFlight, null resp enter check, and post-Success seqId++',
      () {
        final liveHttpSrc = _readRepoFile('lib/http/live.dart');
        final traceEBlock = _extractBlock(
          liveHttpSrc,
          'static Future<LoadingState<LiveTraceResp>> liveTraceE({',
          'static Future<LoadingState<LiveTraceResp>> liveTraceX({',
        );
        final traceXStart = liveHttpSrc.indexOf(
          'static Future<LoadingState<LiveTraceResp>> liveTraceX({',
        );
        final traceXBlock = liveHttpSrc.substring(traceXStart);
        expect(traceEBlock, isNot(contains('seqId++')));
        expect(traceXBlock, isNot(contains('seqId++')));

        final traceSrc = _readRepoFile(
          'lib/pages/live_room/controller_mixin/trace.dart',
        );
        expect(traceSrc, contains('bool _traceInFlight = false;'));
        expect(
          traceSrc,
          contains('if (isClosed || _liveTraceReq == null || _traceInFlight) return;'),
        );
        expect(
          traceSrc,
          contains('final isEnter = _liveTraceReq!.seqId == 0 || resp == null;'),
        );
        final afterGenIdx = traceSrc.indexOf('if (isClosed || gen != _traceGen) return;');
        final successIdx = traceSrc.indexOf('if (res case Success(:final response)) {');
        final seqIncIdx = traceSrc.indexOf('_liveTraceReq!.seqId++;');
        expect(afterGenIdx, greaterThan(0));
        expect(successIdx, greaterThan(afterGenIdx));
        expect(seqIncIdx, greaterThan(successIdx));
      },
    );

    test(
      '10. tcp/live.dart enforces bounded compressed/decompressed sizes, sub-packet cap, and _BoundedBytesSink',
      () {
        final tcpSrc = _readRepoFile('lib/tcp/live.dart');
        expect(tcpSrc, contains('const int _kMaxCompressedPayloadBytes = 512 * 1024;'));
        expect(tcpSrc, contains('const int _kMaxDecompressedBytes = 4 * 1024 * 1024;'));
        expect(tcpSrc, contains('const int _kMaxSubPacketsPerFrame = 2000;'));
        expect(tcpSrc, contains('class _BoundedBytesSink implements Sink<List<int>> {'));
        expect(tcpSrc, contains('throw const _DecompressionLimitException();'));
        expect(tcpSrc, contains('if (payload.length > _kMaxCompressedPayloadBytes)'));
        expect(
          tcpSrc,
          contains('while (offset < data.length && subPacketCount < _kMaxSubPacketsPerFrame)'),
        );
      },
    );

    test(
      '11. tcp/live.dart enforces 10s _authTimer, 65s _lastServerActivity timeout, and drops zlib decompression bombs safely',
      () {
        final tcpSrc = _readRepoFile('lib/tcp/live.dart');
        expect(
          tcpSrc,
          contains('static const Duration _kAuthTimeout = Duration(seconds: 10);'),
        );
        expect(
          tcpSrc,
          contains(
            'static const Duration _kServerActivityTimeout = Duration(seconds: 65);',
          ),
        );
        expect(tcpSrc, contains('Timer? _authTimer;'));
        expect(tcpSrc, contains('DateTime? _lastServerActivity;'));
        expect(tcpSrc, contains('_authTimer = Timer(_kAuthTimeout, () {'));
        expect(
          tcpSrc,
          contains('DateTime.now().difference(lastActivity) > _kServerActivityTimeout'),
        );

        // Behavioral: feed a >4 MiB zero-filled zlib bomb into LiveMessageStream.onData;
        // _BoundedBytesSink must abort decompression cleanly without dispatching or throwing.
        final bombCompressed = Uint8List.fromList(
          ZLibEncoder(level: 9).convert(Uint8List(4 * 1024 * 1024 + 4096)),
        );
        expect(bombCompressed.length, lessThan(512 * 1024));
        final header = const PackageHeader(
          protocolVer: 2,
          operationCode: 5,
          seq: 1,
        ).toBytes(bombCompressed.length);
        final frame = (BytesBuilder(copy: false)
              ..add(header)
              ..add(bombCompressed))
            .toBytes();

        final received = <dynamic>[];
        final stream = LiveMessageStream(
          streamToken: 'token',
          roomId: 100,
          uid: 1,
          servers: const ['wss://example.invalid/sub'],
        )..addEventListener(received.add);
        addTearDown(stream.close);

        expect(() => stream.onData(frame), returnsNormally);
        expect(received, isEmpty);
      },
    );

    test(
      '12. http/reply.dart requires Object type in report() and reply_item_grpc.dart passes item.type.toInt()',
      () {
        final replyHttpSrc = _readRepoFile('lib/http/reply.dart');
        final reportBlock = _extractBlock(
          replyHttpSrc,
          'static Future<LoadingState<void>> report({',
          'if (res.data case {\'code\': 0}) {',
        );
        expect(reportBlock, contains('required Object type,'));
        expect(reportBlock, contains("'type': type,"));

        final grpcSrc = _readRepoFile(
          'lib/pages/video/reply/widgets/reply_item_grpc.dart',
        );
        final callBlock = _extractBlock(
          grpcSrc,
          'final res = await ReplyHttp.report(',
          'if (res.isSuccess) {',
        );
        expect(callBlock, contains('type: item.type.toInt(),'));
      },
    );

    test(
      '13. reply_item_grpc.dart sorts non-empty specialTokens descending by length and makes _morePanelLayout scrollable',
      () {
        final grpcSrc = _readRepoFile(
          'lib/pages/video/reply/widgets/reply_item_grpc.dart',
        );
        final tokensBlock = _extractBlock(
          grpcSrc,
          'final List<String> specialTokens = [',
          'final RegExp pattern = _resolveMessagePattern(specialTokens);',
        );
        expect(tokensBlock, contains('.where((e) => e.isNotEmpty)'));
        expect(
          tokensBlock,
          contains('..sort((a, b) => b.length.compareTo(a.length));'),
        );

        final panelBlock = _extractBlock(
          grpcSrc,
          'Widget _morePanelLayout({',
          'class ReplyItemGrpc extends StatelessWidget {',
        );
        expect(panelBlock, contains('Flexible('));
        expect(panelBlock, contains('child: SingleChildScrollView('));
      },
    );

    test(
      '14. reply_reply/controller.dart invalidates _fetchGen in _cancelReplyTimer() and resets tree/progress/removedReply on reload/refresh',
      () {
        final src = _readRepoFile('lib/pages/video/reply_reply/controller.dart');
        final cancelBlock = _extractBlock(
          src,
          'void _cancelReplyTimer() {',
          'void nextReplyRound() {',
        );
        expect(cancelBlock, contains('_fetchGen++;'));
        expect(cancelBlock, contains('_replyTimer?.cancel();'));

        final reloadBlock = _extractBlock(
          src,
          'Future<void> onReload() {',
          'Future<ReplyInfo?> _sendReply(',
        );
        expect(reloadBlock, contains('_cancelReplyTimer();'));
        expect(reloadBlock, contains('showReplyTree = false;'));
        expect(reloadBlock, contains('replyTree.value = null;'));
        expect(reloadBlock, contains('progress.value = 0;'));
        expect(reloadBlock, contains('removedReply.clear();'));

        final refreshBlock = _extractBlock(
          src,
          'Future<void> onRefresh() async {',
          'void onClose() {',
        );
        expect(refreshBlock, contains('_cancelReplyTimer();'));
        expect(refreshBlock, contains('showReplyTree = false;'));
        expect(refreshBlock, contains('replyTree.value = null;'));
        expect(refreshBlock, contains('progress.value = 0;'));
        expect(refreshBlock, contains('removedReply.clear();'));
      },
    );

    test(
      '15. bottom_control.dart wires liveRoomCtr.toggleDanmaku and superchat_card.dart sanitizes uname for screenshot filename',
      () {
        final bottomSrc = _readRepoFile(
          'lib/pages/live_room/widgets/bottom_control.dart',
        );
        expect(bottomSrc, contains('onTap: liveRoomCtr.toggleDanmaku,'));

        final scSrc = _readRepoFile(
          'lib/pages/live_room/superchat/superchat_card.dart',
        );
        final shotBlock = _extractBlock(
          scSrc,
          'Future<void> _screenShot(BuildContext context, SuperChatItem item) async {',
          'image.dispose();',
        );
        expect(shotBlock, contains('final safeUname = item.userInfo.uname.replaceAll('));
        expect(shotBlock, contains(r"RegExp(r'[\\/:*?" '"<>|]' "')"));
        expect(shotBlock, contains('_\${safeUname}_￥'));

        // Behavioral check of filename sanitization regex
        final sanitized = r'bad/name:with*illegal?"<>|\chars'.replaceAll(
          RegExp(r'[\\/:*?"<>|]'),
          '_',
        );
        expect(sanitized, 'bad_name_with_illegal______chars');
      },
    );

    test(
      '16. live_room/view.dart returns LiveRoomChatPanel directly and omits _BorderIndicator when !liveController.showSuperChat',
      () {
        final src = _readRepoFile('lib/pages/live_room/view.dart');
        final chatBlock = _extractBlock(
          src,
          'Widget _buildChatWidget({bool isPP = false}) {',
          'return PageView(',
        );
        expect(chatBlock, contains('if (!liveController.showSuperChat) {'));
        expect(chatBlock, contains('return LiveRoomChatPanel('));

        final indicatorBlock = _extractBlock(
          src,
          'if (!liveController.showSuperChat) {\n      return child;',
          'class _BorderIndicator extends LeafRenderObjectWidget {',
        );
        expect(indicatorBlock, contains('_BorderIndicator('));
      },
    );
  });

  // =========================================================================
  // Wave BC3: Search Pagination/Submit/Clear & Cursor (6 tests)
  // =========================================================================
  group('Wave BC3: Search Pagination/Submit/Clear & Cursor (6 tests)', () {
    test(
      '17. common_search_controller.dart snapshots submittedKeyword and onClear() invalidates in-flight requests and skips focus on empty text',
      () {
        final src = _readRepoFile(
          'lib/pages/common/search/common_search_controller.dart',
        );
        expect(src, contains("String submittedKeyword = '';"));
        final clearBlock = _extractBlock(
          src,
          'void onClear() {',
          'Future<void> queryData(',
        );
        expect(clearBlock, contains('if (editController.value.text.isNotEmpty) {'));
        expect(clearBlock, contains("submittedKeyword = '';"));
        expect(clearBlock, contains('page = 1;'));
        expect(clearBlock, contains('isEnd = false;'));
        expect(clearBlock, contains('super.onReload();'));
        expect(clearBlock, contains('focusNode.requestFocus();'));
        expect(clearBlock, contains('} else {\n      Get.back();\n    }'));

        expect(src, contains('if (submittedKeyword.isEmpty) {'));
        expect(src, contains('submittedKeyword = keyword;'));
      },
    );

    test(
      '18. common_search_page.dart _onSubmit invokes controller.onReload() for both icon tap and keyboard submit',
      () {
        final src = _readRepoFile(
          'lib/pages/common/search/common_search_page.dart',
        );
        final submitBlock = _extractBlock(
          src,
          'void _onSubmit([String? _]) {',
          'Widget _buildBar(',
        );
        expect(submitBlock, contains('controller.onReload();'));
        expect(submitBlock, isNot(contains('controller.onRefresh()')));
        expect(src, contains('onPressed: _onSubmit,'));
        expect(src, contains('onSubmitted: _onSubmit,'));
      },
    );

    test(
      '19. follow_search, history_search, and later_search controllers query with submittedKeyword',
      () {
        final followSrc = _readRepoFile(
          'lib/pages/follow_search/controller.dart',
        );
        final historySrc = _readRepoFile(
          'lib/pages/history_search/controller.dart',
        );
        final laterSrc = _readRepoFile(
          'lib/pages/later_search/controller.dart',
        );

        expect(followSrc, contains('name: submittedKeyword,'));
        expect(followSrc, isNot(contains('editController')));
        expect(historySrc, contains('keyword: submittedKeyword,'));
        expect(historySrc, isNot(contains('editController')));
        expect(laterSrc, contains('keyword: submittedKeyword,'));
        expect(laterSrc, isNot(contains('editController')));
      },
    );

    test(
      '20. reply_search_item/child/controller.dart snapshots _submittedKeyword and resets _nextCursor on refresh/reload',
      () {
        final src = _readRepoFile(
          'lib/pages/video/reply_search_item/child/controller.dart',
        );
        expect(src, contains("String _submittedKeyword = '';"));
        expect(src, contains('int _nextCursor = 1;'));
        expect(
          src,
          contains('_submittedKeyword = controller.editingController.value.text;'),
        );
        expect(src, contains('page: _nextCursor,'));
        expect(src, contains('keyword: _submittedKeyword,'));
      },
    );

    test(
      '21. reply_search_item/child/controller.dart advances _nextCursor from response.cursor.next_2 and stops on non-advancing cursor',
      () {
        final src = _readRepoFile(
          'lib/pages/video/reply_search_item/child/controller.dart',
        );
        final getDataBlock = _extractBlock(
          src,
          'List<SearchItem>? getDataList(SearchItemReply response) {',
          'Future<LoadingState<SearchItemReply>> customGetData()',
        );
        expect(
          getDataBlock,
          contains('final next = response.cursor.next_2.toInt();'),
        );
        expect(
          getDataBlock,
          contains('if (!response.cursor.hasNext) {'),
        );
        expect(
          getDataBlock,
          contains('} else if (next == _nextCursor || !_seenCursors.add(next)) {'),
        );
        expect(getDataBlock, contains('isEnd = true;'));
        expect(getDataBlock, contains('_nextCursor = next;'));
      },
    );

    test(
      '22. search/controller.dart calls validateUid() in onInit() when initial text parameter is present',
      () {
        final src = _readRepoFile('lib/pages/search/controller.dart');
        final onInitBlock = _extractBlock(
          src,
          'class SSearchController extends GetxController',
          'void validateUid() {',
        );
        expect(onInitBlock, contains("final text = params['text'];"));
        expect(
          onInitBlock,
          contains('if (text != null) {\n      controller.text = text;\n      validateUid();\n    }'),
        );
      },
    );
  });

  // =========================================================================
  // Wave BC4: Custom RenderObjects, SliverGeometry, Gesture, Viewer & Utils (8 tests)
  // =========================================================================
  group('Wave BC4: Custom RenderObjects, SliverGeometry, Gesture, Viewer & Utils (8 tests)', () {
    test(
      '23. sliver_wrap.dart purges zero/stale children, sets didUnderflow(true) on empty early returns, and seeds via addInitialChild',
      () {
        final src = _readRepoFile('lib/common/widgets/sliver_wrap.dart');
        expect(src, contains('RenderBox? _getOrCreateChildAtIndex('));
        expect(src, contains('if (!addInitialChild(index: index)) {'));

        final layoutBlock = _extractBlock(
          src,
          'void performLayout() {',
          'final scrollOffset = constraints.scrollOffset;',
        );
        expect(
          layoutBlock,
          contains(
            'if (childManager.childCount == 0) {\n'
            '      collectGarbage(childCount, 0);\n'
            '      markRowsDirty();\n'
            '      geometry = SliverGeometry.zero;\n'
            '      childManager\n'
            '        ..setDidUnderflow(true)\n'
            '        ..didFinishLayout();\n'
            '      return;\n'
            '    }',
          ),
        );
        expect(
          layoutBlock,
          contains(
            'if (firstChild != null && indexOf(firstChild!) >= childManager.childCount) {\n      collectGarbage(childCount, 0);',
          ),
        );

        final emptyRowsBlock = _extractBlock(
          src,
          'if (_rows.isEmpty) {',
          'assert(firstNeededRow >= 0);',
        );
        expect(emptyRowsBlock, contains('collectGarbage(childCount, 0);'));
        expect(emptyRowsBlock, contains('..setDidUnderflow(true)'));
        expect(emptyRowsBlock, contains('..didFinishLayout();'));
      },
    );

    test(
      '24. pinned & persistent sliver headers guard negative overlap with math.max(0.0, constraints.overlap) and clamp layoutExtent to paintExtent',
      () {
        const files = [
          'lib/common/widgets/sliver/sliver_pinned_dynamic_header.dart',
          'lib/common/widgets/sliver/sliver_pinned_header.dart',
          'lib/common/widgets/dynamic_sliver_app_bar/rendering/sliver_persistent_header.dart',
        ];
        for (final path in files) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('constraints.remainingPaintExtent - math.max(0.0, constraints.overlap)'),
            reason: '$path must guard negative overlap',
          );
          expect(
            src,
            contains('final double layoutExtent = clampDouble('),
            reason: '$path must clamp layoutExtent',
          );
          expect(
            src,
            contains('paintExtent,\n    );'),
            reason: '$path must clamp layoutExtent against paintExtent',
          );
        }
      },
    );

    test(
      '25. mouse_interactive_viewer.dart lazily initializes _scaleStart and _referenceFocalPoint in _onScaleUpdate',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/gesture/mouse_interactive_viewer.dart',
        );
        final updateBlock = _extractBlock(
          src,
          'void _onScaleUpdate(ScaleUpdateDetails details) {',
          'if (_gestureType == _GestureType.pan) {',
        );
        expect(updateBlock, contains('if (_scaleStart == null ||'));
        expect(updateBlock, contains('_referenceFocalPoint == null ||'));
        expect(updateBlock, contains('_scaleStart = scale;'));
        expect(updateBlock, contains('_referenceFocalPoint = focalPointScene;'));
      },
    );

    test(
      '26. image_viewer/image.dart guards zero containerSize/computedMinScale and viewer.dart guards _scale <= 0',
      () {
        final imgSrc = _readRepoFile('lib/common/widgets/image_viewer/image.dart');
        expect(imgSrc, contains('widget.containerSize.width > 0 &&'));
        expect(imgSrc, contains('widget.containerSize.height > 0'));
        expect(imgSrc, contains('if (computedMinScale > 0 && computedMinScale.isFinite)'));

        final viewerSrc = _readRepoFile('lib/common/widgets/image_viewer/viewer.dart');
        expect(viewerSrc, contains('if (_scale <= 0) return Offset.zero;'));
        expect(viewerSrc, contains('if (_scale <= 0) return;'));
      },
    );

    test(
      '27. chat_list_view.dart invokes childManager.didFinishLayout() before early return on advance failure',
      () {
        final src = _readRepoFile('lib/common/widgets/flutter/chat_list_view.dart');
        final earlyReturnBlock = _extractBlock(
          src,
          'while (endScrollOffset < scrollOffset) {',
          'while (endScrollOffset < targetEndScrollOffset) {',
        );
        expect(
          earlyReturnBlock,
          contains(
            'geometry = SliverGeometry(scrollExtent: extent, maxPaintExtent: extent);\n        childManager.didFinishLayout();\n        return;',
          ),
        );
      },
    );

    test(
      '28. connectivity_utils.dart returns true on non-mobile platforms and calc_window_position.dart bounds against workArea.right/bottom - 30',
      () async {
        final connSrc = _readRepoFile('lib/utils/connectivity_utils.dart');
        expect(
          connSrc,
          contains('if (!PlatformUtils.isMobile) {\n        return true;\n      }'),
        );
        // Behavioral check on desktop test host (Windows/macOS/Linux non-mobile)
        if (!Platform.isAndroid && !Platform.isIOS) {
          expect(await ConnectivityUtils.isWiFi, isTrue);
        }

        final posSrc = _readRepoFile('lib/utils/desktop/calc_window_position.dart');
        expect(posSrc, contains('dx < (workArea.right - 30) &&'));
        expect(posSrc, contains('dy < (workArea.bottom - 30)'));
      },
    );

    test(
      '29. scroll_offset_helper.dart calcItemOffset handles empty episodes and clamps negative/oversized indices (behavioral)',
      () {
        final emptyNormal = calcItemOffset(index: 0, episodes: const []);
        expect(emptyNormal, (0.0, 7.0, 100.0));

        final emptyReversed = calcItemOffset(
          index: 5,
          episodes: const [],
          isReversed: true,
        );
        expect(emptyReversed, (0.0, 100.0, 7.0));

        final episodes = <ugc.BaseEpisodeItem>[
          ugc.EpisodeItem(id: 1, title: 'single'),
          ugc.EpisodeItem(
            id: 2,
            title: 'multi',
            pages: [Part(cid: 1), Part(cid: 2)],
          ),
          ugc.EpisodeItem(id: 3, title: 'last'),
        ];

        // Negative index clamps to 0
        final neg = calcItemOffset(index: -3, episodes: episodes);
        expect(neg.$1, 112.0);
        expect(neg.$2, 7.0);
        expect(neg.$3, 2 * 112.0 + 100.0);

        // Oversized index clamps to episodes.length - 1
        final over = calcItemOffset(index: 99, episodes: episodes);
        expect(over.$1, 112.0);
        expect(over.$2, 112.0 + 167.0 + 7.0);
        expect(over.$3, 100.0);
      },
    );

    testWidgets(
      '30. scroll_offset_helper.dart ScrollOffsetMixin.jumpToCurrent guards bounds and clamps jump offset safely (behavioral + contract)',
      (tester) async {
        final src = _readRepoFile('lib/utils/scroll_offset_helper.dart');
        final jumpBlock = _extractBlock(
          src,
          'void jumpToCurrent([_]) {',
          'double calcItemCenteredOffset(',
        );
        expect(
          jumpBlock,
          contains('if (itemCount <= 0 || itemIndex < 0 || itemIndex >= itemCount) return;'),
        );
        expect(jumpBlock, contains('clampDouble('));
        expect(jumpBlock, contains('position.minScrollExtent,'));
        expect(jumpBlock, contains('position.maxScrollExtent,'));

        // Behavioral: invalid bounds (itemIndex >= itemCount) is a safe no-op
        final invalidCtrl = ScrollController();
        addTearDown(invalidCtrl.dispose);
        _TestScrollOffsetWidgetState? invalidState;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 300,
                child: _TestScrollOffsetWidget(
                  key: const ValueKey('invalid'),
                  itemIndex: 10,
                  itemCount: 3,
                  scrollController: invalidCtrl,
                  onStateCreated: (s) => invalidState = s,
                ),
              ),
            ),
          ),
        );
        expect(() => invalidState!.jumpToCurrent(), returnsNormally);
        expect(invalidCtrl.offset, 0.0);

        // Behavioral: valid index jumps and clamps within [minScrollExtent, maxScrollExtent]
        final validCtrl = ScrollController();
        addTearDown(validCtrl.dispose);
        _TestScrollOffsetWidgetState? validState;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 300,
                child: _TestScrollOffsetWidget(
                  key: const ValueKey('valid'),
                  itemIndex: 19,
                  itemCount: 20,
                  scrollController: validCtrl,
                  onStateCreated: (s) => validState = s,
                ),
              ),
            ),
          ),
        );
        expect(() => validState!.jumpToCurrent(), returnsNormally);
        expect(
          validCtrl.offset,
          inInclusiveRange(
            validCtrl.position.minScrollExtent,
            validCtrl.position.maxScrollExtent,
          ),
        );
        expect(validCtrl.offset, greaterThan(0.0));
      },
    );
  });

  // =========================================================================
  // Wave BC5: P0 Chained Dialog Context & OLED Video Side-Sheets (7 tests)
  // =========================================================================
  group('Wave BC5: P0 Chained Dialog Context & OLED Video Side-Sheets (7 tests)', () {
    test(
      '31. pgc_review/view.dart & pgc_review/child/view.dart capture hostContext and guard hostContext.mounted after Get.back()',
      () {
        for (final path in [
          'lib/pages/pgc_review/view.dart',
          'lib/pages/pgc_review/child/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(src, contains('final hostContext = context;'), reason: path);
          expect(src, contains('context: hostContext,'), reason: path);
          expect(
            src,
            contains('Get.back();\n                      if (!hostContext.mounted) return;').or(
              contains('Get.back();\n                  if (!hostContext.mounted) return;'),
            ),
            reason: path,
          );
        }
      },
    );

    test(
      '32. download/detail/widgets/item.dart captures hostContext and guards hostContext.mounted before chained dialog/segments',
      () {
        final src = _readRepoFile('lib/pages/download/detail/widgets/item.dart');
        expect(src, contains('final hostContext = context;'));
        expect(
          'if (!hostContext.mounted) return;'.allMatches(src).length,
          greaterThanOrEqualTo(2),
        );
        expect(src, contains('showSegmentsDetail(hostContext);'));
        expect(src, contains('showConfirmDialog(\n                  context: hostContext,'));
      },
    );

    test(
      '33. download/download/widgets/{page,season}.dart capture hostContext and guard hostContext.mounted before showConfirmDialog',
      () {
        for (final path in [
          'lib/pages/download/download/widgets/page.dart',
          'lib/pages/download/download/widgets/season.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(src, contains('final hostContext = context;'), reason: path);
          expect(src, contains('if (!hostContext.mounted) return;'), reason: path);
          expect(
            src,
            contains('showConfirmDialog(\n                  context: hostContext,'),
            reason: path,
          );
        }
      },
    );

    test(
      '34. follow/view.dart captures hostContext and guards hostContext.mounted in both edit and delete tag branches',
      () {
        final src = _readRepoFile('lib/pages/follow/view.dart');
        final block = _extractBlock(
          src,
          'void _onHandleTag(int index, MemberTagItemModel item) {',
          'onConfirm: () => _followController.onDelTag(index, item.tagid!),',
        );
        expect(block, contains('final hostContext = context;'));
        expect(
          'if (!hostContext.mounted) return;'.allMatches(block).length,
          2,
        );
        expect(
          'context: hostContext,'.allMatches(block).length,
          greaterThanOrEqualTo(3),
        );
      },
    );

    test(
      '35. episode_panel/view.dart & video/view_point/view.dart expose isModal OLED Material surface with 0.5px outlineVariant border',
      () {
        for (final path in [
          'lib/pages/episode_panel/view.dart',
          'lib/pages/video/view_point/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(src, contains('this.isModal = false,'), reason: path);
          expect(src, contains('final bool isModal;'), reason: path);
          expect(
            src,
            contains('colorScheme.surface == Colors.black'),
            reason: path,
          );
          expect(
            src,
            contains('color: colorScheme.outlineVariant.withValues(alpha: 0.18),'),
            reason: path,
          );
          expect(src, contains('width: 0.5,'), reason: path);
        }
      },
    );

    test(
      '36. video/view.dart styles OLED modal side-sheets with 0.5px outlineVariant border and sets tooltip: 定位当前播放',
      () {
        final src = _readRepoFile('lib/pages/video/view.dart');
        expect(src, contains("tooltip: '定位当前播放',"));
        expect(
          src,
          contains('if (isModal && colorScheme.surface == Colors.black) {'),
        );
        expect(
          src,
          contains('color: colorScheme.outlineVariant.withValues(alpha: 0.18),'),
        );
        expect(src, contains('width: 0.5,'));
        expect(src, contains('isModal: isModal,'));
        expect(src, contains('isModal: true,'));
      },
    );

    test(
      '37. video/controller.dart editPlayUrl uses scrollable AlertDialog with 取消 action button',
      () {
        final src = _readRepoFile('lib/pages/video/controller.dart');
        final block = _extractBlock(
          src,
          'void editPlayUrl() {',
          "'取消',",
        );
        expect(block, contains('scrollable: true,'));
        expect(block, contains('onPressed: Get.back,'));
        expect(block, contains("'取消',"));
      },
    );
  });

  // =========================================================================
  // Wave BC6: OLED Sheet Inputs, Scrollable Sheets & Error/Retry States (7 tests)
  // =========================================================================
  group('Wave BC6: OLED Sheet Inputs, Scrollable Sheets & Error/Retry States (7 tests)', () {
    test(
      '38. dynamics_mention, dynamics_select_topic, and whisper_block apply 0.5px OLED input borders and dynamics_mention sets tooltip: 确认',
      () {
        for (final path in [
          'lib/pages/dynamics_mention/view.dart',
          'lib/pages/dynamics_select_topic/view.dart',
          'lib/pages/whisper_block/view.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final isPureBlack = colorScheme.surface == Colors.black;'),
            reason: path,
          );
          expect(
            src,
            contains('color: colorScheme.outlineVariant.withValues(alpha: 0.22),'),
            reason: path,
          );
          expect(src, contains('width: 0.5,'), reason: path);
        }

        final mentionSrc = _readRepoFile('lib/pages/dynamics_mention/view.dart');
        expect(mentionSrc, contains("tooltip: '确认',"));
      },
    );

    test(
      '39. member_opus/view.dart highlights selected filter tile with high-contrast color and closes dialog via Get.back()',
      () {
        final src = _readRepoFile('lib/pages/member_opus/view.dart');
        final block = _extractBlock(
          src,
          'children: _controller.filter!.map((e) {',
          'trailing: isSelected',
        );
        expect(block, contains('Get.back();'));
        expect(
          block,
          contains('dialogColorScheme.secondaryContainer'),
        );
        expect(block, contains('.withValues(alpha: 0.45)'));
        expect(block, contains('color: isSelected'));
        expect(block, contains('dialogColorScheme.primary'));
      },
    );

    test(
      '40. member/view.dart _showReserveList and author_panel.dart morePanel wrap sheet content in Flexible + SingleChildScrollView',
      () {
        final memberSrc = _readRepoFile('lib/pages/member/view.dart');
        final reserveBlock = _extractBlock(
          memberSrc,
          'void _showReserveList(List<ReservationCardItem> list) {',
          'children: list.map((e) {',
        );
        expect(reserveBlock, contains('Flexible('));
        expect(reserveBlock, contains('child: SingleChildScrollView('));

        final authorSrc = _readRepoFile(
          'lib/pages/dynamics/widgets/author_panel.dart',
        );
        final moreBlock = _extractBlock(
          authorSrc,
          'void morePanel(BuildContext context) {',
          'if (bvid != null)',
        );
        expect(moreBlock, contains('Flexible('));
        expect(moreBlock, contains('child: SingleChildScrollView('));
      },
    );

    test(
      '41. danmaku_block/view.dart sets scrollable: true on rule editor AlertDialog',
      () {
        final src = _readRepoFile('lib/pages/danmaku_block/view.dart');
        final block = _extractBlock(
          src,
          'builder: (context) => AlertDialog(',
          'content: Column(',
        );
        expect(block, contains('scrollable: true,'));
      },
    );

    test(
      '42. member/controller.dart emits clear success and error toasts for local and account block operations',
      () {
        final src = _readRepoFile('lib/pages/member/controller.dart');
        expect(src, contains("SmartDialog.showToast('已本地屏蔽');"));
        expect(
          src,
          contains("SmartDialog.showToast(isBlocked ? '已解除拉黑' : '已拉黑');"),
        );
        expect(src, contains('res.toast();'));
      },
    );

    test(
      '43. member_home/view.dart wires onReload: _ctr.onReload and pgc/view.dart uses linearLoading and 加载失败，点击重试 fallback',
      () {
        final homeSrc = _readRepoFile('lib/pages/member_home/view.dart');
        expect(
          homeSrc,
          contains('return scrollErrorWidget(onReload: _ctr.onReload);'),
        );
        expect(homeSrc, contains('onReload: _ctr.onReload,'));

        final pgcSrc = _readRepoFile('lib/pages/pgc/view.dart');
        expect(pgcSrc, contains('Loading() => linearLoading,'));
        expect(
          pgcSrc,
          contains("errMsg?.isNotEmpty == true ? errMsg! : '加载失败，点击重试',"),
        );
      },
    );

    test(
      '44. pgc_index/view.dart shows scrollErrorWidget when condition count == 0 and uses linearLoading',
      () {
        final src = _readRepoFile('lib/pages/pgc_index/view.dart');
        final emptyCondBlock = _extractBlock(
          src,
          'if (count == 0) {',
          'return ViewSafeArea.horizontal(',
        );
        expect(emptyCondBlock, contains('return scrollErrorWidget('));
        expect(emptyCondBlock, contains('getPgcIndexCondition()'));
        expect(src, contains('Loading() => linearLoading,'));
      },
    );
  });

  // =========================================================================
  // Wave BC7: Loading States, Settings Validation & SafeArea (6 tests)
  // =========================================================================
  group('Wave BC7: Loading States, Settings Validation & SafeArea (6 tests)', () {
    test(
      '45. member_pgc/view.dart & login_devices/view.dart use linearLoading',
      () {
        final pgcSrc = _readRepoFile('lib/pages/member_pgc/view.dart');
        expect(pgcSrc, contains('Loading() => linearLoading,'));

        final devSrc = _readRepoFile('lib/pages/login_devices/view.dart');
        expect(devSrc, contains('return linearLoading;'));
      },
    );

    test(
      '46. space_setting, whisper_settings (+ Get.back()), whisper_link_setting, and display_mode use m3eLoading',
      () {
        for (final path in [
          'lib/pages/space_setting/view.dart',
          'lib/pages/whisper_settings/view.dart',
          'lib/pages/whisper_link_setting/view.dart',
          'lib/pages/setting/pages/display_mode.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(src, contains('m3eLoading'), reason: path);
        }

        final whisperSrc = _readRepoFile('lib/pages/whisper_settings/view.dart');
        final selectBlock = _extractBlock(
          whisperSrc,
          'if (e.selected) {',
          'item.redirect.selectedSummary = e.text;',
        );
        expect('Get.back();'.allMatches(selectBlock).length, 2);
      },
    );

    test(
      '47. fav_create/view.dart & space_setting/view.dart use ViewSafeArea.horizontal + constraintWidth() and fav_create shows SmartDialog.showLoading',
      () {
        final favSrc = _readRepoFile('lib/pages/fav_create/view.dart');
        expect(favSrc, contains('SmartDialog.showLoading();'));
        expect(favSrc, contains('body: ViewSafeArea.horizontal('));
        expect(favSrc, contains('.constraintWidth(),'));

        final spaceSrc = _readRepoFile('lib/pages/space_setting/view.dart');
        expect(spaceSrc, contains('body: ViewSafeArea.horizontal('));
        expect(spaceSrc, contains('.constraintWidth(),'));
      },
    );

    test(
      '48. extra_settings.dart & setting/models/model.dart mark AlertDialog as scrollable: true',
      () {
        final extraSrc = _readRepoFile(
          'lib/pages/setting/models/extra_settings.dart',
        );
        final modelSrc = _readRepoFile('lib/pages/setting/models/model.dart');
        expect(extraSrc, contains('scrollable: true,'));
        expect(modelSrc, contains('scrollable: true,'));
      },
    );

    test(
      '49. extra_settings, model, video_settings, and reply_settings use tryParse + friendly 请输入有效的数字 toast (no raw FormatException e.toString())',
      () {
        const files = [
          'lib/pages/setting/models/extra_settings.dart',
          'lib/pages/setting/models/model.dart',
          'lib/pages/setting/models/video_settings.dart',
          'lib/pages/setting/models/reply_settings.dart',
        ];
        for (final path in files) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains("SmartDialog.showToast('请输入有效的数字');"),
            reason: path,
          );
          expect(
            src,
            isNot(contains('SmartDialog.showToast(e.toString())')),
            reason: '$path must not show raw exception toast',
          );
          expect(
            src,
            isNot(contains('int.parse(')),
            reason: '$path must use int.tryParse instead of throwing int.parse',
          );
          expect(
            src,
            isNot(contains('double.parse(')),
            reason: '$path must use double.tryParse instead of throwing double.parse',
          );
          expect(
            src,
            isNot(contains('num.parse(')),
            reason: '$path must use num.tryParse instead of throwing num.parse',
          );
        }
      },
    );

    test(
      '50. Wave BC7 settings models and BC8 interactive dialogs contain zero HapticFeedback calls',
      () {
        const files = [
          'lib/pages/setting/models/extra_settings.dart',
          'lib/pages/setting/models/model.dart',
          'lib/pages/setting/models/video_settings.dart',
          'lib/pages/setting/models/reply_settings.dart',
          'lib/pages/setting/pages/play_speed_set.dart',
          'lib/pages/setting/widgets/select_dialog.dart',
          'lib/pages/setting/pages/bar_set.dart',
          'lib/pages/about/view.dart',
        ];
        for (final path in files) {
          final src = _readRepoFile(path);
          expect(
            src,
            isNot(contains('HapticFeedback.')),
            reason: '$path must not introduce haptic calls',
          );
        }
      },
    );
  });

  // =========================================================================
  // Wave BC8: Dialog Safety, CDN Speed Test, Confirmations & OLED Polish (6 tests)
  // =========================================================================
  group('Wave BC8: Dialog Safety, CDN Speed Test, Confirmations & OLED Polish (6 tests)', () {
    test(
      '51. play_speed_set.dart shows friendly 请输入有效的数字 toast on invalid numeric input',
      () {
        final src = _readRepoFile('lib/pages/setting/pages/play_speed_set.dart');
        expect(src, contains("SmartDialog.showToast('请输入有效的数字');"));
        expect(src, isNot(contains('SmartDialog.showToast(e.toString())')));
      },
    );

    test(
      '52. select_dialog.dart wraps _startSpeedTest in outer catch marking pending CDNs as 测速失败',
      () {
        final src = _readRepoFile('lib/pages/setting/widgets/select_dialog.dart');
        final block = _extractBlock(
          src,
          'Future<void> _startSpeedTest() async {',
          'Future<void> _testAllCdnServices(',
        );
        expect(block, contains('} catch (e) {'));
        expect(block, contains('if (mounted) {'));
        expect(block, contains("notifier.value ??= '测速失败';"));
        expect(block, contains('setState(() {});'));
      },
    );

    test(
      '53. about/view.dart uses colorScheme.error for reset action, showConfirmDialog for destructive actions, and closes cacheSize in dispose()',
      () {
        final src = _readRepoFile('lib/pages/about/view.dart');
        expect(src, contains('cacheSize.close();'));
        expect(src, contains('color: theme.colorScheme.error,'));
        expect(
          'showConfirmDialog('.allMatches(src).length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '54. bar_set.dart confirms reset via showConfirmDialog and wraps body in ViewSafeArea.horizontal',
      () {
        final src = _readRepoFile('lib/pages/setting/pages/bar_set.dart');
        final resetBlock = _extractBlock(
          src,
          'Future<void> onReset() async {',
          'body: ViewSafeArea.horizontal(',
        );
        expect(resetBlock, contains('await showConfirmDialog('));
        expect(src, contains('body: ViewSafeArea.horizontal('));
      },
    );

    test(
      '55. popular_series/view.dart keeps active series enabled: true and highlights it with colorScheme.primary',
      () {
        final src = _readRepoFile('lib/pages/popular_series/view.dart');
        final tileBlock = _extractBlock(
          src,
          'enabled: true,',
          'contentPadding: const .symmetric(horizontal: 16),',
        );
        expect(tileBlock, contains('if (isCurr) {\n                    Get.back();\n                    return;\n                  }'));
        expect(tileBlock, contains('color: isCurr ? colorScheme.primary : null,'));
        expect(tileBlock, contains('Icon(Icons.check, size: 20, color: colorScheme.primary)'));
      },
    );

    test(
      '56. slide_color_picker.dart adds 0.5px preview bottom border + bottom: 8 padding and group_panel/view.dart uses OLED 0.22 divider',
      () {
        final pickerSrc = _readRepoFile(
          'lib/pages/setting/slide_color_picker.dart',
        );
        expect(pickerSrc, contains('bottom: BorderSide('));
        expect(pickerSrc, contains('theme.colorScheme.outlineVariant.withValues('));
        expect(pickerSrc, contains('alpha: 0.22,'));
        expect(pickerSrc, contains('width: 0.5,'));
        expect(pickerSrc, contains('padding: const EdgeInsets.only(bottom: 8),'));

        final groupSrc = _readRepoFile('lib/pages/group_panel/view.dart');
        expect(
          groupSrc,
          contains('theme.colorScheme.surface == Colors.black'),
        );
        expect(
          groupSrc,
          contains('theme.colorScheme.outlineVariant.withValues(alpha: 0.22)'),
        );
      },
    );
  });
}

extension on Matcher {
  Matcher or(Matcher other) => anyOf(this, other);
}
