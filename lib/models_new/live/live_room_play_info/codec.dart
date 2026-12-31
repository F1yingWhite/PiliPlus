import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/url_info.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class CodecItem {
  String? codecName;
  LiveQuality currentQn;
  List<LiveQuality> acceptQn;
  String baseUrl;
  List<UrlInfo> urlInfo;

  CodecItem({
    this.codecName,
    required this.currentQn,
    required this.acceptQn,
    required this.baseUrl,
    required this.urlInfo,
  });

  factory CodecItem.fromJson(
    Map<String, dynamic> json,
    List<LiveQuality>? liveQn,
  ) {
    final rawCurrentQn = json['current_qn'];
    final currentQnCode = rawCurrentQn is num && !rawCurrentQn.isFinite
        ? 0
        : (safeToInt(rawCurrentQn) ?? 0);
    return CodecItem(
      codecName: json['codec_name'] is String
          ? json['codec_name'] as String
          : null,
      currentQn: LiveQuality.fromFormat(currentQnCode, liveQn),
      acceptQn: json['accept_qn'] is List
          ? (json['accept_qn'] as List)
                .whereType<num>()
                .where((e) => e.isFinite)
                .map((e) => LiveQuality.fromFormat(e.toInt(), liveQn))
                .toList()
          : <LiveQuality>[],
      baseUrl: json['base_url'] is String ? json['base_url'] as String : '',
      urlInfo: json['url_info'] is List
          ? (json['url_info'] as List)
                .whereType<Map<String, dynamic>>()
                .map(UrlInfo.fromJson)
                .toList()
          : <UrlInfo>[],
    );
  }
}
