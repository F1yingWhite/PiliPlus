import 'package:PiliPlus/utils/parse_int.dart';
import 'package:flutter/foundation.dart' show immutable;

class SpaceTab2 {
  final String? title;
  final String? param;
  final List<SpaceTab2Item>? items;

  const SpaceTab2({this.title, this.param, this.items});

  factory SpaceTab2.fromJson(Map<String, dynamic> json) => SpaceTab2(
    title: json['title'] is String ? json['title'] as String : null,
    param: json['param'] is String ? json['param'] as String : null,
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceTab2Item.fromJson)
              .toList()
        : null,
  );
}

class SpaceTab2Item {
  final String? title;
  final String? param;
  final List<SpaceTab2SubItem>? items;
  final List<SpaceTabFilter>? filter;
  final int? seasonId;
  final int? seriesId;

  const SpaceTab2Item({
    this.title,
    this.param,
    this.items,
    this.filter,
    this.seasonId,
    this.seriesId,
  });

  factory SpaceTab2Item.fromJson(Map<String, dynamic> json) => SpaceTab2Item(
    title: json['title'] is String ? json['title'] as String : null,
    param: json['param'] is String ? json['param'] as String : null,
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceTab2SubItem.fromJson)
              .toList()
        : null,
    filter: json['filter'] is List
        ? (json['filter'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceTabFilter.fromJson)
              .toList()
        : null,
    seasonId: safeToInt(json['season_id']),
    seriesId: safeToInt(json['series_id']),
  );
}

class SpaceTab2SubItem {
  String? title;
  String? param;
  List<SpaceTabFilter>? filter;
  int? seasonId;
  int? seriesId;

  SpaceTab2SubItem({
    this.title,
    this.param,
    this.filter,
    this.seasonId,
    this.seriesId,
  });

  factory SpaceTab2SubItem.fromJson(Map<String, dynamic> json) =>
      SpaceTab2SubItem(
        title: json['title'] is String ? json['title'] as String : null,
        param: json['param'] is String ? json['param'] as String : null,
        filter: json['filter'] is List
            ? (json['filter'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(SpaceTabFilter.fromJson)
                  .toList()
            : null,
        seasonId: safeToInt(json['season_id']),
        seriesId: safeToInt(json['series_id']),
      );
}

@immutable
class SpaceTabFilter {
  final String? text;
  final String meta;
  final String? tabName;

  const SpaceTabFilter({
    this.text,
    this.meta = 'all',
    this.tabName,
  });

  factory SpaceTabFilter.fromJson(Map<String, dynamic> json) => SpaceTabFilter(
    text: json['text'] is String ? json['text'] as String : null,
    meta: json['meta'] is String ? json['meta'] as String : 'all',
    tabName: json['tab_name'] is String ? json['tab_name'] as String : null,
  );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is SpaceTabFilter) {
      return meta == other.meta;
    }
    return false;
  }

  @override
  int get hashCode => meta.hashCode;
}
