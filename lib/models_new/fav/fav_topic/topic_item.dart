import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class FavTopicItem {
  int? id;
  String? name;

  FavTopicItem({
    this.id,
    this.name,
  });

  factory FavTopicItem.fromJson(Map<String, dynamic> json) => FavTopicItem(
    id: safeToInt(json['id']),
    name: safeToString(json['name']),
  );
}
