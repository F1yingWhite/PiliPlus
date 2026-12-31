import 'package:PiliPlus/models_new/space/space_opus/item.dart';
import 'package:PiliPlus/utils/parse_bool.dart';

class SpaceOpusData {
  bool? hasMore;
  List<SpaceOpusItemModel>? items;
  String? offset;

  SpaceOpusData({this.hasMore, this.items, this.offset});

  factory SpaceOpusData.fromJson(Map<String, dynamic> json) => SpaceOpusData(
    hasMore: safeToBool(json['has_more']),
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceOpusItemModel.fromJson)
              .toList()
        : null,
    offset: json['offset'] is String ? json['offset'] as String : null,
  );
}
