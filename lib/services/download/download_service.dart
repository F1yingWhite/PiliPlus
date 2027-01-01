import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:math' as math;

import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/download.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart'
    show kDebugMode, debugPrint, VoidCallback;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

// ref https://github.com/10miaomiao/bilimiao2/blob/master/bilimiao-download/src/main/java/cn/a10miaomiao/bilimiao/download/DownloadService.kt

class DownloadService extends GetxService {
  static const _entryFile = 'entry.json';
  static const _indexFile = 'index.json';
  static const _maxDanmakuConcurrency = 4;

  final _downloadLock = Lock();
  final _entryJsonLock = Lock();
  final _indexJsonLock = Lock();
  final Set<int> _pendingCreateCids = <int>{};

  final flagNotifier = SetNotifier();
  final waitDownloadQueue = RxList<BiliDownloadEntryInfo>();
  final downloadList = <BiliDownloadEntryInfo>[];

  int? _curCid;
  int? get curCid => _curCid;
  final curDownload = Rxn<BiliDownloadEntryInfo>();
  void _updateCurStatus(DownloadStatus status) {
    if (curDownload.value != null) {
      curDownload
        ..value!.status = status
        ..refresh();
    }
  }

  DownloadManager? _downloadManager;
  DownloadManager? _audioDownloadManager;

  bool _initialized = false;
  Future<void>? _initFuture;
  int _initGen = 0;

  Future<void> get waitForInitialization {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _startReadDownloadList();
  }

  var cachePlayInfo = Pref.cachePlayInfo;
  void toggleCachePlayInfo() {
    cachePlayInfo = !cachePlayInfo;
    GStorage.setting.put(SettingBoxKey.cachePlayInfo, cachePlayInfo);
  }

  @override
  void onInit() {
    super.onInit();
    unawaited(GStorage.ensureWatchProgressBox());
    initDownloadList();
  }

  void initDownloadList() {
    _initialized = false;
    _initFuture = _startReadDownloadList();
  }

  Future<void> _startReadDownloadList() {
    final gen = ++_initGen;
    return _readDownloadList(gen);
  }

  Future<void> _readDownloadList(int gen) async {
    await cancelDownload(
      isDelete: false,
      downloadNext: false,
      clearCurrent: true,
    );
    if (gen != _initGen) {
      return;
    }
    final completed = <BiliDownloadEntryInfo>[];
    final pending = <BiliDownloadEntryInfo>[];
    var readSucceeded = false;
    try {
      final downloadDir = Directory(await _getDownloadPath());
      await for (final dir in downloadDir.list()) {
        if (gen != _initGen) {
          return;
        }
        if (dir is Directory) {
          try {
            await _readDownloadDirectory(dir, completed, pending);
          } catch (e, s) {
            if (kDebugMode) {
              debugPrint(
                '_readDownloadDirectory error (${dir.path}): $e\n$s',
              );
            }
          }
        }
      }
      readSucceeded = true;
    } catch (e, s) {
      if (kDebugMode) {
        debugPrint('_readDownloadList error: $e\n$s');
      }
    } finally {
      if (gen == _initGen) {
        if (completed.isNotEmpty || pending.isNotEmpty || readSucceeded) {
          completed.sort(
            (a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp),
          );
          downloadList
            ..clear()
            ..addAll(completed);
          waitDownloadQueue.assignAll(pending);
        }
        _initialized = readSucceeded;
        if (!readSucceeded) {
          _initFuture = null;
        }
        flagNotifier.refresh();
      }
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _readDownloadDirectory(
    Directory pageDir,
    List<BiliDownloadEntryInfo> completed,
    List<BiliDownloadEntryInfo> pending,
  ) async {
    // ignore: avoid_slow_async_io
    if (!await pageDir.exists()) {
      return;
    }

    await for (final entryDir in pageDir.list()) {
      if (entryDir is Directory) {
        final entryDirPath = entryDir.path;
        final entryFile = File(path.join(entryDirPath, _entryFile));
        // ignore: avoid_slow_async_io
        if (await entryFile.exists()) {
          try {
            final entryJson = await entryFile.readAsString();
            final entry =
                BiliDownloadEntryInfo.fromJson(
                    jsonDecode(entryJson),
                    entryDirPath,
                  )
                  ..pageDirPath = pageDir.path
                  ..entryDirPath = entryDirPath;
            if (entry.isCompleted) {
              completed.add(entry);
            } else {
              pending.add(entry..status = DownloadStatus.wait);
            }
          } catch (e, s) {
            if (kDebugMode) {
              debugPrint('read entry.json error ($entryDirPath): $e\n$s');
            }
          }
        }
      }
    }
  }

  void downloadVideo({
    required Part page,
    VideoDetailData? videoDetail,
    ugc.EpisodeItem? videoArc,
    required VideoQuality videoQuality,
    required AudioQuality audioQuality,
    SeasonInfo? seasonInfo,
    required bool audioOnly,
  }) {
    final cid = page.cid;
    final aid = videoDetail?.aid ?? videoArc?.aid;
    if (cid == null || aid == null) {
      SmartDialog.showToast('视频信息不完整，无法缓存');
      return;
    }
    if (_pendingCreateCids.contains(cid) ||
        downloadList.indexWhere((e) => e.cid == cid) != -1 ||
        waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final title = videoDetail?.title ?? videoArc?.title ?? '';
    final cover = (videoDetail?.pic ?? videoArc?.cover ?? '').http2https;
    final bvid = videoDetail?.bvid ?? videoArc?.bvid ?? '';
    final pageData = PageInfo(
      cid: cid,
      page: page.page ?? 1,
      from: page.from,
      part: page.part,
      vid: page.vid,
      hasAlias: false,
      tid: 0,
      width: 0,
      height: 0,
      rotate: 0,
      downloadTitle: '视频已缓存完成',
      downloadSubtitle: title,
    );
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      audioOnly: audioOnly,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: title,
      typeTag: videoQuality.code.toString(),
      cover: cover,
      preferedVideoQuality: videoQuality.code,
      preferedAudioQuality: audioQuality.code,
      qualityPithyDescription: videoQuality.desc,
      audioQualityPithyDescription: audioQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli: (page.duration ?? 0) * 1000,
      danmakuCount:
          videoDetail?.stat?.danmaku ?? videoArc?.arc?.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      avid: aid,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: bvid,
      ownerId: videoDetail?.owner?.mid ?? videoArc?.arc?.author?.mid,
      ownerName: videoDetail?.owner?.name ?? videoArc?.arc?.author?.name,
      pageData: pageData,
      seasonInfo: seasonInfo,
    );
    unawaited(_createDownload(entry));
  }

  void downloadBangumi({
    required int index,
    required PgcInfoModel pgcItem,
    required pgc.EpisodeItem episode,
    required VideoQuality quality,
    required AudioQuality audioQuality,
    required bool audioOnly,
  }) {
    final cid = episode.cid;
    final aid = episode.aid;
    final episodeId = episode.id;
    final seasonId = pgcItem.seasonId;
    if (cid == null || aid == null || episodeId == null || seasonId == null) {
      SmartDialog.showToast('番剧信息不完整，无法缓存');
      return;
    }
    if (_pendingCreateCids.contains(cid) ||
        downloadList.indexWhere((e) => e.cid == cid) != -1 ||
        waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final cover = (episode.cover ?? '').http2https;
    final bvid = episode.bvid ?? IdUtils.av2bv(aid);
    final source = SourceInfo(
      avId: aid,
      cid: cid,
    );
    final ep = EpInfo(
      avId: source.avId,
      page: index,
      danmaku: source.cid,
      cover: cover,
      episodeId: episodeId,
      index: episode.title ?? '',
      indexTitle: episode.longTitle ?? '',
      showTitle: episode.showTitle,
      from: episode.from ?? 'bangumi',
      seasonType: pgcItem.type ?? (episode.from == 'pugv' ? -1 : 0),
      width: 0,
      height: 0,
      rotate: 0,
      link: episode.link ?? '',
      bvid: bvid,
      sortIndex: index,
    );
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      audioOnly: audioOnly,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: pgcItem.seasonTitle ?? pgcItem.title ?? '',
      typeTag: quality.code.toString(),
      cover: cover,
      preferedVideoQuality: quality.code,
      preferedAudioQuality: audioQuality.code,
      qualityPithyDescription: quality.desc,
      audioQualityPithyDescription: audioQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli:
          (episode.duration ?? 0) *
          (episode.from == 'pugv' ? 1000 : 1), // pgc millisec,, pugv sec
      danmakuCount: pgcItem.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      spid: 0,
      seasonId: seasonId.toString(),
      bvid: bvid,
      avid: source.avId,
      ep: ep,
      source: source,
      ownerId: pgcItem.upInfo?.mid,
      ownerName: pgcItem.upInfo?.uname,
      pageData: null,
    );
    unawaited(_createDownload(entry));
  }

  Future<void> _createDownload(BiliDownloadEntryInfo entry) async {
    final cid = entry.cid;
    if (!_pendingCreateCids.add(cid)) {
      return;
    }
    try {
      await waitForInitialization;
      final initGen = _initGen;
      if (downloadList.indexWhere((e) => e.cid == cid) != -1 ||
          waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
        return;
      }
      final entryDir = await _getDownloadEntryDir(entry);
      if (initGen != _initGen) {
        return;
      }
      final entryDirPath = entryDir.path;
      entry
        ..pageDirPath = entryDir.parent.path
        ..entryDirPath = entryDirPath
        ..status = DownloadStatus.wait;
      await _updateBiliDownloadEntryJson(entry);
      if (initGen != _initGen) {
        return;
      }
      waitDownloadQueue.add(entry);
      if (curDownload.value?.status.isDownloading != true) {
        unawaited(queueDownload(entry).catchError((_) {}));
      }
    } catch (e, s) {
      SmartDialog.showToast('${entry.title} 创建缓存任务失败');
      if (kDebugMode) {
        debugPrint('_createDownload error: $e\n\n$s');
      }
    } finally {
      _pendingCreateCids.remove(cid);
    }
  }

  Future<Directory> _getDownloadEntryDir(BiliDownloadEntryInfo entry) async {
    late final String dirName;
    late final String pageDirName;
    if (entry.ep case final ep?) {
      dirName = 's_${entry.seasonId}';
      pageDirName = ep.episodeId.toString();
    } else if (entry.pageData case final page?) {
      dirName = entry.avid.toString();
      pageDirName = 'c_${page.cid}';
    }
    final pageDir = Directory(
      path.join(await _getDownloadPath(), dirName, pageDirName),
    );
    // ignore: avoid_slow_async_io
    if (!await pageDir.exists()) {
      await pageDir.create(recursive: true);
    }
    return pageDir;
  }

  static Future<bool> _atomicWriteBytes(
    File target,
    List<int> bytes, {
    String? entryDirPath,
    bool isUpdate = false,
  }) async {
    final guardDir = isUpdate
        ? (entryDirPath != null ? Directory(entryDirPath) : target.parent)
        : null;
    if (guardDir != null) {
      // ignore: avoid_slow_async_io
      if (!await guardDir.exists()) {
        return false;
      }
    }
    final parent = target.parent;
    // ignore: avoid_slow_async_io
    if (!await parent.exists()) {
      if (guardDir != null) {
        // ignore: avoid_slow_async_io
        if (!await guardDir.exists()) {
          return false;
        }
      }
      await parent.create(recursive: true);
    }
    final tmpFile = File('${target.path}.tmp');
    try {
      await tmpFile.writeAsBytes(bytes, flush: true);
      if (guardDir != null) {
        // ignore: avoid_slow_async_io
        if (!await guardDir.exists()) {
          // ignore: avoid_slow_async_io
          if (await tmpFile.exists()) {
            await tmpFile.tryDel();
          }
          return false;
        }
      }
      await tmpFile.rename(target.path);
      return true;
    } catch (_) {
      // ignore: avoid_slow_async_io
      if (await tmpFile.exists()) {
        await tmpFile.tryDel();
      }
      rethrow;
    }
  }

  static Future<bool> _atomicWriteString(
    File target,
    String content, {
    bool createParent = false,
    String? entryDirPath,
  }) async {
    final guardDir = entryDirPath != null ? Directory(entryDirPath) : null;
    if (guardDir != null) {
      // ignore: avoid_slow_async_io
      if (!await guardDir.exists()) {
        return false;
      }
    }
    final parent = target.parent;
    // ignore: avoid_slow_async_io
    if (!await parent.exists()) {
      if (!createParent) {
        return false;
      }
      if (guardDir != null) {
        // ignore: avoid_slow_async_io
        if (!await guardDir.exists()) {
          return false;
        }
      }
      await parent.create(recursive: true);
    }
    final tmpFile = File('${target.path}.tmp');
    try {
      await tmpFile.writeAsString(content, flush: true);
      if (guardDir != null) {
        // ignore: avoid_slow_async_io
        if (!await guardDir.exists()) {
          // ignore: avoid_slow_async_io
          if (await tmpFile.exists()) {
            await tmpFile.tryDel();
          }
          return false;
        }
      }
      await tmpFile.rename(target.path);
      return true;
    } catch (_) {
      // ignore: avoid_slow_async_io
      if (await tmpFile.exists()) {
        await tmpFile.tryDel();
      }
      rethrow;
    }
  }

  static Future<String> _getDownloadPath() async {
    final dir = Directory(await PathUtils.ensureDownloadPath());
    // ignore: avoid_slow_async_io
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  int _taskGen = 0;
  int? _completingGen;

  Future<void> queueDownload(BiliDownloadEntryInfo entry) {
    final requestGen = ++_taskGen;
    final requestInitGen = _initGen;
    return _downloadLock.synchronized(
      () => _prepareDownload(entry, requestGen, requestInitGen),
    );
  }

  Future<void> _prepareDownload(
    BiliDownloadEntryInfo entry,
    int requestGen,
    int requestInitGen,
  ) async {
    if (requestGen != _taskGen || requestInitGen != _initGen) {
      return;
    }
    await _cancelCurrentDownload(isDelete: false, updateStatus: false);
    if (requestGen != _taskGen || requestInitGen != _initGen) {
      return;
    }
    if (curDownload.value case final curEntry?) {
      if (curEntry.status.isDownloading) {
        curEntry.status = .pause;
      }
    }

    _curCid = entry.cid;
    curDownload.value = entry;
    waitDownloadQueue.refresh();
    await _startDownload(entry, requestGen, requestInitGen);
  }

  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
    int? gen,
    int? initGen,
  }) async {
    final cid = entry.pageData?.cid ?? entry.source?.cid;
    if (cid == null) return false;
    final danmakuFile = File(
      path.join(entry.entryDirPath, PathUtils.danmakuName),
    );
    // ignore: avoid_slow_async_io
    if (isUpdate || !await danmakuFile.exists()) {
      try {
        if (!isUpdate) {
          _updateCurStatus(DownloadStatus.getDanmaku);
        }
        final seg = math.max(
          1,
          (entry.totalTimeMilli / DmUtils.segLength).ceil(),
        );

        final danmaku = (await DmGrpc.dmSegMobile(
          cid: cid,
          segmentIndex: 1,
        )).data;
        if (gen != null && _isTaskSuperseded(gen, entry, initGen)) {
          return false;
        }
        for (var start = 2; start <= seg; start += _maxDanmakuConcurrency) {
          if (gen != null && _isTaskSuperseded(gen, entry, initGen)) {
            return false;
          }
          final end = start + _maxDanmakuConcurrency - 1;
          final responses = await Future.wait([
            for (var index = start; index <= seg && index <= end; index++)
              DmGrpc.dmSegMobile(cid: cid, segmentIndex: index),
          ]);
          if (gen != null && _isTaskSuperseded(gen, entry, initGen)) {
            return false;
          }
          for (final response in responses) {
            danmaku.elems.addAll(response.data.elems);
          }
          responses.clear();
        }
        if (gen != null && _isTaskSuperseded(gen, entry, initGen)) {
          return false;
        }
        return await _atomicWriteBytes(
          danmakuFile,
          danmaku.writeToBuffer(),
          entryDirPath: entry.entryDirPath,
          isUpdate: true,
        );
      } catch (e) {
        if (!isUpdate &&
            (gen == null || !_isTaskSuperseded(gen, entry, initGen))) {
          _updateCurStatus(DownloadStatus.failDanmaku);
        }
        if (kDebugMode) SmartDialog.showToast(e.toString());
        return false;
      }
    }
    return true;
  }

  Future<bool> _downloadCover({
    required BiliDownloadEntryInfo entry,
  }) async {
    final filePath = path.join(entry.entryDirPath, PathUtils.coverName);
    final tmpPath = '$filePath.tmp';
    final tmpFile = File(tmpPath);
    try {
      // ignore: avoid_slow_async_io
      if (await File(filePath).exists()) {
        return true;
      }
      final coverUrl = entry.cover.http2https;
      final file = (await CacheManager.manager.getFileFromCache(
        coverUrl,
      ))?.file;
      if (file != null) {
        await file.copy(tmpPath);
      } else {
        await Request.dio.download(
          coverUrl,
          tmpPath,
          options: Options(
            headers: {'accept-encoding': 'identity'},
          ),
        );
      }
      await tmpFile.rename(filePath);
      return true;
    } catch (_) {
      // ignore: avoid_slow_async_io
      if (await tmpFile.exists()) {
        await tmpFile.tryDel();
      }
      return false;
    }
  }

  Future<bool> updateSegments(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcSegments(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcSegments(BiliDownloadEntryInfo entry) async {
    final res = await SponsorBlock.getSkipSegments(
      bvid: entry.bvid,
      cid: entry.pageData!.cid,
    );
    if (res case Success(:final response)) {
      if (response.isNotEmpty) {
        entry.segments = response;
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePgcSegmentsAndVolume(BiliDownloadEntryInfo entry) async {
    final ep = entry.ep;
    if (ep == null) return false;
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      seasonId: entry.seasonId,
      epid: ep.episodeId,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: switch (ep.from) {
        'pugv' => .pugv,
        _ => .pgc,
      },
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      bool needsUpdate = false;

      final clipInfoList = response.clipInfoList;
      if (clipInfoList != null && clipInfoList.isNotEmpty) {
        entry.segments = clipInfoList;
        needsUpdate = true;
      }

      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        needsUpdate = true;
      }

      if (needsUpdate) {
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePlayInfo(BiliDownloadEntryInfo entry) async {
    try {
      final cid = entry.cid;
      if (cid == 0) return false;
      final bvid = entry.bvid.isNotEmpty ? entry.bvid : null;
      final aid = bvid == null && entry.avid > 0
          ? entry.avid.toString()
          : null;
      if (bvid == null && aid == null) return false;
      final res = await VideoHttp.playInfo(
        aid: aid,
        bvid: bvid,
        cid: cid,
        seasonId: entry.seasonId,
        epId: entry.ep?.episodeId,
      );
      if (res case Success(:final response)) {
        bool needsUpdate = false;

        final viewPoints = response.viewPoints;
        if (viewPoints != null && viewPoints.isNotEmpty) {
          entry.viewPoints = viewPoints;
          needsUpdate = true;
        }

        final subtitles =
            response.subtitle?.subtitles ??
            (!Accounts.main.isLogin
                ? DmGrpc.dmViewToSubtitle(
                    (await DmGrpc.dmView(
                      entry.avid,
                      cid,
                    )).dataOrNull,
                  )
                : null);

        if (subtitles != null && subtitles.isNotEmpty) {
          final results = await Future.wait(
            subtitles.map((sub) => _downloadSubtitle(entry, sub)),
          );
          final verified = <LocalSubtitle>[
            for (var i = 0; i < subtitles.length; i++)
              if (results[i]) subtitles[i].toLocal(entry.entryDirPath),
          ];
          if (verified.isNotEmpty) {
            entry.subtitles = verified;
            needsUpdate = true;
          }
        }

        if (needsUpdate) {
          await _updateBiliDownloadEntryJson(entry);
        }

        return true;
      }
      return false;
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
      return false;
    }
  }

  Future<bool> _downloadSubtitle(
    BiliDownloadEntryInfo entry,
    Subtitle sub,
  ) async {
    try {
      final file = File(sub.toPath(entry.entryDirPath));
      final url = sub.subtitleUrl;
      if (url != null && url.isNotEmpty) {
        final bytes = await SubtitleUtils.getSubtitle(url);
        if (bytes != null && bytes.isNotEmpty) {
          return await _atomicWriteBytes(
            file,
            bytes,
            entryDirPath: entry.entryDirPath,
            isUpdate: true,
          );
        }
      }
      // ignore: avoid_slow_async_io
      return await file.exists() && await file.length() > 0;
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
      return false;
    }
  }

  Future<bool> updateVolume(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcVolume(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcVolume(BiliDownloadEntryInfo entry) async {
    assert(entry.ep == null);
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: .ugc,
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updateSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) {
    if (entry.pageData != null) {
      return updateUgcSeasonInfo(entry, refresh: refresh);
    } else {
      return Future.syncValue(true);
    }
  }

  void refreshIfUpdated(bool isSuccess) {
    if (isSuccess) flagNotifier.refresh();
  }

  Future<bool> updateUgcSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) async {
    assert(entry.ep == null);
    try {
      final bvid = entry.bvid;
      final res = await VideoHttp.videoIntro(bvid: bvid);
      if (res case Success(:final response)) {
        if (response.hasSeason) {
          int indexInSeason = 0;
          for (final section in response.ugcSeason?.sections ?? const []) {
            for (final episode in section.episodes ?? const []) {
              if (episode.bvid == bvid) {
                entry.seasonInfo = response.seasonInfo(indexInSeason);
                await _updateBiliDownloadEntryJson(entry);
                if (refresh) flagNotifier.refresh();
                return true;
              }
              indexInSeason++;
            }
          }
        }
        return true;
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return false;
  }

  bool _isTaskSuperseded(int gen, BiliDownloadEntryInfo entry, [int? initGen]) {
    return gen != _taskGen ||
        (initGen != null && initGen != _initGen) ||
        curDownload.value?.cid != entry.cid ||
        curDownload.value?.status == DownloadStatus.pause;
  }

  Future<void> _startDownload(
    BiliDownloadEntryInfo entry,
    int gen,
    int initGen,
  ) async {
    try {
      if (!entry.audioOnly &&
          !await downloadDanmaku(entry: entry, gen: gen, initGen: initGen)) {
        return;
      }
      if (_isTaskSuperseded(gen, entry, initGen)) {
        return;
      }

      _updateCurStatus(DownloadStatus.getPlayUrl);

      final noSegmentBefore = entry.segments == null;
      final noVolumeBefore = entry.volume == null;

      final qaBefore = entry.preferedVideoQuality;
      final oldTypeTag = entry.typeTag;
      final mediaFileInfo = await DownloadHttp.getVideoUrl(
        entry: entry,
        ep: entry.ep,
        source: entry.source,
        pageData: entry.pageData,
      );
      if (_isTaskSuperseded(gen, entry, initGen)) {
        return;
      }
      if (qaBefore != entry.preferedVideoQuality) waitDownloadQueue.refresh();

      if (oldTypeTag != null &&
          oldTypeTag.isNotEmpty &&
          oldTypeTag != entry.typeTag) {
        entry
          ..totalBytes = 0
          ..downloadedBytes = 0;
        try {
          final oldDir = Directory(path.join(entry.entryDirPath, oldTypeTag));
          // ignore: avoid_slow_async_io
          if (await oldDir.exists()) {
            await oldDir.tryDel(recursive: true);
          }
        } catch (_) {}
      }

      // ignore: avoid_slow_async_io
      if (!await Directory(entry.entryDirPath).exists()) {
        return;
      }

      // pgc segments, volume
      if ((noSegmentBefore && entry.segments != null) ||
          (noVolumeBefore && entry.volume != null) ||
          oldTypeTag != entry.typeTag) {
        await _updateBiliDownloadEntryJson(entry);
      }

      final videoDir = Directory(path.join(entry.entryDirPath, entry.typeTag));
      // ignore: avoid_slow_async_io
      if (!await videoDir.exists()) {
        await videoDir.create(recursive: true);
      }

      final mediaJsonFile = File(path.join(videoDir.path, _indexFile));
      BiliDownloadMediaInfo? existingMediaInfo;
      // ignore: avoid_slow_async_io
      if (await mediaJsonFile.exists()) {
        try {
          final decoded = jsonDecode(await mediaJsonFile.readAsString());
          if (decoded is Map<String, dynamic>) {
            if (decoded['segment_list'] is List) {
              final parsed = Type1.fromJson(decoded);
              existingMediaInfo = parsed.segmentList.isEmpty
                  ? const None(message: 'corrupted')
                  : parsed;
            } else if (decoded['video'] is List) {
              final parsed = Type2.fromJson(decoded);
              existingMediaInfo = parsed.video.isEmpty
                  ? const None(message: 'corrupted')
                  : parsed;
            } else {
              existingMediaInfo = const None(message: 'corrupted');
            }
          } else {
            existingMediaInfo = const None(message: 'corrupted');
          }
        } catch (_) {
          existingMediaInfo = const None(message: 'corrupted');
        }
      }

      Future<void> deleteStaleMediaFile(String fileName) async {
        final staleFile = File(path.join(videoDir.path, fileName));
        // ignore: avoid_slow_async_io
        if (await staleFile.exists()) {
          await staleFile.tryDel();
        }
      }

      if (existingMediaInfo != null) {
        final mediaTypeChanged =
            existingMediaInfo is None ||
            (existingMediaInfo is Type1 && mediaFileInfo is! Type1) ||
            (existingMediaInfo is Type2 && mediaFileInfo is! Type2);
        if (mediaTypeChanged) {
          await deleteStaleMediaFile(PathUtils.videoNameType1);
          await deleteStaleMediaFile(PathUtils.videoNameType2);
          await deleteStaleMediaFile(PathUtils.audioNameType2);
          entry
            ..totalBytes = 0
            ..downloadedBytes = 0;
        } else if (existingMediaInfo is Type2 && mediaFileInfo is Type2) {
          final oldVideo = existingMediaInfo.video.firstOrNull;
          final newVideo = mediaFileInfo.video.firstOrNull;
          final videoChanged =
              oldVideo == null ||
              newVideo == null ||
              oldVideo.codecid != newVideo.codecid ||
              oldVideo.id != newVideo.id;
          if (videoChanged) {
            await deleteStaleMediaFile(PathUtils.videoNameType2);
            entry
              ..totalBytes = 0
              ..downloadedBytes = 0;
          } else if (newVideo.size == 0 && oldVideo.size > 0) {
            newVideo.size = oldVideo.size;
          }

          final oldAudio = existingMediaInfo.audio?.firstOrNull;
          final newAudio = mediaFileInfo.audio?.firstOrNull;
          final audioChanged =
              oldAudio?.id != newAudio?.id ||
              (oldAudio != null &&
                  newAudio != null &&
                  oldAudio.codecid != newAudio.codecid);
          if (audioChanged) {
            await deleteStaleMediaFile(PathUtils.audioNameType2);
          } else if (oldAudio != null &&
              newAudio != null &&
              newAudio.size == 0 &&
              oldAudio.size > 0) {
            newAudio.size = oldAudio.size;
          }
        } else if (existingMediaInfo is Type1 && mediaFileInfo is Type1) {
          final type1Changed =
              existingMediaInfo.quality != mediaFileInfo.quality ||
              existingMediaInfo.videoCodecId != mediaFileInfo.videoCodecId ||
              existingMediaInfo.format != mediaFileInfo.format;
          if (type1Changed) {
            await deleteStaleMediaFile(PathUtils.videoNameType1);
            entry
              ..totalBytes = 0
              ..downloadedBytes = 0;
          }
        }
      }

      await Future.wait([
        _updateIndexJson(
          mediaJsonFile,
          mediaFileInfo,
          entryDirPath: entry.entryDirPath,
        ),
        _downloadCover(entry: entry),
        if (cachePlayInfo) updatePlayInfo(entry),
        if (entry.pageData != null && Pref.enableSponsorBlock)
          updateUgcSegments(entry),
      ]);

      if (_isTaskSuperseded(gen, entry, initGen)) {
        return;
      }

      switch (mediaFileInfo) {
        case Type1 mediaFileInfo:
          if (mediaFileInfo.segmentList.isEmpty) {
            throw DownloadStatus.failPlayUrl;
          }
          await _updateBiliDownloadEntryJson(entry);
          if (_isTaskSuperseded(gen, entry, initGen)) {
            return;
          }
          final first = mediaFileInfo.segmentList.first;
          final expectedVideoBytes = first.bytes > 0
              ? first.bytes
              : (entry.totalBytes > 0 ? entry.totalBytes : null);
          _downloadManager = DownloadManager(
            url: first.url,
            backupUrls: first.backupUrls,
            expectedTotalBytes: expectedVideoBytes,
            path: path.join(videoDir.path, PathUtils.videoNameType1),
            onReceiveProgress: (progress, total) =>
                _onReceive(gen, entry, progress, total, initGen),
            onDone: ([error]) => _onDone(gen, entry, initGen, error),
          );
          break;
        case Type2 mediaFileInfo:
          if (mediaFileInfo.video.isEmpty) {
            throw DownloadStatus.failPlayUrl;
          }
          final first = mediaFileInfo.video.first;
          entry.pageData
            ?..width = first.width
            ..height = first.height;
          entry.ep
            ?..width = first.width
            ..height = first.height;
          await _updateBiliDownloadEntryJson(entry);
          if (_isTaskSuperseded(gen, entry, initGen)) {
            return;
          }
          final expectedVideoBytes = first.size > 0
              ? first.size
              : (entry.totalBytes > 0 ? entry.totalBytes : null);
          _downloadManager = DownloadManager(
            url: first.baseUrl,
            backupUrls: first.backupUrl ?? const [],
            expectedTotalBytes: expectedVideoBytes,
            path: path.join(videoDir.path, PathUtils.videoNameType2),
            onReceiveProgress: (progress, total) =>
                _onReceive(gen, entry, progress, total, initGen),
            onTotalBytes: (totalBytes) => _onType2MediaTotalBytes(
              gen: gen,
              initGen: initGen,
              entry: entry,
              mediaJsonFile: mediaJsonFile,
              mediaFileInfo: mediaFileInfo,
              mediaFile: first,
              totalBytes: totalBytes,
            ),
            onDone: ([error]) => _onDone(gen, entry, initGen, error),
          );
          final audio = mediaFileInfo.audio;
          if (audio != null && audio.isNotEmpty) {
            final firstAudio = audio.first;
            _audioDownloadManager = DownloadManager(
              url: firstAudio.baseUrl,
              backupUrls: firstAudio.backupUrl ?? const [],
              expectedTotalBytes: firstAudio.size > 0 ? firstAudio.size : null,
              path: path.join(videoDir.path, PathUtils.audioNameType2),
              onReceiveProgress: null,
              onTotalBytes: (totalBytes) => _onType2MediaTotalBytes(
                gen: gen,
                initGen: initGen,
                entry: entry,
                mediaJsonFile: mediaJsonFile,
                mediaFileInfo: mediaFileInfo,
                mediaFile: firstAudio,
                totalBytes: totalBytes,
              ),
              onDone: ([error]) => _onAudioDone(gen, entry, initGen, error),
            );
          }
          break;
        default:
          break;
      }
    } catch (e, s) {
      if (!_isTaskSuperseded(gen, entry, initGen)) {
        final failStatus = e is DownloadStatus ? e : DownloadStatus.failPlayUrl;
        _updateCurStatus(failStatus);
        SmartDialog.showToast('${entry.title} ${failStatus.message}');
      }
      if (kDebugMode) {
        debugPrint('get download url error: $e\n\n$s');
      }
    }
  }

  void _onType2MediaTotalBytes({
    required int gen,
    required int initGen,
    required BiliDownloadEntryInfo entry,
    required File mediaJsonFile,
    required Type2 mediaFileInfo,
    required Type2File mediaFile,
    required int totalBytes,
  }) {
    if (totalBytes <= 0 ||
        mediaFile.size == totalBytes ||
        _isTaskSuperseded(gen, entry, initGen)) {
      return;
    }
    mediaFile.size = totalBytes;
    unawaited(
      _updateIndexJson(
        mediaJsonFile,
        mediaFileInfo,
        entryDirPath: entry.entryDirPath,
      ).catchError((_) => false),
    );
  }

  Future<bool> _updateIndexJson(
    File mediaJsonFile,
    BiliDownloadMediaInfo mediaFileInfo, {
    required String entryDirPath,
  }) {
    return _indexJsonLock.synchronized(
      () => _atomicWriteString(
        mediaJsonFile,
        jsonEncode(mediaFileInfo.toJson()),
        entryDirPath: entryDirPath,
      ),
    );
  }

  Future<void> _updateBiliDownloadEntryJson(BiliDownloadEntryInfo entry) {
    return _entryJsonLock.synchronized(() async {
      final entryDir = Directory(entry.entryDirPath);
      // ignore: avoid_slow_async_io
      if (!await entryDir.exists()) {
        return;
      }
      final entryJsonPath = path.join(entry.entryDirPath, _entryFile);
      final tmpFile = File('$entryJsonPath.tmp');
      try {
        await tmpFile.writeAsString(jsonEncode(entry.toJson()), flush: true);
        await tmpFile.rename(entryJsonPath);
      } catch (_) {
        // ignore: avoid_slow_async_io
        if (await tmpFile.exists()) {
          await tmpFile.tryDel();
        }
        rethrow;
      }
    });
  }

  void _onReceive(
    int gen,
    BiliDownloadEntryInfo entry,
    int progress,
    int total,
    int initGen,
  ) {
    if (_isTaskSuperseded(gen, entry, initGen)) {
      return;
    }
    if (total > 0 && entry.totalBytes != total) {
      entry.totalBytes = total;
      unawaited(_updateBiliDownloadEntryJson(entry).catchError((_) {}));
    }
    entry
      ..downloadedBytes = progress
      ..status = DownloadStatus.downloading;
    curDownload.refresh();
  }

  void _onDone(
    int gen,
    BiliDownloadEntryInfo entry,
    int initGen, [
    Object? error,
  ]) {
    if (_isTaskSuperseded(gen, entry, initGen)) {
      return;
    }
    if (error != null) {
      unawaited(_audioDownloadManager?.cancel(isDelete: false));
      final status = _downloadManager?.status ?? DownloadStatus.pause;
      _updateCurStatus(status);
      if (status == DownloadStatus.failDownload) {
        SmartDialog.showToast('${entry.title} ${status.message}');
      }
      return;
    }

    final status = switch (_audioDownloadManager?.status) {
      DownloadStatus.downloading => DownloadStatus.audioDownloading,
      DownloadStatus.failDownload => DownloadStatus.failDownloadAudio,
      _ => _downloadManager?.status ?? DownloadStatus.pause,
    };
    _updateCurStatus(status);

    if (entry.totalBytes == 0 && entry.downloadedBytes > 0) {
      entry.totalBytes = entry.downloadedBytes;
    }
    entry.downloadedBytes = entry.totalBytes;
    if (status == DownloadStatus.completed) {
      unawaited(_completeDownload(gen, entry, initGen));
    } else {
      if (status == DownloadStatus.failDownloadAudio) {
        SmartDialog.showToast('${entry.title} ${status.message}');
      }
      unawaited(_updateBiliDownloadEntryJson(entry).catchError((_) {}));
    }
  }

  void _onAudioDone(
    int gen,
    BiliDownloadEntryInfo entry,
    int initGen, [
    Object? error,
  ]) {
    if (_isTaskSuperseded(gen, entry, initGen)) {
      return;
    }
    if (error != null) {
      final rawStatus = _audioDownloadManager?.status ?? DownloadStatus.pause;
      if (rawStatus == DownloadStatus.failDownload) {
        if (_downloadManager?.status == DownloadStatus.failDownload) {
          return;
        }
        _taskGen++;
        if (_downloadManager?.status == DownloadStatus.downloading) {
          unawaited(_downloadManager?.cancel(isDelete: false));
        }
        _updateCurStatus(DownloadStatus.failDownloadAudio);
        SmartDialog.showToast(
          '${entry.title} ${DownloadStatus.failDownloadAudio.message}',
        );
        unawaited(_updateBiliDownloadEntryJson(entry).catchError((_) {}));
        return;
      }
      if (_downloadManager?.status == DownloadStatus.completed) {
        _updateCurStatus(rawStatus);
      }
      return;
    }
    if (_downloadManager?.status == DownloadStatus.completed) {
      unawaited(_completeDownload(gen, entry, initGen));
    }
  }

  Future<void> _completeDownload(
    int gen,
    BiliDownloadEntryInfo entry,
    int initGen,
  ) async {
    if (_isTaskSuperseded(gen, entry, initGen) || _completingGen == gen) {
      return;
    }
    _completingGen = gen;
    try {
      var completed = false;
      await _downloadLock.synchronized(() async {
        if (_isTaskSuperseded(gen, entry, initGen)) {
          return;
        }
        if (entry.totalBytes == 0 && entry.downloadedBytes > 0) {
          entry.totalBytes = entry.downloadedBytes;
        }
        entry
          ..downloadedBytes = entry.totalBytes
          ..isCompleted = true;
        try {
          await _updateBiliDownloadEntryJson(entry);
        } catch (_) {
          entry.isCompleted = false;
          rethrow;
        }
        if (_isTaskSuperseded(gen, entry, initGen)) {
          if (initGen == _initGen) {
            entry.isCompleted = false;
            try {
              await _updateBiliDownloadEntryJson(entry);
            } catch (_) {}
          }
          return;
        }
        waitDownloadQueue.remove(entry);
        if (!downloadList.contains(entry)) {
          downloadList.insert(0, entry);
        }
        flagNotifier.refresh();
        _curCid = null;
        curDownload.value = null;
        _downloadManager = null;
        _audioDownloadManager = null;
        completed = true;
      });
      if (completed && initGen == _initGen) {
        nextDownload();
      }
    } catch (e, s) {
      if (kDebugMode) {
        debugPrint('_completeDownload error: $e\n\n$s');
      }
    } finally {
      if (_completingGen == gen) {
        _completingGen = null;
      }
    }
  }

  void nextDownload() {
    if (waitDownloadQueue.isNotEmpty) {
      queueDownload(waitDownloadQueue.first);
    }
  }

  Future<void> deleteDownload({
    required BiliDownloadEntryInfo entry,
    bool removeList = false,
    bool removeQueue = false,
    bool refresh = true,
    bool downloadNext = true,
  }) async {
    if (removeList) {
      downloadList.remove(entry);
    }
    if (removeQueue) {
      waitDownloadQueue.remove(entry);
    }
    if (curDownload.value?.cid == entry.cid) {
      await cancelDownload(
        isDelete: true,
        downloadNext: downloadNext,
      );
    }
    final entryDir = Directory(entry.entryDirPath);
    // ignore: avoid_slow_async_io
    if (await entryDir.exists()) {
      await entryDir.tryDel(recursive: true);
    }
    final downloadDir = Directory(entry.pageDirPath);
    // ignore: avoid_slow_async_io
    if (await downloadDir.exists() && !await downloadDir.lengthGte(1)) {
      await downloadDir.tryDel();
    }
    if (refresh) {
      flagNotifier.refresh();
    }
  }

  Future<void> deletePage({
    required String pageDirPath,
    bool refresh = true,
  }) async {
    final wasDownloading = curDownload.value?.status.isDownloading ?? false;
    waitDownloadQueue.removeWhere((e) => e.pageDirPath == pageDirPath);
    if (curDownload.value?.pageDirPath == pageDirPath) {
      await cancelDownload(
        isDelete: true,
        downloadNext: wasDownloading,
      );
    }
    await Directory(pageDirPath).tryDel(recursive: true);
    downloadList.removeWhere((e) => e.pageDirPath == pageDirPath);
    if (refresh) {
      flagNotifier.refresh();
    }
  }

  Future<void> cancelDownload({
    required bool isDelete,
    bool downloadNext = true,
    bool clearCurrent = false,
  }) async {
    _taskGen++;
    await _downloadLock.synchronized(
      () => _cancelCurrentDownload(
        isDelete: isDelete,
        clearCurrent: clearCurrent,
      ),
    );
    if (downloadNext) {
      nextDownload();
    }
  }

  Future<void> _cancelCurrentDownload({
    required bool isDelete,
    bool updateStatus = true,
    bool clearCurrent = false,
  }) async {
    await _downloadManager?.cancel(isDelete: isDelete);
    await _audioDownloadManager?.cancel(isDelete: isDelete);
    _downloadManager = null;
    _audioDownloadManager = null;
    if (!isDelete) {
      final entry = curDownload.value;
      if (entry != null) {
        try {
          await _updateBiliDownloadEntryJson(entry);
        } catch (_) {}
      }
    }
    if (isDelete || clearCurrent) {
      _curCid = null;
      curDownload.value = null;
    } else if (updateStatus) {
      _updateCurStatus(DownloadStatus.pause);
    }
  }
}

typedef SetNotifier = Set<VoidCallback>;

extension SetNotifierExt on SetNotifier {
  void refresh() {
    for (final i in List<VoidCallback>.of(this)) {
      i();
    }
  }
}
