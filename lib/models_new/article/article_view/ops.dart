class ArticleOps {
  dynamic insert;
  Attributes? attributes;

  ArticleOps({this.insert, this.attributes});

  ArticleOps.fromJson(Map<String, dynamic> json) {
    final rawInsert = json['insert'];
    if (rawInsert is Map<String, dynamic>) {
      insert = Insert.fromJson(rawInsert);
    } else if (rawInsert is Map) {
      insert = Insert.fromJson(Map<String, dynamic>.from(rawInsert));
    } else {
      insert = rawInsert;
    }
    attributes = json['attributes'] is Map<String, dynamic>
        ? Attributes.fromJson(json['attributes'] as Map<String, dynamic>)
        : null;
  }
}

class Attributes {
  String? clazz;

  Attributes({this.clazz});

  factory Attributes.fromJson(Map<String, dynamic> json) => Attributes(
    clazz: json['class'] as String?,
  );
}

class Insert {
  InsertCard? card;

  Insert({
    this.card,
  });

  Insert.fromJson(Map<String, dynamic> json) {
    for (final key in const [
      'article-card',
      'live-card',
      'goods-card',
      'video-card',
      'mall-card',
      'vote-card',
    ]) {
      final value = json[key];
      if (value is Map<String, dynamic>) {
        card = InsertCard.fromJson(value);
        return;
      }
    }
  }
}

class InsertCard {
  dynamic tid;
  String? id;
  dynamic alt;
  String? url;
  double? width;
  double? height;
  num? size;
  String? status;

  InsertCard({
    this.tid,
    this.id,
    this.alt,
    this.url,
    this.width,
    this.height,
    this.size,
    this.status,
  });

  InsertCard.fromJson(Map<String, dynamic> json) {
    tid = json['tid'];
    final rawId = json['id']?.toString();
    id = (rawId == null || rawId.isEmpty) ? null : rawId;
    alt = json['alt'];
    url = json['url'] as String?;
    width = (json['width'] as num?)?.toDouble();
    height = (json['height'] as num?)?.toDouble();
    size = json['size'] as num?;
    status = json['status']?.toString();
  }
}
