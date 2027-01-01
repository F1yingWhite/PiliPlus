import 'package:PiliPlus/utils/parse_bool.dart';

class MsgLikeDetailPage {
  bool? isEnd;

  MsgLikeDetailPage({this.isEnd});

  factory MsgLikeDetailPage.fromJson(Map<String, dynamic> json) =>
      MsgLikeDetailPage(
        isEnd: safeToBool(json['is_end']),
      );
}
