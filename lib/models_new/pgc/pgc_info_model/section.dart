import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';

class Section {
  String? title;
  List<EpisodeItem>? episodes;

  Section({
    this.title,
    this.episodes,
  });

  factory Section.fromJson(Map<String, dynamic> json) {
    final episodes = json['episodes'];
    return Section(
      title: json['title'] is String ? json['title'] as String : null,
      episodes: episodes is List
          ? episodes
                .whereType<Map<String, dynamic>>()
                .map(EpisodeItem.fromJson)
                .toList()
          : null,
    );
  }
}
