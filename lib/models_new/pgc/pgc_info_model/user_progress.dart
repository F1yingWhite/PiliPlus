import 'package:PiliPlus/utils/parse_int.dart';

class UserProgress {
  UserProgress({
    this.lastEpId,
  });

  int? lastEpId;

  UserProgress.fromJson(Map<String, dynamic> json) {
    lastEpId = safeToInt(json['last_ep_id']);
  }
}
