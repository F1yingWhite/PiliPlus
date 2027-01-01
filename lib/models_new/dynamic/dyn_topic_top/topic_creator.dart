import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class TopicCreator {
  int? uid;
  String? face;
  String? name;

  TopicCreator({
    this.uid,
    this.face,
    this.name,
  });

  factory TopicCreator.fromJson(Map<String, dynamic> json) => TopicCreator(
    uid: safeToInt(json['uid']),
    face: safeToString(json['face']),
    name: safeToString(json['name']),
  );
}
