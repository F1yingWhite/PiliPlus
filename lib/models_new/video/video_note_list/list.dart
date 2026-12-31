import 'package:PiliPlus/models_new/video/video_note_list/author.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class VideoNoteItemModel {
  int? cvid;
  String? summary;
  String? pubtime;
  Author? author;

  VideoNoteItemModel({
    this.cvid,
    this.summary,
    this.pubtime,
    this.author,
  });

  factory VideoNoteItemModel.fromJson(Map<String, dynamic> json) =>
      VideoNoteItemModel(
        cvid: safeToInt(json['cvid']),
        summary: json['summary'] is String ? json['summary'] as String : null,
        pubtime: json['pubtime'] is String ? json['pubtime'] as String : null,
        author: json['author'] is Map<String, dynamic>
            ? Author.fromJson(json['author'] as Map<String, dynamic>)
            : null,
      );
}
