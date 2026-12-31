import 'package:PiliPlus/models/dynamics/eva3_user.dart';

class Eva3Toy {
  Eva3ToyInfo? info;

  Eva3Toy({this.info});

  factory Eva3Toy.fromJson(Map<String, dynamic> json) => Eva3Toy(
    info: json['info'] is Map<String, dynamic>
        ? Eva3ToyInfo.fromJson(json['info'] as Map<String, dynamic>)
        : null,
  );
}

class Eva3ToyInfo {
  Eva3UserDetail? up;
  String? title;
  String? poster;
  String? statText;
  String? jumpUri;

  Eva3ToyInfo({
    this.up,
    this.title,
    this.poster,
    this.statText,
    this.jumpUri,
  });

  factory Eva3ToyInfo.fromJson(Map<String, dynamic> json) => Eva3ToyInfo(
    up: json['up'] is Map<String, dynamic>
        ? Eva3UserDetail.fromJson(json['up'] as Map<String, dynamic>)
        : null,
    title: json['title'] is String ? json['title'] as String : null,
    poster: json['poster'] is String ? json['poster'] as String : null,
    statText: json['stat_text'] is String ? json['stat_text'] as String : null,
    jumpUri: json['jump_uri'] is String ? json['jump_uri'] as String : null,
  );
}
