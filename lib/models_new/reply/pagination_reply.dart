import 'package:PiliPlus/utils/parse_string.dart';

class PaginationReply {
  String? nextOffset;

  PaginationReply({this.nextOffset});

  factory PaginationReply.fromJson(Map<String, dynamic> json) {
    return PaginationReply(
      nextOffset: safeToString(json['next_offset']),
    );
  }
}
