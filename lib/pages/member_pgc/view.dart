import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/pages/member_pgc/controller.dart';
import 'package:PiliPlus/pages/member_pgc/widgets/pgc_card_v_member_pgc.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberBangumi extends StatefulWidget {
  const MemberBangumi({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberBangumi> createState() => _MemberBangumiState();
}

class _MemberBangumiState extends State<MemberBangumi>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late final MemberBangumiCtr _controller;
  TextScaler? _textScaler;
  late SliverGridDelegateWithExtentAndRatio gridDelegate;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberBangumiCtr(
        heroTag: widget.heroTag,
        mid: widget.mid,
      ),
      tag: widget.heroTag,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final textScaler = MediaQuery.textScalerOf(context);
    if (_textScaler != textScaler) {
      _textScaler = textScaler;
      gridDelegate = SliverGridDelegateWithExtentAndRatio(
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
        childAspectRatio: 0.75,
        mainAxisExtent: textScaler.scale(52),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return refreshIndicator(
      isClampingScrollPhysics: true,
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ViewSliverSafeArea.bottom(
            minTop: Style.safeSpace,
            minLeft: Style.safeSpace,
            minRight: Style.safeSpace,
            sliver: Obx(() => _buildBody(_controller.loadingState.value)),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(LoadingState<List<SpaceArchiveItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => linearLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                addAutomaticKeepAlives: false,
                itemBuilder: (context, index) {
                  if (index >= response.length - 4) {
                    _controller.onLoadMore();
                  }
                  return PgcCardVMemberPgc(response[index]);
                },
                itemCount: response.length,
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }
}
