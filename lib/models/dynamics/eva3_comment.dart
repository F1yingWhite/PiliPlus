class Eva3Comment {
  String? resourceUrl;
  Eva3CommentInfo? info;

  Eva3Comment({
    this.resourceUrl,
    this.info,
  });

  factory Eva3Comment.fromJson(Map<String, dynamic> json) => Eva3Comment(
    resourceUrl: json['resource_url'] is String
        ? json['resource_url'] as String
        : null,
    info: json['info'] is Map<String, dynamic>
        ? Eva3CommentInfo.fromJson(json['info'] as Map<String, dynamic>)
        : null,
  );
}

class Eva3CommentInfo {
  String? id;
  String? linkShowText;
  Eva3CommentSource? source;

  Eva3CommentInfo({
    this.id,
    this.linkShowText,
    this.source,
  });

  factory Eva3CommentInfo.fromJson(Map<String, dynamic> json) =>
      Eva3CommentInfo(
        id: json['id'] is String ? json['id'] as String : null,
        linkShowText: json['link_show_text'] is String
            ? json['link_show_text'] as String
            : null,
        source: json['source'] is Map<String, dynamic>
            ? Eva3CommentSource.fromJson(json['source'] as Map<String, dynamic>)
            : null,
      );
}

class Eva3CommentSource {
  String? desc;

  Eva3CommentSource({
    this.desc,
  });

  factory Eva3CommentSource.fromJson(Map<String, dynamic> json) =>
      Eva3CommentSource(
        desc: json['desc'] is String ? json['desc'] as String : null,
      );
}
