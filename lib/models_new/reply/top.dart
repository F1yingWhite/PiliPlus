import 'package:PiliPlus/models_new/reply/upper.dart';

class Top {
  dynamic admin;
  Upper? upper;
  dynamic vote;

  Top({this.admin, this.upper, this.vote});

  factory Top.fromJson(Map<String, dynamic> json) => Top(
    admin: json['admin'],
    upper: json['upper'] is Map<String, dynamic>
        ? Upper.fromJson(json['upper'] as Map<String, dynamic>)
        : null,
    vote: json['vote'],
  );
}
