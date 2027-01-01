import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/models_new/upower_rank/rank_info.dart';
import 'package:PiliPlus/pages/member_upower_rank/controller.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/extension/widget_ext.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

class UpowerRankPage extends StatefulWidget {
  const UpowerRankPage({
    super.key,
    this.privilegeType,
    this.upMid,
    this.routeTag,
    this.tabIndex,
  });

  final int? privilegeType;
  final String? upMid;
  final String? routeTag;
  final int? tabIndex;

  @override
  State<UpowerRankPage> createState() => _UpowerRankPageState();

  static Future<void>? toUpowerRank({
    required Object mid,
    required String name,
    required Object? count,
  }) {
    return Get.toNamed(
      '/upowerRank',
      arguments: {
        'mid': mid,
        'name': name,
        'count': count,
      },
    );
  }
}

class _UpowerRankPageState extends State<UpowerRankPage>
    with AutomaticKeepAliveClientMixin {
  String? _name;
  Object? _count;
  late final bool _isChild = widget.routeTag != null;
  late final String _upMid;
  late final String _routeTag = widget.routeTag ?? Utils.makeHeroTag(_upMid);
  late final String _tag;
  late final UpowerRankController _controller;

  String _childTag(int? index, int? privilegeType) =>
      '${_routeTag}_tab_${index}_$privilegeType';

  @override
  void initState() {
    super.initState();
    final params = Get.arguments;
    _upMid =
        widget.upMid ??
        (params is Map ? params['mid']?.toString() : null) ??
        '';
    if (!_isChild && params is Map) {
      _name = params['name']?.toString();
      _count = params['count'];
    }
    _tag = _isChild
        ? _childTag(widget.tabIndex, widget.privilegeType)
        : '${_routeTag}_root_${widget.privilegeType}';
    _controller = Get.put(
      UpowerRankController(
        privilegeType: widget.privilegeType,
        upMid: _upMid,
      ),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    if (Get.isRegistered<UpowerRankController>(tag: _tag)) {
      Get.delete<UpowerRankController>(tag: _tag);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final child = refreshIndicator(
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        controller: _controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ViewSliverSafeArea.bottom(
            sliver: Obx(
              () => _buildBody(theme, _controller.loadingState.value),
            ),
          ),
        ],
      ),
    );
    if (!_isChild) {
      return SimpleScaffold(
        appBar: AppBar(
          title: Text('${_name ?? ''}的充电排行榜${_count == null ? '' : '($_count)'}'),
          actions: [
            TextButton(
              onPressed: () => Get.toNamed(
                '/webview',
                parameters: {
                  'url':
                      'https://member.bilibili.com/mall/upower-pay?mid=$_upMid&oid=$_upMid',
                },
              ),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('充电'),
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: ViewSafeArea.horizontal(
          child: Obx(
            () {
              final tabs = _controller.tabs.value;
              return tabs != null
                  ? DefaultTabController(
                      key: ValueKey(tabs.length),
                      length: tabs.length,
                      child: Builder(
                        builder: (context) {
                          return Column(
                            children: [
                              TabBar(
                                isScrollable: true,
                                tabAlignment: TabAlignment.start,
                                tabs: tabs
                                    .map(
                                      (e) => Tab(
                                        text:
                                            '${e.name ?? ''}(${e.memberTotal ?? 0})',
                                      ),
                                    )
                                    .toList(),
                                onTap: (index) {
                                  if (!DefaultTabController.of(
                                    context,
                                  ).indexIsChanging) {
                                    try {
                                      if (index == 0) {
                                        _controller.animateToTop();
                                      } else {
                                        Get.find<UpowerRankController>(
                                          tag: _childTag(
                                            index,
                                            tabs[index].privilegeType,
                                          ),
                                        ).animateToTop();
                                      }
                                    } catch (_) {}
                                  }
                                },
                              ),
                              Expanded(
                                child: tabBarView(
                                  children: [
                                    KeepAliveWrapper(child: child),
                                    for (int i = 1; i < tabs.length; i++)
                                      UpowerRankPage(
                                        privilegeType: tabs[i].privilegeType,
                                        upMid: _upMid,
                                        routeTag: _routeTag,
                                        tabIndex: i,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    )
                  : child;
            },
          ),
        ).constraintWidth(),
      );
    } else {
      return child;
    }
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<UpowerRankInfo>?> loadingState,
  ) {
    late final width = MediaQuery.textScalerOf(context).scale(32);
    return switch (loadingState) {
      Loading() => const SliverFillRemaining(child: m3eLoading),
      Success<List<UpowerRankInfo>?>(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.builder(
                addAutomaticKeepAlives: false,
                itemCount: response.length,
                itemBuilder: (context, index) {
                  if (index >= response.length - 4) {
                    _controller.onLoadMore();
                  }
                  final item = response[index];
                  return Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      onTap: item.mid != null
                          ? () => Get.toNamed('/member?mid=${item.mid}')
                          : null,
                      leading: SizedBox(
                        width: width,
                        child: Center(
                          child: Text(
                            (index + 1).toString(),
                            style: TextStyle(
                              fontSize: 16,
                              fontStyle: FontStyle.italic,
                              fontWeight: theme.bold,
                              color: switch (index) {
                                0 => const Color(0xFFfdad13),
                                1 => const Color(0xFF8aace1),
                                2 => const Color(0xFFdfa777),
                                _ => theme.colorScheme.outline,
                              },
                            ),
                          ),
                        ),
                      ),
                      title: Row(
                        spacing: 12,
                        children: [
                          NetworkImgLayer(
                            width: 38,
                            height: 38,
                            src: item.avatar,
                            type: ImageType.avatar,
                          ),
                          Expanded(
                            child: Text(
                              item.nickname ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      trailing: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: (item.day ?? 0).toString(),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: theme.bold,
                              ),
                            ),
                            const TextSpan(
                              text: ' 天',
                              style: TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  @override
  bool get wantKeepAlive => _isChild;
}
