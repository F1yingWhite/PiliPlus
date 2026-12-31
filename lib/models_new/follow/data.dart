import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FollowData {
  List<FollowItemModel>? list;
  int? total;

  FollowData({required this.list, this.total});

  factory FollowData.fromJson(Map<String, dynamic> json) {
    final list = json['list'];
    return FollowData(
      list: list is List
          ? list
                .whereType<Map<String, dynamic>>()
                .map(FollowItemModel.fromJson)
                .toList()
          : null,
      total: safeToInt(json['total']),
    );
  }
}
