import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class SegmentItemModel {
  String? cid;
  String category;
  String? actionType;
  List<int> segment;
  String uuid;
  num? videoDuration;
  int? votes;

  SegmentItemModel({
    this.cid,
    required this.category,
    this.actionType,
    required this.segment,
    required this.uuid,
    this.videoDuration,
    this.votes,
  });

  static int? _safeFiniteInt(dynamic value) =>
      value is num && !value.isFinite ? null : safeToInt(value);

  static int? _secondsToMs(dynamic value) {
    if (value is num && value.isFinite) {
      final ms = value * 1000;
      if (ms.isFinite) {
        return ms.round();
      }
    }
    return null;
  }

  static List<int> _parseSegmentSeconds(dynamic raw) {
    if (raw is! List) return <int>[];
    final result = <int>[];
    for (final e in raw) {
      final ms = _secondsToMs(e);
      if (ms != null) {
        result.add(ms);
      }
    }
    return result;
  }

  factory SegmentItemModel.fromJson(Map<String, dynamic> json) {
    final rawDuration = json["videoDuration"];
    final num? videoDuration =
        rawDuration is num &&
            rawDuration.isFinite &&
            (rawDuration * 1000).isFinite
        ? rawDuration * 1000
        : null;
    return SegmentItemModel(
      cid: json["cid"] is String ? json["cid"] as String : null,
      category: json["category"] is String ? json["category"] as String : '',
      actionType: json["actionType"] is String
          ? json["actionType"] as String
          : null,
      segment: _parseSegmentSeconds(json["segment"]),
      uuid: json["UUID"] is String ? json["UUID"] as String : '',
      videoDuration: videoDuration,
      votes: _safeFiniteInt(json["votes"]),
    );
  }

  factory SegmentItemModel.fromPgcJson(
    Map<String, dynamic> json,
    num? videoDuration,
  ) {
    final startMs = _secondsToMs(json['start']);
    final endMs = _secondsToMs(json['end']);
    return SegmentItemModel(
      category: switch (json['clipType']) {
        'CLIP_TYPE_OP' => SegmentType.intro.name,
        'CLIP_TYPE_ED' => SegmentType.outro.name,
        _ => SegmentType.sponsor.name,
      },
      segment: startMs != null && endMs != null ? [startMs, endMs] : <int>[],
      uuid: '',
      videoDuration: videoDuration,
    );
  }

  Map<String, dynamic> toJson() => {
    'cid': ?cid,
    'category': category,
    'actionType': ?actionType,
    'segment': segment,
    'UUID': uuid,
    'videoDuration': ?videoDuration,
    'votes': ?votes,
  };

  factory SegmentItemModel.fromNormalizedJson(Map<String, dynamic> json) {
    final rawDuration = json["videoDuration"];
    return SegmentItemModel(
      cid: json["cid"] is String ? json["cid"] as String : null,
      category: json["category"] is String ? json["category"] as String : '',
      actionType: json["actionType"] is String
          ? json["actionType"] as String
          : null,
      segment: json["segment"] is List
          ? (json["segment"] as List)
                .whereType<num>()
                .where((e) => e.isFinite)
                .map((e) => e.toInt())
                .toList()
          : <int>[],
      uuid: json["UUID"] is String ? json["UUID"] as String : '',
      videoDuration: rawDuration is num && rawDuration.isFinite
          ? rawDuration
          : null,
      votes: _safeFiniteInt(json["votes"]),
    );
  }

  static List<SegmentItemModel>? fromCache(dynamic segments) {
    if (segments is! List) return null;
    try {
      return segments
          .whereType<Map<String, dynamic>>()
          .map(SegmentItemModel.fromNormalizedJson)
          .toList();
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return null;
  }
}
