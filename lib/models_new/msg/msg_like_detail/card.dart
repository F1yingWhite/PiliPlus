import 'package:PiliPlus/utils/parse_string.dart';

class MsgLikeDetailCard {
  String? business;
  String? title;

  MsgLikeDetailCard({
    this.business,
    this.title,
  });

  factory MsgLikeDetailCard.fromJson(Map<String, dynamic> json) =>
      MsgLikeDetailCard(
        business: safeToString(json['business']),
        title: safeToString(json['title']),
      );
}
