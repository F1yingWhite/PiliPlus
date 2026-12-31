import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';

class FavDetailData {
  FavFolderInfo? info;
  List<FavDetailItemModel>? medias;
  bool? hasMore;

  FavDetailData({this.info, this.medias, this.hasMore});

  factory FavDetailData.fromJson(
    Map<String, dynamic> json, {
    bool pageDesc = false,
  }) {
    final rawMedias = json['medias'];
    return FavDetailData(
      info: json['info'] is Map<String, dynamic>
          ? FavFolderInfo.fromJson(json['info'] as Map<String, dynamic>)
          : null,
      medias: rawMedias is List
          ? (pageDesc ? rawMedias.reversed : rawMedias)
                .whereType<Map<String, dynamic>>()
                .map(FavDetailItemModel.fromJson)
                .toList()
          : null,
      hasMore: json['has_more'] is bool ? json['has_more'] as bool : null,
    );
  }
}
