import 'package:PiliPlus/models_new/space/space_fav/media_list_response.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceFavData {
  int? id;
  String? name;
  MediaListResponse? mediaListResponse;

  SpaceFavData({this.id, this.name, this.mediaListResponse});

  factory SpaceFavData.fromJson(Map<String, dynamic> json) => SpaceFavData(
    id: safeToInt(json['id']),
    name: json['name'] is String ? json['name'] as String : null,
    mediaListResponse: json['mediaListResponse'] is Map<String, dynamic>
        ? MediaListResponse.fromJson(
            json['mediaListResponse'] as Map<String, dynamic>,
          )
        : null,
  );
}
