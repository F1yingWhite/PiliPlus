import 'package:PiliPlus/utils/parse_string.dart';

class MatchSeason {
  String? title;
  String? logo;

  MatchSeason({
    this.title,
    this.logo,
  });

  factory MatchSeason.fromJson(Map<String, dynamic> json) => MatchSeason(
    title: safeToString(json['title']),
    logo: safeToString(json['logo']),
  );
}
