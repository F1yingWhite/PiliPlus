import 'package:PiliPlus/utils/parse_bool.dart';

class SpaceCheesePage {
  bool? next;

  SpaceCheesePage({this.next});

  factory SpaceCheesePage.fromJson(Map<String, dynamic> json) =>
      SpaceCheesePage(
        next: safeToBool(json['next']),
      );
}
