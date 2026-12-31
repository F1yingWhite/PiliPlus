import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PageItem {
  int cid;
  // String? title;
  Dimension? dimension;

  PageItem({
    required this.cid,
    // this.title,
    this.dimension,
  });

  factory PageItem.fromJson(Map<String, dynamic> json) {
    final rawCid = json['cid'];
    return PageItem(
      cid: rawCid is num && !rawCid.isFinite ? 0 : (safeToInt(rawCid) ?? 0),
      // title: json['part'],
      dimension: json['dimension'] is Map<String, dynamic>
          ? Dimension.fromJson(json['dimension'] as Map<String, dynamic>)
          : null,
    );
  }
}
