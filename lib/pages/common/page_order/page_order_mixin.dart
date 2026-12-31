import 'dart:math' as math;

import 'package:PiliPlus/pages/common/common_list_controller.dart';

mixin PageOrderMixin<R, T> on CommonListController<R, T> {
  int get ps;
  int get count;

  bool _pageDesc = false;
  bool get pageDesc => _pageDesc;

  @override
  // page++;
  // page = 1;
  set page(int value) {
    if (pageDesc) {
      if (value == 1) {
        super.page = ps > 0 ? math.max(1, (count / ps).ceil()) : 1;
      } else if (super.page <= 1) {
        isEnd = true;
      } else {
        super.page--;
      }
    } else {
      super.page = value;
    }
  }

  void updatePageOrder(bool value) {
    if (updatePageOrderOnly(value)) return;
    onReload();
  }

  bool updatePageOrderOnly(bool value) {
    if (count == 0) return true;
    _pageDesc = value;
    return false;
  }
}
