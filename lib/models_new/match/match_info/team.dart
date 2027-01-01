import 'package:PiliPlus/utils/parse_string.dart';

class MatchTeam {
  String? title;
  String? logo;
  String? logoFull;

  MatchTeam({
    this.title,
    this.logo,
    this.logoFull,
  });

  factory MatchTeam.fromJson(Map<String, dynamic> json) => MatchTeam(
    title: safeToString(json['title']),
    logo: safeToString(json['logo']),
    logoFull: safeToString(json['logoFull']),
  );
}
