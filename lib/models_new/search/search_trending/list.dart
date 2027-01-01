import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class SearchTrendingItemModel {
  String keyword;
  String showName;
  String? icon;
  bool? showLiveIcon;
  String? recommendReason;

  SearchTrendingItemModel({
    required this.keyword,
    required this.showName,
    this.icon,
    this.showLiveIcon,
    this.recommendReason,
  });

  factory SearchTrendingItemModel.fromJson(Map<String, dynamic> json) =>
      SearchTrendingItemModel(
        keyword: safeToString(json['keyword']) ?? '',
        showName:
            safeToString(json['show_name']) ??
            safeToString(json['keyword']) ??
            '',
        icon: safeToString(json['icon']),
        showLiveIcon: safeToBool(json['show_live_icon']),
        recommendReason: safeToString(json['recommend_reason'])?.replaceFirst(
          '·',
          ' ',
        ),
      );
}
