import 'package:PiliPlus/utils/parse_int.dart';

class Rights {
  int? isSteinGate;

  Rights({
    this.isSteinGate,
  });

  factory Rights.fromJson(Map<String, dynamic> json) => Rights(
    isSteinGate: safeToInt(json['is_stein_gate']),
  );
}
