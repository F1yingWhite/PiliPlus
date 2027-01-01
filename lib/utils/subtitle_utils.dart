import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/enum_with_label.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:dio/dio.dart' show Options;

enum SubtitleFormat implements EnumWithLabel {
  json('JSON'),
  vtt('WEBVTT'),
  srt('SRT');

  @override
  final String label;
  const SubtitleFormat(this.label);
}

abstract final class SubtitleUtils {
  static const String _json = '.json';
  static const String _bcc = '.bcc';
  static bool isJson(String fileName) {
    final lower = fileName.toLowerCase();
    return lower.endsWith(_json) ||
        lower.endsWith(_bcc) ||
        lower.endsWith(PathUtils.subtitleExt);
  }

  static const exts = ['json', 'vtt', 'srt', 'ass', 'bcc', 'subtitle'];

  static String _formatTimecode(num seconds, String msSeparator) {
    final totalMs = seconds.isFinite
        ? math.max(0, (seconds * 1000).round())
        : 0;
    final h = (totalMs ~/ 3600000).toString().padLeft(2, '0');
    final m = ((totalMs ~/ 60000) % 60).toString().padLeft(2, '0');
    final s = ((totalMs ~/ 1000) % 60).toString().padLeft(2, '0');
    final ms = (totalMs % 1000).toString().padLeft(3, '0');
    return '$h:$m:$s$msSeparator$ms';
  }

  static final RegExp _blankLineRe = RegExp(r'\n(?:[ \t]*\n)+');

  static String _sanitizeCueContent(Object? raw, {bool escapeVtt = false}) {
    var content = (raw?.toString() ?? '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (content.isEmpty) return '';
    content = content.replaceAll(_blankLineRe, '\n');
    if (escapeVtt) {
      content = content
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
    }
    return content.replaceAll('-->', '-- >');
  }

  static String _vttTimecode(num seconds) => _formatTimecode(seconds, '.');

  static String json2Vtt(List list) {
    final sb = StringBuffer('WEBVTT\n\n');
    var first = true;
    for (final item in list) {
      if (item is! Map) continue;
      final from = item['from'];
      final to = item['to'];
      if (from is! num || to is! num) continue;
      if (!from.isFinite || !to.isFinite || to < from) continue;
      final content = _sanitizeCueContent(item['content'], escapeVtt: true);
      if (content.isEmpty) continue;
      if (!first) sb.write('\n\n');
      first = false;
      sb.write('${_vttTimecode(from)} --> ${_vttTimecode(to)}\n$content');
    }
    return sb.toString();
  }

  static String _srtTimecode(num seconds) => _formatTimecode(seconds, ',');

  static String json2Srt(List list) {
    final sb = StringBuffer();
    var index = 0;
    for (final item in list) {
      if (item is! Map) continue;
      final from = item['from'];
      final to = item['to'];
      if (from is! num || to is! num) continue;
      if (!from.isFinite || !to.isFinite || to < from) continue;
      final content = _sanitizeCueContent(item['content']);
      if (content.isEmpty) continue;
      if (index > 0) sb.write('\n\n');
      index++;
      sb.write('$index\n${_srtTimecode(from)} --> ${_srtTimecode(to)}\n$content');
    }
    return sb.toString();
  }

  static Future<Uint8List?> getSubtitle(String url) async {
    try {
      final res = await Request.dio.get<Uint8List>(
        url.http2https,
        options: Options(
          responseType: .bytes,
          headers: Constants.baseHeaders,
          extra: {'account': const NoAccount()},
        ),
      );
      final data = res.data;
      if (res.statusCode != 200 || data == null) return null;
      return Uint8List.fromList(
        Request.responseBytesDecoder(data, res.headers.map),
      );
    } catch (_) {
      return null;
    }
  }
}
