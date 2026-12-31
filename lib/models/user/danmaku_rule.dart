import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';

class RuleFilter {
  static final _regExp = RegExp(r'^/(.*)/$');

  List<String> dmFilterString = [];
  List<RegExp> dmRegExp = [];
  Set<String> dmUid = {};

  int count = 0;

  RuleFilter(
    List<String> dmFilterString,
    List<RegExp> dmRegExp,
    Set<String> dmUid, [
    int? count,
  ]) : dmFilterString = dmFilterString.where((e) => e.isNotEmpty).toList(),
       dmRegExp = dmRegExp.where((e) => e.pattern.isNotEmpty).toList(),
       dmUid = dmUid.where((e) => e.isNotEmpty).toSet() {
    this.count =
        count ??
        this.dmFilterString.length + this.dmRegExp.length + this.dmUid.length;
  }

  RuleFilter.fromRuleTypeEntries(List<List<SimpleRule>> rules) {
    dmFilterString = rules[0]
        .map((e) => e.filter)
        .where((e) => e.isNotEmpty)
        .toList();

    dmRegExp = <RegExp>[];
    for (final e in rules[1]) {
      final pattern = _regExp.matchAsPrefix(e.filter)?.group(1) ?? e.filter;
      if (pattern.isEmpty) continue;
      try {
        dmRegExp.add(RegExp(pattern, caseSensitive: false));
      } catch (_) {}
    }

    dmUid = rules[2].map((e) => e.filter).where((e) => e.isNotEmpty).toSet();

    count = dmFilterString.length + dmRegExp.length + dmUid.length;
  }

  RuleFilter.empty();

  bool remove(DanmakuElem elem) {
    return dmUid.contains(elem.midHash) ||
        dmFilterString.any((i) => elem.content.contains(i)) ||
        dmRegExp.any((i) => i.hasMatch(elem.content));
  }
}
