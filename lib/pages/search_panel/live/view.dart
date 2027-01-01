import 'dart:math' as math;

import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/search_panel/controller.dart';
import 'package:PiliPlus/pages/search_panel/live/widgets/item.dart';
import 'package:PiliPlus/pages/search_panel/view.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SearchLivePanel extends CommonSearchPanel {
  const SearchLivePanel({
    super.key,
    required super.keyword,
    required super.tag,
    required super.searchType,
  });

  @override
  State<SearchLivePanel> createState() => _SearchLivePanelState();
}

class _SearchLivePanelState
    extends
        CommonSearchPanelState<
          SearchLivePanel,
          SearchLiveData,
          SearchLiveItemModel
        > {
  @override
  late final SearchPanelController<SearchLiveData, SearchLiveItemModel>
  controller;

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      SearchPanelController<SearchLiveData, SearchLiveItemModel>(
        keyword: widget.keyword,
        searchType: widget.searchType,
        tag: widget.tag,
      ),
      tag: widget.searchType.name + widget.tag,
    );
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    maxCrossAxisExtent: Grid.smallCardWidth,
    crossAxisSpacing: Style.cardSpace,
    mainAxisSpacing: Style.cardSpace,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(80),
  );

  double? _computeItemWidth(double crossAxisExtent) {
    if (crossAxisExtent <= 0 || !crossAxisExtent.isFinite) {
      return null;
    }
    final crossAxisCount = math.max(
      1,
      (crossAxisExtent /
              (gridDelegate.maxCrossAxisExtent + gridDelegate.crossAxisSpacing))
          .ceil(),
    );
    return math.max(
      0.0,
      (crossAxisExtent -
              gridDelegate.crossAxisSpacing * (crossAxisCount - 1)) /
          crossAxisCount,
    );
  }

  @override
  Widget buildList(List<SearchLiveItemModel> list) {
    Widget? cachedGrid;
    double? cachedWidth;
    return SliverPadding(
      padding: const .only(left: Style.safeSpace, right: Style.safeSpace),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = _computeItemWidth(constraints.crossAxisExtent);
          if (cachedGrid != null && cachedWidth == itemWidth) {
            return cachedGrid!;
          }
          cachedWidth = itemWidth;
          return cachedGrid = SliverGrid.builder(
            gridDelegate: gridDelegate,
            addAutomaticKeepAlives: false,
            itemBuilder: (context, index) {
              if (index >= list.length - 4) {
                controller.onLoadMore();
              }
              return LiveItem(
                liveItem: list[index],
                width: itemWidth,
              );
            },
            itemCount: list.length,
          );
        },
      ),
    );
  }

  @override
  Widget get buildLoading => SliverPadding(
    padding: const .only(left: Style.safeSpace, right: Style.safeSpace),
    sliver: SliverGrid(
      gridDelegate: gridDelegate,
      delegate: const SliverSingleChildDelegate(
        count: 10,
        child: VideoCardVSkeleton(),
      ),
    ),
  );
}
