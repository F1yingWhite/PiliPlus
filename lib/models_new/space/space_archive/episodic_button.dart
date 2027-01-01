import 'package:PiliPlus/utils/parse_string.dart';

class EpisodicButton {
  String? text;
  String? uri;

  EpisodicButton({this.text, this.uri});

  factory EpisodicButton.fromJson(Map<String, dynamic> json) {
    return EpisodicButton(
      text: safeToString(json['text']),
      uri: safeToString(json['uri']),
    );
  }
}
