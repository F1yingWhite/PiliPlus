import 'package:PiliPlus/common/widgets/appbar/appbar.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart'
    show BaseMultiSelectMixin;
import 'package:PiliPlus/pages/download/detail/widgets/item.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart'
    hide SliverGridDelegateWithMaxCrossAxisExtent;

class DownloadingPage extends StatefulWidget {
  const DownloadingPage({super.key});

  @override
  State<DownloadingPage> createState() => _DownloadingPageState();
}

class _DownloadingPageState extends State<DownloadingPage>
    with BaseMultiSelectMixin<BiliDownloadEntryInfo>, GridMixin {
  final _downloadService = Get.find<DownloadService>();
  late final _waitDownloadQueue = _downloadService.waitDownloadQueue;
  @override
  RxList<BiliDownloadEntryInfo> get list => _waitDownloadQueue;
  @override
  RxList<BiliDownloadEntryInfo> get state => _waitDownloadQueue;

  @override
  void dispose() {
    disposeMultiSelect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
      title: const Text('正在缓存'),
      actions: [
        IconButton(
          tooltip: '多选',
          onPressed: () {
            if (enableMultiSelect.value) {
              handleSelect();
            } else {
              enableMultiSelect.value = true;
            }
          },
          icon: const Icon(Icons.edit_note),
        ),
        const SizedBox(width: 6),
      ],
    );
    final child = SimpleScaffold(
      appBar: Obx(
        () => MultiSelectAppBarWidget(
          visible: enableMultiSelect.value,
          ctr: this,
          child: appBar,
        ),
      ),
      body: CustomScrollView(
        slivers: [
          ViewSliverSafeArea.all(
            sliver: Obx(() {
              final _ = enableMultiSelect.value;
              if (_waitDownloadQueue.isNotEmpty) {
                return SliverGrid.builder(
                  addAutomaticKeepAlives: false,
                  gridDelegate: gridDelegate,
                  itemCount: _waitDownloadQueue.length,
                  itemBuilder: (context, index) {
                    final entry = _waitDownloadQueue[index];
                    final isCurr = entry.cid == _downloadService.curCid;
                    return DetailItem(
                      key: ValueKey(entry.entryDirPath),
                      entry: entry,
                      downloadService: _downloadService,
                      showTitle: true,
                      isCurr: isCurr,
                      onDelete: () async {
                        final cur = _downloadService.curDownload.value;
                        await _downloadService.deleteDownload(
                          entry: entry,
                          removeList: true,
                          removeQueue: true,
                          downloadNext:
                              cur?.cid == entry.cid &&
                              cur!.status.isDownloading,
                        );
                      },
                      controller: this,
                    );
                  },
                );
              }
              return const HttpError();
            }),
          ),
        ],
      ),
    );
    return Obx(() {
      final enableMultiSelect = this.enableMultiSelect.value;
      return popScope(
        canPop: !enableMultiSelect,
        onPopInvokedWithResult: (didPop, result) {
          if (enableMultiSelect) {
            handleSelect();
          }
        },
        child: child,
      );
    });
  }

  @override
  void onRemove() {
    showConfirmDialog(
      context: context,
      title: const Text('确定删除选中视频？'),
      onConfirm: () async {
        SmartDialog.showLoading();
        var removedFromList = false;
        try {
          final allChecked = this.allChecked.toSet();
          final isDownloading =
              _downloadService.curDownload.value?.status.isDownloading ?? false;
          for (final entry in allChecked) {
            if (_downloadService.downloadList.contains(entry)) {
              removedFromList = true;
            }
            await _downloadService.deleteDownload(
              entry: entry,
              removeList: true,
              removeQueue: true,
              refresh: false,
              downloadNext: false,
            );
          }
          _downloadService.waitDownloadQueue.removeWhere(allChecked.contains);
          if (removedFromList) {
            _downloadService.flagNotifier.refresh();
            removedFromList = false;
          }
          if (isDownloading && _downloadService.curDownload.value == null) {
            _downloadService.nextDownload();
          }
          if (mounted && enableMultiSelect.value) {
            rxCount.value = 0;
            enableMultiSelect.value = false;
          }
        } finally {
          if (removedFromList) {
            _downloadService.flagNotifier.refresh();
          }
          SmartDialog.dismiss();
        }
      },
    );
  }
}
