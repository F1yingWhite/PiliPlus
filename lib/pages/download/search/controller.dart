import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart'
    show BaseMultiSelectMixin;
import 'package:PiliPlus/pages/common/search/common_search_controller.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DownloadSearchController
    extends
        CommonSearchController<
          List<BiliDownloadEntryInfo>,
          BiliDownloadEntryInfo
        >
    with BaseMultiSelectMixin<BiliDownloadEntryInfo> {
  final _downloadService = Get.find<DownloadService>();

  @override
  List<BiliDownloadEntryInfo> get list =>
      loadingState.value.dataOrNull ?? const [];
  @override
  Rx<LoadingState<List<BiliDownloadEntryInfo>?>> get state => loadingState;

  @override
  Future<LoadingState<List<BiliDownloadEntryInfo>>> customGetData() async {
    final text = editController.text.toLowerCase();
    return Success(
      _downloadService.downloadList
          .where(
            (e) =>
                e.title.toLowerCase().contains(text) ||
                e.showTitle.toLowerCase().contains(text) ||
                (e.ownerName?.toLowerCase().contains(text) ?? false),
          )
          .toList(),
    );
  }

  void onRemoveSingle(int index, BiliDownloadEntryInfo entry) {
    loadingState
      ..value.dataOrNull?.remove(entry)
      ..refresh();
    _downloadService.deleteDownload(
      entry: entry,
      removeList: true,
    );
    GStorage.watchProgress.delete(entry.cid.toString());
  }

  @override
  void onRemove() {
    final context = Get.context;
    if (context == null) return;
    showConfirmDialog(
      context: context,
      title: const Text('确定删除选中视频？'),
      onConfirm: () async {
        SmartDialog.showLoading();
        try {
          final allChecked = this.allChecked.toSet();
          for (final entry in allChecked) {
            await GStorage.watchProgress.delete(entry.cid.toString());
            await _downloadService.deleteDownload(
              entry: entry,
              removeList: true,
              refresh: false,
            );
          }
          _downloadService.flagNotifier.refresh();
          if (!isClosed) {
            loadingState
              ..value.dataOrNull?.removeWhere(allChecked.contains)
              ..refresh();
            if (enableMultiSelect.value) {
              rxCount.value = 0;
              enableMultiSelect.value = false;
            }
          }
        } finally {
          SmartDialog.dismiss();
        }
      },
    );
  }
}
