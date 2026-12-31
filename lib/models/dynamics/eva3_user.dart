class Eva3User {
  Eva3UserInfo? info;

  Eva3User({this.info});

  factory Eva3User.fromJson(Map<String, dynamic> json) => Eva3User(
    info: json['info'] is Map<String, dynamic>
        ? Eva3UserInfo.fromJson(json['info'] as Map<String, dynamic>)
        : null,
  );
}

class Eva3UserInfo {
  Eva3UserDetail? user;
  String? follower;
  String? like;
  String? desc;

  Eva3UserInfo({
    this.user,
    this.follower,
    this.like,
    this.desc,
  });

  factory Eva3UserInfo.fromJson(Map<String, dynamic> json) => Eva3UserInfo(
    user: json['user'] is Map<String, dynamic>
        ? Eva3UserDetail.fromJson(json['user'] as Map<String, dynamic>)
        : null,
    follower: json['follower'] is String ? json['follower'] as String : null,
    like: json['like'] is String ? json['like'] as String : null,
    desc: json['desc'] is String ? json['desc'] as String : null,
  );
}

class Eva3UserDetail {
  String? mid;
  String? name;
  String? face;

  Eva3UserDetail({
    this.mid,
    this.name,
    this.face,
  });

  factory Eva3UserDetail.fromJson(Map<String, dynamic> json) => Eva3UserDetail(
    mid: json['mid'] is String ? json['mid'] as String : null,
    name: json['name'] is String ? json['name'] as String : null,
    face: json['face'] is String ? json['face'] as String : null,
  );
}
