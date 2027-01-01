import 'package:PiliPlus/utils/parse_int.dart';

class Stat {
  int? disliked;
  int? liked;
  int? likes;

  Stat({this.disliked, this.liked, this.likes});

  factory Stat.fromJson(Map<String, dynamic> json) => Stat(
    disliked: safeToInt(json['disliked']),
    liked: safeToInt(json['liked']),
    likes: safeToInt(json['likes']),
  );
}
