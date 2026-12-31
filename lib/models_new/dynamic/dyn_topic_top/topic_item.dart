import 'package:PiliPlus/utils/parse_int.dart';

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
    name: (json['name'] as String?) ?? '',
    view: safeToInt(json['view']) ?? 0,
    discuss: safeToInt(json['discuss']) ?? 0,
    fav: safeToInt(json['fav']) ?? 0,
    like: safeToInt(json['like']) ?? 0,
    description: json['description'] as String?,
    isFav: json['is_fav'] as bool?,
    isLike: json['is_like'] as bool?,
  );
}
