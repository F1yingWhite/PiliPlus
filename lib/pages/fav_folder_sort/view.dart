import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/reorder_mixin.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/fav/video/controller.dart';
import 'package:PiliPlus/pages/fav/video/widgets/item.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavFolderSortPage extends StatefulWidget {
  const FavFolderSortPage({super.key, required this.favController});

  final FavController favController;

  @override
  State<FavFolderSortPage> createState() => _FavFolderSortPageState();
}

class _FavFolderSortPageState extends State<FavFolderSortPage>
    with ReorderMixin {
  FavController get _favController => widget.favController;

  late List<FavFolderInfo> sortList = List<FavFolderInfo>.from(
    _favController.loadingState.value.dataOrNull ?? const [],
  );
  late bool _allLoaded = _favController.isEnd;
  bool _isLoadingAll = false;
  String? _loadError;
  bool _isSubmitting = false;

  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    if (!_allLoaded) {
      _loadAllFolders();
    }
  }

  Future<void> _loadAllFolders() async {
    if (_isLoadingAll) return;
    setState(() {
      _isLoadingAll = true;
      _loadError = null;
    });
    final res = await FavHttp.allFavFolders(_favController.account.mid);
    if (!mounted) return;
    if (res case Success(:final response)) {
      final allList = response.list;
      if (allList != null && allList.isNotEmpty) {
        final existingById = {
          for (final item in sortList) item.id: item,
        };
        sortList = allList.map((item) {
          final existing = existingById[item.id];
          if (existing != null) {
            if (item.cover.isEmpty && existing.cover.isNotEmpty) {
              item.cover = existing.cover;
            }
            if ((item.intro == null || item.intro!.isEmpty) &&
                existing.intro?.isNotEmpty == true) {
              item.intro = existing.intro;
            }
          }
          return item;
        }).toList();
        _allLoaded = true;
      } else {
        _loadError = '未获取到全部收藏夹';
      }
    } else {
      _loadError = res is Error ? (res.errMsg ?? '加载全部收藏夹失败') : '加载全部收藏夹失败';
      res.toast();
    }
    setState(() {
      _isLoadingAll = false;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    padding =
        MediaQuery.viewPaddingOf(context).copyWith(top: 0) +
        const .only(bottom: 100);
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('收藏夹排序'),
        actions: [
          TextButton(
            onPressed: _allLoaded && !_isSubmitting
                ? () async {
                    if (_isSubmitting || !_allLoaded) return;
                    if (sortList.isEmpty) {
                      _isSubmitting = true;
                      Get.back();
                      return;
                    }
                    setState(() => _isSubmitting = true);
                    var popped = false;
                    try {
                      final res = await FavHttp.sortFavFolder(
                        sort: sortList.map((item) => item.id).join(','),
                      );
                      if (res.isSuccess) {
                        SmartDialog.showToast('排序完成');
                        if (!_favController.isClosed) {
                          if (_favController.isEnd) {
                            _favController.loadingState.value = Success(
                              sortList,
                            );
                          } else {
                            _favController.onReload();
                          }
                        }
                        if (mounted) {
                          popped = true;
                          Get.back();
                        }
                      } else {
                        res.toast();
                      }
                    } finally {
                      if (!popped && mounted) {
                        setState(() => _isSubmitting = false);
                      } else if (!popped) {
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
    if (!_allLoaded) return;
    if (oldIndex == 0 || newIndex == 0) {
      SmartDialog.showToast('默认收藏夹不支持排序');
      return;
    }

    sortList.insert(newIndex, sortList.removeAt(oldIndex));

    setState(() {});
  }

  Widget get _buildBody {
    if (_isLoadingAll) {
      return m3eLoading;
    }
    if (!_allLoaded) {
      return scrollErrorWidget(
        errMsg: _loadError,
        onReload: _loadAllFolders,
      );
    }
    return ReorderableListView.builder(
      onReorderItem: onReorderItem,
      proxyDecorator: proxyDecorator,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: sortList.length,
      padding: padding,
      itemBuilder: (context, index) {
        final item = sortList[index];
        final key = item.id.toString();
        return SizedBox(
          key: Key(key),
          height: 110,
          child: FavVideoItem(
            heroTag: key,
            item: item,
            onLongPress: index == 0
                ? () => SmartDialog.showToast('默认收藏夹不支持排序')
                : null,
          ),
        );
      },
    );
  }
}
