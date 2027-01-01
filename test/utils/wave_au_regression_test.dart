import 'dart:io';

import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/common/widgets/image/opus_image_layout.dart';
import 'package:PiliPlus/common/widgets/image_viewer/loading_indicator.dart';
import 'package:PiliPlus/common/widgets/marquee.dart';
import 'package:PiliPlus/common/widgets/player_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/common/widgets/sliver_wrap.dart';
import 'package:PiliPlus/common/widgets/translucent_row.dart';
import 'package:PiliPlus/pages/live_room/widgets/live_room_layout.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LoadingIndicator;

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

  group('Wave AU1: Wave AT Adversarial Fixes', () {
    test(
      'live_room/view.dart applies _kLiveOverlayStyle in both outer AnnotatedRegion and AppBar',
      () {
        final src = _resolveRepoFile(
          'lib/pages/live_room/view.dart',
        ).readAsStringSync();

        expect(
          src,
          contains('const SystemUiOverlayStyle _kLiveOverlayStyle ='),
        );

        final buildBlock = _extractBlock(
          src,
          'Widget build(BuildContext context) {',
          'Widget _playerBuilder(',
        );
        expect(
          buildBlock,
          contains('AnnotatedRegion<SystemUiOverlayStyle>('),
        );
        expect(buildBlock, contains('value: _kLiveOverlayStyle,'));

        final appBarBlock = _extractBlock(
          src,
          'Widget _buildAppBar(bool isFullScreen) {',
          'List<PopupMenuItem> get _menuItems =>',
        );
        expect(appBarBlock, contains('systemOverlayStyle: _kLiveOverlayStyle,'));
      },
    );

    testWidgets(
      'live_room_layout.dart case .PH clamps playerHeight below maxHeight - appBarSize.height - inputSize.height',
      (WidgetTester tester) async {
        final src = _resolveRepoFile(
          'lib/pages/live_room/widgets/live_room_layout.dart',
        ).readAsStringSync();

        final phBlock = _extractBlock(src, 'case .PH:', 'case .H:');
        expect(phBlock, contains('math.min('));
        expect(phBlock, contains('maxHeight -'));
        expect(phBlock, contains('appBarSize.height -'));
        expect(phBlock, contains('inputSize.height -'));
        expect(phBlock, contains('_kChatPadding * 2'));

        // Behavioral verification in a very short portrait viewport (PH mode):
        // player height must clamp so player + appBar + input never overlap.
        final playerKey = GlobalKey();
        final inputKey = GlobalKey();
        const viewportSize = Size(360, 260);
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: viewportSize),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox.fromSize(
                  size: viewportSize,
                  child: LiveRoomLayout(
                    padding: EdgeInsets.zero,
                    isVertical: false,
                    isPortrait: true,
                    isFullScreen: false,
                    appBar: const SizedBox.expand(),
                    player: SizedBox.expand(key: playerKey),
                    chat: const SizedBox.expand(),
                    input: SizedBox.expand(key: inputKey),
                    background: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        final playerBox =
            playerKey.currentContext!.findRenderObject()! as RenderBox;
        final inputBox =
            inputKey.currentContext!.findRenderObject()! as RenderBox;
        final playerBottom =
            playerBox.localToGlobal(Offset(0, playerBox.size.height)).dy;
        final inputTop = inputBox.localToGlobal(Offset.zero).dy;
        expect(playerBottom, lessThanOrEqualTo(inputTop));
      },
    );

    test(
      'BiliDevicePlugin.ets and EntryAbility.ets wire pendingSystemColorModeSync and consumePendingSystemColorModeSync()',
      () {
        final deviceSrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();
        expect(
          deviceSrc,
          contains('private pendingSystemColorModeSync: boolean = false;'),
        );
        final consumeBlock = _extractBlock(
          deviceSrc,
          'consumePendingSystemColorModeSync(): boolean {',
          'applySystemBarForCurrentMode(',
        );
        expect(consumeBlock, contains('this.pendingSystemColorModeSync'));
        expect(consumeBlock, contains('this.pendingSystemColorModeSync = false;'));

        final setColorBlock = _extractBlock(
          deviceSrc,
          "if (method === 'setColorMode') {",
          "if (method === 'moveToBackground') {",
        );
        expect(
          setColorBlock,
          contains('this.pendingSystemColorModeSync = returningToSystemFromOverride;'),
        );

        final entrySrc = _resolveRepoFile(
          'ohos/entry/src/main/ets/entryability/EntryAbility.ets',
        ).readAsStringSync();
        final configBlock = _extractBlock(
          entrySrc,
          'onConfigurationUpdate(newConfig: Configuration): void {',
          'configureFlutterEngine(',
        );
        expect(
          configBlock,
          contains('this.devicePlugin.consumePendingSystemColorModeSync()'),
        );
        expect(
          configBlock,
          contains('this.devicePlugin.applySystemBarForCurrentMode(nextColorMode)'),
        );
      },
    );

    test(
      'BiliMediaExportPlugin.ets validates file:// URI via fs.open + fs.stat(srcFile.fd) and copies via fd',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliMediaExportPlugin.ets',
        ).readAsStringSync();

        final validateBlock = _extractBlock(
          src,
          'private async validateSourceFile(sourcePath: string): Promise<void> {',
          'private replySuccess(',
        );
        expect(validateBlock, contains("if (sourcePath.startsWith('file://'))"));
        expect(
          validateBlock,
          contains('srcFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);'),
        );
        expect(validateBlock, contains('const st: fs.Stat = await fs.stat(srcFile.fd);'));
        expect(validateBlock, contains('if (!st.isFile())'));

        final saveGalleryBlock = _extractBlock(
          src,
          'private async saveFileToGallery(',
          'private async writeBytesToPath(',
        );
        expect(
          saveGalleryBlock,
          contains('srcFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);'),
        );
        expect(
          saveGalleryBlock,
          contains('await fs.copyFile(srcFile.fd, destFile.fd);'),
        );

        final exportBlock = _extractBlock(
          src,
          'private async exportFile(',
          'private async saveBytes(',
        );
        expect(
          exportBlock,
          contains("if (sourcePath.startsWith('file://'))"),
        );
        expect(
          exportBlock,
          contains('await fs.copyFile(srcFile.fd, targetFile.fd);'),
        );
      },
    );
  });

  group('Wave AU2: Audio Player & Articles/Opus/ArticleList', () {
    test(
      'audio controllers copy playlist via List<BiliDownloadEntryInfo>.of, pass vid: no in options & Media.extras, and check isUgc => itemType == 1',
      () {
        final offlineSrc = _resolveRepoFile(
          'lib/pages/audio/offline_controller.dart',
        ).readAsStringSync();
        expect(offlineSrc, contains('List<BiliDownloadEntryInfo>.of(source)'));

        final onlineSrc = _resolveRepoFile(
          'lib/pages/audio/online_controller.dart',
        ).readAsStringSync();
        expect(onlineSrc, contains('bool get isUgc => itemType == 1;'));

        final baseSrc = _resolveRepoFile(
          'lib/pages/audio/base_controller.dart',
        ).readAsStringSync();
        final openMediaBlock = _extractBlock(
          baseSrc,
          'Future<void> onOpenMedia(',
          'void updatePlaybackState(',
        );
        expect(
          openMediaBlock,
          contains("const {'vid': 'no'}"),
        );
        expect(
          openMediaBlock,
          contains("Media(url, start: start, extras: mediaExtras)"),
        );
        final initPlayerBlock = _extractBlock(
          baseSrc,
          'Future<void> _initPlayer() async {',
          'bool playPrev();',
        );
        expect(initPlayerBlock, contains("'vid': 'no',"));
      },
    );

    test(
      'audio/view.dart deletes tagged controller in dispose(), provides Image.file errorBuilder, and uses ConstrainedBox(minHeight)',
      () {
        final src = _resolveRepoFile(
          'lib/pages/audio/view.dart',
        ).readAsStringSync();

        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'void didChangeDependencies()',
        );
        expect(
          disposeBlock,
          contains('Get.delete<OnlineAudioController>(tag: _tag);'),
        );
        expect(
          disposeBlock,
          contains('Get.delete<OfflineAudioController>(tag: _tag);'),
        );

        final offlineInfoBlock = _extractBlock(
          src,
          'Widget _buildOfflineInfo() {',
          'Widget _buildOnlineInfo() {',
        );
        expect(offlineInfoBlock, contains('Image.file('));
        expect(offlineInfoBlock, contains('errorBuilder:'));

        final actionsBlock = _extractBlock(
          src,
          'Widget _buildActions(DetailItem audioItem) {',
          'void _onDragStart(',
        );
        expect(actionsBlock, contains('ConstrainedBox('));
        expect(actionsBlock, contains('constraints: const BoxConstraints(minHeight:'));

        final durationBlock = _extractBlock(
          src,
          'Widget _buildDuration() {',
          'Widget _buildControls() {',
        );
        expect(durationBlock, contains('ConstrainedBox('));
        expect(durationBlock, contains('constraints: const BoxConstraints(minHeight:'));
      },
    );

    test(
      'article/view.dart caps long-pic pixels in _buildImageGallery and opus_content.dart preserves isQuote + dark/day image fallback',
      () {
        final articleSrc = _resolveRepoFile(
          'lib/pages/article/view.dart',
        ).readAsStringSync();
        expect(
          articleSrc,
          contains('static const int _kMaxLongPicPixels = 1048576;'),
        );
        final galleryBlock = _extractBlock(
          articleSrc,
          'Widget _buildImageGallery(List<Pic> pics) {',
          'Widget? _buildAuthor() {',
        );
        expect(galleryBlock, contains('_kMaxLongPicPixels * picW / picH'));

        final opusSrc = _resolveRepoFile(
          'lib/pages/article/widgets/opus_content.dart',
        ).readAsStringSync();
        final quoteBlock = _extractBlock(
          opusSrc,
          'else if (element.blockquote?.children case final children?)',
          'Widget widget = ManagedRichText(',
        );
        expect(quoteBlock, contains('isQuote: isQuote,'));

        final blockedBlock = _extractBlock(
          opusSrc,
          'Widget moduleBlockedItem(',
          'Widget opusCollection(',
        );
        expect(
          blockedBlock,
          contains('bgImg.imgDark?.isNotEmpty == true ? bgImg.imgDark : bgImg.imgDay'),
        );
        expect(
          blockedBlock,
          contains('bgImg.imgDay?.isNotEmpty == true ? bgImg.imgDay : bgImg.imgDark'),
        );
        expect(
          blockedBlock,
          contains('icon.imgDark?.isNotEmpty == true ? icon.imgDark : icon.imgDay'),
        );
        expect(
          blockedBlock,
          contains('icon.imgDay?.isNotEmpty == true ? icon.imgDay : icon.imgDark'),
        );
      },
    );

    test(
      'article_list/view.dart shows pinned SliverAppBar fallback with title 专栏文集 when item is null',
      () {
        final src = _resolveRepoFile(
          'lib/pages/article_list/view.dart',
        ).readAsStringSync();

        final headerBlock = _extractBlock(
          src,
          'Widget _buildHeader(ArticleListInfo? item) {',
          'return SliverAppBar.medium(',
        );
        expect(headerBlock, contains('if (item == null)'));
        expect(headerBlock, contains('const SliverAppBar('));
        expect(headerBlock, contains('pinned: true,'));
        expect(headerBlock, contains("title: Text('专栏文集'),"));
      },
    );
  });

  group('Wave AU3: PGC, PopularSeries, Rank & Live Feed/Area', () {
    test(
      'pgc timeline non-empty fallback, PgcIndexPage Get.delete, PgcReviewController _pendingVotes, and PgcReviewPostPanel SingleChildScrollView',
      () {
        final pgcSrc = _resolveRepoFile(
          'lib/pages/pgc/controller.dart',
        ).readAsStringSync();
        expect(
          pgcSrc,
          contains('(list1 != null && list1.isNotEmpty) ? list1 : list2'),
        );

        final pgcIndexSrc = _resolveRepoFile(
          'lib/pages/pgc_index/view.dart',
        ).readAsStringSync();
        final indexDispose = _extractBlock(
          pgcIndexSrc,
          'void dispose() {',
          'bool get wantKeepAlive',
        );
        expect(
          indexDispose,
          contains('Get.delete<PgcIndexController>(tag: _tag);'),
        );

        final reviewCtrSrc = _resolveRepoFile(
          'lib/pages/pgc_review/child/controller.dart',
        ).readAsStringSync();
        expect(reviewCtrSrc, contains('final Set<int> _pendingVotes = {};'));
        expect(reviewCtrSrc, contains('if (!_pendingVotes.add(reviewId)) return;'));
        expect(reviewCtrSrc, contains('_pendingVotes.remove(reviewId);'));

        final reviewPostSrc = _resolveRepoFile(
          'lib/pages/pgc_review/post/view.dart',
        ).readAsStringSync();
        expect(reviewPostSrc, contains('SingleChildScrollView('));
        expect(reviewPostSrc, contains('bool _isPosting = false;'));
      },
    );

    test(
      'PopularSeriesController guards _isLoadingSeries + empty seriesList fallback in onRefresh(), and ZonePage deletes ZoneController',
      () {
        final seriesSrc = _resolveRepoFile(
          'lib/pages/popular_series/controller.dart',
        ).readAsStringSync();
        expect(seriesSrc, contains('bool _isLoadingSeries = false;'));
        final getSeriesBlock = _extractBlock(
          seriesSrc,
          'Future<void> _getSeriesList() async {',
          'List<HotVideoItemModel>? getDataList(',
        );
        expect(getSeriesBlock, contains('if (_isLoadingSeries) return;'));
        expect(getSeriesBlock, contains('_isLoadingSeries = false;'));

        final refreshBlock = _extractBlock(
          seriesSrc,
          'Future<void> onRefresh() {',
          'Future<void> onReload() {',
        );
        expect(refreshBlock, contains('if (seriesList.isNullOrEmpty)'));
        expect(refreshBlock, contains('return _getSeriesList();'));

        final zoneSrc = _resolveRepoFile(
          'lib/pages/rank/zone/view.dart',
        ).readAsStringSync();
        final zoneDispose = _extractBlock(
          zoneSrc,
          'void dispose() {',
          'bool get wantKeepAlive',
        );
        expect(zoneDispose, contains('Get.delete<ZoneController>(tag: _tag);'));
      },
    );

    test(
      'live/controller.dart checks hasMore == 0 outside isRefresh and resets queryTop(), and live/view.dart builds gridDelegate in didChangeDependencies',
      () {
        final ctrSrc = _resolveRepoFile(
          'lib/pages/live/controller.dart',
        ).readAsStringSync();

        final handleBlock = _extractBlock(
          ctrSrc,
          'bool customHandleResponse(bool isRefresh, Success response) {',
          'Future<LoadingState> customGetData() {',
        );
        final hasMoreIdx = handleBlock.indexOf(
          'if (res is LiveIndexData && res.hasMore == 0)',
        );
        final isRefreshIdx = handleBlock.indexOf('if (isRefresh) {');
        expect(hasMoreIdx, isNonNegative);
        expect(isRefreshIdx, greaterThan(hasMoreIdx));

        final queryTopBlock = _extractBlock(
          ctrSrc,
          'Future<void> queryTop() async {',
          'void onSelectArea(',
        );
        expect(
          queryTopBlock,
          contains('else if (areaIndex.value != 0)'),
        );
        expect(queryTopBlock, contains('areaIndex.value = 0;'));
        expect(queryTopBlock, contains('areaId = null;'));
        expect(queryTopBlock, contains('parentAreaId = null;'));
        expect(queryTopBlock, contains('sortType = null;'));
        expect(queryTopBlock, contains('newTags = null;'));
        expect(queryTopBlock, contains('tagIndex.value = 0;'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/live/view.dart',
        ).readAsStringSync();
        final depsBlock = _extractBlock(
          viewSrc,
          'void didChangeDependencies() {',
          'Widget build(BuildContext context) {',
        );
        expect(depsBlock, contains('gridDelegate = SliverGridDelegateWithExtentAndRatio('));
      },
    );

    test(
      'live_item_app, live_area, live_area_detail, and live_follow harden systemCover, Flexible areaName, Get.delete, and didChangeDependencies',
      () {
        final itemAppSrc = _resolveRepoFile(
          'lib/pages/live/widgets/live_item_app.dart',
        ).readAsStringSync();
        expect(
          itemAppSrc,
          contains('showFirstFrame && item.systemCover?.isNotEmpty == true'),
        );
        final appStatBlock = _extractBlock(itemAppSrc, 'Widget videoStat() {', '}');
        expect(appStatBlock, contains('Flexible('));
        expect(appStatBlock, contains('item.areaName'));

        final areaSrc = _resolveRepoFile(
          'lib/pages/live_area/view.dart',
        ).readAsStringSync();
        final areaDeps = _extractBlock(
          areaSrc,
          'void didChangeDependencies() {',
          'Widget build(BuildContext context) {',
        );
        expect(areaDeps, contains('_tagMainAxisExtent ='));

        final areaChildSrc = _resolveRepoFile(
          'lib/pages/live_area_detail/child/view.dart',
        ).readAsStringSync();
        final areaChildDeps = _extractBlock(
          areaChildSrc,
          'void didChangeDependencies() {',
          'void initState() {',
        );
        expect(
          areaChildDeps,
          contains('gridDelegate = SliverGridDelegateWithExtentAndRatio('),
        );
        final areaChildDispose = _extractBlock(
          areaChildSrc,
          'void dispose() {',
          'Widget build(BuildContext context) {',
        );
        expect(
          areaChildDispose,
          contains('Get.delete<LiveAreaChildController>(tag: _tag);'),
        );

        final followViewSrc = _resolveRepoFile(
          'lib/pages/live_follow/view.dart',
        ).readAsStringSync();
        final followDeps = _extractBlock(
          followViewSrc,
          'void didChangeDependencies() {',
          'Widget build(BuildContext context) {',
        );
        expect(
          followDeps,
          contains('gridDelegate = SliverGridDelegateWithExtentAndRatio('),
        );

        final itemFollowSrc = _resolveRepoFile(
          'lib/pages/live_follow/widgets/live_item_follow.dart',
        ).readAsStringSync();
        final followStatBlock = _extractBlock(
          itemFollowSrc,
          'Widget videoStat() {',
          'textSmall',
        );
        expect(followStatBlock, contains('Flexible('));
        expect(followStatBlock, contains('liveItem.areaName'));
      },
    );
  });

  group('Wave AU4 & AU5: Login, Composers, Dynamics Detail & Topic', () {
    test(
      'login/controller.dart & login/view.dart enforce _persistAndBindAccount, _applyAccountModes, re-entrancy guards, Navigator.pop, and await saveByteImg',
      () {
        final ctrSrc = _resolveRepoFile(
          'lib/pages/login/controller.dart',
        ).readAsStringSync();

        expect(ctrSrc, contains('bool _isSubmitting = false;'));
        expect(ctrSrc, contains('bool _isSendingSms = false;'));
        expect(ctrSrc, contains('bool _isRefreshingQr = false;'));
        expect(
          ctrSrc,
          contains('Future<void> _persistAndBindAccount(LoginAccount account)'),
        );
        expect(
          ctrSrc,
          contains('static Future<void> _applyAccountModes('),
        );
        expect(ctrSrc, contains('Navigator.of(context).pop()'));

        final viewSrc = _resolveRepoFile(
          'lib/pages/login/view.dart',
        ).readAsStringSync();
        expect(viewSrc, contains('await ImageUtils.saveByteImg('));
      },
    );

    test(
      'common_rich_text_pub_page.dart handles invalid selection append, _uploadCancelToken disposal, sublist cleanup, and imageList.indexOf',
      () {
        final src = _resolveRepoFile(
          'lib/pages/common/publish/common_rich_text_pub_page.dart',
        ).readAsStringSync();

        expect(src, contains('CancelToken? _uploadCancelToken;'));
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'void didChangeDependencies()',
        );
        expect(disposeBlock, contains('_uploadCancelToken?.cancel();'));

        final cropBlock = _extractBlock(
          src,
          'Future<void> onCropImage(int index, PicModel image) async {',
          'void onPickImageThrottle(',
        );
        expect(cropBlock, contains('final targetIndex = imageList.indexOf(image);'));

        final pickBlock = _extractBlock(
          src,
          'Future<void> _onPickImage([VoidCallback? callback]) async {',
          'void onChooseEmote(',
        );
        expect(pickBlock, contains('pickedFiles.sublist(i)'));

        final insertBlock = _extractBlock(
          src,
          'void onInsertText(',
          'void onSave() =>',
        );
        expect(
          insertBlock,
          contains('if (selection.isValid || oldValue.text.isNotEmpty)'),
        );
        expect(insertBlock, contains('if (!selection.isValid)'));
        expect(insertBlock, contains('RichTextEditingDeltaInsertion('));
      },
    );

    test(
      'reply_new/view.dart and dynamics_create/view.dart wire popScope and ReplyPage guards _isCapturingScreenshot',
      () {
        final replySrc = _resolveRepoFile(
          'lib/pages/video/reply_new/view.dart',
        ).readAsStringSync();
        expect(replySrc, contains('bool _isCapturingScreenshot = false;'));
        expect(replySrc, contains('if (_isCapturingScreenshot) return;'));
        expect(replySrc, contains('popScope('));
        expect(replySrc, contains('canPop: panelType.value == .none,'));

        final createSrc = _resolveRepoFile(
          'lib/pages/dynamics_create/view.dart',
        ).readAsStringSync();
        expect(createSrc, contains('popScope('));
        expect(createSrc, contains('canPop: panelType.value == .none,'));
      },
    );

    test(
      'dynamics_repost/view.dart wires popScope, onChanged, await _replyIfNeeded() in Success, and vote/reserve controllers guard _isSubmitting',
      () {
        final repostSrc = _resolveRepoFile(
          'lib/pages/dynamics_repost/view.dart',
        ).readAsStringSync();
        expect(repostSrc, contains('popScope('));
        expect(repostSrc, contains('canPop: panelType.value == .none,'));

        final editBlock = _extractBlock(
          repostSrc,
          'Widget _buildEditWidget() => RichTextField(',
          'Widget _buildAppBar()',
        );
        expect(editBlock, contains('onChanged: onChanged,'));

        final publishBlock = _extractBlock(
          repostSrc,
          'Future<void> onCustomPublish({List? pictures}) async {',
          'void onSave() {}',
        );
        final successBlock = _extractBlock(
          publishBlock,
          'if (res case Success(:final response)) {',
          '} else {',
        );
        expect(successBlock, contains('await _replyIfNeeded();'));

        final voteSrc = _resolveRepoFile(
          'lib/pages/dynamics_create_vote/controller.dart',
        ).readAsStringSync();
        expect(voteSrc, contains('bool _isSubmitting = false;'));
        expect(voteSrc, contains('if (_isSubmitting) return;'));

        final reserveSrc = _resolveRepoFile(
          'lib/pages/dynamics_create_reserve/controller.dart',
        ).readAsStringSync();
        expect(reserveSrc, contains('bool _isSubmitting = false;'));
        expect(reserveSrc, contains('if (_isSubmitting) return;'));
      },
    );

    test(
      'dynamics_detail/view.dart strips @ rawText safely and guards replyInfo with controller.oid != 0 && controller.replyType != 0',
      () {
        final src = _resolveRepoFile(
          'lib/pages/dynamics_detail/view.dart',
        ).readAsStringSync();

        final stripBlock = _extractBlock(
          src,
          'static String _stripAtRawText(String origText) {',
          'PreferredSizeWidget _buildAppBar()',
        );
        expect(stripBlock, contains("if (result.startsWith('@'))"));
        expect(stripBlock, contains("if (result.endsWith(' '))"));
        expect(src, contains('rawText: _stripAtRawText(origText),'));

        final replyInfoBlock = _extractBlock(
          src,
          'replyInfo:',
          'mentionItem:',
        );
        expect(replyInfoBlock, contains('controller.oid != 0 &&'));
        expect(replyInfoBlock, contains('controller.replyType != 0'));
        expect(src, contains('bool _isLiking = false;'));
      },
    );

    test(
      'dynamics_topic view & controller guard topicItem != null, encode query component, guard isLoading/fav/like/fold, and check foldCardItem != null',
      () {
        final viewSrc = _resolveRepoFile(
          'lib/pages/dynamics_topic/view.dart',
        ).readAsStringSync();
        expect(
          viewSrc,
          contains('Success(:final response) when response?.topicItem != null =>'),
        );
        expect(
          viewSrc,
          contains('Uri.encodeQueryComponent(_controller.topicName)'),
        );

        final ctrSrc = _resolveRepoFile(
          'lib/pages/dynamics_topic/controller.dart',
        ).readAsStringSync();
        expect(ctrSrc, contains('bool _isFavLoading = false;'));
        expect(ctrSrc, contains('bool _isLikeLoading = false;'));
        expect(ctrSrc, contains('bool _isFolding = false;'));

        final refreshBlock = _extractBlock(
          ctrSrc,
          'Future<void> onRefresh() {',
          'Future<void> onReload() {',
        );
        expect(refreshBlock, contains('if (isLoading) return Future.syncValue(null);'));

        final foldBlock = _extractBlock(
          ctrSrc,
          'Future<void> topicFold() async {',
          '_isFolding = false;',
        );
        expect(foldBlock, contains('if (_isFolding) return;'));
        expect(
          foldBlock,
          contains('if (data.isNotEmpty && data.last.foldCardItem != null)'),
        );
      },
    );
  });

  group('Wave AU6: MsgFeed, Follow, Fans & Mine', () {
    test(
      'like_me, like_detail, and mine controllers guard onRefresh with isLoading and dedup notice updates with _updatingNoticeIds',
      () {
        final likeMeSrc = _resolveRepoFile(
          'lib/pages/msg_feed_top/like_me/controller.dart',
        ).readAsStringSync();
        final likeMeRefresh = _extractBlock(
          likeMeSrc,
          'Future<void> onRefresh() {',
          'Future<LoadingState<MsgLikeData>> customGetData()',
        );
        expect(likeMeRefresh, contains('if (isLoading) return Future.syncValue(null);'));
        expect(likeMeSrc, contains('final Set<dynamic> _updatingNoticeIds = {};'));
        expect(likeMeSrc, contains('if (id == null || !_updatingNoticeIds.add(id)) return;'));

        final likeDetailSrc = _resolveRepoFile(
          'lib/pages/msg_feed_top/like_detail/controller.dart',
        ).readAsStringSync();
        final likeDetailRefresh = _extractBlock(
          likeDetailSrc,
          'Future<void> onRefresh() {',
          'Future<LoadingState<MsgLikeDetailData>> customGetData()',
        );
        expect(likeDetailRefresh, contains('if (isLoading) return Future.syncValue(null);'));

        final mineSrc = _resolveRepoFile(
          'lib/pages/mine/controller.dart',
        ).readAsStringSync();
        final mixinRefresh = _extractBlock(
          mineSrc,
          'mixin MineRefreshMixin<R, T> on CommonListController<R, T> {',
          'class FavCtr',
        );
        expect(mixinRefresh, contains('if (isLoading) return Future.syncValue(null);'));

        final historyRefresh = _extractBlock(
          mineSrc,
          'class HistoryCtr',
          'class LaterCtr',
        );
        expect(historyRefresh, contains('if (isLoading) return Future.syncValue(null);'));
      },
    );

    test(
      'follow view/controller & follow_tag_sort key children by ValueKey(item?.tagid), delete FollowChildController, guard _pendingTagIds, _isSubmitting, and isClosed',
      () {
        final followViewSrc = _resolveRepoFile(
          'lib/pages/follow/view.dart',
        ).readAsStringSync();
        expect(followViewSrc, contains('key: ValueKey(item?.tagid),'));

        final followCtrSrc = _resolveRepoFile(
          'lib/pages/follow/controller.dart',
        ).readAsStringSync();
        expect(followCtrSrc, contains('final Set<int?> _pendingTagIds = {};'));
        expect(
          followCtrSrc,
          contains('Get.delete<FollowChildController>(tag: childTag);'),
        );

        final sortSrc = _resolveRepoFile(
          'lib/pages/follow_tag_sort/view.dart',
        ).readAsStringSync();
        expect(sortSrc, contains('bool _isSubmitting = false;'));
        expect(sortSrc, contains('if (_isSubmitting) return;'));
        expect(sortSrc, contains('if (widget.controller.isClosed) return;'));
      },
    );

    test(
      'fan/controller.dart guards onRemoveFan with _removingMids and decrements total.value--',
      () {
        final fanSrc = _resolveRepoFile(
          'lib/pages/fan/controller.dart',
        ).readAsStringSync();
        expect(fanSrc, contains('final Set<int> _removingMids = {};'));
        final removeBlock = _extractBlock(
          fanSrc,
          'Future<void> onRemoveFan(int index, int mid) async {',
          '_removingMids.remove(mid);',
        );
        expect(removeBlock, contains('if (!_removingMids.add(mid)) return;'));
        expect(removeBlock, contains('if (total.value > 0)'));
        expect(removeBlock, contains('total.value--;'));
      },
    );
  });

  group('Wave AU7: Custom RenderObjects, Marquee, RefreshIndicator, MiniScaffold', () {
    testWidgets(
      'SliverFixedWrap lays out 24 items inside CustomScrollView and scrolls to bottom and back without paintExtent > maxPaintExtent crash',
      (WidgetTester tester) async {
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 220,
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    SliverFixedWrap(
                      mainAxisExtent: 36,
                      spacing: 8,
                      runSpacing: 8,
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => SizedBox(
                          width: 60.0 + (index % 4) * 28.0,
                          height: 36,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(color: Colors.blue),
                            child: Center(child: Text('Item $index')),
                          ),
                        ),
                        childCount: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(scrollController.position.maxScrollExtent, greaterThan(0));

        // Scroll all the way to the bottom and verify the last item renders cleanly.
        scrollController.jumpTo(scrollController.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Item 23'), findsOneWidget);

        // Scroll back to top cleanly.
        scrollController.jumpTo(0);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Item 0'), findsOneWidget);
      },
    );

    testWidgets(
      'Marquee mounts, resizes, ticks, and unmounts cleanly with constant isRepaintBoundary == true',
      (WidgetTester tester) async {
        double boxWidth = 100;
        late StateSetter outerSetState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  outerSetState = setState;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: boxWidth,
                        height: 28,
                        child: const MarqueeText(
                          'Very long scrolling title that overflows 100px width easily',
                          spacing: 24,
                          velocity: 40,
                        ),
                      ),
                      SizedBox(
                        width: boxWidth,
                        height: 28,
                        child: const BounceMarquee(
                          velocity: 30,
                          spacing: 16,
                          child: Text(
                            'Bouncing marquee content longer than container width',
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);

        final normalRender = tester.renderObject<MarqueeRender>(
          find.byType(NormalMarquee),
        );
        final bounceRender = tester.renderObject<MarqueeRender>(
          find.byType(BounceMarquee),
        );
        expect(normalRender.isRepaintBoundary, isTrue);
        expect(bounceRender.isRepaintBoundary, isTrue);

        // Advance marquee animation frames.
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        // Resize wide enough so text no longer overflows, then narrow again.
        outerSetState(() => boxWidth = 800);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        expect(normalRender.isRepaintBoundary, isTrue);
        expect(bounceRender.isRepaintBoundary, isTrue);

        outerSetState(() => boxWidth = 80);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        // Unmount cleanly without leaking tickers.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'sliver_persistent_header.dart returns bool from updateChildIfNeeded + uses calculateCacheOffset, and sliver_floating_header.dart lays out child before height read',
      () {
        final persistentSrc = _resolveRepoFile(
          'lib/common/widgets/dynamic_sliver_app_bar/rendering/sliver_persistent_header.dart',
        ).readAsStringSync();
        expect(persistentSrc, contains('bool updateChildIfNeeded('));
        expect(
          persistentSrc,
          contains('cacheExtent: calculateCacheOffset(constraints, from: 0.0, to: childExtent),'),
        );

        final floatingSrc = _resolveRepoFile(
          'lib/common/widgets/sliver/sliver_floating_header.dart',
        ).readAsStringSync();
        final layoutBlock = _extractBlock(
          floatingSrc,
          'void performLayout() {',
          'final double paintExtent =',
        );
        final layoutIdx = layoutBlock.indexOf(
          'child.layout(constraints.asBoxConstraints(), parentUsesSize: true);',
        );
        final heightIdx = layoutBlock.indexOf(
          'final double childExtent = child.size.height;',
        );
        final needsUpdateIdx = layoutBlock.indexOf(
          'floatingHeaderNeedsToBeUpdated(childExtent)',
        );
        expect(layoutIdx, isNonNegative);
        expect(heightIdx, greaterThan(layoutIdx));
        expect(needsUpdateIdx, greaterThan(heightIdx));
      },
    );

    test(
      'chat_list_view.dart preserves null offset and refresh_indicator.dart guards scrollDelta/Axis.vertical/completer with ZERO haptics',
      () {
        final chatSrc = _resolveRepoFile(
          'lib/common/widgets/flutter/chat_list_view.dart',
        ).readAsStringSync();
        expect(
          chatSrc,
          contains('return offset == null ? null : offset + _closeToTrailingDistance;'),
        );

        final refreshSrc = _resolveRepoFile(
          'lib/common/widgets/flutter/refresh_indicator.dart',
        ).readAsStringSync();
        expect(refreshSrc, contains('Completer<void>? _pendingRefreshCompleter;'));
        expect(refreshSrc, contains('notification.metrics.axis == Axis.vertical'));
        expect(refreshSrc, contains('final delta = notification.scrollDelta;'));
        expect(refreshSrc, contains('if (delta != null)'));
        final disposeBlock = _extractBlock(
          refreshSrc,
          'void dispose() {',
          'void _setupColorTween()',
        );
        expect(disposeBlock, contains('_pendingRefreshCompleter'));
        expect(disposeBlock, contains('completer.complete();'));

        // Policy invariant: ZERO haptics in RefreshIndicator.
        expect(refreshSrc, isNot(contains('HapticFeedback')));
        expect(refreshSrc, isNot(contains('feedBack')));
      },
    );

    test(
      'mini_scaffold.dart uses ModalRoute.of(context) and bottom_sheet.dart updates mutable dragHeight in didUpdateWidget',
      () {
        final miniSrc = _resolveRepoFile(
          'lib/common/widgets/scaffold/mini_scaffold.dart',
        ).readAsStringSync();
        expect(miniSrc, contains('final ModalRoute<dynamic>? route = ModalRoute.of(context);'));
        expect(miniSrc, isNot(contains('Get.routing.route')));

        final sheetSrc = _resolveRepoFile(
          'lib/common/widgets/scaffold/bottom_sheet.dart',
        ).readAsStringSync();
        final updateBlock = _extractBlock(
          sheetSrc,
          'void didUpdateWidget(BottomSheet_ oldWidget) {',
          'void dispose()',
        );
        expect(
          updateBlock,
          contains('_verticalDragGestureRecognizer?.dragHeight = widget.dragHeight;'),
        );
        expect(sheetSrc, contains('double dragHeight;'));
      },
    );

    testWidgets(
      'paragraph_more marks needsPaint, TranslucentRow updates extraWidth, and FloatingNavigationBar syncs animation updates cleanly',
      (WidgetTester tester) async {
        final paraSrc = _resolveRepoFile(
          'lib/common/widgets/text_more/paragraph_more.dart',
        ).readAsStringSync();
        final setTextBlock = _extractBlock(
          paraSrc,
          'void setText(({InlineSpan text, Color primary}) params) {',
          'void performLayout()',
        );
        expect(setTextBlock, contains('markNeedsPaint();'));

        final rowSrc = _resolveRepoFile(
          'lib/common/widgets/translucent_row.dart',
        ).readAsStringSync();
        final rowUpdateBlock = _extractBlock(
          rowSrc,
          'void updateRenderObject(',
          'class RenderTranslucentRow',
        );
        expect(rowUpdateBlock, contains('renderObject.extraWidth = extraWidth;'));

        final navSrc = _resolveRepoFile(
          'lib/common/widgets/floating_navigation_bar.dart',
        ).readAsStringSync();
        expect(navSrc, contains('onTap != oldWidget.onTap;'));
        expect(navSrc, contains('void _syncStatus(AnimationStatus status)'));

        // Behavioral check: TranslucentRow updates extraWidth and FloatingNavigationBar switches index cleanly.
        var selectedIndex = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const TranslucentRow(
                    extraWidth: 24,
                    children: [SizedBox(width: 40, height: 20)],
                  ),
                  FloatingNavigationBar(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (i) => selectedIndex = i,
                    destinations: const [
                      FloatingNavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: '首页',
                      ),
                      FloatingNavigationDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: '我的',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const TranslucentRow(
                    extraWidth: 80,
                    children: [SizedBox(width: 40, height: 20)],
                  ),
                  FloatingNavigationBar(
                    selectedIndex: 1,
                    onDestinationSelected: (i) => selectedIndex = i,
                    destinations: const [
                      FloatingNavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: '首页',
                      ),
                      FloatingNavigationDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: '我的',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final renderRow = tester.renderObject<RenderTranslucentRow>(
          find.byType(TranslucentRow),
        );
        expect(renderRow.extraWidth, 80);
      },
    );
  });

  group('Wave AU8: PlayerBar, Progress/Image RenderObjects, Core Utils & Dialogs', () {
    test(
      'DurationUtils.formatDuration & formatTimeDuration handle negative, NaN/infinity, and 59.9999 carry-over cleanly',
      () {
        expect(DurationUtils.formatDuration(-1), '00:00');
        expect(DurationUtils.formatDuration(-5.5), '00:00');
        expect(DurationUtils.formatDuration(double.nan), '00:00');
        expect(DurationUtils.formatDuration(double.infinity), '00:00');
        expect(DurationUtils.formatDuration(double.negativeInfinity), '00:00');
        // Must carry rounded milliseconds into the next minute rather than emitting 00:60.000.
        expect(DurationUtils.formatDuration(59.9999), '01:00.000');
        expect(DurationUtils.formatDuration(3599.9999), '01:00:00.000');
        expect(
          DurationUtils.formatTimeDuration(const Duration(seconds: -5)),
          '',
        );
      },
    );

    testWidgets(
      'num_ext.dart guards formatSize for negative/NaN/infinity and ensures cacheSize never returns 0',
      (WidgetTester tester) async {
        expect((-1).formatSize, '0.00B');
        expect((-1024).formatSize, '0.00B');
        expect(double.nan.formatSize, '0.00B');
        expect(double.infinity.formatSize, '0.00B');
        expect(double.negativeInfinity.formatSize, '0.00B');

        int? tinyCache;
        int? normalCache;
        int? nanCache;
        int? negCache;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2.0),
            child: Builder(
              builder: (context) {
                tinyCache = 0.001.cacheSize(context);
                normalCache = 100.cacheSize(context);
                nanCache = double.nan.cacheSize(context);
                negCache = (-10).cacheSize(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(tinyCache, isNot(equals(0)));
        expect(tinyCache, isNull);
        expect(normalCache, 200);
        expect(nanCache, isNull);
        expect(negCache, isNull);
      },
    );

    testWidgets(
      'VideoProgressIndicator and LoadingIndicator handle double.nan and non-finite progress with zero exceptions',
      (WidgetTester tester) async {
        for (final value in const <double>[
          double.nan,
          double.infinity,
          double.negativeInfinity,
          -0.5,
          0.0,
          0.5,
          1.5,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    SizedBox(
                      width: 200,
                      height: 8,
                      child: VideoProgressIndicator(
                        color: Colors.pink,
                        backgroundColor: Colors.grey,
                        progress: value,
                      ),
                    ),
                    Semantics(
                      textDirection: TextDirection.ltr,
                      child: LoadingIndicator(
                        size: 40,
                        progress: value,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Failed for progress=$value',
          );
        }
      },
    );

    testWidgets(
      'player_bar.dart applies _transform in applyPaintTransform and audio_video_progress_bar.dart resets _thumbValue on drag finish',
      (WidgetTester tester) async {
        final playerBarSrc = _resolveRepoFile(
          'lib/common/widgets/player_bar.dart',
        ).readAsStringSync();
        final applyBlock = _extractBlock(
          playerBarSrc,
          'void applyPaintTransform(RenderBox child, Matrix4 transform) {',
          'class PlayerBarConstraints',
        );
        expect(applyBlock, contains('..multiply(_transform!)'));
        expect(applyBlock, contains('..translateByDouble(offset.dx, offset.dy, 0, 1);'));

        final progressBarSrc = _resolveRepoFile(
          'lib/common/widgets/progress_bar/audio_video_progress_bar.dart',
        ).readAsStringSync();
        final finishDragBlock = _extractBlock(
          progressBarSrc,
          'void _finishDrag() {',
          'int _currentThumbDuration()',
        );
        expect(finishDragBlock, contains('_thumbValue = _proportionOfTotal(_progress);'));

        // Behavioral check: PlayerBar scales down cleanly when left+right exceed maxWidth.
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 120,
                height: 48,
                child: PlayerBar(
                  left: SizedBox(width: 100, height: 32),
                  right: SizedBox(width: 100, height: 32),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'opus_image_layout, image_save_layout, scale_app, and horizontal_drag_gesture_recognizer guard non-finite dimensions and dpr',
      (WidgetTester tester) async {
        final opusLayoutSrc = _resolveRepoFile(
          'lib/common/widgets/image/opus_image_layout.dart',
        ).readAsStringSync();
        expect(opusLayoutSrc, contains('final hasValidWidth = _width.isFinite && _width > 0;'));
        expect(
          opusLayoutSrc,
          contains('final hasValidSize = hasValidWidth && _height.isFinite && _height > 0;'),
        );

        // Behavioral check: OpusImageLayout handles 0 / NaN dimensions without NaN Size crash.
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 240,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OpusImageLayout(
                      width: 0,
                      height: 0,
                      child: SizedBox.expand(),
                    ),
                    OpusImageLayout(
                      width: double.nan,
                      height: double.infinity,
                      child: SizedBox.expand(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        final imageSaveSrc = _resolveRepoFile(
          'lib/common/widgets/image/image_save_layout.dart',
        ).readAsStringSync();
        expect(imageSaveSrc, contains('final double width = math.max('));

        final scaleAppSrc = _resolveRepoFile(
          'lib/common/widgets/scale_app.dart',
        ).readAsStringSync();
        expect(
          scaleAppSrc,
          contains('view.devicePixelRatio > 0 && view.devicePixelRatio.isFinite'),
        );
        expect(
          scaleAppSrc,
          contains('rawDpr != null && rawDpr > 0 && rawDpr.isFinite'),
        );

        final hDragSrc = _resolveRepoFile(
          'lib/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart',
        ).readAsStringSync();
        expect(
          hDragSrc,
          contains('view.devicePixelRatio > 0 && view.devicePixelRatio.isFinite'),
        );
      },
    );

    test(
      'config_archive.dart builds newSet before clear(), and dialog/report.dart & dialog/export_import.dart guard submitting',
      () {
        final archiveSrc = _resolveRepoFile(
          'lib/utils/config_archive.dart',
        ).readAsStringSync();
        final blacklistBlock = _extractBlock(
          archiveSrc,
          'static void _importBlacklist(List<dynamic> list) {',
          'static Future<void> _importReply(',
        );
        final newSetIdx = blacklistBlock.indexOf('final newSet = Set<int>.from(list);');
        final clearIdx = blacklistBlock.indexOf('..clear()');
        expect(newSetIdx, isNonNegative);
        expect(clearIdx, greaterThan(newSetIdx));

        final reportSrc = _resolveRepoFile(
          'lib/common/widgets/dialog/report.dart',
        ).readAsStringSync();
        expect(reportSrc, contains('var submitting = false;'));
        expect(reportSrc, contains('if (submitting) return;'));
        expect(reportSrc, contains('if (!popped) submitting = false;'));

        final exportImportSrc = _resolveRepoFile(
          'lib/common/widgets/dialog/export_import.dart',
        ).readAsStringSync();
        final inputBlock = _extractBlock(
          exportImportSrc,
          'void importFromInput<T>(',
          'Future<void> _exportAllDataToArchive()',
        );
        expect(inputBlock, contains('var submitting = false;'));
        expect(inputBlock, contains('if (submitting) return;'));
        expect(inputBlock, contains('if (!popped) submitting = false;'));
      },
    );
  });
}
