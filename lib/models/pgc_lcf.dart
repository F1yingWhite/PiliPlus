import 'package:PiliPlus/utils/parse_int.dart';

class PgcLCF {
  num? coinNumber;
  int? favorite;
  int? isOriginal;
  int? like;

  PgcLCF({
    this.coinNumber,
    this.favorite,
    this.isOriginal,
    this.like,
  });

  factory PgcLCF.fromJson(Map<String, dynamic> json) => PgcLCF(
    coinNumber: safeToNum(json["coin_number"]),
    favorite: safeToInt(json["favorite"]),
    isOriginal: safeToInt(json["is_original"]),
    like: safeToInt(json["like"]),
  );
}
