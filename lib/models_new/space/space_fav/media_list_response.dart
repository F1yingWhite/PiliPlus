import 'package:PiliPlus/models_new/space/space_fav/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MediaListResponse {
  int? count;
  List<SpaceFavItemModel>? list;

  MediaListResponse({this.count, this.list});

  factory MediaListResponse.fromJson(Map<String, dynamic> json) {
    return MediaListResponse(
      count: safeToInt(json['count']),
      list: json['list'] is List
          ? (json['list'] as List)
                .whereType<Map<String, dynamic>>()
                .map(SpaceFavItemModel.fromJson)
                .toList()
          : null,
    );
  }
}
