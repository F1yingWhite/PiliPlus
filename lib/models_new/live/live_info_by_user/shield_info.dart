import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';

class ShieldInfo {
  List<ShieldUserList>? shieldUserList;
  List<String>? keywordList;

  ShieldInfo({
    this.shieldUserList,
    this.keywordList,
  });

  factory ShieldInfo.fromJson(Map<String, dynamic> json) {
    final shieldUserList = json['shield_user_list'];
    final keywordList = json['keyword_list'];
    return ShieldInfo(
      shieldUserList: shieldUserList is List
          ? shieldUserList
                .whereType<Map<String, dynamic>>()
                .map(ShieldUserList.fromJson)
                .toList()
          : null,
      keywordList: keywordList is List ? keywordList.fromCast<String>() : null,
    );
  }
}
