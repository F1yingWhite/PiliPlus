import 'package:PiliPlus/utils/parse_int.dart';

class UpSelection {
  int? pendingCount;
  int? ignoreCount;

  UpSelection({this.pendingCount, this.ignoreCount});

  factory UpSelection.fromJson(Map<String, dynamic> json) => UpSelection(
    pendingCount: safeToInt(json['pending_count']),
    ignoreCount: safeToInt(json['ignore_count']),
  );
}
