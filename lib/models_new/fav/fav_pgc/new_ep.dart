import 'package:PiliPlus/utils/parse_string.dart';

class NewEp {
  String? indexShow;

  NewEp({
    this.indexShow,
  });

  factory NewEp.fromJson(Map<String, dynamic> json) => NewEp(
    indexShow: safeToString(json['index_show']),
  );
}
