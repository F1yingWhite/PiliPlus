import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Cursor {
  bool? isEnd;
  int? id;
  int? time;

  Cursor({this.isEnd, this.id, this.time});

  factory Cursor.fromJson(Map<String, dynamic> json) => Cursor(
    isEnd: safeToBool(json['is_end']),
    id: safeToInt(json['id']),
    time: safeToInt(json['time']),
  );
}
