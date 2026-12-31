import 'package:PiliPlus/models_new/video/video_note_list/list.dart';
import 'package:PiliPlus/models_new/video/video_note_list/page.dart';

class VideoNoteData {
  List<VideoNoteItemModel>? list;
  Page? page;

  VideoNoteData({this.list, this.page});

  factory VideoNoteData.fromJson(Map<String, dynamic> json) => VideoNoteData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(VideoNoteItemModel.fromJson)
              .toList()
        : null,
    page: json['page'] is Map<String, dynamic>
        ? Page.fromJson(json['page'] as Map<String, dynamic>)
        : null,
  );
}
