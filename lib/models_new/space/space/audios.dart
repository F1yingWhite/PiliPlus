import 'package:PiliPlus/models_new/space/space_audio/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Audios {
  int? count;
  List<SpaceAudioItem>? item;

  Audios({this.count, this.item});

  factory Audios.fromJson(Map<String, dynamic> json) => Audios(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceAudioItem.fromJson)
              .toList()
        : null,
  );
}
