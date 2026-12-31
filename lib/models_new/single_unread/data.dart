import 'package:PiliPlus/utils/parse_int.dart';

class SingleUnreadData {
  int unfollowUnread;
  int followUnread;
  int unfollowPushMsg;
  int dustbinPushMsg;
  int dustbinUnread;
  int bizMsgUnfollowUnread;
  int bizMsgFollowUnread;
  int customUnread;

  SingleUnreadData({
    required this.unfollowUnread,
    required this.followUnread,
    required this.unfollowPushMsg,
    required this.dustbinPushMsg,
    required this.dustbinUnread,
    required this.bizMsgUnfollowUnread,
    required this.bizMsgFollowUnread,
    required this.customUnread,
  });

  factory SingleUnreadData.fromJson(Map<String, dynamic> json) =>
      SingleUnreadData(
        unfollowUnread: safeToInt(json['unfollow_unread']) ?? 0,
        followUnread: safeToInt(json['follow_unread']) ?? 0,
        unfollowPushMsg: safeToInt(json['unfollow_push_msg']) ?? 0,
        dustbinPushMsg: safeToInt(json['dustbin_push_msg']) ?? 0,
        dustbinUnread: safeToInt(json['dustbin_unread']) ?? 0,
        bizMsgUnfollowUnread: safeToInt(json['biz_msg_unfollow_unread']) ?? 0,
        bizMsgFollowUnread: safeToInt(json['biz_msg_follow_unread']) ?? 0,
        customUnread: safeToInt(json['custom_unread']) ?? 0,
      );
}
