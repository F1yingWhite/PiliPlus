import 'package:PiliPlus/utils/parse_bool.dart';

class PageInfo {
  bool? hasMore;

  PageInfo({this.hasMore});

  factory PageInfo.fromJson(Map<String, dynamic> json) => PageInfo(
    hasMore: safeToBool(json['has_more']),
  );
}
