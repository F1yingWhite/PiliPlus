import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class FollowUpModel {
  LiveUsers? liveUsers;
  List<UpItem>? upList;
  bool? hasMore;
  String? offset;

  void addAllUpList(List<UpItem> newList) {
    if (upList != null) {
      upList!.addAll(newList);
    } else {
      upList = newList;
    }
  }

  factory FollowUpModel.fromJson(Map<String, dynamic> json) {
    final rawUpList = json['up_list'];
    final model = FollowUpModel.fromUpList(
      rawUpList is Map<String, dynamic> ? rawUpList : null,
    );
    final liveUsers = json['live_users'];
    if (liveUsers is Map<String, dynamic>) {
      model.liveUsers = LiveUsers.fromJson(liveUsers);
    }
    return model;
  }

  FollowUpModel.fromUpList(Map<String, dynamic>? json) {
    if (json != null) {
      upList = json['items'] is List
          ? (json['items'] as List)
                .whereType<Map<String, dynamic>>()
                .map(UpItem.fromJson)
                .toList()
          : null;
      hasMore = safeToBool(json['has_more']);
      offset = safeToString(json['offset']);
    }
  }

  FollowUpModel.fromFollowList(Map<String, dynamic> json) {
    upList = json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(FollowItemModel.fromJson)
              .toList()
        : null;
  }
}

class LiveUsers {
  LiveUsers({
    this.count,
    this.group,
    this.items,
  });

  int? count;
  String? group;
  List<LiveUserItem>? items;

  LiveUsers.fromJson(Map<String, dynamic> json) {
    count = safeToInt(json['count']) ?? 0;
    group = safeToString(json['group']);
    items = json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LiveUserItem.fromJson)
              .toList()
        : null;
  }
}

class LiveUserItem extends UpItem {
  bool? isReserveRecall;
  String? jumpUrl;
  int? roomId;
  String? title;

  LiveUserItem.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    isReserveRecall = safeToBool(json['is_reserve_recall']);
    jumpUrl = safeToString(json['jump_url']);
    roomId = safeToInt(json['room_id']);
    title = safeToString(json['title']);
  }
}

class UpItem {
  String? face;
  bool? hasUpdate;
  late int mid;
  String? uname;

  UpItem({
    this.face,
    this.hasUpdate,
    required this.mid,
    this.uname,
  });

  UpItem.fromJson(Map<String, dynamic> json) {
    face = safeToString(json['face']);
    hasUpdate = safeToBool(json['has_update']);
    mid = safeToInt(json['mid']) ?? 0;
    uname = safeToString(json['uname']);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is UpItem && mid == other.mid;

  @override
  int get hashCode => mid.hashCode;
}
