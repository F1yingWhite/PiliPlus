import 'package:PiliPlus/models/model_owner.dart';

class FollowingsFollowedUpper {
  List<Owner>? items;
  String? jumpUrl;

  FollowingsFollowedUpper({this.items, this.jumpUrl});

  factory FollowingsFollowedUpper.fromJson(Map<String, dynamic> json) =>
      FollowingsFollowedUpper(
        items: json['items'] is List
            ? (json['items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(Owner.fromJson)
                  .toList()
            : null,
        jumpUrl: json['jump_url'] is String ? json['jump_url'] as String : null,
      );
}
