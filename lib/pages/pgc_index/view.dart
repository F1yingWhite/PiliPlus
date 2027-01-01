import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/animated_height.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/pgc/pgc_index_condition/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_index_condition/sort.dart';
import 'package:PiliPlus/models_new/pgc/pgc_index_condition/value.dart';
import 'package:PiliPlus/models_new/pgc/pgc_index_result/list.dart';
import 'package:PiliPlus/pages/pgc_index/controller.dart';
import 'package:PiliPlus/pages/pgc_index/widgets/pgc_card_v_pgc_index.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PgcIndexPage extends StatefulWidget {
  const PgcIndexPage({super.key, this.indexType});

  final int? indexType;

  @override
  State<PgcIndexPage> createState() => _PgcIndexPageState();
}

class _PgcIndexPageState extends State<PgcIndexPage>
    with AutomaticKeepAliveClientMixin {
  static final Map<String, int> _refCounts = {};

  late final PgcIndexController _ctr;
  late final String _tag;

  late double tagHeight;
  late ColorScheme colorScheme;
  late SliverGridDelegateWithExtentAndRatio gridDelegate;
  double? _lastMainAxisExtent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    tagHeight = textScaler.scale(14) + 2 * 6;
    final mainAxisExtent = textScaler.scale(50);
    if (_lastMainAxisExtent != mainAxisExtent) {
      _lastMainAxisExtent = mainAxisExtent;
      gridDelegate = SliverGridDelegateWithExtentAndRatio(
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
        childAspectRatio: 0.75,
        mainAxisExtent: mainAxisExtent,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _tag = widget.indexType.toString();
    _refCounts[_tag] = (_refCounts[_tag] ?? 0) + 1;
    _ctr = Get.put(
      PgcIndexController(widget.indexType),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    final remaining = (_refCounts[_tag] ?? 1) - 1;
    if (remaining <= 0) {
      _refCounts.remove(_tag);
      if (Get.isRegistered<PgcIndexController>(tag: _tag)) {
        Get.delete<PgcIndexController>(tag: _tag);
      }
    } else {
      _refCounts[_tag] = remaining;
    }
    super.dispose();
  }

  @override
  bool get wantKeepAlive => widget.indexType != null;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.indexType == null
        ? SimpleScaffold(
            appBar: AppBar(title: const Text('索引')),
            body: Obx(() => _buildBody(_ctr.conditionState.value)),
          )
        : Obx(() => _buildBody(_ctr.conditionState.value));
  }

  Widget _buildBody(LoadingState<PgcIndexConditionData> loadingState) {
    switch (loadingState) {
      case Loading():
        return m3eLoading;
      case Success(:final response):
        int count =
            (response.order?.isNotEmpty == true ? 1 : 0) +
            (response.filter?.length ?? 0);
        if (count == 0) {
          return scrollErrorWidget(
            onReload: () => _ctr
              ..conditionState.value = LoadingState.loading()
              ..getPgcIndexCondition(),
          );
        }
        return ViewSafeArea.horizontal(
          child: CustomScrollView(
            controller: _ctr.scrollController,
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            slivers: [
              if (widget.indexType != null)
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              SliverToBoxAdapter(
                child: count > 5
                    ? Obx(
                        () => AnimatedHeightWidget(
                          curve: Curves.easeInOut,
                          expand: _ctr.isExpand.value,
                          duration: const Duration(milliseconds: 200),
                          child: _buildSortsWidget(count, response),
                        ),
                      )
                    : _buildSortsWidget(count, response),
              ),
              ViewSliverSafeArea.bottom(
                minLeft: Style.safeSpace,
                minTop: Style.safeSpace,
                minRight: Style.safeSpace,
                sliver: Obx(() => _buildList(_ctr.loadingState.value)),
              ),
            ],
          ),
        );
      case Error(:final errMsg):
        return scrollErrorWidget(
          errMsg: errMsg,
          onReload: () => _ctr
            ..conditionState.value = LoadingState.loading()
            ..getPgcIndexCondition(),
        );
    }
  }

  Widget _buildSortWidget(
    int index,
    PgcIndexConditionData data,
    Object item,
    Map<String, dynamic> indexParams,
  ) {
    final String text;
    final String key;
    final String? value;
    final bool isCurr;

    if (item is PgcConditionOrder) {
      text = item.name ?? '';
      key = 'order';
      value = item.field;
      isCurr = indexParams[key] == item.field;
    } else if (item is PgcConditionValue) {
      text = item.name ?? '';
      if (data.order?.isNotEmpty == true) index -= 1;
      final filters = data.filter;
      if (filters == null || index < 0 || index >= filters.length) {
        return const SizedBox.shrink();
      }
      final field = filters[index].field;
      if (field == null) {
        return const SizedBox.shrink();
      }
      key = field;
      value = item.keyword;
      isCurr = indexParams[key] == item.keyword;
    } else {
      throw UnsupportedError(item.toString());
    }

    return SearchText(
      height: 1,
      bgColor: isCurr ? colorScheme.secondaryContainer : Colors.transparent,
      textColor: isCurr
          ? colorScheme.onSecondaryContainer
          : colorScheme.onSurfaceVariant,
      text: text,
      padding: const .all(6),
      onTap: (_) => _ctr
        ..indexParams[key] = value
        ..onReload(),
    );
  }

  Widget _buildSortsWidget(
    int count,
    PgcIndexConditionData data,
  ) => Column(
    mainAxisSize: .min,
    crossAxisAlignment: .start,
    children: [
      ...List.generate(
        count > 5
            ? _ctr.isExpand.value
                  ? count
                  : count ~/ 2
            : count,
        (index) {
          final isFirst = index == 0;
          final hasOrder = data.order?.isNotEmpty == true;
          final List? item;
          if (hasOrder && isFirst) {
            item = data.order;
          } else {
            final filterIndex = hasOrder ? index - 1 : index;
            final filters = data.filter;
            item =
                filters != null &&
                    filterIndex >= 0 &&
                    filterIndex < filters.length
                ? filters[filterIndex].values
                : null;
          }
          if (item != null && item.isNotEmpty) {
            final items = item;
            return SizedBox(
              height: isFirst ? tagHeight : tagHeight + 10,
              child: Obx(() {
                // ignore: invalid_use_of_protected_member
                final indexParams = _ctr.indexParams.value;
                return ListView.separated(
                  addAutomaticKeepAlives: false,
                  scrollDirection: .horizontal,
                  padding: isFirst
                      ? const .symmetric(horizontal: 12)
                      : const .fromLTRB(12, 10, 12, 0),
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, childIndex) => _buildSortWidget(
                    index,
                    data,
                    items[childIndex],
                    indexParams,
                  ),
                  itemCount: items.length,
                );
              }),
            );
          }
          return const SizedBox.shrink();
        },
      ),
      if (count > 5) ...[
        const SizedBox(height: 8),
        GestureDetector(
          behavior: .opaque,
          onTap: _ctr.isExpand.toggle,
          child: Center(
            child: Row(
              mainAxisSize: .min,
              children: [
                Text(
                  _ctr.isExpand.value ? '收起' : '展开',
                  style: TextStyle(color: colorScheme.outline),
                ),
                Icon(
                  _ctr.isExpand.value
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: colorScheme.outline,
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  Widget _buildList(LoadingState<List<PgcIndexItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => linearLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                addAutomaticKeepAlives: false,
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index >= response.length - 4) {
                    _ctr.onLoadMore();
                  }
                  return PgcCardVPgcIndex(item: response[index]);
                },
                itemCount: response.length,
              )
            : HttpError(onReload: _ctr.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _ctr.onReload,
      ),
    };
  }
}
