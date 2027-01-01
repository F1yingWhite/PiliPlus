import 'package:PiliPlus/utils/parse_int.dart';

class SpaceRelation {
  int? status;
  int? isFollow;
  int? isFollowed;

  SpaceRelation({
    this.status,
    this.isFollow,
    this.isFollowed,
  });

  factory SpaceRelation.fromJson(Map<String, dynamic> json) => SpaceRelation(
    status: safeToInt(json['status']),
    isFollow: safeToInt(json['is_follow']),
    isFollowed: safeToInt(json['is_followed']),
  );
}
