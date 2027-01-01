// Wbi签名 用于生成 REST API 请求中的 w_rid 和 wts 字段
// https://github.com/SocialSisterYi/bilibili-API-collect/blob/master/docs/misc/sign/wbi.md
// import md5 from 'md5'
// import axios from 'axios'
import 'dart:async';
import 'dart:convert';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' show Options;
import 'package:hive_ce/hive.dart';

abstract final class WbiSign {
  static Box get _localCache => GStorage.localCache;
  static final RegExp _chrFilter = RegExp(r"[!\'\(\)\*]");
  static const _mixinKeyEncTab = <int>[
    46,
    47,
    18,
    2,
    53,
    8,
    23,
    32,
    15,
    50,
    10,
    31,
    58,
    3,
    45,
    35,
    27,
    43,
    5,
    49,
    33,
    9,
    42,
    19,
    29,
    28,
    14,
    39,
    12,
    38,
    41,
    13,
  ];

  static const _failureCooldown = Duration(seconds: 15);
  static Future<String>? _future;
  static DateTime? _lastFailedAt;

  static String? _cachedMixinKey() {
    final raw = _localCache.get(LocalCacheKey.mixinKey);
    return raw is String && raw.isNotEmpty ? raw : null;
  }

  static void clearFailureCooldown() {
    _lastFailedAt = null;
  }

  static void invalidate() {
    _lastFailedAt = null;
    unawaited(_localCache.delete(LocalCacheKey.timeStamp));
  }

  // 对 imgKey 和 subKey 进行字符顺序打乱编码
  static String getMixinKey(String orig) {
    return String.fromCharCodes(_mixinKeyEncTab.map(orig.codeUnitAt));
  }

  // 为请求参数进行 wbi 签名
  static void encWbi(Map<String, Object> params, String mixinKey) {
    params
      ..remove('w_rid')
      ..['wts'] = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    // 按照 key 重排参数
    final List<String> keys = params.keys.toList()..sort();
    final queryStr = keys
        .map(
          (i) =>
              '${Uri.encodeComponent(i)}=${Uri.encodeComponent(params[i].toString().replaceAll(_chrFilter, ''))}',
        )
        .join('&');
    params['w_rid'] = md5
        .convert(utf8.encode(queryStr + mixinKey))
        .toString(); // 计算 w_rid
  }

  static Future<String> _getWbiKeys() async {
    try {
      final resp = await Request().get(
        Api.userInfo,
        options: Options(extra: const {'silent': true}),
      );
      final wbiUrls = resp.data['data']['wbi_img'];

      final mixinKey = getMixinKey(
        Utils.getFileName(wbiUrls['img_url'], fileExt: false) +
            Utils.getFileName(wbiUrls['sub_url'], fileExt: false),
      );

      if (mixinKey.isEmpty) {
        throw StateError('Empty mixinKey');
      }

      _lastFailedAt = null;
      await _localCache.put(LocalCacheKey.mixinKey, mixinKey);
      await _localCache.put(
        LocalCacheKey.timeStamp,
        DateTime.now().millisecondsSinceEpoch,
      );

      return mixinKey;
    } catch (_) {
      _lastFailedAt = DateTime.now();
      return _cachedMixinKey() ?? '';
    }
  }

  static FutureOr<String> getWbiKeys() {
    final nowDate = DateTime.now();
    final nowBjt = nowDate.toUtc().add(const Duration(hours: 8));
    final rawTs = _localCache.get(LocalCacheKey.timeStamp);
    final ts = rawTs is int ? rawTs : 0;
    final cachedBjt = DateTime.fromMillisecondsSinceEpoch(
      ts,
    ).toUtc().add(const Duration(hours: 8));
    final cachedKey = _cachedMixinKey();
    if (ts > 0 &&
        cachedBjt.year == nowBjt.year &&
        cachedBjt.month == nowBjt.month &&
        cachedBjt.day == nowBjt.day &&
        cachedKey != null) {
      return cachedKey;
    }
    final lastFailedAt = _lastFailedAt;
    if (lastFailedAt != null &&
        nowDate.difference(lastFailedAt) < _failureCooldown) {
      return cachedKey ?? '';
    }
    // Deduplicate concurrent fetches, then clear _future on both success and
    // failure so subsequent calls check the date cache (across midnight
    // rollover) or retry after failure.
    return _future ??= _getWbiKeys().whenComplete(() => _future = null);
  }

  static Future<Map<String, Object>> makSign(
    Map<String, Object> params,
  ) async {
    // params 为需要加密的请求参数
    final String mixinKey = await getWbiKeys();
    encWbi(params, mixinKey);
    return params;
  }
}
