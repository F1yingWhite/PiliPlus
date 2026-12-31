import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:hive_ce/hive.dart';

class RuleFilterAdapter extends TypeAdapter<RuleFilter> {
  @override
  final int typeId = 12;

  @override
  RuleFilter read(BinaryReader reader) {
    final dmFilterString = reader
        .readStringList()
        .where((e) => e.isNotEmpty)
        .toList();
    final dmRegExp = <RegExp>[];
    for (final pattern in reader.readStringList()) {
      if (pattern.isEmpty) continue;
      try {
        dmRegExp.add(RegExp(pattern, caseSensitive: false));
      } catch (_) {}
    }
    final dmUid = reader.readStringList().where((e) => e.isNotEmpty).toSet();
    return RuleFilter(dmFilterString, dmRegExp, dmUid);
  }

  @override
  void write(BinaryWriter writer, RuleFilter obj) {
    writer
      ..writeStringList(obj.dmFilterString)
      ..writeStringList(obj.dmRegExp.map((i) => i.pattern).toList())
      ..writeStringList(obj.dmUid.toList());
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuleFilterAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
