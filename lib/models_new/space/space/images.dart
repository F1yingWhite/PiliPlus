import 'package:PiliPlus/models_new/space/space/collection_top_simple.dart';

class SpaceImages {
  String? imgUrl;
  String? nightImgurl;
  CollectionTopSimple? collectionTopSimple;

  SpaceImages({
    this.imgUrl,
    this.nightImgurl,
    this.collectionTopSimple,
  });

  factory SpaceImages.fromJson(Map<String, dynamic> json) => SpaceImages(
    imgUrl: json['imgUrl'] is String ? json['imgUrl'] as String : null,
    nightImgurl: json['night_imgurl'] is String
        ? json['night_imgurl'] as String
        : null,
    collectionTopSimple: json['collection_top_simple'] is Map<String, dynamic>
        ? CollectionTopSimple.fromJson(
            json['collection_top_simple'] as Map<String, dynamic>,
          )
        : null,
  );
}
