import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class RelationData {
  int? attribute;
  int? mtime;
  List<int>? tag;
  int? special;

  RelationData({
    this.attribute,
    this.mtime,
    this.tag,
    this.special,
  });

  factory RelationData.fromJson(Map<String, dynamic> json) => RelationData(
    attribute: safeToInt(json['attribute']),
    mtime: safeToInt(json['mtime']),
    tag: json['tag'] is List ? (json['tag'] as List).fromCast<int>() : null,
    special: safeToInt(json['special']),
  );
}
