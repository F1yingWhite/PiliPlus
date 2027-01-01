import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

Map<String, dynamic> _normalizeStringKeyMap(Map<dynamic, dynamic> raw) => {
  for (final entry in raw.entries) entry.key.toString(): entry.value,
};

class ArticleOps {
  dynamic insert;
  Attributes? attributes;

  ArticleOps({this.insert, this.attributes});

  ArticleOps.fromJson(Map<String, dynamic> json) {
    final rawInsert = json['insert'];
    if (rawInsert is Map<String, dynamic>) {
      insert = Insert.fromJson(rawInsert);
    } else if (rawInsert is Map) {
      insert = Insert.fromJson(_normalizeStringKeyMap(rawInsert));
    } else {
      insert = rawInsert;
    }
    final rawAttr = json['attributes'];
    if (rawAttr is Map<String, dynamic>) {
      attributes = Attributes.fromJson(rawAttr);
    } else if (rawAttr is Map) {
      attributes = Attributes.fromJson(_normalizeStringKeyMap(rawAttr));
    }
  }
}

class Attributes {
  String? clazz;

  Attributes({this.clazz});

  factory Attributes.fromJson(Map<String, dynamic> json) => Attributes(
    clazz: safeToString(json['class']),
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
      } else if (value is Map) {
        card = InsertCard.fromJson(_normalizeStringKeyMap(value));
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
    url = safeToString(json['url']);
    width = safeToNum(json['width'])?.toDouble();
    height = safeToNum(json['height'])?.toDouble();
    size = safeToNum(json['size']);
    status = json['status']?.toString();
  }
}
