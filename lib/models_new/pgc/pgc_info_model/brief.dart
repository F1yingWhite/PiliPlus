class Brief {
  List<Img>? img;

  Brief({
    this.img,
  });

  factory Brief.fromJson(Map<String, dynamic> json) => Brief(
    img: json['img'] is List
        ? (json['img'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Img.fromJson)
              .toList()
        : null,
  );
}

class Img {
  num aspectRatio;
  String? url;

  Img({
    required this.aspectRatio,
    this.url,
  });

  factory Img.fromJson(Map<String, dynamic> json) {
    final r = json['aspect_ratio'];
    return Img(
      aspectRatio: r is num && r.isFinite && r > 0 ? r : 1,
      url: json['url'] is String ? json['url'] as String : null,
    );
  }
}
