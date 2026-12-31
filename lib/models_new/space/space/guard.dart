import 'package:PiliPlus/models/model_owner.dart';

class Guard {
  String? uri;
  Object? count;
  List<Owner>? item;

  static final RegExp _countRegExp = RegExp(r'^(\d+)');

  Guard.fromJson(Map<String, dynamic> json) {
    uri = json['uri']?.toString();
    final rawItem = json['item'];
    if (rawItem is List) {
      item = rawItem
          .whereType<Map<String, dynamic>>()
          .map(Owner.fromJson)
          .toList();
    }
    final desc = json['desc']?.toString();
    if (desc != null) {
      count = _countRegExp.firstMatch(desc)?.group(1);
    }
  }
}
