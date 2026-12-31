import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LiveContributionRankItem {
  int? uid;
  String? name;
  String? face;
  int? score;
  UinfoMedal? uinfoMedal;

  LiveContributionRankItem({
    this.uid,
    this.name,
    this.face,
    this.score,
    this.uinfoMedal,
  });

  factory LiveContributionRankItem.fromJson(Map<String, dynamic> json) {
    final uinfo = json['uinfo'];
    final medal = uinfo is Map<String, dynamic> ? uinfo['medal'] : null;
    return LiveContributionRankItem(
      uid: safeToInt(json['uid']),
      name: json['name'] is String ? json['name'] as String : null,
      face: json['face'] is String ? json['face'] as String : null,
      score: safeToInt(json['score']),
      uinfoMedal: medal is Map<String, dynamic>
          ? UinfoMedal.fromJson(medal)
          : null,
    );
  }
}
