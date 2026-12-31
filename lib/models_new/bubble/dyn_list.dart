import 'package:PiliPlus/models_new/bubble/meta.dart';

class DynList {
  String? dynId;
  String? title;
  Meta? meta;

  DynList({
    this.dynId,
    this.title,
    this.meta,
  });

  factory DynList.fromJson(Map<String, dynamic> json) => DynList(
    dynId: json['dyn_id'] is String ? json['dyn_id'] as String : null,
    title: json['title'] is String ? json['title'] as String : null,
    meta: json['meta'] is Map<String, dynamic>
        ? Meta.fromJson(json['meta'] as Map<String, dynamic>)
        : null,
  );
}
