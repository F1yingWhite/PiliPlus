import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class SimpleVoteInfo {
  int? choiceCnt;
  int? defaultShare;
  String? desc;
  int? endTime;
  int? status;
  int? uid;
  int? voteId;
  late int joinNum;

  SimpleVoteInfo({
    this.choiceCnt,
    this.defaultShare,
    this.desc,
    this.endTime,
    this.status,
    this.uid,
    this.voteId,
    this.joinNum = 0,
  });

  SimpleVoteInfo.fromJson(Map<String, dynamic> json) {
    choiceCnt = safeToInt(json['choice_cnt']);
    defaultShare = safeToInt(json['default_share']);
    desc = safeToString(json['desc']);
    endTime = safeToInt(json['end_time']);
    status = safeToInt(json['status']);
    uid = safeToInt(json['uid']);
    voteId = safeToInt(json['vote_id']);
    joinNum = safeToInt(json['join_num']) ?? 0;
  }
}

class VoteInfo extends SimpleVoteInfo {
  String? title;
  int? ctime;
  List<int>? myVotes;
  late List<Option> options;
  int? optionsCnt;
  int? voterLevel;
  String? face;
  String? name;
  // 0 文字, 1 图片
  int? type;
  int? votePublisher;
  int? duration;
  int? onlyFansLevel;

  VoteInfo({
    super.choiceCnt,
    super.defaultShare,
    super.desc,
    super.endTime,
    super.status,
    super.uid,
    super.voteId,
    super.joinNum = 0,
    this.title,
    this.ctime,
    this.myVotes,
    List<Option>? options,
    this.optionsCnt,
    this.voterLevel,
    this.face,
    this.name,
    this.type,
    this.votePublisher,
    this.duration,
    this.onlyFansLevel,
  }) : options = options ?? <Option>[];

  VoteInfo.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    title = safeToString(json['title']);
    votePublisher = safeToInt(json['vote_publisher']);
    uid = votePublisher ?? uid;
    ctime = safeToInt(json['ctime']);
    myVotes = json['my_votes'] is List
        ? (json['my_votes'] as List).map(safeToInt).nonNulls.toList()
        : null; // doVote
    options = json['options'] is List
        ? (json['options'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Option.fromJson)
              .toList()
        : <Option>[];
    optionsCnt = safeToInt(json['options_cnt']);
    voterLevel = safeToInt(json['voter_level']);
    face = safeToString(json['face']);
    name = safeToString(json['name']);
    type = safeToInt(json['type']);
  }

  factory VoteInfo.fromSeparatedJson(Map<String, dynamic> json) {
    final rawInfo = json['vote_info'];
    final info = rawInfo is Map<String, dynamic>
        ? VoteInfo.fromJson(rawInfo)
        : VoteInfo();
    final rawMyVotes = json['my_votes'];
    info.myVotes = rawMyVotes is List
        ? rawMyVotes.map(safeToInt).nonNulls.toList()
        : null; // voteInfo
    return info;
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'desc': desc,
    'type': type,
    'choice_cnt': choiceCnt,
    'duration': duration,
    'options': options.map((e) => e.toJson()).toList(),
    'only_fans_level': onlyFansLevel,
    'vote_publisher': votePublisher,
    if (voteId != null) 'vote_id': voteId,
  };
}

class Option {
  int? optIdx;
  String? optDesc;
  late int cnt;
  String? imgUrl;

  Option({
    this.optDesc,
    this.imgUrl,
  });

  Option.fromJson(Map<String, dynamic> json) {
    optIdx = safeToInt(json['opt_idx']);
    optDesc = safeToString(json['opt_desc']);
    cnt = safeToInt(json['cnt']) ?? 0;
    imgUrl = safeToString(json['img_url']);
  }

  Map<String, dynamic> toJson() => {
    'opt_desc': optDesc,
    'img_url': imgUrl,
  };
}
