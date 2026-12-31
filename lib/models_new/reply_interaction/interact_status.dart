import 'package:PiliPlus/utils/parse_int.dart';

class InteractStatus {
  bool canModify;
  int status;

  InteractStatus({
    required this.canModify,
    required this.status,
  });

  factory InteractStatus.fromJson(Map<String, dynamic> json) => InteractStatus(
    canModify: json['can_modify'] == true,
    status: safeToInt(json['status']) ?? 0,
  );
}
