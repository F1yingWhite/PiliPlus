import 'package:PiliPlus/models_new/reply/control.dart';
import 'package:PiliPlus/models_new/reply/cursor.dart';
import 'package:PiliPlus/models_new/reply/reply.dart';
import 'package:PiliPlus/models_new/reply/top.dart';
import 'package:PiliPlus/models_new/reply/up_selection.dart';
import 'package:PiliPlus/models_new/reply/upper.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ReplyData {
  ReplyCursor? cursor;
  List<ReplyItemModel>? replies;
  Top? top;
  List<ReplyItemModel>? topReplies;
  UpSelection? upSelection;
  int? assist;
  int? blacklist;
  int? vote;
  Upper? upper;
  ReplyControl? control;
  int? note;
  dynamic esportsGradeCard;
  dynamic callbacks;
  String? contextFeature;

  ReplyData({
    this.cursor,
    this.replies,
    this.top,
    this.topReplies,
    this.upSelection,
    this.assist,
    this.blacklist,
    this.vote,
    this.upper,
    this.control,
    this.note,
    this.esportsGradeCard,
    this.callbacks,
    this.contextFeature,
  });

  factory ReplyData.fromJson(Map<String, dynamic> json) => ReplyData(
    cursor: json['cursor'] is Map<String, dynamic>
        ? ReplyCursor.fromJson(json['cursor'] as Map<String, dynamic>)
        : null,
    replies: json['replies'] is List
        ? (json['replies'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ReplyItemModel.fromJson)
              .toList()
        : null,
    top: json['top'] is Map<String, dynamic>
        ? Top.fromJson(json['top'] as Map<String, dynamic>)
        : null,
    topReplies: json['top_replies'] is List
        ? (json['top_replies'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ReplyItemModel.fromJson)
              .toList()
        : null,
    upSelection: json['up_selection'] is Map<String, dynamic>
        ? UpSelection.fromJson(json['up_selection'] as Map<String, dynamic>)
        : null,
    assist: safeToInt(json['assist']),
    blacklist: safeToInt(json['blacklist']),
    vote: safeToInt(json['vote']),
    upper: json['upper'] is Map<String, dynamic>
        ? Upper.fromJson(json['upper'] as Map<String, dynamic>)
        : null,
    control: json['control'] is Map<String, dynamic>
        ? ReplyControl.fromJson(json['control'] as Map<String, dynamic>)
        : null,
    note: safeToInt(json['note']),
    esportsGradeCard: json['esports_grade_card'],
    callbacks: json['callbacks'],
    contextFeature: json['context_feature'] is String
        ? json['context_feature'] as String
        : null,
  );
}
