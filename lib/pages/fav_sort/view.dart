import 'package:PiliPlus/common/widgets/reorder_mixin.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/pages/fav_detail/controller.dart';
import 'package:PiliPlus/pages/fav_detail/widget/fav_video_card.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavSortPage extends StatefulWidget {
  const FavSortPage({super.key, required this.favDetailController});

  final FavDetailController favDetailController;

  @override
  State<FavSortPage> createState() => _FavSortPageState();
}

class _FavSortPageState extends State<FavSortPage> with ReorderMixin {
  FavDetailController get _favDetailController => widget.favDetailController;

  bool get _isCanonicalOrder =>
      _favDetailController.order.value == FavOrderType.mtime &&
      !_favDetailController.pageDesc;

  late List<FavDetailItemModel> sortList = List<FavDetailItemModel>.from(
    _favDetailController.loadingState.value.dataOrNull ?? const [],
  );
  List<String> sort = <String>[];
  bool _isSubmitting = false;

  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    if (!_isCanonicalOrder) {
      SmartDialog.showToast('请切换为「最近收藏」正序后再排序');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    padding =
        MediaQuery.viewPaddingOf(context).copyWith(top: 0) +
        const .only(bottom: 100);
  }

  void onLoadMore() {
    if (!_isCanonicalOrder ||
        _favDetailController.isEnd ||
        _favDetailController.isClosed) {
      return;
    }
    _favDetailController.onLoadMore().whenComplete(() {
      if (_favDetailController.isClosed) return;
      try {
        if (_favDetailController.loadingState.value case Success(
          :final response,
        ) when response != null) {
          sortList.addAll(response.skip(sortList.length));
          if (mounted) {
            setState(() {});
          }
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: Text('排序: ${_favDetailController.folderInfo.value.title}'),
        actions: [
          TextButton(
            onPressed: _isCanonicalOrder
                ? () async {
                    if (_isSubmitting || !_isCanonicalOrder) return;
                    if (sort.isEmpty) {
                      _isSubmitting = true;
                      Get.back();
                      return;
                    }
                    _isSubmitting = true;
                    var popped = false;
                    try {
                      final res = await FavHttp.sortFav(
                        mediaId: _favDetailController.mediaId,
                        sort: sort.join(','),
                      );
                      if (res.isSuccess) {
                        SmartDialog.showToast('排序完成');
                        if (!_favDetailController.isClosed) {
                          _favDetailController.loadingState.value = Success(
                            sortList,
                          );
                        }
                        if (mounted) {
                          popped = true;
                          Get.back();
                        }
                      } else {
                        res.toast();
                      }
                    } finally {
                      if (!popped) {
                        _isSubmitting = false;
                      }
                    }
                  }
                : null,
            child: const Text('完成'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: _buildBody,
    );
  }

  void onReorderItem(int oldIndex, int newIndex) {
    if (!_isCanonicalOrder) return;
    final oldItem = sortList[oldIndex];
    final newItem = sortList.getOrNull(
      oldIndex > newIndex ? newIndex - 1 : newIndex, // might be Negative
    );
    sort.add(
      '${newItem == null ? '0:0' : '${newItem.id}:${newItem.type}'}:${oldItem.id}:${oldItem.type}',
    );

    sortList.insert(newIndex, sortList.removeAt(oldIndex));

    setState(() {});
  }

  Widget get _buildBody {
    if (!_isCanonicalOrder) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            '仅在「最近收藏」正序模式下支持排序\n请返回切换排序方式后再试',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final child = ReorderableListView.builder(
      onReorderItem: onReorderItem,
      proxyDecorator: proxyDecorator,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      itemCount: sortList.length,
      itemBuilder: (context, index) {
        final item = sortList[index];
        return SizedBox(
          key: ValueKey('${item.id}:${item.type}'),
          height: 110,
          child: FavVideoCardH(item: item),
        );
      },
    );
    if (!_favDetailController.isEnd) {
      return NotificationListener<ScrollEndNotification>(
        onNotification: (notification) {
          final metrics = notification.metrics;
          if (metrics.pixels >= metrics.maxScrollExtent - 300) {
            onLoadMore();
          }
          return false;
        },
        child: child,
      );
    }
    return child;
  }
}
