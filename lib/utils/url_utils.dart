import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class UrlUtils {
  static const _allowedRedirectDomains = [
    'bilibili.com',
    'bilibili.cn',
    'b23.tv',
    'bili2233.cn',
  ];

  static bool _isAllowedRedirectHost(String host) {
    final normalized = host.toLowerCase();
    for (final domain in _allowedRedirectDomains) {
      if (normalized == domain || normalized.endsWith('.$domain')) {
        return true;
      }
    }
    return false;
  }

  // 302重定向路由截取
  static Future<String?> parseRedirectUrl(String url) async {
    final trimmed = url.trim();
    final parsed = Uri.tryParse(trimmed);
    final scheme = parsed?.scheme.toLowerCase();
    if (parsed == null ||
        (scheme != 'http' && scheme != 'https') ||
        !_isAllowedRedirectHost(parsed.host)) {
      return null;
    }
    String? redirectUrl;
    try {
      const timeout = Duration(seconds: 5);
      final requestOptions = Options(
        method: 'HEAD',
        followRedirects: false,
        sendTimeout: timeout,
        receiveTimeout: timeout,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 400,
        extra: {'account': AnonymousAccount()},
      ).compose(Request.dio.options, trimmed)..connectTimeout = timeout;
      final response = await Request.dio.fetch<void>(requestOptions);
      final location = response.headers['location']?.firstOrNull?.trim();
      if (kDebugMode) debugPrint('redirectUrl: $location');
      if (location != null && location.isNotEmpty) {
        final locUri =
            Uri.tryParse(location) ?? Uri.tryParse(Uri.encodeFull(location));
        if (locUri != null) {
          final locScheme = locUri.scheme.toLowerCase();
          if (locScheme == 'http' ||
              locScheme == 'https' ||
              locScheme == 'bilibili') {
            redirectUrl = locUri.toString();
          } else if (!locUri.hasScheme) {
            redirectUrl = parsed.resolveUri(locUri).toString();
          }
        }
      }
    } catch (_) {}
    return redirectUrl;
  }

  // 匹配url路由跳转
  static Future<void> matchUrlPush(
    String pathSegment,
    String redirectUrl,
  ) async {
    final matchRes = IdUtils.matchAvorBv(input: pathSegment);
    if (matchRes.isNotEmpty) {
      final aid = matchRes.av;
      final bvid = matchRes.bv;
      final res = await SearchHttp.ab2cWithDimension(aid: aid, bvid: bvid);
      final cid = res?.cid;
      if (cid != null) {
        PageUtils.toVideoPage(
          aid: aid,
          bvid: bvid,
          cid: cid,
          dimension: res!.dimension,
          // title: res.title,
        );
      }
    } else {
      if (redirectUrl.isNotEmpty) {
        PageUtils.handleWebview(redirectUrl);
      } else {
        SmartDialog.showToast('matchUrlPush: $pathSegment');
      }
    }
  }
}
