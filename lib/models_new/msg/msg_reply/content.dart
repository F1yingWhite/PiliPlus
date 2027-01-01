import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class MsgReplyContent {
  int? subjectId;
  int? businessId;
  String? business;
  String? nativeUri;
  String? rootReplyContent;
  String? sourceContent;
  String? targetReplyContent;

  MsgReplyContent({
    this.subjectId,
    this.businessId,
    this.business,
    this.nativeUri,
    this.rootReplyContent,
    this.sourceContent,
    this.targetReplyContent,
  });

  factory MsgReplyContent.fromJson(Map<String, dynamic> json) {
    return MsgReplyContent(
      subjectId: safeToInt(json['subject_id']),
      businessId: safeToInt(json['business_id']),
      business: safeToString(json['business']),
      nativeUri: safeToString(json['native_uri']),
      rootReplyContent: safeToString(json['root_reply_content']),
      sourceContent: safeToString(json['source_content']),
      targetReplyContent: safeToString(json['target_reply_content']),
    );
  }
}
