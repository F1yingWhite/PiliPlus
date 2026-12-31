import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PopularPreciousData {
  int? mediaId;
  List<HotVideoItemModel>? list;

  PopularPreciousData({this.mediaId, this.list});

  factory PopularPreciousData.fromJson(Map<String, dynamic> json) =>
      PopularPreciousData(
        mediaId: safeToInt(json['media_id']),
        list: json['list'] is List
            ? (json['list'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(HotVideoItemModel.fromJson)
                  .toList()
            : null,
      );
}
