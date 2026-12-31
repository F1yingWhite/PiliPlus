import 'package:PiliPlus/models_new/space/space_fav/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Favourite2 {
  int? count;
  List<SpaceFavItemModel>? item;

  Favourite2({this.count, this.item});

  factory Favourite2.fromJson(Map<String, dynamic> json) => Favourite2(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceFavItemModel.fromJson)
              .toList()
        : null,
  );
}
