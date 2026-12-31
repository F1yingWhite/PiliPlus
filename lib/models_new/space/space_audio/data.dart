import 'package:PiliPlus/models_new/space/space_audio/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceAudioData {
  int? totalSize;
  List<SpaceAudioItem>? items;

  SpaceAudioData({
    this.totalSize,
    this.items,
  });

  factory SpaceAudioData.fromJson(Map<String, dynamic> json) => SpaceAudioData(
    totalSize: safeToInt(json['totalSize']),
    items: json['data'] is List
        ? (json['data'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceAudioItem.fromJson)
              .toList()
        : null,
  );
}
