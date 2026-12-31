import 'package:PiliPlus/models_new/space/space_cheese/item.dart';
import 'package:PiliPlus/models_new/space/space_cheese/page.dart';

class SpaceCheeseData {
  List<SpaceCheeseItem>? items;
  SpaceCheesePage? page;

  SpaceCheeseData({this.items, this.page});

  factory SpaceCheeseData.fromJson(Map<String, dynamic> json) =>
      SpaceCheeseData(
        items: json['items'] is List
            ? (json['items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(SpaceCheeseItem.fromJson)
                  .toList()
            : null,
        page: json['page'] is Map<String, dynamic>
            ? SpaceCheesePage.fromJson(json['page'] as Map<String, dynamic>)
            : null,
      );
}
