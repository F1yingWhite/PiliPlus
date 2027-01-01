import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/bubble/dyn_list.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/bubble/controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:collection/collection.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart'
    hide ListTile, SliverGridDelegateWithMaxCrossAxisExtent;

class BubblePage extends StatefulWidget {
  const BubblePage({
    super.key,
    this.categoryId,
    this.scopeTag,
    this.tribeId,
    this.tabIndex,
  });

  final String? categoryId;
  final String? scopeTag;
  final Object? tribeId;
  final int? tabIndex;

  @override
  State<BubblePage> createState() => _BubblePageState();
}

class _BubblePageState extends State<BubblePage>
    with AutomaticKeepAliveClientMixin {
  late final bool _isChild = widget.scopeTag != null;
  late final String _scopeTag = widget.scopeTag ?? '${identityHashCode(this)}';
  late final String _tag = _isChild
      ? _childTag(widget.tabIndex, widget.categoryId)
      : '$_scopeTag:root:${widget.categoryId ?? 'all'}';
  late final BubbleController _controller;

  String _childTag(int? index, String? categoryId) =>
      '$_scopeTag:tab:$index:${categoryId ?? 'all'}';

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      BubbleController(widget.categoryId, tribeId: widget.tribeId),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    if (Get.isRegistered<BubbleController>(tag: _tag)) {
      Get.delete<BubbleController>(tag: _tag);
    }
    super.dispose();
  }

  BubbleController currCtr([int? index]) {
    try {
      index ??= _controller.tabController!.index;
      if (index != 0) {
        final tabId = _controller.tabs.value![index].id;
        return Get.find<BubbleController>(
          tag: _childTag(index, tabId),
        );
      }
    } catch (_) {}
    return _controller;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
      mainAxisExtent: math.max(
        56.0,
        MediaQuery.textScalerOf(context).scale(56.0),
      ),
      maxCrossAxisExtent: 2 * Grid.smallCardWidth,
    );
    Widget child = refreshIndicator(
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _controller.scrollController,
        slivers: [
          ViewSliverSafeArea.bottom(
            sliver: Obx(
              () => _buildBody(_controller.loadingState.value, gridDelegate),
            ),
          ),
        ],
      ),
    );
    if (_isChild) {
      return child;
    } else {
      child = ScaffoldLayout(
        body: child,
        fab: ViewSafeArea.bottom(
          minRight: kFloatingActionButtonMargin,
          minBottom: kFloatingActionButtonMargin,
          child: Obx(
            () {
              final sortInfo = _controller.sortInfo.value;
              final sortItems = sortInfo?.sortItems;
              if (sortInfo == null ||
                  sortInfo.showSort != true ||
                  sortItems == null) {
                return const SizedBox.shrink();
              }
              final item = sortItems.firstWhereOrNull(
                (e) => e.sortType == sortInfo.curSortType,
              );
              if (item != null) {
                return FloatingActionButton.extended(
                  tooltip: '排序',
                  onPressed: () => showDialog(
                    context: context,
                    builder: (context) => SimpleDialog(
                      clipBehavior: .hardEdge,
                      contentPadding: const .symmetric(vertical: 12),
                      children: sortItems.map(
                        (e) {
                          final isSelected = item.sortType == e.sortType;
                          return ListTile(
                            dense: true,
                            enabled: !isSelected,
                            onTap: () {
                              Get.back();
                              if (!isSelected) {
                                _controller.onSort(e.sortType);
                              }
                            },
                            title: Text(
                              e.text ?? '',
                              style: const TextStyle(fontSize: 14),
                            ),
                            trailing: isSelected
                                ? const Icon(size: 22, Icons.check)
                                : null,
                          );
                        },
                      ).toList(),
                    ),
                  ),
                  icon: const Icon(Icons.sort, size: 20),
                  label: Text(item.text ?? ''),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }
    return SimpleScaffold(
      appBar: AppBar(
        title: Obx(() {
          final tribeName = _controller.tribeName.value;
          if (tribeName == null) {
            return const SizedBox.shrink();
          }
          return Text('$tribeName小站');
        }),
      ),
      body: ViewSafeArea.horizontal(
        child: Obx(() {
          final tabs = _controller.tabs.value;
          if (tabs == null || tabs.isEmpty) {
            return child;
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TabBar(
                isScrollable: true,
                tabAlignment: .start,
                controller: _controller.tabController,
                onTap: (index) {
                  if (!_controller.tabController!.indexIsChanging) {
                    currCtr().scrollController.animToTop();
                  }
                },
                tabs: tabs.map((item) => Tab(text: item.name ?? '')).toList(),
              ),
              Expanded(
                child: tabBarView(
                  controller: _controller.tabController,
                  children: [
                    KeepAliveWrapper(child: child),
                    for (int i = 1; i < tabs.length; i++)
                      BubblePage(
                        categoryId: tabs[i].id,
                        scopeTag: _scopeTag,
                        tribeId: _controller.tribeId,
                        tabIndex: i,
                      ),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildBody(
    LoadingState<List<DynList>?> loadingState,
    SliverGridDelegateWithMaxCrossAxisExtent gridDelegate,
  ) {
    switch (loadingState) {
      case Loading():
        return const SliverFillRemaining(child: m3eLoading);
      case Success(:final response):
        if (response != null && response.isNotEmpty) {
          return SliverGrid.builder(
            addAutomaticKeepAlives: false,
            gridDelegate: gridDelegate,
            itemBuilder: (context, index) {
              if (index == response.length - 1) {
                _controller.onLoadMore();
              }
              final item = response[index];
              final dynId = item.dynId;
              final timeText = item.meta?.timeText;
              return Material(
                type: .transparency,
                child: ListTile(
                  safeArea: false,
                  visualDensity: .standard,
                  // PageUtils.pushDynFromId(id: item.dynId);
                  onTap: dynId == null || dynId.isEmpty
                      ? null
                      : () => ArticlePage.toArticlePage(
                          id: dynId,
                          type: .opus,
                        ),
                  title: Text(
                    item.title ?? '',
                    maxLines: 1,
                    overflow: .ellipsis,
                  ),
                  trailing: timeText == null
                      ? null
                      : Text(
                          timeText,
                          style: const TextStyle(fontSize: 13),
                        ),
                ),
              );
            },
            itemCount: response.length,
          );
        }
        return HttpError(onReload: _controller.onReload);
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: _controller.onReload,
        );
    }
  }

  @override
  bool get wantKeepAlive => _isChild;
}
