import 'package:PiliPlus/models_new/match/match_info/contest.dart';

class MatchInfoData {
  MatchContest? contest;

  MatchInfoData({this.contest});

  factory MatchInfoData.fromJson(Map<String, dynamic> json) => MatchInfoData(
    contest: json['contest'] is Map<String, dynamic>
        ? MatchContest.fromJson(json['contest'] as Map<String, dynamic>)
        : null,
  );
}
