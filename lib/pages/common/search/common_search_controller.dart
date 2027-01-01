import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

abstract class CommonSearchController<R, T> extends CommonListController<R, T> {
  final editController = TextEditingController();
  final focusNode = FocusNode();

  String submittedKeyword = '';

  void onClear() {
    if (editController.value.text.isNotEmpty) {
      editController.clear();
      submittedKeyword = '';
      page = 1;
      isEnd = false;
      super.onReload();
      focusNode.requestFocus();
    } else {
      Get.back();
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (submittedKeyword.isEmpty) {
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  Future<void> onRefresh() {
    final keyword = editController.value.text;
    if (keyword.isEmpty || isLoading) {
      return Future.syncValue(null);
    }
    submittedKeyword = keyword;
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    final keyword = editController.value.text;
    if (keyword.isEmpty) {
      return Future.syncValue(null);
    }
    submittedKeyword = keyword;
    return super.onReload();
  }

  @override
  void onClose() {
    editController.dispose();
    focusNode.dispose();
    super.onClose();
  }
}
