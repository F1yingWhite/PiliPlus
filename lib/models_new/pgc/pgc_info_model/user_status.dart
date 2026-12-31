import 'package:PiliPlus/models_new/pgc/pgc_info_model/user_progress.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class UserStatus {
  UserProgress? progress;
  int? favored;

  UserStatus({
    this.progress,
    this.favored,
  });

  factory UserStatus.fromJson(Map<String, dynamic> json) => UserStatus(
    progress: json['progress'] is Map<String, dynamic>
        ? UserProgress.fromJson(json['progress'] as Map<String, dynamic>)
        : null,
    favored: safeToInt(json['favored']),
  );
}
