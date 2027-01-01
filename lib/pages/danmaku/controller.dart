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
    this._isFileSource, {
    this.entryDirPath,
  }) : _mergeDanmaku = _plPlayerController.mergeDanmaku;

  final bool _mergeDanmaku;
  final bool _isFileSource;
  String? entryDirPath;
  late final _isLogin = Accounts.main.isLogin;
  final PlPlayerController _plPlayerController;

  static final int _maxCachedSegments = PlatformUtils.isMobile ? 3 : 4;
  static const Duration _retryBackoff = Duration(seconds: 15);

  late int _cid;
  int _gen = 0;
  int _lastTouchedSegment = -1;
  bool _disposed = false;
  late final Set<int> _requestedSeg = HashSet();
  final Map<int, DateTime> _retryAfter = {};
  late final LinkedHashMap<int, Map<int, List<DanmakuElem>>> _segMap =
      LinkedHashMap();
  late final Map<int, List<DanmakuElem>> _fileDmMap = HashMap();

  void dispose() {
    _disposed = true;
    _gen++;
    _lastTouchedSegment = -1;
    _segMap.clear();
    _fileDmMap.clear();
    _requestedSeg.clear();
    _retryAfter.clear();
  }

  void reset(int cid, {String? entryDirPath}) {
    _cid = cid;
    this.entryDirPath = entryDirPath;
    _gen++;
    _lastTouchedSegment = -1;
    _fileDmLoaded = false;
    _segMap.clear();
    _fileDmMap.clear();
    _requestedSeg.clear();
    _retryAfter.clear();
  }

  bool isSegmentLoaded(int progress) {
    if (_isFileSource) return true;
    return _segMap.containsKey(DmUtils.calcSegment(progress));
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_isFileSource || _disposed) {
      return;
    }
    if (_requestedSeg.contains(segmentIndex)) {
      return;
    }
    final retryAfter = _retryAfter[segmentIndex];
    if (retryAfter != null) {
      if (DateTime.now().isBefore(retryAfter)) {
        return;
      }
      _retryAfter.remove(segmentIndex);
    }
    final gen = _gen;
    final cid = _cid;
    _requestedSeg.add(segmentIndex);
    final LoadingState<DmSegMobileReply> res;
    try {
      res = await DmGrpc.dmSegMobile(
        cid: cid,
        segmentIndex: segmentIndex + 1,
      );
    } catch (_) {
      if (!_disposed && gen == _gen) {
        _requestedSeg.remove(segmentIndex);
        _retryAfter[segmentIndex] = DateTime.now().add(_retryBackoff);
      }
      return;
    }

    if (_disposed || gen != _gen) {
      return;
    }
    if (res case Success(:final response)) {
      _retryAfter.remove(segmentIndex);
      if (response.state == 1) {
        _plPlayerController.dmState.add(cid);
      }
      handleDanmaku(response.elems, segmentIndex: segmentIndex);
    } else {
      _requestedSeg.remove(segmentIndex);
      _retryAfter[segmentIndex] = DateTime.now().add(_retryBackoff);
    }
  }

  void _touchSegment(int segmentIndex, Map<int, List<DanmakuElem>> segData) {
    if (segmentIndex == _lastTouchedSegment) return;
    _segMap.remove(segmentIndex);
    _segMap[segmentIndex] = segData;
    _lastTouchedSegment = segmentIndex;
  }

  void _evictOldSegmentsIfNeeded() {
    while (_segMap.length > _maxCachedSegments) {
      final oldestSeg = _segMap.keys.first;
      _segMap.remove(oldestSeg);
      _requestedSeg.remove(oldestSeg);
      if (oldestSeg == _lastTouchedSegment) {
        _lastTouchedSegment = -1;
      }
    }
  }

  void handleDanmaku(List<DanmakuElem> elems, {int? segmentIndex}) {
    if (elems.isEmpty) {
      if (segmentIndex != null) {
        _segMap.remove(segmentIndex);
        _segMap[segmentIndex] = const <int, List<DanmakuElem>>{};
        _lastTouchedSegment = segmentIndex;
        _evictOldSegmentsIfNeeded();
      }
      return;
    }
    final uniques = _mergeDanmaku ? HashMap<String, DanmakuElem>() : null;
    final Map<int, List<DanmakuElem>> targetMap =
        segmentIndex != null ? HashMap<int, List<DanmakuElem>>() : _fileDmMap;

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
      final list = targetMap[pos];
      if (list == null) {
        targetMap[pos] = [element];
      } else {
        list.add(element);
      }
    }
    if (segmentIndex != null) {
      _segMap.remove(segmentIndex);
      _segMap[segmentIndex] = targetMap;
      _lastTouchedSegment = segmentIndex;
      _evictOldSegmentsIfNeeded();
    }
  }

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    if (_isFileSource) {
      initFileDmIfNeeded();
      return _fileDmMap[progress ~/ 100];
    }
    final int segmentIndex = DmUtils.calcSegment(progress);
    final segData = _segMap[segmentIndex];
    if (segData == null) {
      if (!_requestedSeg.contains(segmentIndex)) {
        final retryAfter = _retryAfter[segmentIndex];
        if (retryAfter == null || !DateTime.now().isBefore(retryAfter)) {
          queryDanmaku(segmentIndex);
        }
      }
      return null;
    }
    _touchSegment(segmentIndex, segData);
    if (progress >= 0 &&
        progress % DmUtils.segLength >= DmUtils.segLength - 15000) {
      final nextSeg = segmentIndex + 1;
      if (!_segMap.containsKey(nextSeg) && !_requestedSeg.contains(nextSeg)) {
        final retryAfter = _retryAfter[nextSeg];
        if (retryAfter == null || !DateTime.now().isBefore(retryAfter)) {
          queryDanmaku(nextSeg);
        }
      }
    }
    return segData[progress ~/ 100];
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
      String? dir = entryDirPath;
      if (dir == null || dir.isEmpty) {
        final dataSource = _plPlayerController.dataSource;
        if (dataSource is FileSource) {
          dir = dataSource.dir;
        }
      }
      if (dir == null || dir.isEmpty) return;
      final file = File(
        path.join(
          dir,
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
