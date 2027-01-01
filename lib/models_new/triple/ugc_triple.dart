import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class UgcTriple {
  bool? like;
  bool? coin;
  bool? fav;
  int? multiply;

  UgcTriple({
    this.like,
    this.coin,
    this.fav,
    this.multiply,
  });

  factory UgcTriple.fromJson(Map<String, dynamic> json) => UgcTriple(
    like: safeToBool(json["like"]),
    coin: safeToBool(json["coin"]),
    fav: safeToBool(json["fav"]),
    multiply: safeToInt(json["multiply"]),
  );
}
