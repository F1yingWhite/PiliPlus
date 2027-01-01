import 'package:PiliPlus/utils/parse_string.dart';

class RejectPage {
  String? title;
  String? text;

  RejectPage({this.title, this.text});

  factory RejectPage.fromJson(Map<String, dynamic> json) => RejectPage(
    title: safeToString(json['title']),
    text: safeToString(json['text']),
  );
}
