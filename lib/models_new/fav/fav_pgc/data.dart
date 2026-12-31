import 'package:PiliPlus/models_new/fav/fav_pgc/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FavPgcData {
  List<FavPgcItemModel>? list;
  int? total;

  FavPgcData({this.list, this.total});

  factory FavPgcData.fromJson(Map<String, dynamic> json) => FavPgcData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(FavPgcItemModel.fromJson)
              .toList()
        : null,
    total: safeToInt(json['total']),
  );
}
