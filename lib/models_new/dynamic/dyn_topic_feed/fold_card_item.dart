import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class FoldCardItem {
  int? foldCount;
  String? foldDesc;

  FoldCardItem({this.foldCount, this.foldDesc});

  factory FoldCardItem.fromJson(Map<String, dynamic> json) => FoldCardItem(
    foldCount: safeToInt(json['fold_count']),
    foldDesc: safeToString(json['fold_desc']),
  );
}
