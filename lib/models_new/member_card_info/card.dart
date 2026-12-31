import 'package:PiliPlus/models/model_avatar.dart';

class Card {
  String? mid;
  String? name;
  String? face;
  BaseOfficialVerify? official;
  Vip? vip;

  Card({
    this.mid,
    this.name,
    this.face,
    this.official,
    this.vip,
  });

  factory Card.fromJson(Map<String, dynamic> json) => Card(
    mid: json['mid'] is String ? json['mid'] as String : null,
    name: json['name'] is String ? json['name'] as String : null,
    face: json['face'] is String ? json['face'] as String : null,
    official: json['Official'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(
            json['Official'] as Map<String, dynamic>,
          )
        : null,
    vip: json['vip'] is Map<String, dynamic>
        ? Vip.fromJson(json['vip'] as Map<String, dynamic>)
        : null,
  );
}
