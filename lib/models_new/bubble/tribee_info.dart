import 'package:PiliPlus/utils/parse_string.dart';

class TribeInfo {
  String? id;
  String? title;
  String? subTitle;
  String? faceUrl;
  String? jumpUri;
  String? summary;

  TribeInfo({
    this.id,
    this.title,
    this.subTitle,
    this.faceUrl,
    this.jumpUri,
    this.summary,
  });

  factory TribeInfo.fromJson(Map<String, dynamic> json) => TribeInfo(
    id: safeToString(json['id']),
    title: safeToString(json['title']),
    subTitle: safeToString(json['sub_title']),
    faceUrl: safeToString(json['face_url']),
    jumpUri: safeToString(json['jump_uri']),
    summary: safeToString(json['summary']),
  );
}
