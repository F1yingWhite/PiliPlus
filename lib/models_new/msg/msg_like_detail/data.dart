import 'package:PiliPlus/models_new/msg/msg_like_detail/card.dart';
import 'package:PiliPlus/models_new/msg/msg_like_detail/item.dart';
import 'package:PiliPlus/models_new/msg/msg_like_detail/page.dart';

class MsgLikeDetailData {
  MsgLikeDetailPage? page;
  MsgLikeDetailCard? card;
  List<MsgLikeDetailItem>? items;

  MsgLikeDetailData({this.page, this.card, this.items});

  factory MsgLikeDetailData.fromJson(Map<String, dynamic> json) =>
      MsgLikeDetailData(
        page: json['page'] is Map<String, dynamic>
            ? MsgLikeDetailPage.fromJson(json['page'] as Map<String, dynamic>)
            : null,
        card: json['card'] is Map<String, dynamic>
            ? MsgLikeDetailCard.fromJson(json['card'] as Map<String, dynamic>)
            : null,
        items: json['items'] is List
            ? (json['items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(MsgLikeDetailItem.fromJson)
                  .toList()
            : null,
      );
}
