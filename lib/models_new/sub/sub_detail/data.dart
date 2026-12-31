import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/models_new/sub/sub_detail/media.dart';

class SubDetailData {
  SubItemModel? info;
  List<SubDetailItemModel>? medias;

  SubDetailData({this.info, this.medias});

  factory SubDetailData.fromJson(
    Map<String, dynamic> json, {
    bool pageDesc = false,
  }) {
    final rawMedias = json['medias'];
    return SubDetailData(
      info: json['info'] is Map<String, dynamic>
          ? SubItemModel.fromJson(json['info'] as Map<String, dynamic>)
          : null,
      medias: rawMedias is List
          ? (pageDesc ? rawMedias.reversed : rawMedias)
                .whereType<Map<String, dynamic>>()
                .map(SubDetailItemModel.fromJson)
                .toList()
          : null,
    );
  }
}
