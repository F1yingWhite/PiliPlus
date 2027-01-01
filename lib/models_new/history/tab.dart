import 'package:PiliPlus/utils/parse_string.dart';

class HistoryTab {
  String? type;
  String? name;

  HistoryTab({this.type, this.name});

  factory HistoryTab.fromJson(Map<String, dynamic> json) => HistoryTab(
    type: safeToString(json['type']),
    name: safeToString(json['name']),
  );
}
