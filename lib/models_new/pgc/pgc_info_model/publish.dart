import 'package:PiliPlus/utils/parse_string.dart';

class Publish {
  String? pubTimeShow;

  Publish({
    this.pubTimeShow,
  });

  factory Publish.fromJson(Map<String, dynamic> json) => Publish(
    pubTimeShow: safeToString(json['pub_time_show']),
  );
}
