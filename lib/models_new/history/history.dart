import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class History {
  int? oid;
  int? epid;
  String? bvid;
  int? page;
  int? cid;
  String? business;

  History({
    this.oid,
    this.epid,
    this.bvid,
    this.page,
    this.cid,
    this.business,
  });

  factory History.fromJson(Map<String, dynamic> json) {
    final cid = safeToInt(json['cid']);
    return History(
      oid: safeToInt(json['oid']),
      epid: safeToInt(json['epid']),
      bvid: safeToString(json['bvid']),
      page: safeToInt(json['page']),
      cid: cid == 0 ? null : cid,
      business: safeToString(json['business']),
    );
  }
}
