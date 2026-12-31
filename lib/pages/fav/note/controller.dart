import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_note/list.dart';
import 'package:PiliPlus/pages/common/multi_select/multi_select_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FavNoteController
    extends MultiSelectController<List<FavNoteItemModel>?, FavNoteItemModel> {
  FavNoteController(this.isPublish);

  final bool isPublish;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  final RxBool allSelected = false.obs;

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {
    allSelected.value = checked;
    super.handleSelect(checked: checked, disableSelect: disableSelect);
  }

  @override
  Future<LoadingState<List<FavNoteItemModel>?>> customGetData() {
    return isPublish
        ? FavHttp.userNoteList(page: page)
        : FavHttp.noteList(page: page);
  }

  bool _isRemoving = false;

  @override
  Future<void> onRemove() async {
    if (_isRemoving) return;
    final removeList = allChecked.toSet();
    if (removeList.isEmpty) return;
    _isRemoving = true;
    try {
      final res = await FavHttp.delNote(
        isPublish: isPublish,
        noteIds: removeList
            .map((item) => isPublish ? item.cvid : item.noteId)
            .join(','),
      );
      if (isClosed) return;
      if (res.isSuccess) {
        afterDelete(removeList);
        SmartDialog.showToast('删除成功');
      } else {
        res.toast();
      }
    } finally {
      _isRemoving = false;
    }
  }

  void onDisable() {
    if (checkedCount != 0) {
      handleSelect();
    }
    enableMultiSelect.value = false;
  }
}
