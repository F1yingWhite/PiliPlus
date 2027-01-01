import 'package:PiliPlus/models_new/member_guard/guard_top_list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MemberGuardData {
  List<GuardItem> guardTopList;
  int? hasMore;

  MemberGuardData({
    required this.guardTopList,
    this.hasMore,
  });

  factory MemberGuardData.fromJson(Map<String, dynamic> json) =>
      MemberGuardData(
        guardTopList: json['guard_top_list'] is List
            ? (json['guard_top_list'] as List<dynamic>)
                  .whereType<Map<String, dynamic>>()
                  .map(GuardItem.fromJson)
                  .toList()
            : const [],
        hasMore: safeToInt(json['has_more']),
      );
}
