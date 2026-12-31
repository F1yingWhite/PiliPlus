import 'package:PiliPlus/models_new/dynamic/dyn_reaction/item.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class DynReactionData {
  bool? hasMore;
  List<DynReactionItem>? items;
  String? offset;
  int total;

  DynReactionData({this.hasMore, this.items, this.offset, required this.total});

  factory DynReactionData.fromJson(Map<String, dynamic> json) =>
      DynReactionData(
        hasMore: safeToBool(json['has_more']),
        items: json['items'] is List
            ? (json['items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(DynReactionItem.fromJson)
                  .toList()
            : null,
        offset: json['offset'] is String ? json['offset'] as String : null,
        total: safeToInt(json['total']) ?? 0,
      );
}
