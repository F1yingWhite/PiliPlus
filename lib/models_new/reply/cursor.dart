import 'package:PiliPlus/models_new/reply/pagination_reply.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ReplyCursor {
  bool? isBegin;
  int? prev;
  int? next;
  bool? isEnd;
  PaginationReply? paginationReply;
  String? sessionId;
  int? mode;
  String? modeText;
  int? allCount;
  List<int>? supportMode;
  String? name;

  ReplyCursor({
    this.isBegin,
    this.prev,
    this.next,
    this.isEnd,
    this.paginationReply,
    this.sessionId,
    this.mode,
    this.modeText,
    this.allCount,
    this.supportMode,
    this.name,
  });

  factory ReplyCursor.fromJson(Map<String, dynamic> json) => ReplyCursor(
    isBegin: json['is_begin'] is String ? null : safeToBool(json['is_begin']),
    prev: safeToInt(json['prev']),
    next: safeToInt(json['next']),
    isEnd: json['is_end'] is String ? null : safeToBool(json['is_end']),
    paginationReply: json['pagination_reply'] is Map<String, dynamic>
        ? PaginationReply.fromJson(
            json['pagination_reply'] as Map<String, dynamic>,
          )
        : null,
    sessionId: json['session_id'] is String
        ? json['session_id'] as String
        : null,
    mode: safeToInt(json['mode']),
    modeText: json['mode_text'] is String ? json['mode_text'] as String : null,
    allCount: safeToInt(json['all_count']),
    supportMode: json['support_mode'] is List
        ? (json['support_mode'] as List).fromCast<int>()
        : null,
    name: json['name'] is String ? json['name'] as String : null,
  );
}
