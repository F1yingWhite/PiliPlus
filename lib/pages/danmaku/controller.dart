import 'dart:collection';
import 'dart:io' show File;
import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:path/path.dart' as path;

List<DanmakuElem> _parseFileDanmaku(Uint8List bytes) {
  return DmSegMobileReply.fromBuffer(bytes).elems;
}

class PlDanmakuController {
  PlDanmakuController(
    this._cid,
    this._plPlayerController,
    this._isFileSource,
  ) : _mergeDanmaku = _plPlayerController.mergeDanmaku;

  final bool _mergeDanmaku;
  final bool _isFileSource;
  late final _isLogin = Accounts.main.isLogin;
  final PlPlayerController _plPlayerController;

  static final int _maxCachedSegments = PlatformUtils.isMobile ? 3 : 4;

  late int _cid;
  int _gen = 0;
  int _lastTouchedSegment = -1;
  bool _disposed = false;
  late final Set<int> _requestedSeg = HashSet();
  late final Map<int, List<DanmakuElem>> _dmSegMap = HashMap();
  late final LinkedHashMap<int, List<int>> _segBuckets = LinkedHashMap();

  void dispose() {
    _disposed = true;
    _gen++;
    _lastTouchedSegment = -1;
    _dmSegMap.clear();
    _requestedSeg.clear();
    _segBuckets.clear();
  }

  void reset(int cid) {
    _cid = cid;
    _gen++;
    _lastTouchedSegment = -1;
    _fileDmLoaded = false;
    _dmSegMap.clear();
    _requestedSeg.clear();
    _segBuckets.clear();
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_isFileSource || _disposed) {
      return;
    }
    if (_requestedSeg.contains(segmentIndex)) {
      return;
    }
    final gen = _gen;
    final cid = _cid;
    _requestedSeg.add(segmentIndex);
    final res = await DmGrpc.dmSegMobile(
      cid: cid,
      segmentIndex: segmentIndex + 1,
    );

    if (_disposed || gen != _gen) {
      return;
    }
    if (res case Success(:final response)) {
      if (response.state == 1) {
        _plPlayerController.dmState.add(cid);
      }
      handleDanmaku(response.elems, segmentIndex: segmentIndex);
    } else {
      _requestedSeg.remove(segmentIndex);
    }
  }

  void _touchSegment(int segmentIndex) {
    if (segmentIndex == _lastTouchedSegment) return;
    final buckets = _segBuckets.remove(segmentIndex);
    if (buckets != null) {
      _segBuckets[segmentIndex] = buckets;
      _lastTouchedSegment = segmentIndex;
    }
  }

  void _evictOldSegmentsIfNeeded() {
    while (_segBuckets.length > _maxCachedSegments) {
      final oldestSeg = _segBuckets.keys.first;
      final buckets = _segBuckets.remove(oldestSeg);
      _requestedSeg.remove(oldestSeg);
      if (oldestSeg == _lastTouchedSegment) {
        _lastTouchedSegment = -1;
      }
      if (buckets != null) {
        for (final pos in buckets) {
          _dmSegMap.remove(pos);
        }
      }
    }
  }

  void handleDanmaku(List<DanmakuElem> elems, {int? segmentIndex}) {
    if (elems.isEmpty) return;
    final uniques = _mergeDanmaku ? HashMap<String, DanmakuElem>() : null;
    final List<int>? addedBuckets = segmentIndex != null ? <int>[] : null;

    final filters = _plPlayerController.filters;
    final shouldFilter = filters.count != 0;
    for (final element in elems) {
      if (_isLogin) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }

      if (!element.isSelf) {
        if (shouldFilter && filters.remove(element)) {
          continue;
        }

        if (uniques != null) {
          final elem = uniques[element.content];
          if (elem == null) {
            uniques[element.content] = element..count = 1;
          } else {
            elem.count++;
            continue;
          }
        }
      }

      final int pos = element.progress ~/ 100; //每0.1秒存储一次
      final list = _dmSegMap[pos];
      if (list == null) {
        _dmSegMap[pos] = [element];
        addedBuckets?.add(pos);
      } else {
        list.add(element);
      }
    }
    if (segmentIndex != null) {
      _segBuckets.remove(segmentIndex);
      _segBuckets[segmentIndex] = addedBuckets!;
      _lastTouchedSegment = segmentIndex;
      _evictOldSegmentsIfNeeded();
    }
  }

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    if (_isFileSource) {
      initFileDmIfNeeded();
    } else {
      final int segmentIndex = DmUtils.calcSegment(progress);
      if (!_requestedSeg.contains(segmentIndex)) {
        queryDanmaku(segmentIndex);
        return null;
      }
      _touchSegment(segmentIndex);
    }
    return _dmSegMap[progress ~/ 100];
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded || _disposed) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    final gen = _gen;
    try {
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      // ignore: avoid_slow_async_io
      if (!await file.exists()) return;
      if (_disposed || gen != _gen) return;
      final bytes = await file.readAsBytes();
      if (_disposed || gen != _gen || bytes.isEmpty) return;
      final elem = await compute(_parseFileDanmaku, bytes);
      if (_disposed || gen != _gen) return;
      handleDanmaku(elem);
    } catch (e, s) {
      Utils.reportError(e, s);
    }
  }
}
