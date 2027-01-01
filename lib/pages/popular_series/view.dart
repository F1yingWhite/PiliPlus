import 'dart:math';

import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics;
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models_new/popular/popular_series_one/config.dart';
import 'package:PiliPlus/pages/common/play_all_btn_mixin.dart';
import 'package:PiliPlus/pages/popular_series/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart'
    show calcItemCenteredOffset;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PopularSeriesPage extends StatefulWidget {
  const PopularSeriesPage({super.key});

  @override
  State<PopularSeriesPage> createState() => _PopularSeriesPageState();
}

class _PopularSeriesPageState extends State<PopularSeriesPage>
    with GridMixin, PlayAllBtnMixin {
  final _controller = Get.put(PopularSeriesController());

  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: Obx(() {
          final config = _controller.config.value;
          if (config != null) {
            return Text(config.name ?? '每周必看');
          }
          return const Text('每周必看');
        }),
      ),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          controller: _controller.scrollController,
          physics: ReloadScrollPhysics(controller: _controller),
          scrollCacheExtent: const ScrollCacheExtent.pixels(600),
          slivers: [
            ViewSliverSafeArea.all(
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ),
      fab: ViewSafeArea.fab(
        minRight: kFloatingActionButtonMargin,
        minBottom: kFloatingActionButtonMargin,
        child: Obx(() {
          if (_controller.loadingState.value case Success(:final response)
              when response != null && response.isNotEmpty) {
            return playAllBtn(() => toVideoPage(response.first));
          }
          return const SizedBox.shrink();
        }),
      ),
    );
  }

  void toVideoPage(
    HotVideoItemModel item, {
    int index = 0,
    bool isPlayAll = true,
  }) {
    final cid = item.cid;
    if (cid == null) return;
    final config = _controller.config.value;
    PageUtils.toVideoPage(
      bvid: item.bvid,
      cid: cid,
      dimension: item.dimension,
      title: item.title,
      cover: item.cover,
      extraArguments: isPlayAll
          ? {
              'sourceType': SourceType.playlist,
              'favTitle': '每周必看 ${config?.label ?? ''}',
              'mediaId': config?.mediaId,
              'desc': true,
              'oid': item.aid,
              'isContinuePlaying': index != 0,
            }
          : null,
    );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> value) {
    switch (value) {
      case Loading _:
        return gridSkeleton;
      case Success<List<HotVideoItemModel>?>(:final response):
        Widget sliver;
        if (response != null && response.isNotEmpty) {
          sliver = SliverGrid.builder(
            addAutomaticKeepAlives: false,
            gridDelegate: gridDelegate,
            itemCount: response.length,
            itemBuilder: (context, index) {
              final item = response[index];
              return VideoCardH(
                videoItem: item,
                onTap: () =>
                    toVideoPage(item, index: index, isPlayAll: isPlayAll.value),
              );
            },
          );
        } else {
          sliver = HttpError(onReload: _controller.onReload);
        }
        if (_controller.config.value case final config?) {
          sliver = SliverMainAxisGroup(
            slivers: [
              _buildSeriesList(config),
              sliver,
            ],
          );
        }
        return sliver;
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: _controller.onReload,
        );
    }
  }

  Widget _buildSeriesList(PopularSeriesConfig config) {
    Widget child = GestureDetector(
      behavior: .opaque,
      onTap: _showSeriesList,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Text.rich(
            style: TextStyle(
              height: 1,
              fontSize: 14,
              color: colorScheme.onSurfaceVariant,
            ),
            strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 14),
            TextSpan(
              children: [
                TextSpan(text: config.label ?? ''),
                WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    size: 18,
                    Icons.keyboard_arrow_down,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (_controller.reminder case final reminder?) {
      child = Row(
        spacing: 16,
        children: [
          child,
          Expanded(
            child: Text(
              reminder,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colorScheme.outline),
            ),
          ),
        ],
      );
    }
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const .symmetric(horizontal: 14),
        child: child,
      ),
    );
  }

  void _showSeriesList() {
    final seriesList = _controller.seriesList;
    if (seriesList == null || seriesList.isEmpty) return;
    final itemExtent = max(44.0, MediaQuery.textScalerOf(context).scale(44.0));
    const kPadding = 12.0;
    final number = _controller.number;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final width = min(
      min(
        size.width - padding.horizontal - 80,
        size.height - padding.vertical - 48,
      ),
      525.0,
    ).clamp(240.0, 525.0);
    final currIndex = seriesList.indexWhere((e) => e.number == number);
    final controller = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!controller.hasClients || currIndex < 0) return;
      final position = controller.position;
      final offset = calcItemCenteredOffset(
        index: currIndex,
        itemCount: seriesList.length,
        extent: itemExtent,
        viewportDimension: position.viewportDimension,
        padding: kPadding,
      );
      position.jumpTo(offset);
    });
    showDialog(
      context: context,
      builder: (context) => Dialog(
        clipBehavior: .hardEdge,
        child: SizedBox.square(
          dimension: width,
          child: ListView.builder(
            addAutomaticKeepAlives: false,
            controller: controller,
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            padding: const .symmetric(vertical: kPadding),
            itemCount: seriesList.length,
            itemExtent: itemExtent,
            itemBuilder: (context, index) {
              final item = seriesList[index];
              final isCurr = index == currIndex;
              return ListTile(
                dense: true,
                minTileHeight: itemExtent,
                enabled: true,
                onTap: () {
                  if (isCurr) {
                    Get.back();
                    return;
                  }
                  final itemNumber = item.number;
                  if (itemNumber == null) return;
                  Get.back();
                  _controller
                    ..number = itemNumber
                    ..onReload();
                },
                title: Text(
                  item.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: isCurr ? colorScheme.primary : null,
                  ),
                ),
                trailing: isCurr
                    ? Icon(Icons.check, size: 20, color: colorScheme.primary)
                    : null,
                contentPadding: const .symmetric(horizontal: 16),
              );
            },
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }
}
