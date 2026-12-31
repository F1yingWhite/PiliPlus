class Eva3Vote {
  Eva3VoteInfo? info;

  Eva3Vote({this.info});

  factory Eva3Vote.fromJson(Map<String, dynamic> json) => Eva3Vote(
    info: json['info'] is Map<String, dynamic>
        ? Eva3VoteInfo.fromJson(json['info'] as Map<String, dynamic>)
        : null,
  );
}

class Eva3VoteInfo {
  String? voteId;
  String? joinNum;
  String? title;

  Eva3VoteInfo({
    this.voteId,
    this.joinNum,
    this.title,
  });

  factory Eva3VoteInfo.fromJson(Map<String, dynamic> json) => Eva3VoteInfo(
    voteId: json['vote_id'] is String ? json['vote_id'] as String : null,
    joinNum: json['join_num'] is String ? json['join_num'] as String : null,
    title: json['title'] is String ? json['title'] as String : null,
  );
}
