import 'package:PiliPlus/models_new/reply/content.dart';
import 'package:PiliPlus/models_new/reply/folder.dart';
import 'package:PiliPlus/models_new/reply/member.dart';
import 'package:PiliPlus/models_new/reply/reply.dart';
import 'package:PiliPlus/models_new/reply/reply_control.dart';
import 'package:PiliPlus/models_new/reply/up_action.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class TopReply {
  int? rpid;
  int? oid;
  int? type;
  int? mid;
  int? root;
  int? parent;
  int? dialog;
  int? count;
  int? rcount;
  int? state;
  int? fansgrade;
  int? attr;
  int? ctime;
  String? midStr;
  String? oidStr;
  String? rpidStr;
  String? rootStr;
  String? parentStr;
  String? dialogStr;
  int? like;
  int? action;
  ReplyMember? member;
  ReplyContent? content;
  List<ReplyItemModel>? replies;
  int? assist;
  UpAction? upAction;
  bool? invisible;
  ReplyControl? replyControl;
  ReplyFolder? folder;
  String? dynamicIdStr;
  String? noteCvidStr;
  String? trackInfo;

  TopReply({
    this.rpid,
    this.oid,
    this.type,
    this.mid,
    this.root,
    this.parent,
    this.dialog,
    this.count,
    this.rcount,
    this.state,
    this.fansgrade,
    this.attr,
    this.ctime,
    this.midStr,
    this.oidStr,
    this.rpidStr,
    this.rootStr,
    this.parentStr,
    this.dialogStr,
    this.like,
    this.action,
    this.member,
    this.content,
    this.replies,
    this.assist,
    this.upAction,
    this.invisible,
    this.replyControl,
    this.folder,
    this.dynamicIdStr,
    this.noteCvidStr,
    this.trackInfo,
  });

  factory TopReply.fromJson(Map<String, dynamic> json) => TopReply(
    rpid: safeToInt(json['rpid']),
    oid: safeToInt(json['oid']),
    type: safeToInt(json['type']),
    mid: safeToInt(json['mid']),
    root: safeToInt(json['root']),
    parent: safeToInt(json['parent']),
    dialog: safeToInt(json['dialog']),
    count: safeToInt(json['count']),
    rcount: safeToInt(json['rcount']),
    state: safeToInt(json['state']),
    fansgrade: safeToInt(json['fansgrade']),
    attr: safeToInt(json['attr']),
    ctime: safeToInt(json['ctime']),
    midStr: json['mid_str'] is String ? json['mid_str'] as String : null,
    oidStr: json['oid_str'] is String ? json['oid_str'] as String : null,
    rpidStr: json['rpid_str'] is String ? json['rpid_str'] as String : null,
    rootStr: json['root_str'] is String ? json['root_str'] as String : null,
    parentStr: json['parent_str'] is String
        ? json['parent_str'] as String
        : null,
    dialogStr: json['dialog_str'] is String
        ? json['dialog_str'] as String
        : null,
    like: safeToInt(json['like']),
    action: safeToInt(json['action']),
    member: json['member'] is Map<String, dynamic>
        ? ReplyMember.fromJson(json['member'] as Map<String, dynamic>)
        : null,
    content: json['content'] is Map<String, dynamic>
        ? ReplyContent.fromJson(json['content'] as Map<String, dynamic>)
        : null,
    replies: json['replies'] is List
        ? (json['replies'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ReplyItemModel.fromJson)
              .toList()
        : null,
    assist: safeToInt(json['assist']),
    upAction: json['up_action'] is Map<String, dynamic>
        ? UpAction.fromJson(json['up_action'] as Map<String, dynamic>)
        : null,
    invisible: json['invisible'] is String
        ? null
        : safeToBool(json['invisible']),
    replyControl: json['reply_control'] is Map<String, dynamic>
        ? ReplyControl.fromJson(json['reply_control'] as Map<String, dynamic>)
        : null,
    folder: json['folder'] is Map<String, dynamic>
        ? ReplyFolder.fromJson(json['folder'] as Map<String, dynamic>)
        : null,
    dynamicIdStr: json['dynamic_id_str'] is String
        ? json['dynamic_id_str'] as String
        : null,
    noteCvidStr: json['note_cvid_str'] is String
        ? json['note_cvid_str'] as String
        : null,
    trackInfo: json['track_info'] is String
        ? json['track_info'] as String
        : null,
  );
}
