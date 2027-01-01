import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class TopicItem {
  int id;
  String name;
  int view;
  int discuss;
  int fav;
  int like;
  String? description;
  bool? isFav;
  bool? isLike;

  TopicItem({
    required this.id,
    required this.name,
    required this.view,
    required this.discuss,
    required this.fav,
    required this.like,
    this.description,
    this.isFav,
    this.isLike,
  });

  factory TopicItem.fromJson(Map<String, dynamic> json) => TopicItem(
    id: safeToInt(json['id']) ?? 0,
    name: safeToString(json['name']) ?? '',
    view: safeToInt(json['view']) ?? 0,
    discuss: safeToInt(json['discuss']) ?? 0,
    fav: safeToInt(json['fav']) ?? 0,
    like: safeToInt(json['like']) ?? 0,
    description: safeToString(json['description']),
    isFav: safeToBool(json['is_fav']),
    isLike: safeToBool(json['is_like']),
  );
}
