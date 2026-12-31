import 'package:PiliPlus/models_new/space/space_archive/episodic_button.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceArchiveData {
  EpisodicButton? episodicButton;
  int? count;
  List<SpaceArchiveItem>? item;
  bool? hasNext;
  bool? hasPrev;
  int? next;

  SpaceArchiveData({
    this.episodicButton,
    this.count,
    this.item,
    this.hasNext,
    this.hasPrev,
    this.next,
  });

  factory SpaceArchiveData.fromJson(Map<String, dynamic> json) {
    final episodicButton = json['episodic_button'];
    final item = json['item'];
    return SpaceArchiveData(
      episodicButton: episodicButton is Map<String, dynamic>
          ? EpisodicButton.fromJson(episodicButton)
          : null,
      count: safeToInt(json['count']),
      item: item is List
          ? item
                .whereType<Map<String, dynamic>>()
                .map(SpaceArchiveItem.fromJson)
                .toList()
          : null,
      hasNext: json['has_next'] is bool ? json['has_next'] as bool : null,
      hasPrev: json['has_prev'] is bool ? json['has_prev'] as bool : null,
      next: safeToInt(json['next']),
    );
  }
}
