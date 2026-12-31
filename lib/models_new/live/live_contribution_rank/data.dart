import 'package:PiliPlus/models_new/live/live_contribution_rank/item.dart';

class LiveContributionRankData {
  List<LiveContributionRankItem>? item;

  LiveContributionRankData({
    this.item,
  });

  factory LiveContributionRankData.fromJson(Map<String, dynamic> json) =>
      LiveContributionRankData(
        item: json['item'] is List
            ? (json['item'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(LiveContributionRankItem.fromJson)
                  .toList()
            : null,
      );
}
