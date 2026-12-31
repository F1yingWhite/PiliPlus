// ignore_for_file: constant_identifier_names, non_constant_identifier_names

import 'dart:convert' show ascii, base64;

import 'package:PiliPlus/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:uuid/v4.dart';

abstract final class IdUtils {
  static const XOR_CODE = 23442827791579;
  static const MASK_CODE = 2251799813685247;
  static const MAX_AID = 1 << 51;
  static const BASE = 58;

  static const data =
      'FcwAPNKTMug3GV5Lj7EJnHpWsx4tb8haYeviqBz6rkCy12mUSDQX9RdoZf';
  static final invData = {for (final (i, c) in data.codeUnits.indexed) c: i};

  static final bvRegex = RegExp(r'[bB][vV]1[1-9A-HJ-NP-Za-km-z]{9}');
  static final bvRegexExact = RegExp(r'^[bB][vV]1[1-9A-HJ-NP-Za-km-z]{9}$');
  static final avRegex = RegExp(r'av(\d+)', caseSensitive: false);
  static final avRegexExact = RegExp(r'^av(\d+)$', caseSensitive: false);
  static final digitOnlyRegExp = RegExp(r'^\d+$');

  /// av转bv（非法 aid 返回 null）
  static String? tryAv2bv(int aid) {
    if (aid < 0 || aid >= MAX_AID) {
      return null;
    }
    final bytes = ['B', 'V', '1', '0', '0', '0', '0', '0', '0', '0', '0', '0'];
    int bvIndex = bytes.length - 1;
    int tmp = (MAX_AID | aid) ^ XOR_CODE;
    while (tmp > 0) {
      bytes[bvIndex--] = data[tmp % BASE];
      tmp ~/= BASE;
    }

    bytes
      ..swap(3, 9)
      ..swap(4, 7);

    return bytes.join();
  }

  /// av转bv
  static String av2bv(int aid) {
    final bvid = tryAv2bv(aid);
    if (bvid == null) {
      throw ArgumentError.value(aid, 'aid', 'Must be in range [0, $MAX_AID)');
    }
    return bvid;
  }

  /// bv转av（非法 bvid 返回 null）
  static int? tryBv2av(String bvid) {
    if (!bvRegexExact.hasMatch(bvid)) {
      return null;
    }
    final bvidArr = bvid.codeUnits.sublist(3)
      ..swap(0, 6)
      ..swap(1, 4);

    int tmp = 0;
    for (final char in bvidArr) {
      final val = invData[char];
      if (val == null) {
        return null;
      }
      tmp = tmp * BASE + val;
    }
    return (tmp & MASK_CODE) ^ XOR_CODE;
  }

  /// bv转av
  static int bv2av(String bvid) {
    final aid = tryBv2av(bvid);
    if (aid == null) {
      throw ArgumentError.value(bvid, 'bvid', 'Invalid BV id');
    }
    return aid;
  }

  // 匹配
  static AvBvRes matchAvorBv({String? input}) {
    if (input == null || input.isEmpty) {
      return const (av: null, bv: null);
    }
    String? bvid = bvRegex.firstMatch(input)?.group(0);

    late String? aid = avRegex.firstMatch(input)?.group(1);

    if (bvid != null) {
      return (av: null, bv: bvid);
    } else if (aid != null) {
      if (int.tryParse(aid) case final av? when av >= 0 && av < MAX_AID) {
        return (av: av, bv: null);
      }
    }
    return const (av: null, bv: null);
  }

  static String genBuvid3() {
    return '${const UuidV4().generate().toUpperCase()}${Utils.random.nextInt(100000).toString().padLeft(5, "0")}infoc';
  }

  static String genAuroraEid(int uid) {
    if (uid == 0) {
      return '';
    }

    final midByte = ascii.encode(uid.toString());

    const key = 'ad1va46a7lza';
    for (int i = 0; i < midByte.length; i++) {
      midByte[i] ^= key.codeUnitAt(i % key.length);
    }

    String base64Encoded = base64.encode(midByte).replaceAll('=', '');

    return base64Encoded;
  }

  // https://github.com/SocialSisterYi/bilibili-API-collect/blob/master/grpc_api/readme.md#x-bili-trace-id-生成算法
  static String genTraceId() {
    final randomTraceId = StringBuffer(Utils.generateRandomString(24));

    final ts = (DateTime.now().millisecondsSinceEpoch ~/ 1000) >> 8;

    randomTraceId
      ..write((ts & 0xFFFFFF).toRadixString(16).padLeft(6, '0'))
      ..write(Utils.generateRandomString(2));

    return '${randomTraceId.toString()}:${randomTraceId.toString().substring(16, 32)}:0:0';
  }
}

typedef AvBvRes = ({int? av, String? bv});

extension AvBvExt on AvBvRes {
  bool get isNotEmpty => this != const (av: null, bv: null);
}
