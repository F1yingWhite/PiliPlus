import 'package:PiliPlus/utils/parse_int.dart';

class Ugc {
  int? firstCid;

  Ugc({this.firstCid});

  factory Ugc.fromJson(Map<String, dynamic> json) => Ugc(
    firstCid: safeToInt(json['first_cid']),
  );
}
