import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models_new/popular/popular_series_one/config.dart';

class PopularSeriesOneData {
  PopularSeriesConfig? config;
  String? reminder;
  List<HotVideoItemModel>? list;

  PopularSeriesOneData({this.config, this.reminder, this.list});

  factory PopularSeriesOneData.fromJson(Map<String, dynamic> json) =>
      PopularSeriesOneData(
        config: json['config'] is Map<String, dynamic>
            ? PopularSeriesConfig.fromJson(
                json['config'] as Map<String, dynamic>,
              )
            : null,
        reminder: json['reminder'] is String
            ? json['reminder'] as String
            : null,
        list: json['list'] is List
            ? (json['list'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(HotVideoItemModel.fromJson)
                  .toList()
            : null,
      );
}
