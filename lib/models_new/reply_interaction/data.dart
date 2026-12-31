import 'package:PiliPlus/models_new/reply_interaction/interact_status.dart';

class ReplyInteractData {
  InteractStatus upReplySelection;
  InteractStatus upReply;
  // InteractStatus upDm;

  ReplyInteractData({
    required this.upReplySelection,
    required this.upReply,
    // required this.upDm,
  });

  factory ReplyInteractData.fromJson(Map<String, dynamic> json) =>
      ReplyInteractData(
        upReplySelection: json['up_reply_selection'] is Map<String, dynamic>
            ? InteractStatus.fromJson(
                json['up_reply_selection'] as Map<String, dynamic>,
              )
            : InteractStatus(canModify: false, status: 0),
        upReply: json['up_reply'] is Map<String, dynamic>
            ? InteractStatus.fromJson(json['up_reply'] as Map<String, dynamic>)
            : InteractStatus(canModify: false, status: 0),
        // upDm: InteractStatus.fromJson(json["up_dm"]),
      );
}
