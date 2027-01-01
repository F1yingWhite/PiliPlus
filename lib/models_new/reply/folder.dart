import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ReplyFolder {
  bool? hasFolded;
  bool? isFolded;
  String? rule;

  ReplyFolder({this.hasFolded, this.isFolded, this.rule});

  factory ReplyFolder.fromJson(Map<String, dynamic> json) => ReplyFolder(
    hasFolded: safeToBool(json['has_folded']),
    isFolded: safeToBool(json['is_folded']),
    rule: safeToString(json['rule']),
  );
}
