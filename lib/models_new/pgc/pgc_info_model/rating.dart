class Rating {
  double? score;

  Rating({this.score});

  factory Rating.fromJson(Map<String, dynamic> json) {
    final rawScore = json['score'];
    double? score;
    if (rawScore is num) {
      if (rawScore.isFinite) {
        score = rawScore.toDouble();
      }
    } else if (rawScore is String) {
      final parsed = double.tryParse(rawScore);
      if (parsed != null && parsed.isFinite) {
        score = parsed;
      }
    }
    return Rating(score: score);
  }
}
