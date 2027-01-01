import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/tcp/live.dart';
import 'package:brotli/brotli.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _encodeFrame({
  required int protocolVer,
  required int operationCode,
  required List<int> body,
  int seq = 1,
}) {
  final header = PackageHeader(
    protocolVer: protocolVer,
    operationCode: operationCode,
    seq: seq,
  ).toBytes(body.length);
  final builder = BytesBuilder(copy: false)
    ..add(header)
    ..add(body);
  return builder.toBytes();
}

Uint8List _encodeJsonFrame(
  Map<String, Object?> payload, {
  int protocolVer = 0,
  int operationCode = 5,
  int seq = 1,
}) {
  return _encodeFrame(
    protocolVer: protocolVer,
    operationCode: operationCode,
    body: utf8.encode(jsonEncode(payload)),
    seq: seq,
  );
}

void main() {
  group('PackageHeader & PackageHeaderRes binary framing', () {
    test('encodes big-endian 16-byte header and round-trips via fromBytesData', () {
      const header = PackageHeader(
        protocolVer: 3,
        operationCode: 7,
        seq: 42,
      );
      final encoded = header.toBytes(128);
      expect(encoded.length, PackageHeaderRes.fixedHeaderSize);

      final parsed = PackageHeaderRes.fromBytesData(encoded);
      expect(parsed, isNotNull);
      expect(parsed!.totalSize, 16 + 128);
      expect(parsed.headerSize, 16);
      expect(parsed.protocolVer, 3);
      expect(parsed.operationCode, 7);
      expect(parsed.seq, 42);
      expect(header.toString(), contains('protocolVer: 3'));
      expect(parsed.toString(), contains('totalSize: 144'));
    });

    test('supports valid extended headerSize when within buffer length', () {
      final raw = ByteData(24)
        ..setUint32(0, 24, Endian.big)
        ..setUint16(4, 20, Endian.big)
        ..setUint16(6, 1, Endian.big)
        ..setUint32(8, 5, Endian.big)
        ..setUint32(12, 9, Endian.big);

      final parsed = PackageHeaderRes.fromBytesData(raw.buffer.asUint8List());
      expect(parsed, isNotNull);
      expect(parsed!.headerSize, 20);
      expect(parsed.totalSize, 24);
      expect(parsed.seq, 9);
    });

    test('rejects short, out-of-range headerSize, and totalSize < headerSize', () {
      expect(PackageHeaderRes.fromBytesData(Uint8List(0)), isNull);
      expect(PackageHeaderRes.fromBytesData(Uint8List(15)), isNull);

      final badHeaderSize = ByteData(16)
        ..setUint32(0, 16, Endian.big)
        ..setUint16(4, 12, Endian.big);
      expect(
        PackageHeaderRes.fromBytesData(badHeaderSize.buffer.asUint8List()),
        isNull,
      );

      final headerExceedsBuf = ByteData(16)
        ..setUint32(0, 32, Endian.big)
        ..setUint16(4, 24, Endian.big);
      expect(
        PackageHeaderRes.fromBytesData(headerExceedsBuf.buffer.asUint8List()),
        isNull,
      );

      final totalLessThanHeader = ByteData(16)
        ..setUint32(0, 10, Endian.big)
        ..setUint16(4, 16, Endian.big);
      expect(
        PackageHeaderRes.fromBytesData(totalLessThanHeader.buffer.asUint8List()),
        isNull,
      );
    });
  });

  group('AuthPackage & HeartbeatPackage marshaling', () {
    test('AuthPackage marshals 16-byte header + UTF-8 JSON AuthMessage', () {
      final pkg = AuthPackage(
        header: const PackageHeader(
          protocolVer: 1,
          operationCode: 7,
          seq: 1,
        ),
        body: AuthMessage(
          roomid: 22637261,
          uid: 123456,
          protover: 3,
          platform: 'web',
          type: 2,
          key: 'token_abc',
        ),
      );

      final bytes = pkg.marshal();
      final header = PackageHeaderRes.fromBytesData(bytes);
      expect(header, isNotNull);
      expect(header!.totalSize, bytes.length);
      expect(header.headerSize, 16);
      expect(header.protocolVer, 1);
      expect(header.operationCode, 7);
      expect(header.seq, 1);

      final decoded =
          jsonDecode(utf8.decode(bytes.sublist(16))) as Map<String, dynamic>;
      expect(decoded['roomid'], 22637261);
      expect(decoded['uid'], 123456);
      expect(decoded['protover'], 3);
      expect(decoded['platform'], 'web');
      expect(decoded['type'], 2);
      expect(decoded['key'], 'token_abc');
    });

    test('HeartbeatPackage marshals exact 16-byte header with empty body', () {
      final pkg = HeartbeatPackage(
        header: const PackageHeader(
          protocolVer: 1,
          operationCode: 2,
          seq: 5,
        ),
      );

      final bytes = pkg.marshal();
      expect(bytes.length, 16);
      final header = PackageHeaderRes.fromBytesData(bytes)!;
      expect(header.totalSize, 16);
      expect(header.operationCode, 2);
      expect(header.seq, 5);
    });
  });

  group('LiveMessageStream packet decoding & lifecycle', () {
    late LiveMessageStream stream;

    setUp(() {
      stream = LiveMessageStream(
        streamToken: 'test-token',
        roomId: 1001,
        uid: 42,
        servers: const <String>[],
      );
    });

    tearDown(() {
      stream.close();
    });

    test('dispatches raw JSON packets for protocolVer 0 and 1', () {
      final received = <dynamic>[];
      stream
        ..addEventListener(received.add)
        ..onData(
          _encodeJsonFrame(
            const <String, Object?>{'cmd': 'DANMU_MSG', 'text': 'hello'},
            protocolVer: 0,
          ),
        )
        ..onData(
          _encodeJsonFrame(
            const <String, Object?>{'cmd': 'ROOM_CHANGE', 'title': 'live'},
            protocolVer: 1,
          ),
        );

      expect(received, hasLength(2));
      expect((received[0] as Map)['cmd'], 'DANMU_MSG');
      expect((received[1] as Map)['title'], 'live');
    });

    test('decompresses protocolVer 2 (zlib) with concatenated multi-frame body', () {
      final received = <dynamic>[];
      stream.addEventListener(received.add);

      final inner = BytesBuilder(copy: false)
        ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'MSG_1'}))
        ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'MSG_2'}));
      final compressed = zlib.encode(inner.toBytes());

      final outer = _encodeFrame(
        protocolVer: 2,
        operationCode: 5,
        body: compressed,
      );
      stream.onData(outer);

      expect(received, hasLength(2));
      expect((received[0] as Map)['cmd'], 'MSG_1');
      expect((received[1] as Map)['cmd'], 'MSG_2');
    });

    test('decompresses protocolVer 3 (brotli) with concatenated multi-frame body', () {
      final received = <dynamic>[];
      stream.addEventListener(received.add);

      final inner = BytesBuilder(copy: false)
        ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'BR_1'}))
        ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'BR_2'}));
      final compressed = brotli.encode(inner.toBytes());

      final outer = _encodeFrame(
        protocolVer: 3,
        operationCode: 5,
        body: compressed,
      );
      stream.onData(outer);

      expect(received, hasLength(2));
      expect((received[0] as Map)['cmd'], 'BR_1');
      expect((received[1] as Map)['cmd'], 'BR_2');
    });

    test('ignores heartbeat replies (op=3) and unknown protocol versions', () {
      final received = <dynamic>[];
      stream
        ..addEventListener(received.add)
        ..onData(
          _encodeFrame(
            protocolVer: 1,
            operationCode: 3,
            body: <int>[0, 0, 0, 99],
          ),
        )
        ..onData(
          _encodeFrame(
            protocolVer: 99,
            operationCode: 5,
            body: utf8.encode('{"cmd":"IGNORED"}'),
          ),
        );

      expect(received, isEmpty);
    });

    test('auth ack (op=8) with code=0 starts heartbeat without dispatching and close() cancels timer', () {
      var disconnects = 0;
      final authStream = LiveMessageStream(
        streamToken: 'test-token',
        roomId: 1001,
        uid: 42,
        servers: const <String>[],
        onDisconnect: () => disconnects++,
      );
      addTearDown(authStream.close);

      final received = <dynamic>[];
      authStream
        ..addEventListener(received.add)
        ..onData(
          _encodeJsonFrame(
            const <String, Object?>{'code': 0},
            protocolVer: 1,
            operationCode: 8,
          ),
        );

      expect(received, isEmpty);
      expect(disconnects, 0);

      // Closing must cancel the periodic heartbeat timer cleanly.
      authStream.close();
    });

    test('auth ack (op=8) with non-zero code (-101) triggers disconnect without starting heartbeat', () {
      var disconnects = 0;
      final authStream = LiveMessageStream(
        streamToken: 'test-token',
        roomId: 1001,
        uid: 42,
        servers: const <String>[],
        onDisconnect: () => disconnects++,
      );
      addTearDown(authStream.close);

      final received = <dynamic>[];
      authStream
        ..addEventListener(received.add)
        ..onData(
          _encodeJsonFrame(
            const <String, Object?>{'code': -101},
            protocolVer: 1,
            operationCode: 8,
          ),
        );

      expect(received, isEmpty);
      expect(disconnects, 1);

      // Stream is now closed; subsequent packets must be ignored.
      authStream.onData(
        _encodeJsonFrame(const <String, Object?>{'cmd': 'AFTER_AUTH_FAIL'}),
      );
      expect(received, isEmpty);
      expect(disconnects, 1);
    });

    test('survives malformed buffers and keeps dispatching subsequent valid packets', () {
      final received = <dynamic>[];
      stream.addEventListener(received.add);

      // Corrupt zlib payload.
      expect(
        () => stream.onData(
          _encodeFrame(
            protocolVer: 2,
            operationCode: 5,
            body: <int>[0xDE, 0xAD, 0xBE, 0xEF],
          ),
        ),
        returnsNormally,
      );
      // Corrupt brotli payload.
      expect(
        () => stream.onData(
          _encodeFrame(
            protocolVer: 3,
            operationCode: 5,
            body: <int>[0xFF, 0xFF, 0xFF, 0xFF],
          ),
        ),
        returnsNormally,
      );
      // Truncated body where totalSize exceeds actual buffer length.
      final truncated = ByteData(20)
        ..setUint32(0, 64, Endian.big)
        ..setUint16(4, 16, Endian.big)
        ..setUint16(6, 0, Endian.big)
        ..setUint32(8, 5, Endian.big)
        ..setUint32(12, 1, Endian.big);
      expect(
        () => stream.onData(truncated.buffer.asUint8List()),
        returnsNormally,
      );
      // Invalid JSON body.
      expect(
        () => stream.onData(
          _encodeFrame(
            protocolVer: 0,
            operationCode: 5,
            body: utf8.encode('{not-json'),
          ),
        ),
        returnsNormally,
      );

      expect(received, isEmpty);

      // Valid frame afterwards still decodes properly.
      stream.onData(_encodeJsonFrame(const <String, Object?>{'cmd': 'OK'}));
      expect(received, hasLength(1));
      expect((received.single as Map)['cmd'], 'OK');
    });

    test('close() is idempotent and clears all registered listeners', () {
      final received = <dynamic>[];
      stream
        ..addEventListener(received.add)
        ..close()
        ..close()
        ..onData(_encodeJsonFrame(const <String, Object?>{'cmd': 'AFTER'}));
      expect(received, isEmpty);
    });

    test('init() invokes onDisconnect once when all servers fail, and skips if pre-closed', () async {
      var disconnects = 0;
      final failing = LiveMessageStream(
        streamToken: 'tok',
        roomId: 1,
        uid: 2,
        servers: const <String>[],
        onDisconnect: () => disconnects++,
      );
      await failing.init();
      expect(disconnects, 1);
      failing.close();

      var preClosedDisconnects = 0;
      final preClosed = LiveMessageStream(
        streamToken: 'tok',
        roomId: 1,
        uid: 2,
        servers: const <String>[],
        onDisconnect: () => preClosedDisconnects++,
      )..close();
      await preClosed.init();
      expect(preClosedDisconnects, 0);
    });
  });
}
