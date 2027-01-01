import 'package:PiliPlus/utils/parse_string.dart';

class MsgAtContent {
  String? business;
  String? image;
  String? sourceContent;
  String? nativeUri;

  MsgAtContent({
    this.business,
    this.image,
    this.sourceContent,
    this.nativeUri,
  });

  factory MsgAtContent.fromJson(Map<String, dynamic> json) => MsgAtContent(
    business: safeToString(json['business']),
    image: safeToString(json['image']),
    sourceContent: safeToString(json['source_content']),
    nativeUri: safeToString(json['native_uri']),
  );
}
