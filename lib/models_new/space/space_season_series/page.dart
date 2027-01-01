import 'package:PiliPlus/utils/parse_int.dart';

class SpaceSsPage {
  int? total;

  SpaceSsPage({
    this.total,
  });

  factory SpaceSsPage.fromJson(Map<String, dynamic> json) => SpaceSsPage(
    total: safeToInt(json["total"]),
  );
}
