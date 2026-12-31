import 'package:PiliPlus/models_new/reply/control.dart';
import 'package:PiliPlus/models_new/reply/reply.dart';
import 'package:PiliPlus/models_new/reply/upper.dart';
import 'package:PiliPlus/models_new/reply2reply/page.dart';
import 'package:PiliPlus/models_new/reply2reply/root.dart';

class ReplyReplyData {
  ReplyPage? page;
  Upper? upper;
  List<ReplyItemModel>? replies;
  ReplyRoot? root;
  ReplyControl? control;

  ReplyReplyData({
    this.page,
    this.upper,
    this.replies,
    this.root,
    this.control,
  });

  factory ReplyReplyData.fromJson(Map<String, dynamic> json) => ReplyReplyData(
    page: json['page'] is Map<String, dynamic>
        ? ReplyPage.fromJson(json['page'] as Map<String, dynamic>)
        : null,
    upper: json['upper'] is Map<String, dynamic>
        ? Upper.fromJson(json['upper'] as Map<String, dynamic>)
        : null,
    replies: json['replies'] is List
        ? (json['replies'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ReplyItemModel.fromJson)
              .toList()
        : null,
    root: json['root'] is Map<String, dynamic>
        ? ReplyRoot.fromJson(json['root'] as Map<String, dynamic>)
        : null,
    control: json['control'] is Map<String, dynamic>
        ? ReplyControl.fromJson(json['control'] as Map<String, dynamic>)
        : null,
  );
}
