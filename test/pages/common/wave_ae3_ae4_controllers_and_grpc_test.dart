import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliPlus/grpc/bilibili/rpc.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/common/page_order/page_order_mixin.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _TestDataController extends CommonDataController<String, String> {
  final List<Future<LoadingState<String>> Function()> _handlers = [];
  int customGetDataCalls = 0;

  Completer<LoadingState<String>> enqueueCompleter() {
    final completer = Completer<LoadingState<String>>();
    _handlers.add(() => completer.future);
    return completer;
  }

  void enqueueHandler(Future<LoadingState<String>> Function() handler) {
    _handlers.add(handler);
  }

  @override
  Future<LoadingState<String>> customGetData() {
    customGetDataCalls++;
    if (_handlers.isNotEmpty) {
      return _handlers.removeAt(0)();
    }
    return Future.value(const Success('default'));
  }
}

class _TestListController extends CommonListController<List<int>?, int> {
  _TestListController({
    this.endIfNullOrEmpty = true,
    this.maxItems,
  });

  @override
  final bool endIfNullOrEmpty;
  final int? maxItems;

  final List<Future<LoadingState<List<int>?>> Function()> _handlers = [];
  final List<int> requestedPages = [];
  final List<int> checkIsEndLengths = [];
  int customGetDataCalls = 0;

  Completer<LoadingState<List<int>?>> enqueueCompleter() {
    final completer = Completer<LoadingState<List<int>?>>();
    _handlers.add(() => completer.future);
    return completer;
  }

  void enqueueHandler(Future<LoadingState<List<int>?>> Function() handler) {
    _handlers.add(handler);
  }

  @override
  Future<LoadingState<List<int>?>> customGetData() {
    customGetDataCalls++;
    requestedPages.add(page);
    if (_handlers.isNotEmpty) {
      return _handlers.removeAt(0)();
    }
    return Future.value(const Success(<int>[]));
  }

  @override
  void checkIsEnd(int length) {
    checkIsEndLengths.add(length);
    if (maxItems != null && length >= maxItems!) {
      isEnd = true;
    }
  }
}

class _TestPageOrderController extends CommonListController<List<int>, int>
    with PageOrderMixin<List<int>, int> {
  _TestPageOrderController({
    required this.psValue,
    required this.countValue,
  });

  int psValue;
  int countValue;

  final List<int> requestedPages = [];
  final List<LoadingState<List<int>>> _responses = [];

  @override
  int get ps => psValue;

  @override
  int get count => countValue;

  void enqueueResponse(LoadingState<List<int>> response) {
    _responses.add(response);
  }

  @override
  Future<LoadingState<List<int>>> customGetData() {
    requestedPages.add(page);
    if (_responses.isNotEmpty) {
      return Future.value(_responses.removeAt(0));
    }
    return Future.value(Success(<int>[page]));
  }
}

class _ScriptedHttpAdapter implements HttpClientAdapter {
  _ScriptedHttpAdapter(this.handler);

  Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('Wave AE3 CommonDataController', () {
    tearDown(Get.reset);

    test(
      'exception thrown by customGetData resets isLoading in finally so subsequent queryData succeeds',
      () async {
        final controller = Get.put(_TestDataController())
          ..enqueueHandler(
            () => Future<LoadingState<String>>.error(StateError('fetch failed')),
          );

        await expectLater(
          controller.queryData(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'fetch failed',
            ),
          ),
        );
        expect(controller.isLoading, isFalse);
        expect(controller.customGetDataCalls, 1);

        // Synchronous throw from customGetData also resets isLoading in finally.
        controller.enqueueHandler(() => throw StateError('sync boom'));
        await expectLater(
          controller.queryData(),
          throwsA(isA<StateError>()),
        );
        expect(controller.isLoading, isFalse);
        expect(controller.customGetDataCalls, 2);

        // Subsequent queryData must not be locked out.
        controller.enqueueHandler(
          () => Future.value(const Success('recovered')),
        );
        await controller.queryData();

        expect(controller.isLoading, isFalse);
        expect(controller.customGetDataCalls, 3);
        expect(controller.loadingState.value, const Success('recovered'));
      },
    );

    test(
      'calling onReload while isLoading is true preserves existing Success state instead of wiping to Loading',
      () async {
        final controller = Get.put(_TestDataController())
          ..enqueueHandler(() => Future.value(const Success('initial')));
        await controller.queryData();
        expect(controller.loadingState.value, const Success('initial'));
        expect(controller.isLoading, isFalse);

        // Start an in-flight refresh.
        final inFlight = controller.enqueueCompleter();
        final refreshFuture = controller.onRefresh();
        expect(controller.isLoading, isTrue);
        expect(controller.loadingState.value, const Success('initial'));
        expect(controller.customGetDataCalls, 2);

        // Calling onReload while busy must be a no-op and keep Success('initial').
        await controller.onReload();
        expect(controller.loadingState.value, const Success('initial'));
        expect(controller.isLoading, isTrue);
        expect(controller.customGetDataCalls, 2);

        // Completing the in-flight request updates state cleanly.
        inFlight.complete(const Success('updated'));
        await refreshFuture;
        expect(controller.loadingState.value, const Success('updated'));
        expect(controller.isLoading, isFalse);

        // Once idle, onReload does transition to Loading and re-fetches.
        final reloadCompleter = controller.enqueueCompleter();
        final reloadFuture = controller.onReload();
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.isLoading, isTrue);
        reloadCompleter.complete(const Success('reloaded'));
        await reloadFuture;
        expect(controller.loadingState.value, const Success('reloaded'));
        expect(controller.isLoading, isFalse);
      },
    );
  });

  group('Wave AE3 CommonListController', () {
    tearDown(Get.reset);

    test(
      'exception thrown by customGetData resets isLoading in finally so subsequent queryData succeeds',
      () async {
        final controller = Get.put(_TestListController())
          ..enqueueHandler(
            () => Future<LoadingState<List<int>?>>.error(
              StateError('list fetch failed'),
            ),
          );

        await expectLater(
          controller.queryData(),
          throwsA(isA<StateError>()),
        );
        expect(controller.isLoading, isFalse);
        expect(controller.page, 1);

        controller.enqueueHandler(
          () => Future.value(Success(List<int>.of(const [1, 2]))),
        );
        await controller.queryData();

        expect(controller.isLoading, isFalse);
        expect(controller.page, 2);
        expect(controller.loadingState.value.data, <int>[1, 2]);
      },
    );

    test(
      'calling onRefresh while isLoading is true (in-flight onLoadMore) does not reset page or isEnd prematurely',
      () async {
        final controller = Get.put(_TestListController())
          ..enqueueHandler(
            () => Future.value(Success(List<int>.of(const [1, 2]))),
          );
        await controller.onRefresh();
        expect(controller.page, 2);
        expect(controller.isEnd, isFalse);

        // Start in-flight page 2 onLoadMore.
        final loadMoreCompleter = controller.enqueueCompleter();
        final loadMoreFuture = controller.onLoadMore();
        expect(controller.isLoading, isTrue);
        expect(controller.page, 2);

        // Simulate isEnd toggled while loading to verify onRefresh skips both resets.
        controller.isEnd = true;
        await controller.onRefresh();

        expect(controller.page, 2);
        expect(controller.isEnd, isTrue);
        expect(controller.customGetDataCalls, 2);

        // Restore isEnd and finish the in-flight loadMore; page should advance to 3.
        controller.isEnd = false;
        loadMoreCompleter.complete(Success(List<int>.of(const [3, 4])));
        await loadMoreFuture;

        expect(controller.isLoading, isFalse);
        expect(controller.page, 3);
        expect(controller.loadingState.value.data, <int>[1, 2, 3, 4]);
      },
    );

    test(
      'calling onReload while isLoading is true supersedes in-flight request via _requestGen',
      () async {
        final controller = Get.put(_TestListController())
          ..enqueueHandler(
            () => Future.value(Success(List<int>.of(const [10, 20]))),
          );
        await controller.onRefresh();
        expect(controller.loadingState.value.data, <int>[10, 20]);
        expect(controller.page, 2);

        final loadMoreCompleter = controller.enqueueCompleter();
        final loadMoreFuture = controller.onLoadMore();
        expect(controller.isLoading, isTrue);

        // Wave AP1: onReload increments _requestGen, transitions cleanly to
        // Loading, resets page to 1, and starts request #2 superseding #1.
        final reloadCompleter = controller.enqueueCompleter();
        final reloadFuture = controller.onReload();
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.isLoading, isTrue);
        expect(controller.page, 1);
        expect(controller.customGetDataCalls, 3);

        // Stale request #1 resolving later must be discarded and must not
        // prematurely clear isLoading while request #2 is still pending.
        loadMoreCompleter.complete(Success(List<int>.of(const [30])));
        await loadMoreFuture;
        expect(controller.isLoading, isTrue);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.page, 1);

        // Request #2 resolves with fresh data.
        reloadCompleter.complete(Success(List<int>.of(const [99, 100])));
        await reloadFuture;

        expect(controller.isLoading, isFalse);
        expect(controller.page, 2);
        expect(controller.loadingState.value, isA<Success<List<int>?>>());
        expect(controller.loadingState.value.data, <int>[99, 100]);
      },
    );

    test(
      'appending dataList when loadingState.value is Success(null) transitions cleanly to Success(dataList)',
      () async {
        final controller = Get.put(
          _TestListController(endIfNullOrEmpty: false, maxItems: 5),
        )..enqueueHandler(() => Future.value(const Success(null)));
        await controller.onRefresh();
        expect(controller.loadingState.value, const Success<List<int>?>(null));
        expect(controller.isEnd, isFalse);

        // LoadMore returns a non-empty list while loadingState is Success(null).
        controller.enqueueHandler(
          () => Future.value(Success(List<int>.of(const [7, 8, 9]))),
        );
        await controller.onLoadMore();

        expect(controller.loadingState.value, isA<Success<List<int>?>>());
        expect(controller.loadingState.value.data, <int>[7, 8, 9]);
        expect(controller.checkIsEndLengths, <int>[3]);
        expect(controller.isEnd, isFalse);
        expect(controller.page, 2);
      },
    );
  });

  group('Wave AE3 PageOrderMixin', () {
    tearDown(Get.reset);

    test(
      'descending mode with count == 0 starts at page 1 and page++ at page 1 sets isEnd without going to 0 or -1',
      () async {
        final controller = Get.put(
          _TestPageOrderController(psValue: 10, countValue: 20),
        );

        // Enable descending order while count > 0, then drop count to 0.
        expect(controller.updatePageOrderOnly(true), isFalse);
        expect(controller.pageDesc, isTrue);

        // Setting page = 1 with count == 0 must clamp to 1 (never 0).
        controller
          ..countValue = 0
          ..page = 1;
        expect(controller.page, 1);
        expect(controller.isEnd, isFalse);

        // Setting page = 1 with ps == 0 must also clamp to 1.
        controller
          ..psValue = 0
          ..page = 1;
        expect(controller.page, 1);

        controller.psValue = 10;
        expect(controller.ps, 10);

        // Incrementing page at page == 1 in descending mode must set isEnd = true
        // and keep page == 1 instead of decrementing to 0 or -1.
        controller.page++;
        expect(controller.isEnd, isTrue);
        expect(controller.page, 1);

        controller.page++;
        expect(controller.isEnd, isTrue);
        expect(controller.page, 1);

        // Full onRefresh -> onLoadMore flow when count == 0 in descending mode.
        controller.enqueueResponse(Success(List<int>.of(const [100])));
        await controller.onRefresh();
        expect(controller.requestedPages, <int>[1]);
        expect(controller.page, 1);
        expect(controller.isEnd, isTrue);

        // Subsequent onLoadMore is blocked because isEnd is true.
        await controller.onLoadMore();
        expect(controller.requestedPages, <int>[1]);
      },
    );

    test(
      'descending mode with multiple pages walks down to page 1 then marks isEnd',
      () async {
        final controller = Get.put(
          _TestPageOrderController(psValue: 10, countValue: 25),
        );

        expect(controller.updatePageOrderOnly(true), isFalse);
        expect(controller.pageDesc, isTrue);

        controller
          ..enqueueResponse(Success(List<int>.of(const [30])))
          ..enqueueResponse(Success(List<int>.of(const [20])))
          ..enqueueResponse(Success(List<int>.of(const [10])));

        await controller.onRefresh();
        expect(controller.requestedPages, <int>[3]);
        expect(controller.page, 2);
        expect(controller.isEnd, isFalse);

        await controller.onLoadMore();
        expect(controller.requestedPages, <int>[3, 2]);
        expect(controller.page, 1);
        expect(controller.isEnd, isFalse);

        await controller.onLoadMore();
        expect(controller.requestedPages, <int>[3, 2, 1]);
        expect(controller.page, 1);
        expect(controller.isEnd, isTrue);
      },
    );
  });

  group('Wave AE4 GrpcReq & ReplyGrpc.detailList', () {
    late Directory tempDir;
    late HttpClientAdapter originalAdapter;
    late Transformer originalTransformer;
    late _ScriptedHttpAdapter adapter;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'piliplus-wave-ae5-grpc-test-',
      );
      Hive.init(tempDir.path);
      GStorage.regAdapter();
      GStorage.setting = await Hive.openBox('setting');
      GStorage.localCache = await Hive.openBox('localCache');
      GStorage.video = await Hive.openBox('video');

      await GStorage.setting.putAll(const <String, Object>{
        SettingBoxKey.buvid: 'wave-ae5-test-buvid',
        SettingBoxKey.enableHttp2: false,
        SettingBoxKey.enableSystemProxy: false,
        SettingBoxKey.retryCount: 0,
      });
      await GStorage.localCache.putAll(<String, Object>{
        LocalCacheKey.mixinKey: '0123456789abcdef0123456789abcdef',
        LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      });

      Request();
      originalAdapter = Request.dio.httpClientAdapter;
      originalTransformer = Request.dio.transformer;
      Request.dio.transformer = SyncTransformer();
    });

    tearDownAll(() async {
      Request.dio
        ..httpClientAdapter = originalAdapter
        ..transformer = originalTransformer;
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    setUp(() {
      adapter = _ScriptedHttpAdapter(
        (_) async => ResponseBody.fromBytes(Uint8List(0), 200),
      );
      Request.dio.httpClientAdapter = adapter;
    });

    tearDown(() {
      Request.dio.httpClientAdapter = originalAdapter;
    });

    test(
      'malformed Grpc-Status-Details-Bin does not throw FormatException and falls back to URL-decoded Grpc-Message',
      () async {
        adapter.handler = (_) async => ResponseBody.fromBytes(
          Uint8List(0),
          200,
          headers: const <String, List<String>>{
            'Grpc-Status': <String>['13'],
            'Grpc-Status-Details-Bin': <String>['!!!not-base64!'],
            'Grpc-Message': <String>[
              'invalid%20argument%20%E5%8F%82%E6%95%B0%E9%94%99%E8%AF%AF',
            ],
          },
        );

        final res = await GrpcReq.request(
          '/test.Service/MalformedDetailsBin',
          Status(),
          Status.fromBuffer,
          silent: true,
        );

        expect(
          res,
          isA<Error>()
              .having((e) => e.errMsg, 'errMsg', 'invalid argument 参数错误')
              .having((e) => e.code, 'code', isNull),
        );
      },
    );

    test(
      'valid Grpc-Status-Details-Bin with top-level Status.message and empty details preserves Status.message and Status.code',
      () async {
        final status = Status(
          code: -400,
          message: 'top level grpc error',
        );
        // Use unpadded URL-safe base64 to also exercise header normalization.
        final encodedDetails = base64Url
            .encode(status.writeToBuffer())
            .replaceAll('=', '');

        adapter.handler = (_) async => ResponseBody.fromBytes(
          Uint8List(0),
          200,
          headers: <String, List<String>>{
            'Grpc-Status': const <String>['2'],
            'Grpc-Status-Details-Bin': <String>[encodedDetails],
            'Grpc-Message': const <String>['fallback%20ignored'],
          },
        );

        final res = await GrpcReq.request(
          '/test.Service/TopLevelStatus',
          Status(),
          Status.fromBuffer,
          silent: true,
        );

        expect(
          res,
          isA<Error>()
              .having((e) => e.code, 'code', -400)
              .having(
                (e) => e.errMsg,
                'errMsg',
                kDebugMode
                    ? 'CODE: -400(top level grpc error)\n'
                          'MSG: top level grpc error'
                    : 'top level grpc error',
              ),
        );
      },
    );

    test(
      'ReplyGrpc.detailList handles 0-byte Success protobuf response without UnsupportedError on frozen default ReplyInfo',
      () async {
        adapter.handler = (_) async => ResponseBody.fromBytes(
          Uint8List(0),
          200,
          headers: const <String, List<String>>{
            'Grpc-Status': <String>['0'],
          },
        );

        final removed = <Int64, ReplyInfo>{};
        final res = await ReplyGrpc.detailList(
          type: 1,
          oid: 123456,
          root: 999,
          rpid: 0,
          mode: Mode.MAIN_LIST_HOT,
          offset: null,
          removed: removed,
        );

        expect(res, isA<Success<DetailListReply>>());
        final reply = (res as Success<DetailListReply>).response;
        expect(reply.hasRoot(), isFalse);
        expect(reply.root.replies, isEmpty);
        expect(removed, isEmpty);

        // Also verify with removed == null.
        final resNoRemoved = await ReplyGrpc.detailList(
          type: 1,
          oid: 123456,
          root: 999,
          rpid: 0,
          mode: Mode.MAIN_LIST_HOT,
          offset: null,
        );
        expect(resNoRemoved, isA<Success<DetailListReply>>());
        expect((resNoRemoved as Success<DetailListReply>).response.hasRoot(), isFalse);
      },
    );
  });
}
