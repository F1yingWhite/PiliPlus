import 'dart:convert' show utf8;
import 'dart:ffi';

import 'package:media_kit/ffi/src/allocation.dart';

/// UTF-8 conversion helpers matching PiliPlus's `media_kit/ffi/src/utf8.dart`.
extension StringUtf8Pointer on String {
  /// Encodes this string as a null-terminated UTF-8 buffer allocated with [allocator].
  Pointer<Uint8> toNativeUtf8({Allocator allocator = calloc}) {
    final units = utf8.encode(this);
    final result = allocator<Uint8>(units.length + 1);
    if (result == nullptr) {
      return result;
    }
    result.asTypedList(units.length + 1)
      ..setAll(0, units)
      ..[units.length] = 0;
    return result;
  }
}

extension Utf8Pointer on Pointer<Uint8> {
  /// Decodes a null-terminated UTF-8 native buffer into a Dart [String].
  String toDartString({int? length}) {
    if (this == nullptr) return '';
    if (length != null) {
      if (length <= 0) return '';
      return utf8.decode(asTypedList(length), allowMalformed: true);
    }
    var len = 0;
    while (this[len] != 0) {
      len++;
    }
    if (len == 0) return '';
    return utf8.decode(asTypedList(len), allowMalformed: true);
  }
}
