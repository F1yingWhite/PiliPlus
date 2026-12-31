import 'package:PiliPlus/pages/common/multi_select/base.dart';

class FavNoteItemModel with MultiSelectData {
  FavNoteItemModel({
    this.webUrl,
    this.title,
    this.summary,
    this.message,
    this.pic,
    this.cvid,
    this.noteId,
  });

  String? webUrl;
  String? title;
  String? summary;
  String? message;
  String? pic;
  dynamic cvid;
  dynamic noteId;

  FavNoteItemModel.fromJson(Map json) {
    webUrl = json['web_url'] is String ? json['web_url'] as String : null;
    title = json['title'] is String ? json['title'] as String : null;
    summary = json['summary'] is String ? json['summary'] as String : null;
    message = json['message'] is String ? json['message'] as String : null;
    final arc = json['arc'];
    pic = arc is Map && arc['pic'] is String ? arc['pic'] as String : null;
    cvid = json['cvid'];
    noteId = json['note_id'];
  }
}
