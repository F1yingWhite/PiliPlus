import 'package:PiliPlus/utils/parse_string.dart';

class MsgLikeContent {
  String? business;
  String? title;
  String? image;
  String? nativeUri;

  MsgLikeContent({
    this.business,
    this.title,
    this.image,
    this.nativeUri,
  });

  factory MsgLikeContent.fromJson(Map<String, dynamic> json) {
    return MsgLikeContent(
      business: safeToString(json['business']),
      title: safeToString(json['title']),
      image: safeToString(json['image']),
      nativeUri: safeToString(json['native_uri']),
    );
  }
}
