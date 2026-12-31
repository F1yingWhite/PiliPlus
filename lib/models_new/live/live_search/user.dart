import 'package:PiliPlus/models_new/live/live_search/user_item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class User {
  List<LiveSearchUserItemModel>? list;
  int? totalUser;

  User({this.list, this.totalUser});

  factory User.fromJson(Map<String, dynamic> json) => User(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LiveSearchUserItemModel.fromJson)
              .toList()
        : null,
    totalUser: safeToInt(json['total_user']),
  );
}
