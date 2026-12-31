import 'package:PiliPlus/models_new/msg/msg_like_detail/user.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MsgLikeDetailItem {
  MsgLikeDetailUser? user;
  int? likeTime;

  MsgLikeDetailItem({this.user, this.likeTime});

  factory MsgLikeDetailItem.fromJson(Map<String, dynamic> json) =>
      MsgLikeDetailItem(
        user: json['user'] is Map<String, dynamic>
            ? MsgLikeDetailUser.fromJson(json['user'] as Map<String, dynamic>)
            : null,
        likeTime: safeToInt(json['like_time']),
      );
}
