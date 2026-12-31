import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _TestDataController extends CommonDataController<String, String> {
  final List<Completer<LoadingState<String>>> _completers = [];
  int customGetDataCalls = 0;
  int customHandleResponseCalls = 0;
  int handleErrorCalls = 0;
  String? lastErrorMsg;
  bool interceptResponse = false;
  bool interceptError = false;

  Completer<LoadingState<String>> enqueueCompleter() {
    final c = Completer<LoadingState<String>>();
    _completers.add(c);
    return c;
  }

  @override
  Future<LoadingState<String>> customGetData() {
    customGetDataCalls++;
    if (_completers.isNotEmpty) {
      return _completers.removeAt(0).future;
    }
    return Future.value(const Success('default'));
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<String> response) {
    customHandleResponseCalls++;
    return interceptResponse;
  }

  @override
  bool handleError(String? errMsg) {
    handleErrorCalls++;
    lastErrorMsg = errMsg;
    return interceptError;
  }
}

class _TestListController extends CommonListController<List<int>, int> {
  _TestListController({this.maxItems});

  final int? maxItems;

  final List<Completer<LoadingState<List<int>>>> _completers = [];
  final List<int> requestedPages = [];
  int customGetDataCalls = 0;
  int customHandleResponseCalls = 0;
  int getDataListCalls = 0;
  int handleListResponseCalls = 0;
  int handleErrorCalls = 0;
  String? lastErrorMsg;
  bool interceptResponse = false;
  bool interceptError = false;

  Completer<LoadingState<List<int>>> enqueueCompleter() {
    final c = Completer<LoadingState<List<int>>>();
    _completers.add(c);
    return c;
  }

  @override
  Future<LoadingState<List<int>>> customGetData() {
    customGetDataCalls++;
    requestedPages.add(page);
    if (_completers.isNotEmpty) {
      return _completers.removeAt(0).future;
    }
    return Future.value(const Success(<int>[]));
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<List<int>> response) {
    customHandleResponseCalls++;
    return interceptResponse;
  }

  @override
  List<int>? getDataList(List<int> response) {
    getDataListCalls++;
    return super.getDataList(response);
  }

  @override
  void handleListResponse(List<int> dataList) {
    handleListResponseCalls++;
  }

  @override
  void checkIsEnd(int length) {
    if (maxItems != null && length >= maxItems!) {
      isEnd = true;
    }
  }

  @override
  bool handleError(String? errMsg) {
    handleErrorCalls++;
    lastErrorMsg = errMsg;
    return interceptError;
  }
}

void main() {
  tearDown(Get.reset);

  group('CommonDataController lifecycle & queryData', () {
    test(
      'closing controller while customGetData is in flight ignores late Success, skips customHandleResponse, keeps loadingState, and resets isLoading',
      () async {
        final controller = Get.put(_TestDataController());
        final completer = controller.enqueueCompleter();

        final queryFuture = controller.queryData();
        expect(controller.isLoading, isTrue);
        expect(controller.loadingState.value, isA<Loading>());

        // Deleting from Get invokes onDelete -> onClose and sets isClosed = true.
        final deleted = Get.delete<_TestDataController>();
        expect(deleted, isTrue);
        expect(controller.isClosed, isTrue);

        completer.complete(const Success('late_payload'));
        await queryFuture;

        expect(controller.customHandleResponseCalls, 0);
        expect(controller.handleErrorCalls, 0);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.isLoading, isFalse);
      },
    );

    test(
      'closing controller while customGetData is in flight ignores late Error, skips handleError, keeps loadingState, and resets isLoading',
      () async {
        final controller = Get.put(_TestDataController());
        final completer = controller.enqueueCompleter();

        final queryFuture = controller.queryData();
        expect(controller.isLoading, isTrue);

        Get.delete<_TestDataController>();
        expect(controller.isClosed, isTrue);

        completer.complete(const Error('network down', code: -500));
        await queryFuture;

        expect(controller.customHandleResponseCalls, 0);
        expect(controller.handleErrorCalls, 0);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.isLoading, isFalse);
      },
    );

    test(
      'handles success, error, custom hooks, reload, and concurrent queryData deduplication',
      () async {
        final controller = Get.put(_TestDataController());

        // Concurrent call while first request is in flight is ignored.
        final first = controller.enqueueCompleter();
        final f1 = controller.queryData();
        final f2 = controller.queryData();
        expect(controller.customGetDataCalls, 1);

        first.complete(const Success('hello'));
        await Future.wait([f1, f2]);
        expect(controller.isLoading, isFalse);
        expect(controller.loadingState.value, const Success('hello'));
        expect(controller.customHandleResponseCalls, 1);

        // Error on refresh updates loadingState when handleError returns false.
        final errCompleter = controller.enqueueCompleter();
        final errFuture = controller.onRefresh();
        errCompleter.complete(const Error('timeout', code: 504));
        await errFuture;
        expect(controller.handleErrorCalls, 1);
        expect(controller.lastErrorMsg, 'timeout');
        expect(controller.loadingState.value, const Error('timeout', code: 504));

        // onReload resets loadingState to Loading immediately before refetching.
        final reloadCompleter = controller.enqueueCompleter();
        final reloadFuture = controller.onReload();
        expect(controller.loadingState.value, isA<Loading>());
        reloadCompleter.complete(const Success('reloaded'));
        await reloadFuture;
        expect(controller.loadingState.value, const Success('reloaded'));

        // customHandleResponse returning true prevents loadingState mutation.
        controller.interceptResponse = true;
        final customCompleter = controller.enqueueCompleter();
        final customFuture = controller.onRefresh();
        customCompleter.complete(const Success('ignored_by_default_handler'));
        await customFuture;
        expect(controller.loadingState.value, const Success('reloaded'));

        // handleError returning true prevents loadingState mutation.
        controller.interceptError = true;
        final handledErr = controller.enqueueCompleter();
        final handledErrFuture = controller.onRefresh();
        handledErr.complete(const Error('handled'));
        await handledErrFuture;
        expect(controller.loadingState.value, const Success('reloaded'));
      },
    );
  });

  group('CommonListController lifecycle & pagination', () {
    test(
      'closing controller while customGetData is in flight ignores late Success, skips hooks/getDataList, keeps loadingState & page, and resets isLoading',
      () async {
        final controller = Get.put(_TestListController());
        final completer = controller.enqueueCompleter();

        final queryFuture = controller.queryData();
        expect(controller.isLoading, isTrue);
        expect(controller.page, 1);

        Get.delete<_TestListController>();
        expect(controller.isClosed, isTrue);

        completer.complete(const Success(<int>[1, 2, 3]));
        await queryFuture;

        expect(controller.customHandleResponseCalls, 0);
        expect(controller.getDataListCalls, 0);
        expect(controller.handleListResponseCalls, 0);
        expect(controller.handleErrorCalls, 0);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.page, 1);
        expect(controller.isLoading, isFalse);
      },
    );

    test(
      'closing controller while customGetData is in flight ignores late Error, skips handleError, keeps loadingState, and resets isLoading',
      () async {
        final controller = Get.put(_TestListController());
        final completer = controller.enqueueCompleter();

        final queryFuture = controller.queryData();
        Get.delete<_TestListController>();
        expect(controller.isClosed, isTrue);

        completer.complete(const Error('aborted'));
        await queryFuture;

        expect(controller.handleErrorCalls, 0);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.isLoading, isFalse);
      },
    );

    test(
      'refresh, loadMore append, empty-page isEnd guard, and onRefresh reset work accurately',
      () async {
        final controller = Get.put(_TestListController());

        // Page 1 refresh.
        final p1 = controller.enqueueCompleter();
        final f1 = controller.onRefresh();
        p1.complete(Success(List<int>.of(const [10, 20])));
        await f1;

        expect(controller.page, 2);
        expect(controller.isEnd, isFalse);
        expect(controller.isLoading, isFalse);
        expect(controller.loadingState.value.data, <int>[10, 20]);

        // Page 2 loadMore appends to existing list and increments page.
        final p2 = controller.enqueueCompleter();
        final f2 = controller.onLoadMore();
        p2.complete(Success(List<int>.of(const [30, 40])));
        await f2;

        expect(controller.page, 3);
        expect(controller.isEnd, isFalse);
        expect(controller.loadingState.value.data, <int>[10, 20, 30, 40]);

        // Page 3 returns empty -> marks isEnd = true and preserves existing data.
        final p3 = controller.enqueueCompleter();
        final f3 = controller.onLoadMore();
        p3.complete(const Success(<int>[]));
        await f3;

        expect(controller.isEnd, isTrue);
        expect(controller.page, 3);
        expect(controller.loadingState.value.data, <int>[10, 20, 30, 40]);

        // Further onLoadMore calls are ignored while isEnd == true.
        final callsBefore = controller.customGetDataCalls;
        await controller.onLoadMore();
        expect(controller.customGetDataCalls, callsBefore);

        // onRefresh resets page = 1 and isEnd = false and fetches fresh data.
        final refresh = controller.enqueueCompleter();
        final fRefresh = controller.onRefresh();
        refresh.complete(Success(List<int>.of(const [99])));
        await fRefresh;

        expect(controller.requestedPages, <int>[1, 2, 3, 1]);
        expect(controller.page, 2);
        expect(controller.isEnd, isFalse);
        expect(controller.loadingState.value.data, <int>[99]);
      },
    );

    test(
      'deduplicates concurrent onLoadMore calls while isLoading is true',
      () async {
        final controller = Get.put(_TestListController());

        final p1 = controller.enqueueCompleter();
        final f1 = controller.onRefresh();
        p1.complete(Success(List<int>.of(const [1, 2])));
        await f1;
        expect(controller.page, 2);

        final p2 = controller.enqueueCompleter();
        final loadA = controller.onLoadMore();
        final loadB = controller.onLoadMore();
        final loadC = controller.onLoadMore();
        expect(controller.isLoading, isTrue);
        expect(controller.customGetDataCalls, 2);

        p2.complete(Success(List<int>.of(const [3, 4])));
        await Future.wait([loadA, loadB, loadC]);

        expect(controller.isLoading, isFalse);
        expect(controller.page, 3);
        expect(controller.loadingState.value.data, <int>[1, 2, 3, 4]);
      },
    );

    test(
      'checkIsEnd halts pagination at maxItems and loadMore errors preserve existing data',
      () async {
        final controller = Get.put(_TestListController(maxItems: 4));

        final p1 = controller.enqueueCompleter();
        final f1 = controller.onRefresh();
        p1.complete(Success(List<int>.of(const [1, 2])));
        await f1;
        expect(controller.isEnd, isFalse);

        // Error during loadMore must not wipe out existing Success state or advance page.
        final errC = controller.enqueueCompleter();
        final errF = controller.onLoadMore();
        errC.complete(const Error('transient'));
        await errF;

        expect(controller.page, 2);
        expect(controller.isLoading, isFalse);
        expect(controller.loadingState.value.data, <int>[1, 2]);
        expect(controller.handleErrorCalls, 0);

        // Next loadMore reaches maxItems (4) -> checkIsEnd sets isEnd = true.
        final p2 = controller.enqueueCompleter();
        final f2 = controller.onLoadMore();
        p2.complete(Success(List<int>.of(const [3, 4])));
        await f2;

        expect(controller.isEnd, isTrue);
        expect(controller.loadingState.value.data, <int>[1, 2, 3, 4]);

        final callsBefore = controller.customGetDataCalls;
        await controller.onLoadMore();
        expect(controller.customGetDataCalls, callsBefore);
      },
    );
  });
}
