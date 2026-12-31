import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FavFolderData {
  int? count;
  List<FavFolderInfo>? list;
  bool? hasMore;

  FavFolderData({this.count, this.list, this.hasMore});

  factory FavFolderData.fromJson(Map<String, dynamic> json) => FavFolderData(
    count: safeToInt(json['count']),
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(FavFolderInfo.fromJson)
              .toList()
        : null,
    hasMore: safeToBool(json['has_more']),
  );
}
