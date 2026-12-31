import 'package:PiliPlus/models_new/coin_log/list.dart';

class CoinLogData {
  CoinLogData({this.list});

  List<CoinLogItem>? list;

  factory CoinLogData.fromJson(Map<String, dynamic> json) => CoinLogData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(CoinLogItem.fromJson)
              .toList()
        : null,
  );
}
