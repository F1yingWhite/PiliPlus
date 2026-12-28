import 'dart:async' show Timer;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/common/reply/reply_option_type.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/common/dyn/like_list/controller.dart';
import 'package:PiliPlus/pages/common/dyn/repost_list/controller.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/author_panel.dart';
import 'package:PiliPlus/pages/dynamics_create/view.dart';
import 'package:PiliPlus/pages/dynamics_detail/controller.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/live_follow/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Isolates all HarmonyOS Dynamics page accesses to upstream PiliPlus
/// [DynamicsController], [MainController], [HomeController], and account APIs.
///
/// Keeps upstream controller signatures and GetX lookups behind a single
/// Harmony-owned boundary so upstream refactors only require updating this file.
class HarmonyDynamicsAdapter {
  HarmonyDynamicsAdapter({
    DynamicsController? controller,
    MainController? mainController,
    HomeController? homeController,
  }) : controller = controller ?? Get.putOrFind(DynamicsController.new),
       _mainController = mainController ?? Get.safeFind<MainController>(),
       _homeController = homeController ?? Get.safeFind<HomeController>();

  final DynamicsController controller;
  final MainController? _mainController;
  final HomeController? _homeController;

  /// Primary feed filter tabs exposed in `FloatingDynTypeFilter`.
  ///
  /// Matches upstream `DynamicsTabType` order (`0..3`); index `4`
  /// ([DynamicsTabType.up]) is activated when a specific UP is chosen from the
  /// sidebar.
  static const List<DynamicsTabType> primaryFilterTabs = <DynamicsTabType>[
    DynamicsTabType.all,
    DynamicsTabType.video,
    DynamicsTabType.pgc,
    DynamicsTabType.article,
  ];

  TabController get tabController => controller.tabController;

  ScrollController get upScrollController => controller.scrollController;

  Rx<LoadingState<FollowUpModel>> get upLoadingState => controller.loadingState;

  UpPanelPosition get upPanelPosition => controller.upPanelPosition;

  int get currentMid => controller.currentMid;

  int get hostMid => controller.hostMid;

  bool get showLiveUp => controller.showLiveUp;

  set showLiveUp(bool value) => controller.showLiveUp = value;

  RxString get accountFace => controller.accountService.face;

  RxBool get accountIsLogin => controller.accountService.isLogin;

  int get myMid => Accounts.main.mid;

  bool get isLoggedIn => Accounts.main.isLogin;

  RxDouble? get mainBarOffset => _mainController?.barOffset;

  RxBool? get mainShowBottomBar => _mainController?.showBottomBar;

  RxBool? get homeShowTopBar => _homeController?.showTopBar;

  bool get useMainBottomNav => _mainController?.useBottomNav ?? false;

  RxnString? get unreadMsgCountRx => _mainController?.msgUnReadCount;

  /// Parses `MainController.msgUnReadCount` (`'99+'` or integer string) to an
  /// integer count for `HarmonyHeaderMessageButton`.
  int get unreadMsgCount {
    final raw = _mainController?.msgUnReadCount.value;
    if (raw == null || raw.isEmpty) {
      return 0;
    }
    if (raw.endsWith('+')) {
      return 100;
    }
    return int.tryParse(raw) ?? 0;
  }

  /// Mirrors upstream `DynamicsPage.checkPage` guard so MainApp scroll-bar
  /// hiding only triggers when Dynamics is actually the active tab.
  bool get shouldIgnoreMainScrollCheck {
    final main = _mainController;
    if (main == null || main.navigationBars.isEmpty) {
      return false;
    }
    return main.navigationBars[0] != NavigationBarType.dynamics &&
        main.selectedIndex.value == 0;
  }

  /// Resolves the display name of the currently selected UP (or `null` when
  /// viewing all dynamics or when unavailable).
  String? get selectedUpName {
    final mid = controller.currentMid;
    if (mid <= 0) {
      return null;
    }
    if (mid == Accounts.main.mid) {
      return '我';
    }
    final state = controller.loadingState.value;
    if (state case Success(:final response)) {
      final upList = response.upList;
      if (upList != null) {
        for (final item in upList) {
          if (item.mid == mid) {
            return item.uname;
          }
        }
      }
      final liveList = response.liveUsers?.items;
      if (liveList != null) {
        for (final item in liveList) {
          if (item.mid == mid) {
            return item.uname;
          }
        }
      }
    }
    return null;
  }

  /// Human-friendly label for each primary filter tab.
  String filterTabLabel(DynamicsTabType type) {
    return switch (type) {
      DynamicsTabType.all => '全部',
      DynamicsTabType.video => '视频',
      DynamicsTabType.pgc => '番剧',
      DynamicsTabType.article => '专栏',
      DynamicsTabType.up => 'UP',
    };
  }

  /// Selects a primary feed tab (`0..3`). Tapping the currently active tab
  /// scrolls to top; leaving the single-UP tab resets `currentMid` to `-1`.
  void selectFilterTab(int index) {
    if (index < 0 || index >= primaryFilterTabs.length) {
      return;
    }
    if (controller.currentMid != -1) {
      controller.currentMid = -1;
    }
    if (tabController.index == index && !tabController.indexIsChanging) {
      controller.animateToTop();
      return;
    }
    tabController.animateTo(index);
  }

  /// Selects a specific UP or resets to all dynamics (`mid == -1`).
  ///
  /// Matches `DynamicUpSidebar.ets` toggle semantics: tapping the already
  /// active UP toggles back to all dynamics (`-1`), while tapping `"全部动态"`
  /// refreshes all dynamics.
  void toggleOrSelectUp(UpItem item) {
    feedBack();
    item.hasUpdate = false;
    if (item.mid == -1) {
      controller.onSelectUp(-1);
      return;
    }
    if (controller.currentMid == item.mid) {
      controller.onSelectUp(-1);
    } else {
      controller.onSelectUp(item.mid);
    }
  }

  /// Explicitly selects [mid] (or `-1` for all dynamics) without toggle logic.
  void selectUpMid(int mid) {
    feedBack();
    controller.onSelectUp(mid);
  }

  /// Toggles the collapsible `Live(N)` section on the UP sidebar.
  bool toggleLiveSection() {
    controller.showLiveUp = !controller.showLiveUp;
    return controller.showLiveUp;
  }

  Future<void> onReloadUpList() => controller.onReload();

  Future<void> onLoadMoreUpList() => controller.onLoadMore();

  Future<void> onRefresh() => controller.onRefresh();

  void animateToTop() => controller.animateToTop();

  void openCreateDynamic(BuildContext context) {
    feedBack();
    CreateDynPanel.onCreateDyn(context);
  }

  void openSearch() {
    feedBack();
    Get.toNamed('/search');
  }

  void openMessages() {
    feedBack();
    Get.toNamed('/whisper');
  }

  void openLiveRoom(int? roomId) {
    feedBack();
    PageUtils.toLiveRoom(roomId);
  }

  void openLiveFollowList() {
    feedBack();
    Get.to(const LiveFollowPage());
  }

  void openUserSpace(int mid) {
    if (mid <= 0) {
      return;
    }
    feedBack();
    Get.toNamed('/member?mid=$mid');
  }

  void openLogin() {
    feedBack();
    Get.toNamed('/loginPage');
  }
}

/// Isolates all HarmonyOS Dynamic Detail page accesses to upstream PiliPlus
/// [DynamicDetailController], [DynRepostController], [DynLikeController],
/// [DynamicItemModel], and dynamic edit/repost/like/share operations.
class HarmonyDynamicDetailAdapter {
  HarmonyDynamicDetailAdapter._({
    required this.id,
    required this.controller,
    required this.repostController,
    required this.likeController,
    required this.shouldJumpToCommentOnInit,
  });

  /// Resolves route arguments from `Get.arguments` (or an explicit [item]) and
  /// binds/finds the tagged upstream controllers identically to upstream
  /// `DynamicDetailPage`.
  factory HarmonyDynamicDetailAdapter.fromRoute({
    DynamicItemModel? overrideItem,
    Map<dynamic, dynamic>? overrideArgs,
  }) {
    final dynamic rawArgs = overrideArgs ?? Get.arguments;
    final Map<dynamic, dynamic> argsMap = rawArgs is Map
        ? rawArgs
        : const <dynamic, dynamic>{};
    final DynamicItemModel item =
        overrideItem ??
        (rawArgs is DynamicItemModel
            ? rawArgs
            : argsMap['item'] as DynamicItemModel);
    final id = item.idStr.toString();
    final stat = item.modules.moduleStat;

    final detailController = Get.putOrFind<DynamicDetailController>(
      () => DynamicDetailController(count: stat?.comment?.count ?? -1),
      tag: id,
    );
    final repostController = Get.putOrFind<DynRepostController>(
      () => DynRepostController(id, count: stat?.forward?.count ?? -1),
      tag: id,
    );
    final likeController = Get.putOrFind<DynLikeController>(
      () => DynLikeController(id, count: stat?.like?.count ?? -1),
      tag: id,
    );

    final jumpToComment =
        argsMap['viewComment'] == true || argsMap.containsKey(rootRpIdKey);

    return HarmonyDynamicDetailAdapter._(
      id: id,
      controller: detailController,
      repostController: repostController,
      likeController: likeController,
      shouldJumpToCommentOnInit: jumpToComment,
    );
  }

  final String id;
  final DynamicDetailController controller;
  final DynRepostController repostController;
  final DynLikeController likeController;
  final bool shouldJumpToCommentOnInit;

  DynamicItemModel get dynItem => controller.dynItem;

  set dynItem(DynamicItemModel value) => controller.dynItem = value;

  Map<String, dynamic> get routeArguments => <String, dynamic>{'item': dynItem};

  RxBool get showTitle => controller.showTitle;

  RxInt get replyCount => controller.count;

  RxInt get repostCount => repostController.count;

  RxInt get likeCount => likeController.count;

  Rx<ReplySortType> get sortType => controller.sortType;

  bool get showDynActionBar => controller.showDynActionBar;

  double get ratio => controller.ratio;

  String get authorFace => dynItem.modules.moduleAuthor?.face ?? '';

  String get authorName => dynItem.modules.moduleAuthor?.name ?? '';

  int get authorMid => dynItem.modules.moduleAuthor?.mid ?? 0;

  bool get canOpenAuthorSpace =>
      dynItem.modules.moduleAuthor?.type == 'AUTHOR_TYPE_NORMAL' &&
      authorMid > 0;

  String get authorMeta {
    final author = dynItem.modules.moduleAuthor;
    if (author == null) {
      return '';
    }
    final pubTime = author.pubTs != null
        ? DateFormatUtils.dateFormat(author.pubTs)
        : author.pubTime;
    if (pubTime == null || pubTime.isEmpty) {
      return author.pubAction ?? '';
    }
    final action = author.pubAction;
    if (action != null && action.isNotEmpty) {
      return '$pubTime $action';
    }
    return pubTime;
  }

  void openAuthorSpace() {
    if (!canOpenAuthorSpace) {
      return;
    }
    feedBack();
    Get.toNamed('/member?mid=$authorMid');
  }

  Future<LoadingState> onSetPubSetting(bool isPrivate, Object dynId) =>
      controller.onSetPubSetting(isPrivate, dynId);

  Future<void> onSetReplySubject(int action) =>
      controller.onSetReplySubject(action);

  void toggleReplySort() {
    feedBack();
    controller.queryBySort();
  }

  /// Switches to a specific [ReplySortType] (`hot` or `time`) if it differs
  /// from the current sort mode.
  void selectReplySort(ReplySortType target) {
    if (controller.sortType.value == target) {
      return;
    }
    feedBack();
    controller.queryBySort();
  }

  Future<void> refreshReplies() => controller.onRefresh();

  Future<void> refreshReposts() => repostController.onRefresh();

  Future<void> refreshLikes() => likeController.onRefresh();

  void shareDynamic() {
    feedBack();
    ShareUtils.shareText('${HttpString.opusBaseUrl}/${dynItem.idStr}');
  }

  void toggleLikeDynamic({
    required bool currentlyLiked,
    required VoidCallback onUpdated,
  }) {
    RequestUtils.onLikeDynamic(dynItem, currentlyLiked, onUpdated);
  }

  void openRepostSheet(
    BuildContext context, {
    required VoidCallback onForwarded,
  }) {
    final item = dynItem;
    final forward = item.modules.moduleStat?.forward;
    ({int oid, int replyType})? replyInfo;
    try {
      replyInfo = (oid: controller.oid, replyType: controller.replyType);
    } catch (_) {
      replyInfo = item.basic?.replyInfo;
    }
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => RepostPanel(
        item: item,
        onSuccess: () {
          if (forward != null) {
            forward.count = (forward.count ?? 0) + 1;
            onForwarded();
          }
        },
        replyInfo: replyInfo,
        mentionItem: item.modules.moduleAuthor?.mentionItem,
      ),
    );
  }

  /// Opens the upstream `AuthorPanel.morePanel` bottom sheet from the floating
  /// HarmonyOS glass header so all upstream actions stay 100% intact.
  void openMorePanel(BuildContext context, {required VoidCallback onEdit}) {
    feedBack();
    AuthorPanel(
      item: dynItem,
      isDetail: true,
      onSetPubSetting: onSetPubSetting,
      onEdit: onEdit,
      onSetReplySubject: onSetReplySubject,
    ).morePanel(context);
  }

  /// Opens upstream `CreateDynPanel` in edit mode for the current dynamic and
  /// refreshes `controller.dynItem` on success.
  void openEditDynamic(
    BuildContext context, {
    required bool Function() isMounted,
    required VoidCallback onItemUpdated,
  }) {
    final item = dynItem;
    List<RichTextItem>? items;
    final moduleDynamic = item.modules.moduleDynamic;
    final desc = moduleDynamic?.desc;
    final opus = moduleDynamic?.major?.opus;

    Pair<int, String>? topic;
    if (moduleDynamic?.topic case final t?) {
      try {
        topic = Pair(first: t.id!, second: t.name!);
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    }

    final richTextNodes = desc?.richTextNodes ?? opus?.summary?.richTextNodes;
    if (richTextNodes != null && richTextNodes.isNotEmpty) {
      items = <RichTextItem>[];
      final buffer = StringBuffer();
      try {
        for (final node in richTextNodes) {
          if (node.type == 'RICH_TEXT_NODE_TYPE_EMOJI') {
            items.add(
              RichTextItem(
                text: Style.placeHolder,
                rawText: node.origText,
                type: RichTextType.emoji,
                range: TextRange(
                  start: buffer.length,
                  end: buffer.length + Style.placeHolder.length,
                ),
                emote: Emote(url: node.emoji!.url!, width: 22),
              ),
            );
            buffer.write(Style.placeHolder);
            continue;
          }
          final origText = node.origText!;
          final range = TextRange(
            start: buffer.length,
            end: buffer.length + origText.length,
          );
          final richItem = switch (node.type) {
            'RICH_TEXT_NODE_TYPE_AT' => RichTextItem(
              text: origText,
              type: RichTextType.at,
              range: range,
              id: node.rid,
            ),
            'RICH_TEXT_NODE_TYPE_BV' ||
            'RICH_TEXT_NODE_TYPE_TOPIC' ||
            'RICH_TEXT_NODE_TYPE_LOTTERY' ||
            'RICH_TEXT_NODE_TYPE_VIEW_PICTURE' => RichTextItem(
              text: origText,
              type: RichTextType.common,
              range: range,
              id: node.rid,
            ),
            'RICH_TEXT_NODE_TYPE_VOTE' => RichTextItem(
              text: origText,
              type: RichTextType.vote,
              range: range,
              id: node.rid,
            ),
            _ => RichTextItem(text: origText, range: range),
          };
          items.add(richItem);
          buffer.write(origText);
        }
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    } else {
      final text = desc?.text ?? opus?.summary?.text;
      if (text != null && text.isNotEmpty) {
        items = <RichTextItem>[RichTextItem.fromStart(text)];
      }
    }

    ReplyOptionType? replyOption;
    if (controller.loadingState.value case Error(:final code)) {
      if (code == 12061 || code == 12002) {
        replyOption = ReplyOptionType.close;
      }
    }

    CreateDynPanel.onCreateDyn(
      context,
      title: opus?.title,
      items: items,
      pics: opus?.pics,
      topic: topic,
      replyOption: replyOption ?? ReplyOptionType.allow,
      isPrivate: item.modules.moduleAuthor?.badgeText != null,
      editConfig: (dynId: item.idStr, repostDynId: item.orig?.idStr),
      onSuccess: () {
        Timer(const Duration(milliseconds: 500), () async {
          if (!isMounted()) return;
          final res = await DynamicsHttp.dynamicDetail(id: item.idStr);
          if (res case Success(:final response)) {
            if (isMounted()) {
              controller.dynItem = response;
              onItemUpdated();
            }
          }
        });
      },
    );
  }
}
