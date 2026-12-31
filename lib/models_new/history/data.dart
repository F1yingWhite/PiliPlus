import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/history/tab.dart';

class HistoryData {
  List<HistoryTab>? tab;
  List<HistoryItemModel>? list;

  HistoryData({this.tab, this.list});

  factory HistoryData.fromJson(Map<String, dynamic> json) => HistoryData(
    tab: json['tab'] is List
        ? (json['tab'] as List)
              .whereType<Map<String, dynamic>>()
              .map(HistoryTab.fromJson)
              .toList()
        : null,
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(HistoryItemModel.fromJson)
              .toList()
        : null,
  );
}
