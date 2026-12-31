import 'package:PiliPlus/models_new/fav/fav_note/list.dart';

class FavNoteData {
  List<FavNoteItemModel>? list;

  FavNoteData({this.list});

  factory FavNoteData.fromJson(Map<String, dynamic> json) => FavNoteData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(FavNoteItemModel.fromJson)
              .toList()
        : null,
  );
}
