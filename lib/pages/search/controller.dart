import 'dart:async';

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/search/suggest.dart';
import 'package:PiliPlus/models_new/search/search_rcmd/data.dart';
import 'package:PiliPlus/models_new/search/search_trending/data.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stream_transform/stream_transform.dart';

mixin DebounceStreamMixin<T> {
  final Duration duration = const Duration(milliseconds: 200);
  StreamController<T>? ctr;
  StreamSubscription<T>? _sub;
  void onValueChanged(T value);

  void subInit() {
    _sub = (ctr = StreamController<T>()).stream
        .debounce(duration, trailing: true)
        .listen(onValueChanged);
  }

  void subDispose() {
    _sub?.cancel();
    ctr?.close();
    _sub = null;
    ctr = null;
  }
}

abstract class DebounceStreamState<T extends StatefulWidget, S> extends State<T>
    with DebounceStreamMixin<S> {
  @override
  void dispose() {
    subDispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    subInit();
  }
}

class BaseSearchController extends GetxController {
  final historyList = List<String>.from(
    GStorage.historyWord.get('cacheList') ?? const <String>[],
  ).obs;

  bool _isHistoryHydrated = GStorage.isHistoryWordReady;
  bool _historyClearedBeforeHydrate = false;
  bool _historyDirtyBeforeHydrate = false;
  final Set<String> _removedBeforeHydrate = <String>{};

  late final Rx<LoadingState<SearchTrendingData>> trendingState;

  final recordSearchHistory = Pref.recordSearchHistory.obs;
  final searchSuggestion = Pref.searchSuggestion;
  final enableTrending = Pref.enableTrending;
  final enableSearchRcmd = Pref.enableSearchRcmd;

  @override
  void onInit() {
    super.onInit();

    if (!_isHistoryHydrated) {
      unawaited(_hydrateHistoryList());
    }

    if (enableTrending) {
      trendingState = LoadingState<SearchTrendingData>.loading().obs;
      queryTrendingList();
    }
  }

  Future<void> _hydrateHistoryList() async {
    final box = await GStorage.ensureHistoryWordBox();
    if (box == null || !box.isOpen) return;
    _isHistoryHydrated = true;

    final merged = <String>[];
    final seen = <String>{};
    for (final item in historyList) {
      if (seen.add(item)) {
        merged.add(item);
      }
    }

    if (!_historyClearedBeforeHydrate) {
      final raw = box.get('cacheList');
      if (raw is Iterable) {
        for (final entry in raw) {
          if (entry is String &&
              !_removedBeforeHydrate.contains(entry) &&
              seen.add(entry)) {
            merged.add(entry);
          }
        }
      }
    }

    final dirty = _historyDirtyBeforeHydrate;
    final cleared = _historyClearedBeforeHydrate;
    _historyDirtyBeforeHydrate = false;
    _historyClearedBeforeHydrate = false;
    _removedBeforeHydrate.clear();

    if (!isClosed) {
      historyList.assignAll(merged);
    }

    if (dirty) {
      if (merged.isEmpty && cleared) {
        await box.delete('cacheList');
      } else {
        await box.put('cacheList', merged);
      }
    }
  }

  void addHistory(String text) {
    final index = historyList.indexOf(text);
    if (index == 0) return;
    if (index != -1) historyList.removeAt(index);
    historyList.insert(0, text);
    if (_isHistoryHydrated) {
      GStorage.historyWord.put('cacheList', List<String>.of(historyList));
    } else {
      _removedBeforeHydrate.remove(text);
      _historyDirtyBeforeHydrate = true;
    }
  }

  void removeHistory(String word) {
    historyList.remove(word);
    if (_isHistoryHydrated) {
      GStorage.historyWord.put('cacheList', List<String>.of(historyList));
    } else {
      _removedBeforeHydrate.add(word);
      _historyDirtyBeforeHydrate = true;
    }
  }

  void clearHistory() {
    historyList.clear();
    if (_isHistoryHydrated) {
      GStorage.historyWord.delete('cacheList');
    } else {
      _historyClearedBeforeHydrate = true;
      _historyDirtyBeforeHydrate = true;
      _removedBeforeHydrate.clear();
    }
  }

  void replaceHistory(List<String> list) {
    historyList.assignAll(list);
    if (_isHistoryHydrated) {
      if (historyList.isEmpty) {
        GStorage.historyWord.delete('cacheList');
      } else {
        GStorage.historyWord.put('cacheList', List<String>.of(historyList));
      }
    } else {
      _historyClearedBeforeHydrate = true;
      _historyDirtyBeforeHydrate = true;
      _removedBeforeHydrate.clear();
    }
  }

  // 获取热搜关键词
  Future<void> queryTrendingList() async {
    final res = await SearchHttp.searchTrending(limit: 10);
    if (isClosed) return;
    trendingState.value = res;
  }
}

class SSearchController extends GetxController
    with DebounceStreamMixin<String> {
  SSearchController(this.tag);
  final String tag;

  final searchFocusNode = FocusNode();
  final controller = TextEditingController();
  final _baseCtr = Get.putOrFind(BaseSearchController.new);

  String? hintText;

  int initIndex = 0;

  // uid
  final RxBool showUidBtn = false.obs;

  // history
  RxBool get recordSearchHistory => _baseCtr.recordSearchHistory;
  RxList<String> get historyList => _baseCtr.historyList;

  // suggestion
  bool get searchSuggestion => _baseCtr.searchSuggestion;
  late final RxList<SearchSuggestItem> searchSuggestList;
  int _suggestGen = 0;

  // trending
  bool get enableTrending => _baseCtr.enableTrending;
  Rx<LoadingState<SearchTrendingData>> get trendingState =>
      _baseCtr.trendingState;

  // rcmd
  bool get enableSearchRcmd => _baseCtr.enableSearchRcmd;
  late final Rx<LoadingState<SearchRcmdData>> recommendData;

  Future<void> Function() get queryTrendingList => _baseCtr.queryTrendingList;

  @override
  void onInit() {
    super.onInit();
    final params = Get.parameters;
    hintText = params['hintText'];
    final text = params['text'];
    if (text != null) {
      controller.text = text;
      validateUid();
    }

    if (searchSuggestion) {
      subInit();
      searchSuggestList = <SearchSuggestItem>[].obs;
      if (text != null) onValueChanged(text);
    }

    if (enableSearchRcmd) {
      recommendData = LoadingState<SearchRcmdData>.loading().obs;
      queryRecommendList();
    }
  }

  void validateUid() {
    showUidBtn.value = IdUtils.digitOnlyRegExp.hasMatch(controller.text);
  }

  void onChange(String value) {
    validateUid();
    if (searchSuggestion) {
      if (value.isEmpty) {
        _suggestGen++;
        searchSuggestList.clear();
      } else {
        ctr!.add(value);
      }
    }
  }

  void onClear() {
    if (controller.value.text != '') {
      controller.clear();
      if (searchSuggestion) {
        _suggestGen++;
        searchSuggestList.clear();
      }
      searchFocusNode.requestFocus();
      showUidBtn.value = false;
    } else {
      Get.back();
    }
  }

  bool _isSubmitting = false;

  // 搜索
  Future<void> submit() async {
    if (_isSubmitting) return;
    if (controller.text.isEmpty) {
      if (hintText.isNullOrEmpty) return;
      controller.text = hintText!;
      validateUid();
    }

    final text = controller.text;
    _isSubmitting = true;
    try {
      if (await PiliScheme.routePushFromUrl(text, selfHandle: true)) {
        return;
      }
      if (isClosed) return;

      if (recordSearchHistory.value) {
        _baseCtr.addHistory(text);
      }

      searchFocusNode.unfocus();
      Get.toNamed(
        '/searchResult',
        parameters: {'tag': tag, 'keyword': text},
        arguments: {'initIndex': initIndex, 'fromSearch': true},
      )?.then((val) {
        if (isClosed) return;
        searchFocusNode.requestFocus();
        if (searchSuggestion && val is bool && val) {
          onValueChanged(text);
        }
      });
    } finally {
      _isSubmitting = false;
    }
  }

  Future<void> queryRecommendList() async {
    final res = await SearchHttp.searchRecommend();
    if (isClosed) return;
    recommendData.value = res;
  }

  void onClickKeyword(String keyword, {bool clearSuggest = true}) {
    if (_isSubmitting) return;
    controller.text = keyword;
    validateUid();

    if (searchSuggestion && clearSuggest) {
      _suggestGen++;
      searchSuggestList.clear();
    }
    submit();
  }

  @override
  Future<void> onValueChanged(String value) async {
    final gen = ++_suggestGen;
    if (value.isEmpty) {
      searchSuggestList.clear();
      return;
    }
    final res = await SearchHttp.searchSuggest(term: value);
    if (isClosed || gen != _suggestGen || value != controller.text) return;
    if (res case Success(:final response)) {
      searchSuggestList.value = response.tag ?? const [];
    }
  }

  void replaceHistory(List<String> list) {
    _baseCtr.replaceHistory(list);
  }

  void onLongSelect(String word) {
    _baseCtr.removeHistory(word);
  }

  void onClearHistory() {
    final context = Get.context;
    if (context == null) return;
    showConfirmDialog(
      context: context,
      title: const Text('确定清空搜索历史？'),
      onConfirm: _baseCtr.clearHistory,
    );
  }

  @override
  void onClose() {
    subDispose();
    searchFocusNode.dispose();
    controller.dispose();
    super.onClose();
  }
}
