import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/rpc.pb.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, compute;
import 'package:protobuf/protobuf.dart' show GeneratedMessage;

abstract final class GrpcReq {
  static const _isolateSize = 256 * 1024;
  static const _gzipMinLength = 64;
  static final RegExp _wsRegExp = RegExp(r'\s+');

  static final options = Options(
    contentType: 'application/grpc',
    responseType: ResponseType.bytes,
    headers: const {'accept-encoding': 'identity'},
  );

  static final _silentOptions = Options(
    contentType: 'application/grpc',
    responseType: ResponseType.bytes,
    headers: const {'accept-encoding': 'identity'},
    extra: const {'silent': true},
  );

  static Uint8List compressProtobuf(Uint8List proto) {
    final compress = proto.length > _gzipMinLength;
    if (compress) {
      proto = const GZipEncoder().encodeBytes(proto);
    }
    return Uint8List(5 + proto.length)
      ..[0] = compress ? 1 : 0
      ..buffer.asByteData(1, 4).setInt32(0, proto.length, Endian.big)
      ..setAll(5, proto);
  }

  static String? _headerValue(Headers headers, String name) =>
      headers[name]?.lastOrNull;

  static Uint8List decompressProtobuf(Uint8List data) {
    if (data.isEmpty) return Uint8List(0);
    if (data.length < 5) {
      throw FormatException(
        'Truncated gRPC frame header: expected at least 5 bytes, got ${data.length}',
      );
    }
    final length = ByteData.sublistView(data, 1, 5).getUint32(0, Endian.big);
    if (5 + length > data.length) {
      throw FormatException(
        'Truncated gRPC frame payload: expected ${5 + length} bytes, got ${data.length}',
      );
    }

    if (data[0] == 1) {
      final decoded = Request.gzip.convert(
        Uint8List.sublistView(data, 5, length + 5),
      );
      return decoded is Uint8List ? decoded : Uint8List.fromList(decoded);
    } else if (data[0] == 0) {
      return Uint8List.sublistView(data, 5, length + 5);
    } else {
      throw FormatException('Unsupported gRPC compression flag: ${data[0]}');
    }
  }

  static LoadingState<T> _parse<T>((Uint8List, T Function(Uint8List)) args) {
    try {
      final data = decompressProtobuf(args.$1);
      final grpcResponse = args.$2(data);
      return Success(grpcResponse);
    } catch (e) {
      return Error(e.toString());
    }
  }

  static Future<LoadingState<T>> request<T extends GeneratedMessage>(
    String url,
    GeneratedMessage request,
    T Function(Uint8List) grpcParser, {
    bool isolate = false,
    bool silent = false,
    CancelToken? cancelToken,
  }) async {
    final Response<Uint8List> response;
    try {
      response = await Request.http11Dio.post<Uint8List>(
        HttpString.appBaseUrl + url,
        data: compressProtobuf(request.writeToBuffer()),
        options: silent ? _silentOptions : options,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      AccountManager.toast(e);
      return Error(await AccountManager.dioError(e));
    }

    if (_headerValue(response.headers, 'Grpc-Status') == '0') {
      final raw = response.data;
      if (raw == null) {
        return const Error('grpc: empty response');
      }
      final Uint8List bytes;
      try {
        final decoded = Request.responseBytesDecoder(
          raw,
          response.headers.map,
        );
        bytes = decoded is Uint8List ? decoded : Uint8List.fromList(decoded);
      } catch (e) {
        return Error(e.toString());
      }
      if (isolate && bytes.length > _isolateSize) {
        try {
          return await compute(_parse, (bytes, grpcParser));
        } catch (_) {
          return _parse((bytes, grpcParser));
        }
      }
      return _parse((bytes, grpcParser));
    } else {
      try {
        int? code;
        String msg =
            _headerValue(response.headers, 'Grpc-Status-Details-Bin')?.trim() ??
            '';
        if (msg.isNotEmpty) {
          Uint8List? msgBytes;
          try {
            var normalized = msg
                .replaceAll(_wsRegExp, '')
                .replaceAll('-', '+')
                .replaceAll('_', '/');
            final padding = -normalized.length & 3;
            if (padding != 0) {
              normalized += '=' * padding;
            }
            msgBytes = base64Decode(normalized);
            final grpcMsg = Status.fromBuffer(msgBytes);
            final details = <Status>[];
            for (final e in grpcMsg.details) {
              try {
                details.add(Status.fromBuffer(e.value));
              } catch (_) {}
            }
            code = details.firstOrNull?.code;
            code ??= grpcMsg.code != 0 ? grpcMsg.code : null;
            // UNKNOWN : -400 : msg
            var errMsg = details
                .map((e) => e.message)
                .where((m) => m.isNotEmpty)
                .join('\n');
            if (errMsg.isEmpty) {
              errMsg = grpcMsg.message;
            }
            msg = kDebugMode
                ? 'CODE: ${grpcMsg.code}(${grpcMsg.message})\n'
                      'MSG: $errMsg'
                : errMsg;
          } catch (e) {
            msg = msgBytes != null
                ? utf8.decode(msgBytes, allowMalformed: true)
                : '';
          }
        }
        if (msg.isEmpty) {
          final grpcMessage = _headerValue(response.headers, 'Grpc-Message');
          if (grpcMessage != null && grpcMessage.isNotEmpty) {
            try {
              msg = Uri.decodeComponent(grpcMessage);
            } catch (_) {
              msg = grpcMessage;
            }
          }
        }
        if (msg.isEmpty) {
          msg =
              'gRPC error (${_headerValue(response.headers, 'Grpc-Status') ?? response.statusCode})';
        }
        return Error(msg, code: code);
      } catch (e) {
        return Error(e.toString());
      }
    }
  }

  // static Future playerOnline({
  //   int aid = 0,
  //   int cid = 0,
  // }) {
  //   return _request(
  //       GrpcUrl.playerOnline,
  //       PlayerOnlineReq(aid: Int64(aid), cid: Int64(cid), playOpen: true),
  //       PlayerOnlineReply.fromBuffer,
  //       onSuccess: (response) => response.totalNumberText);
  // }

  // static Future popular(int idx) {
  //   return _request(GrpcUrl.popular, PopularResultReq(idx: Int64(idx)),
  //       PopularReply.fromBuffer, onSuccess: (response) {
  //     response.items.retainWhere((item) => item.smallCoverV5.base.goto == 'av');
  //     return {'status': true, 'data': response.items};
  //   });
  // }
}
