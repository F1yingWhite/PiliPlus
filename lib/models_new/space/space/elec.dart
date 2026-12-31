import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Elec {
  int? total;
  List<ElecItem>? list;

  Elec({
    this.total,
    this.list,
  });

  factory Elec.fromJson(Map<String, dynamic> json) => Elec(
    total: safeToInt(json['total']),
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ElecItem.fromJson)
              .toList()
        : null,
  );
}

class ElecItem extends Owner {
  String? uname;
  String? avatar;
  @override
  String? get face => avatar;

  ElecItem({
    this.uname,
    this.avatar,
  });

  factory ElecItem.fromJson(Map<String, dynamic> json) => ElecItem(
    uname: json['uname'] is String ? json['uname'] as String : null,
    avatar: json['avatar'] is String ? json['avatar'] as String : null,
  );
}
