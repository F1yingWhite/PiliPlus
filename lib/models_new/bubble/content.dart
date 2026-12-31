import 'package:PiliPlus/models_new/bubble/dyn_list.dart';

class Content {
  String? count;
  List<DynList>? dynList;

  Content({this.count, this.dynList});

  factory Content.fromJson(Map<String, dynamic> json) => Content(
    count: json['count'] is String ? json['count'] as String : null,
    dynList: json['dyn_list'] is List
        ? (json['dyn_list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(DynList.fromJson)
              .toList()
        : null,
  );
}
