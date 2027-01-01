import 'package:PiliPlus/utils/parse_bool.dart';

class UpAction {
  bool? like;
  bool? reply;

  UpAction({this.like, this.reply});

  factory UpAction.fromJson(Map<String, dynamic> json) => UpAction(
    like: safeToBool(json['like']),
    reply: safeToBool(json['reply']),
  );
}
