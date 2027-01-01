import 'package:PiliPlus/models_new/space/space/tab2.dart';
import 'package:PiliPlus/pages/member/controller.dart';
import 'package:collection/collection.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberContributeCtr extends GetxController
    with GetSingleTickerProviderStateMixin {
  MemberContributeCtr({
    required this.heroTag,
    required this.initialIndex,
  });
  final String? heroTag;
  final int? initialIndex;

  TabController? tabController;
  List<Tab>? tabs;
  late final _ctr = Get.find<MemberController>(tag: heroTag);
  List<SpaceTab2Item>? items;

  @override
  void onInit() {
    super.onInit();
    final contribute = _ctr.tab2?.firstWhereOrNull(
      (item) => item.param == 'contribute',
    );
    if (contribute == null) return;
    final rawItems = contribute.items;
    if (rawItems != null && rawItems.isNotEmpty) {
      final items = List<SpaceTab2Item>.of(rawItems);
      this.items = items;
      if (items.length > 1) {
        // show if exist
        if (_ctr.hasSeasonOrSeries == true &&
            !items.any((item) => item.param == 'ugcSeason')) {
          items.add(const SpaceTab2Item(param: 'ugcSeason', title: '全部合集/列表'));
        }
        tabs = items.map((item) => Tab(text: item.title)).toList();
        tabController = TabController(
          vsync: this,
          length: items.length,
          initialIndex: (initialIndex ?? 0).clamp(0, items.length - 1),
        );
      }
    }
  }

  @override
  void onClose() {
    tabController?.dispose();
    super.onClose();
  }
}
