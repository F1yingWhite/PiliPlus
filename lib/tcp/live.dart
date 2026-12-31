import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/services/logger.dart';
import 'package:flutter/foundation.dart' show kDebugMode, compute;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class PackageHeader {
  final int protocolVer;
  final int operationCode;
  final int seq;

  @override
  String toString() {
    return 'PackageHeader{protocolVer: $protocolVer, operationCode: $operationCode, seq: $seq}';
  }

  const PackageHeader({
    required this.protocolVer,
    required this.operationCode,
    required this.seq,
  });

  Uint8List toBytes(int contentSize) {
    final bytes = ByteData(0x10)
      ..setInt32(0, 0x10 + contentSize, Endian.big)
      ..setInt16(4, 0x10, Endian.big)
      ..setInt16(6, protocolVer, Endian.big)
      ..setInt32(8, operationCode, Endian.big)
      ..setInt32(12, seq, Endian.big);
    return bytes.buffer.asUint8List();
  }
}

class PackageHeaderRes extends PackageHeader {
  PackageHeaderRes({
    required this.totalSize,
    required this.headerSize,
    required super.protocolVer,
    required super.operationCode,
    required super.seq,
  });
  final int totalSize;
  final int headerSize;

  /// 固定头长度：totalSize(4) + headerSize(2) + protocolVer(2)
  /// + operationCode(4) + seq(4)，即读取 seq 至少需要 16 字节。
  static const int fixedHeaderSize = 0x10;

  static PackageHeaderRes? fromBytesData(Uint8List data) {
    if (data.length < fixedHeaderSize) {
      logger.w('数据不足以解析PackageHeader');
      return null;
    }
    final byteData = ByteData.sublistView(data);

    final totalSize = byteData.getUint32(0, Endian.big);
    final headerSize = byteData.getUint16(4, Endian.big);
    final protocolVer = byteData.getUint16(6, Endian.big);
    final operationCode = byteData.getUint32(8, Endian.big);
    final seq = byteData.getUint32(12, Endian.big);

    if (headerSize < fixedHeaderSize || headerSize > data.length) {
      logger.w('PackageHeader 头长非法: headerSize=$headerSize len=${data.length}');
      return null;
    }
    if (totalSize < headerSize) {
      logger.w(
        'PackageHeader 总长非法: totalSize=$totalSize headerSize=$headerSize',
      );
      return null;
    }

    return PackageHeaderRes(
      totalSize: totalSize,
      headerSize: headerSize,
      protocolVer: protocolVer,
      operationCode: operationCode,
      seq: seq,
    );
  }

  @override
  String toString() {
    return 'PackageHeaderRes{totalSize: $totalSize, headerSize: $headerSize, protocolVer: $protocolVer, operationCode: $operationCode, seq: $seq}';
  }
}

abstract class Message {
  String toJsonStr();
}

class AuthMessage implements Message {
  int roomid;
  int uid;
  int protover;
  String platform;
  int type;
  String key;

  AuthMessage({
    required this.roomid,
    required this.uid,
    required this.protover,
    required this.platform,
    required this.type,
    required this.key,
  });

  @override
  String toJsonStr() {
    final message = {
      'roomid': roomid,
      'uid': uid,
      'protover': protover,
      'platform': platform,
      'type': type,
      'key': key,
    };
    return jsonEncode(message);
  }
}

abstract class AbstractPackage<T> {
  PackageHeader header;
  T body;
  Uint8List marshal();
  AbstractPackage({required this.header, required this.body});
}

//认证包
class AuthPackage extends AbstractPackage<Message> {
  AuthPackage({required super.header, required super.body});

  @override
  Uint8List marshal() {
    final json = utf8.encode(body.toJsonStr());
    final buffer = BytesBuilder()
      ..add(header.toBytes(json.length))
      ..add(json);
    return buffer.toBytes();
  }
}

//心跳包
class HeartbeatPackage extends AbstractPackage<dynamic> {
  HeartbeatPackage({required super.header, super.body});

  @override
  Uint8List marshal() {
    return header.toBytes(0);
  }
}

typedef _CompressedLivePacketArgs = ({int protocolVer, Uint8List payload});

List<dynamic> _decodeCompressedLivePacket(_CompressedLivePacketArgs args) {
  final List<int> decompressed;
  try {
    switch (args.protocolVer) {
      case 2:
        decompressed = zlib.decode(args.payload);
      case 3:
        decompressed = Request.brotli.convert(args.payload);
      default:
        return const <dynamic>[];
    }
  } catch (_) {
    return const <dynamic>[];
  }

  final data = decompressed is Uint8List
      ? decompressed
      : Uint8List.fromList(decompressed);
  final messages = <dynamic>[];
  var offset = 0;
  while (offset < data.length) {
    if (data.length - offset < PackageHeaderRes.fixedHeaderSize) {
      break;
    }
    final byteData = ByteData.sublistView(data, offset);
    final totalSize = byteData.getUint32(0, Endian.big);
    final headerSize = byteData.getUint16(4, Endian.big);
    if (headerSize < PackageHeaderRes.fixedHeaderSize ||
        totalSize < headerSize ||
        offset + totalSize > data.length) {
      break;
    }
    try {
      final msgBody = jsonDecode(
        utf8.decode(
          Uint8List.sublistView(
            data,
            offset + headerSize,
            offset + totalSize,
          ),
        ),
      );
      messages.add(msgBody);
    } catch (_) {}
    offset += totalSize;
  }
  return messages;
}

class LiveMessageStream {
  String streamToken;
  int roomId, uid;
  List<String> servers;
  final List<void Function(dynamic obj)> _eventListeners = [];
  final void Function()? onDisconnect;
  LiveMessageStream({
    required this.streamToken,
    required this.roomId,
    required this.uid,
    required this.servers,
    this.onDisconnect,
  });

  static final _zlib = ZLibDecoder();

  bool _active = true;
  WebSocketChannel? _channel;
  StreamSubscription? _socketSubscription;
  Timer? _timer;
  Future<void> _decodeQueue = Future<void>.value();
  int _pendingAsyncCount = 0;
  static const String logTag = "LiveStreamService";

  Future<void> init() async {
    final authPackage = AuthPackage(
      header: const PackageHeader(
        protocolVer: 1,
        operationCode: 7,
        seq: 1,
      ),
      body: AuthMessage(
        roomid: roomId,
        uid: uid,
        protover: 3,
        platform: 'web',
        type: 2,
        key: streamToken,
      ),
    );

    // final marshaledData = authPackage.marshal();
    // logger.d(marshaledData);
    try {
      Future<WebSocketChannel?> getSocket() async {
        for (final server in servers) {
          if (!_active) return null;
          try {
            final channel = WebSocketChannel.connect(Uri.parse(server));
            await channel.ready;
            if (!_active) {
              channel.sink.close();
              return null;
            }
            return channel;
          } catch (_) {}
        }
        throw Exception("all servers connect failed");
      }

      _channel = await getSocket();
      if (!_active || _channel == null) {
        if (kDebugMode) logger.i("$logTag init inactive $hashCode");
        close();
        return;
      }
      // logger
      //   ..d('$logTag ===> TCP连接建立')
      //   ..d('$logTag ===> 发送认证包');
      void handleDrop() {
        final wasActive = _active;
        close();
        if (wasActive) {
          onDisconnect?.call();
        }
      }

      _socketSubscription = _channel?.stream.listen(
        onData,
        onDone: handleDrop,
        onError: (_) => handleDrop(),
      );
      _channel?.sink.add(authPackage.marshal());
    } catch (e) {
      if (_active) {
        final cb = onDisconnect;
        close();
        if (cb != null) {
          cb();
        } else {
          SmartDialog.showToast("弹幕地址链接失败: $e");
        }
      }
    }
  }

  void _dispatchMessage(dynamic msgBody) {
    if (!_active || _eventListeners.isEmpty) return;
    for (final f in List<void Function(dynamic)>.of(_eventListeners)) {
      if (!_active) return;
      f(msgBody);
    }
  }

  void _enqueueAsync(FutureOr<void> Function() task) {
    _pendingAsyncCount++;
    _decodeQueue = _decodeQueue
        .then((_) async {
          if (!_active) return;
          await task();
        })
        .catchError((_) {})
        .whenComplete(() {
          _pendingAsyncCount--;
        });
  }

  @pragma('vm:notify-debugger-on-exception')
  void _processingData(Uint8List data) {
    var offset = 0;
    while (offset < data.length) {
      if (!_active) return;
      final subHeader = PackageHeaderRes.fromBytesData(
        Uint8List.sublistView(data, offset),
      );
      if (subHeader == null ||
          subHeader.totalSize < subHeader.headerSize ||
          offset + subHeader.totalSize > data.length) {
        break;
      }
      if (_eventListeners.isNotEmpty) {
        try {
          final msgBody = jsonDecode(
            utf8.decode(
              Uint8List.sublistView(
                data,
                offset + subHeader.headerSize,
                offset + subHeader.totalSize,
              ),
            ),
          );
          _dispatchMessage(msgBody);
        } catch (_) {}
      }
      offset += subHeader.totalSize;
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  void _decodeSyncPacket(int protocolVer, int headerSize, Uint8List data) {
    if (!_active) return;
    final List<int> decompressedData;
    try {
      switch (protocolVer) {
        case 0:
        case 1:
          _processingData(data);
          return;
        case 2:
          decompressedData = _zlib.convert(
            Uint8List.sublistView(data, headerSize),
          );
        case 3:
          decompressedData = Request.brotli.convert(
            Uint8List.sublistView(data, headerSize),
          );
        default:
          return;
      }
      _processingData(
        decompressedData is Uint8List
            ? decompressedData
            : Uint8List.fromList(decompressedData),
      );
    } catch (_) {}
  }

  Future<void> _heartBeat() async {
    if (!_active) {
      if (kDebugMode) logger.i("$logTag init heartBeat inactive $hashCode");
      close();
      return;
    }
    if (kDebugMode) logger.i("$logTag 直播间信息流认证成功 $hashCode");
    int heartBeatCount = 1;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (timer) {
      if (!_active) {
        if (kDebugMode) logger.i("$logTag heartBeat inactive $hashCode");
        timer.cancel();
        close();
        return;
      }
      if (kDebugMode) logger.i("$logTag heartBeat $hashCode");
      final package = HeartbeatPackage(
        header: PackageHeader(
          protocolVer: 1,
          operationCode: 2,
          seq: heartBeatCount,
        ),
      );
      try {
        _channel?.sink.add(package.marshal());
      } catch (_) {
        timer.cancel();
      }
      heartBeatCount++;
    });
  }

  void addEventListener(void Function(dynamic) func) {
    _eventListeners.add(func);
  }

  @pragma('vm:notify-debugger-on-exception')
  void onData(dynamic data) {
    if (!_active || data is! Uint8List) return;
    final header = PackageHeaderRes.fromBytesData(data);
    if (header != null) {
      //心跳包回复不用处理
      if (header.operationCode == 3) return;
      if (header.operationCode == 8) {
        _heartBeat();
      }
      final isLargeCompressed =
          (header.protocolVer == 3 && data.length >= 2048) ||
          (header.protocolVer == 2 && data.length >= 4096);
      if (isLargeCompressed) {
        if (header.headerSize >= data.length) return;
        final payload = Uint8List.fromList(
          Uint8List.sublistView(data, header.headerSize),
        );
        final protocolVer = header.protocolVer;
        _enqueueAsync(() async {
          final messages = await compute(
            _decodeCompressedLivePacket,
            (protocolVer: protocolVer, payload: payload),
          );
          if (!_active || _eventListeners.isEmpty || messages.isEmpty) return;
          for (final msgBody in messages) {
            if (!_active) return;
            _dispatchMessage(msgBody);
          }
        });
        return;
      }
      if (_pendingAsyncCount > 0) {
        final copy = Uint8List.fromList(data);
        final protocolVer = header.protocolVer;
        final headerSize = header.headerSize;
        _enqueueAsync(() => _decodeSyncPacket(protocolVer, headerSize, copy));
        return;
      }
      _decodeSyncPacket(header.protocolVer, header.headerSize, data);
    }
  }

  void close() {
    _active = false;
    if (kDebugMode) logger.i("$logTag close $hashCode");
    _timer?.cancel();
    _timer = null;
    _eventListeners.clear();
    _socketSubscription?.cancel();
    _socketSubscription = null;
    _channel?.sink.close();
    _channel = null;
  }
}
