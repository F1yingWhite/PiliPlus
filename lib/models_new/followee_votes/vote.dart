import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FolloweeVote extends Owner {
  String _name;
  @override
  String get name => _name;
  String _face;
  @override
  String get face => _face;
  List<int> votes;
  int ctime;

  FolloweeVote({
    required super.mid,
    required this._name,
    required this._face,
    required this.votes,
    required this.ctime,
  });

  factory FolloweeVote.fromJson(Map<String, dynamic> json) {
    final rawUid = json['uid'];
    final rawCtime = json['ctime'];
    return FolloweeVote(
      mid: rawUid is num && !rawUid.isFinite ? null : safeToInt(rawUid),
      name: json['name'] is String ? json['name'] as String : '',
      face: json['face'] is String ? json['face'] as String : '',
      votes: json['votes'] is List
          ? (json['votes'] as List)
                .whereType<num>()
                .where((e) => e.isFinite)
                .map((e) => e.toInt())
                .toList()
          : <int>[],
      ctime: rawCtime is num && !rawCtime.isFinite
          ? 0
          : (safeToInt(rawCtime) ?? 0),
    );
  }
}
