import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PgcTriple {
  num? coin;
  num? coinNumber;
  int? favorite;
  int? fmid;
  int? follow;
  int? like;
  bool? relation;

  PgcTriple({
    this.coin,
    this.coinNumber,
    this.favorite,
    this.fmid,
    this.follow,
    this.like,
    this.relation,
  });

  factory PgcTriple.fromJson(Map<String, dynamic> json) => PgcTriple(
    coin: safeToNum(json["coin"]),
    coinNumber: safeToNum(json["coin_number"]),
    favorite: safeToInt(json["favorite"]),
    fmid: safeToInt(json["fmid"]),
    follow: safeToInt(json["follow"]),
    like: safeToInt(json["like"]),
    relation: safeToBool(json["relation"]),
  );
}
