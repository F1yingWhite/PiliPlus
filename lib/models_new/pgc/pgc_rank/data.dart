import 'package:PiliPlus/models_new/pgc/pgc_rank/pgc_rank_item_model.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Data {
  List<PgcRankItemModel>? list;
  String? note;
  int? seasonType;

  Data({this.list, this.note, this.seasonType});

  factory Data.fromJson(Map<String, dynamic> json) => Data(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(PgcRankItemModel.fromJson)
              .toList()
        : null,
    note: json['note'] is String ? json['note'] as String : null,
    seasonType: safeToInt(json['season_type']),
  );
}
