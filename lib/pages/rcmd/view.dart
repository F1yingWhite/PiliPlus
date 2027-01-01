import 'dart:math' as math;

import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final child = Padding(
      padding: const .symmetric(horizontal: Style.safeSpace),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: const ScrollCacheExtent.pixels(600),
          slivers: [
            SliverPadding(
              padding: const .only(top: Style.cardSpace, bottom: 100),
              sliver: Obx(
                () => _buildBody(colorScheme, controller.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
    if (PlatformUtils.isDesktop && Pref.showRefreshFAB) {
      return ScaffoldLayout(
        body: child,
        fab: Padding(
          padding: const .only(
            right: kFloatingActionButtonMargin,
            bottom: 80 + kFloatingActionButtonMargin,
          ),
          child: FloatingActionButton(
            tooltip: '刷新',
            onPressed: controller.toTopAndRefresh,
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            child: const Icon(Icons.refresh),
          ),
        ),
      );
    }
    return child;
  }

  late SliverGridDelegateWithExtentAndRatio gridDelegate;
  double? _lastMainAxisExtent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mainAxisExtent = MediaQuery.textScalerOf(context).scale(90);
    if (_lastMainAxisExtent != mainAxisExtent) {
      _lastMainAxisExtent = mainAxisExtent;
      gridDelegate = SliverGridDelegateWithExtentAndRatio(
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        maxCrossAxisExtent: Pref.recommendCardWidth,
        childAspectRatio: Style.aspectRatio,
        mainAxisExtent: mainAxisExtent,
      );
    }
  }

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => _buildSkeleton,
      Success(:final response) => _buildSuccess(colorScheme, response),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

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

  Widget _buildSuccess(ColorScheme colorScheme, List<dynamic>? response) {
    if (response == null || response.isEmpty) {
      return HttpError(onReload: controller.onReload);
    }
    final tipIdx = controller.lastRefreshAt;
    final hasTip = tipIdx != null && tipIdx > 0 && tipIdx < response.length;
    Widget? cachedGrid;
    double? cachedWidth;
    return SliverLayoutBuilder(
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
            if (index >= response.length - 4) {
              controller.onLoadMore();
            }
            if (hasTip && index == tipIdx) {
              return GestureDetector(
                onTap: () => controller
                  ..animateToTop()
                  ..showRefresh(),
                child: Card(
                  child: Container(
                    alignment: Alignment.center,
                    padding: const .symmetric(horizontal: 10),
                    child: Text(
                      '上次看到这里\n点击刷新',
                      textAlign: .center,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );
            }
            final actualIndex = hasTip && index > tipIdx ? index - 1 : index;
            final item = response[actualIndex];
            return VideoCardV(
              videoItem: item,
              width: itemWidth,
              onRemove: () {
                final list = controller.loadingState.value.dataOrNull;
                if (list == null) return;
                final idx = list.indexOf(item);
                if (idx == -1) return;
                list.removeAt(idx);
                final currentTip = controller.lastRefreshAt;
                if (currentTip != null) {
                  if (idx < currentTip) {
                    final nextTip = currentTip - 1;
                    controller.lastRefreshAt =
                        nextTip > 0 && nextTip < list.length ? nextTip : null;
                  } else if (currentTip >= list.length) {
                    controller.lastRefreshAt = null;
                  }
                }
                controller.loadingState.refresh();
              },
            );
          },
          itemCount: hasTip ? response.length + 1 : response.length,
        );
      },
    );
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
