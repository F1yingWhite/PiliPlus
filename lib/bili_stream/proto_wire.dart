import 'dart:convert';
import 'dart:typed_data';

/// Minimal, zero-dependency Protobuf wire writer for Bilibili gRPC payloads.
/// Kept independent from generated `lib/grpc/*.pb.dart` files so upstream
/// protobuf regenerations never cause merge conflicts.
class BiliProtoWriter {
  final BytesBuilder _buf = BytesBuilder(copy: false);

  void _varint(int value) {
    if (value < 0) {
      // Standard 64-bit two's complement varint (10 bytes max).
      var v = BigInt.from(value).toUnsigned(64);
      while (v >= BigInt.from(0x80)) {
        _buf.addByte((v & BigInt.from(0x7F)).toInt() | 0x80);
        v = v >> 7;
      }
      _buf.addByte(v.toInt());
      return;
    }
    var v = value;
    while (v >= 0x80) {
      _buf.addByte((v & 0x7F) | 0x80);
      v >>>= 7;
    }
    _buf.addByte(v);
  }

  BiliProtoWriter number(int field, int value, {bool omitZero = true}) {
    if (omitZero && value == 0) return this;
    _varint((field << 3) | 0);
    _varint(value);
    return this;
  }

  BiliProtoWriter text(int field, String value, {bool omitEmpty = true}) {
    if (omitEmpty && value.isEmpty) return this;
    final bytes = utf8.encode(value);
    _varint((field << 3) | 2);
    _varint(bytes.length);
    _buf.add(bytes);
    return this;
  }

  BiliProtoWriter message(int field, Uint8List bytes, {bool omitEmpty = true}) {
    if (omitEmpty && bytes.isEmpty) return this;
    _varint((field << 3) | 2);
    _varint(bytes.length);
    _buf.add(bytes);
    return this;
  }

  Uint8List result() => _buf.toBytes();
}

class _ProtoField {
  const _ProtoField(this.number, this.wire, {this.data, this.varint});
  final int number;
  final int wire;
  final Uint8List? data;
  final int? varint;
}

class _ProtoReader {
  _ProtoReader(this._bytes);
  final Uint8List _bytes;
  int _pos = 0;

  bool get eof => _pos >= _bytes.length;

  int readVarint() {
    var result = 0;
    var shift = 0;
    for (var i = 0; i < 10; i++) {
      if (_pos >= _bytes.length) {
        throw const FormatException('Unexpected EOF while reading varint');
      }
      final b = _bytes[_pos++];
      if (shift < 63) {
        result |= (b & 0x7F) << shift;
      } else {
        result |= (b & 0x01) << 63;
      }
      if ((b & 0x80) == 0) return result;
      shift += 7;
    }
    throw const FormatException('Malformed varint (>10 bytes)');
  }

  Uint8List readBytes(int len) {
    if (len < 0 || _pos + len > _bytes.length) {
      throw const FormatException(
        'Unexpected EOF while reading length-delimited field',
      );
    }
    final slice = Uint8List.sublistView(_bytes, _pos, _pos + len);
    _pos += len;
    return slice;
  }
}

/// Minimal Protobuf wire message reader supporting unknown-field tolerance.
class BiliProtoMessage {
  BiliProtoMessage._empty() : _fields = const <_ProtoField>[];

  static final BiliProtoMessage empty = BiliProtoMessage._empty();

  BiliProtoMessage(Uint8List bytes) : _fields = <_ProtoField>[] {
    if (bytes.isEmpty) return;
    final reader = _ProtoReader(bytes);
    while (!reader.eof) {
      final tag = reader.readVarint();
      final fieldNumber = tag >>> 3;
      final wire = tag & 7;
      if (fieldNumber <= 0) {
        throw const FormatException('Invalid protobuf field number');
      }
      switch (wire) {
        case 0:
          _fields.add(
            _ProtoField(fieldNumber, wire, varint: reader.readVarint()),
          );
        case 1:
          _fields.add(
            _ProtoField(fieldNumber, wire, data: reader.readBytes(8)),
          );
        case 2:
          final len = reader.readVarint();
          _fields.add(
            _ProtoField(fieldNumber, wire, data: reader.readBytes(len)),
          );
        case 5:
          _fields.add(
            _ProtoField(fieldNumber, wire, data: reader.readBytes(4)),
          );
        default:
          throw FormatException('Unsupported protobuf wire type: $wire');
      }
      if (_fields.length > 32768) {
        throw const FormatException('Protobuf message exceeded field limit');
      }
    }
  }

  final List<_ProtoField> _fields;

  bool has(int field) => _fields.any((f) => f.number == field);

  int number(int field, {int fallback = 0}) {
    for (final f in _fields) {
      if (f.number == field && f.wire == 0) {
        return f.varint ?? fallback;
      }
    }
    return fallback;
  }

  String text(int field) {
    for (final f in _fields) {
      final data = f.data;
      if (f.number == field && f.wire == 2 && data != null) {
        return utf8.decode(data, allowMalformed: true);
      }
    }
    return '';
  }

  List<String> texts(int field) {
    final out = <String>[];
    for (final f in _fields) {
      final data = f.data;
      if (f.number == field && f.wire == 2 && data != null) {
        final s = utf8.decode(data, allowMalformed: true);
        if (s.isNotEmpty) out.add(s);
      }
    }
    return out;
  }

  BiliProtoMessage message(int field) {
    for (final f in _fields) {
      final data = f.data;
      if (f.number == field && f.wire == 2 && data != null) {
        return BiliProtoMessage(data);
      }
    }
    return empty;
  }

  List<BiliProtoMessage> messages(int field) {
    final out = <BiliProtoMessage>[];
    for (final f in _fields) {
      final data = f.data;
      if (f.number == field && f.wire == 2 && data != null) {
        out.add(BiliProtoMessage(data));
      }
    }
    return out;
  }
}
