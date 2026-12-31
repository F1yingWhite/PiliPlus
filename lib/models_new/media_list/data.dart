import 'package:PiliPlus/models_new/media_list/media_list.dart';

class MediaListData {
  List<MediaListItemModel> mediaList;

  MediaListData({
    required this.mediaList,
  });

  factory MediaListData.fromJson(Map<String, dynamic> json) {
    final mediaList = json['media_list'];
    return MediaListData(
      mediaList: mediaList is List
          ? mediaList
                .whereType<Map<String, dynamic>>()
                .map(MediaListItemModel.fromJson)
                .toList()
          : <MediaListItemModel>[],
    );
  }
}
