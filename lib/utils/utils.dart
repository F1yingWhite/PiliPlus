import 'dart:convert' show JsonEncoder, base64;
import 'dart:math' show Random;

import 'package:catcher_2/catcher_2.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class Utils {
  static final random = Random();

  static const jsonEncoder = JsonEncoder.withIndent('    ');

  static final numericRegex = RegExp(r'^[\d\.]+$');
  static bool isStringNumeric(String str) {
    return numericRegex.hasMatch(str);
  }

  static String generateRandomString(int length) {
    const characters = '0123456789abcdefghijklmnopqrstuvwxyz';

    return String.fromCharCodes(
      Iterable.generate(
        length,
        (_) => characters.codeUnitAt(random.nextInt(characters.length)),
      ),
    );
  }

  static Future<void> copyText(
    String text, {
    bool needToast = true,
    String? toastText,
  }) {
    if (needToast) {
      SmartDialog.showToast(toastText ?? '已复制');
    }
    return Clipboard.setData(ClipboardData(text: text));
  }

  static Future<void> copyJson(Object? json, {String? toastText}) {
    return copyText(jsonEncoder.convert(json), toastText: toastText);
  }

  static String makeHeroTag(dynamic v) {
    return v.toString() + random.nextInt(9999).toString();
  }

  static List<int> generateRandomBytes(int minLength, int maxLength) {
    return List<int>.generate(
      minLength + random.nextInt(maxLength - minLength + 1),
      (_) => 0x26 + random.nextInt(0x59), // dm_img_str不能有`%`
    );
  }

  static String base64EncodeRandomString(int minLength, int maxLength) {
    final randomBytes = generateRandomBytes(minLength, maxLength);
    final randomBase64 = base64.encode(randomBytes);
    return randomBase64.substring(0, randomBase64.length - 2);
  }

  static String getFileName(String uri, {bool fileExt = true}) {
    int end = uri.length;
    for (int i = 0; i < uri.length; i++) {
      final code = uri.codeUnitAt(i);
      if (code == 0x3F || code == 0x23) {
        // `?` or `#`
        end = i;
        break;
      }
    }

    int slash = -1;
    int dot = -1;
    for (int index = end - 1; index >= 0; index--) {
      final code = uri.codeUnitAt(index);
      if (code == 0x2F) {
        // `/`
        slash = index;
        break;
      } else if (code == 0x2E && dot == -1) {
        // `.`
        dot = index;
      }
    }
    final start = slash == -1 ? 0 : slash + 1;
    final hasValidDot = dot >= start && dot <= end;
    return uri.substring(start, (fileExt || !hasValidDot) ? end : dot);
  }

  /// When calling this from a `catch` block consider annotating the method
  /// containing the `catch` block with
  /// `@pragma('vm:notify-debugger-on-exception')` to allow an attached debugger
  /// to treat the exception as unhandled.
  static void reportError(Object exception, [StackTrace? stack]) {
    Catcher2.reportCheckedError(exception, stack);
  }
}
