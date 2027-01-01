import 'package:PiliPlus/utils/parse_int.dart';

class Rights {
  int? isCooperation;

  Rights({
    this.isCooperation,
  });

  factory Rights.fromJson(Map<String, dynamic> json) => Rights(
    isCooperation: safeToInt(json['is_cooperation']),
  );
}
