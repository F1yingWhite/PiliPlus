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

  late Future<void> waitForInitialization;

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
    waitForInitialization = _readDownloadList();
  }

  Future<void> _readDownloadList() async {
    final completed = <BiliDownloadEntryInfo>[];
    final pending = <BiliDownloadEntryInfo>[];
    final downloadDir = Directory(await _getDownloadPath());
    await for (final dir in downloadDir.list()) {
      if (dir is Directory) {
        await _readDownloadDirectory(dir, completed, pending);
      }
    }
    completed.sort((a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp));
    downloadList
      ..clear()
      ..addAll(completed);
    waitDownloadQueue.assignAll(pending);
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
          } catch (_) {
            if (kDebugMode) rethrow;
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
    final cid = page.cid!;
    if (_pendingCreateCids.contains(cid) ||
        downloadList.indexWhere((e) => e.cid == cid) != -1 ||
        waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final pageData = PageInfo(
      cid: cid,
      page: page.page!,
      from: page.from,
      part: page.part,
      vid: page.vid,
      hasAlias: false,
      tid: 0,
      width: 0,
      height: 0,
      rotate: 0,
      downloadTitle: '视频已缓存完成',
      downloadSubtitle: videoDetail?.title ?? videoArc!.title,
    );
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      audioOnly: audioOnly,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: videoDetail?.title ?? videoArc!.title!,
      typeTag: videoQuality.code.toString(),
      cover: (videoDetail?.pic ?? videoArc!.cover!).http2https,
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
      avid: videoDetail?.aid ?? videoArc!.aid!,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: videoDetail?.bvid ?? videoArc!.bvid!,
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
    final cid = episode.cid!;
    if (_pendingCreateCids.contains(cid) ||
        downloadList.indexWhere((e) => e.cid == cid) != -1 ||
        waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final cover = episode.cover!.http2https;
    final source = SourceInfo(
      avId: episode.aid!,
      cid: cid,
    );
    final ep = EpInfo(
      avId: source.avId,
      page: index,
      danmaku: source.cid,
      cover: cover,
      episodeId: episode.id!,
      index: episode.title!,
      indexTitle: episode.longTitle ?? '',
      showTitle: episode.showTitle,
      from: episode.from ?? 'bangumi',
      seasonType: pgcItem.type ?? (episode.from == 'pugv' ? -1 : 0),
      width: 0,
      height: 0,
      rotate: 0,
      link: episode.link ?? '',
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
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
      seasonId: pgcItem.seasonId!.toString(),
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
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
      if (downloadList.indexWhere((e) => e.cid == cid) != -1 ||
          waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
        return;
      }
      final entryDir = await _getDownloadEntryDir(entry);
      final entryDirPath = entryDir.path;
      entry
        ..pageDirPath = entryDir.parent.path
        ..entryDirPath = entryDirPath
        ..status = DownloadStatus.wait;
      await _updateBiliDownloadEntryJson(entry);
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
    return _downloadLock.synchronized(
      () => _prepareDownload(entry, requestGen),
    );
  }

  Future<void> _prepareDownload(
    BiliDownloadEntryInfo entry,
    int requestGen,
  ) async {
    if (requestGen != _taskGen) {
      return;
    }
    await _cancelCurrentDownload(isDelete: false, updateStatus: false);
    if (requestGen != _taskGen) {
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
    await _startDownload(entry, requestGen);
  }

  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
    int? gen,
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
        if (gen != null && _isTaskSuperseded(gen, entry)) {
          return false;
        }
        for (var start = 2; start <= seg; start += _maxDanmakuConcurrency) {
          if (gen != null && _isTaskSuperseded(gen, entry)) {
            return false;
          }
          final end = start + _maxDanmakuConcurrency - 1;
          final responses = await Future.wait([
            for (var index = start; index <= seg && index <= end; index++)
              DmGrpc.dmSegMobile(cid: cid, segmentIndex: index),
          ]);
          if (gen != null && _isTaskSuperseded(gen, entry)) {
            return false;
          }
          for (final response in responses) {
            danmaku.elems.addAll(response.data.elems);
          }
          responses.clear();
        }
        if (gen != null && _isTaskSuperseded(gen, entry)) {
          return false;
        }
        await danmakuFile.writeAsBytes(danmaku.writeToBuffer());

        return true;
      } catch (e) {
        if (!isUpdate && (gen == null || !_isTaskSuperseded(gen, entry))) {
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
      final pageData = entry.pageData;
      if (pageData == null) return true;
      final res = await VideoHttp.playInfo(
        bvid: entry.bvid,
        cid: pageData.cid,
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
                      pageData.cid,
                    )).dataOrNull,
                  )
                : null);

        if (subtitles != null && subtitles.isNotEmpty) {
          entry.subtitles = subtitles
              .map((e) => e.toLocal(entry.entryDirPath))
              .toList();
          needsUpdate = true;
          await Future.wait(subtitles.map((sub) => _downloadSubtitle(entry, sub)));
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

  Future<void> _downloadSubtitle(
    BiliDownloadEntryInfo entry,
    Subtitle sub,
  ) async {
    try {
      final bytes = await SubtitleUtils.getSubtitle(sub.subtitleUrl!);
      if (bytes == null) return;
      final file = File(sub.toPath(entry.entryDirPath));
      // ignore: avoid_slow_async_io
      if (!await file.exists()) await file.create(recursive: true);
      await file.writeAsBytes(bytes);
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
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
          for (final section in response.ugcSeason!.sections!) {
            for (final episode in section.episodes!) {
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

  bool _isTaskSuperseded(int gen, BiliDownloadEntryInfo entry) {
    return gen != _taskGen ||
        curDownload.value?.cid != entry.cid ||
        curDownload.value?.status == DownloadStatus.pause;
  }

  Future<void> _startDownload(BiliDownloadEntryInfo entry, int gen) async {
    try {
      if (!entry.audioOnly &&
          !await downloadDanmaku(entry: entry, gen: gen)) {
        return;
      }
      if (_isTaskSuperseded(gen, entry)) {
        return;
      }

      _updateCurStatus(DownloadStatus.getPlayUrl);

      final noSegmentBefore = entry.segments == null;
      final noVolumeBefore = entry.volume == null;

      final qaBefore = entry.preferedVideoQuality;
      final mediaFileInfo = await DownloadHttp.getVideoUrl(
        entry: entry,
        ep: entry.ep,
        source: entry.source,
        pageData: entry.pageData,
      );
      if (_isTaskSuperseded(gen, entry)) {
        return;
      }
      if (qaBefore != entry.preferedVideoQuality) waitDownloadQueue.refresh();

      // pgc segments, volume
      if ((noSegmentBefore && entry.segments != null) ||
          (noVolumeBefore && entry.volume != null)) {
        await _updateBiliDownloadEntryJson(entry);
      }

      final videoDir = Directory(path.join(entry.entryDirPath, entry.typeTag));
      // ignore: avoid_slow_async_io
      if (!await videoDir.exists()) {
        await videoDir.create(recursive: true);
      }

      final mediaJsonFile = File(path.join(videoDir.path, _indexFile));
      await Future.wait([
        mediaJsonFile.writeAsString(jsonEncode(mediaFileInfo.toJson())),
        _downloadCover(entry: entry),
        if (cachePlayInfo) updatePlayInfo(entry),
        if (entry.pageData != null && Pref.enableSponsorBlock)
          updateUgcSegments(entry),
      ]);

      if (_isTaskSuperseded(gen, entry)) {
        return;
      }

      switch (mediaFileInfo) {
        case Type1 mediaFileInfo:
          await _updateBiliDownloadEntryJson(entry);
          if (_isTaskSuperseded(gen, entry)) {
            return;
          }
          final first = mediaFileInfo.segmentList.first;
          _downloadManager = DownloadManager(
            url: first.url,
            path: path.join(videoDir.path, PathUtils.videoNameType1),
            onReceiveProgress: (progress, total) =>
                _onReceive(gen, entry, progress, total),
            onDone: ([error]) => _onDone(gen, entry, error),
          );
          break;
        case Type2 mediaFileInfo:
          final first = mediaFileInfo.video.first;
          entry.pageData
            ?..width = first.width
            ..height = first.height;
          entry.ep
            ?..width = first.width
            ..height = first.height;
          await _updateBiliDownloadEntryJson(entry);
          if (_isTaskSuperseded(gen, entry)) {
            return;
          }
          _downloadManager = DownloadManager(
            url: first.baseUrl,
            path: path.join(videoDir.path, PathUtils.videoNameType2),
            onReceiveProgress: (progress, total) =>
                _onReceive(gen, entry, progress, total),
            onDone: ([error]) => _onDone(gen, entry, error),
          );
          final audio = mediaFileInfo.audio;
          if (audio != null && audio.isNotEmpty) {
            _audioDownloadManager = DownloadManager(
              url: audio.first.baseUrl,
              path: path.join(videoDir.path, PathUtils.audioNameType2),
              onReceiveProgress: null,
              onDone: ([error]) => _onAudioDone(gen, entry, error),
            );
          }
          break;
        default:
          break;
      }
    } catch (e, s) {
      if (!_isTaskSuperseded(gen, entry)) {
        final failStatus = e is DownloadStatus ? e : DownloadStatus.failPlayUrl;
        _updateCurStatus(failStatus);
        SmartDialog.showToast('${entry.title} ${failStatus.message}');
      }
      if (kDebugMode) {
        debugPrint('get download url error: $e\n\n$s');
      }
    }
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

  void _onReceive(int gen, BiliDownloadEntryInfo entry, int progress, int total) {
    if (_isTaskSuperseded(gen, entry)) {
      return;
    }
    if ((progress == 0 || entry.totalBytes == 0) && total > 0) {
      entry.totalBytes = total;
      unawaited(_updateBiliDownloadEntryJson(entry).catchError((_) {}));
    }
    entry
      ..downloadedBytes = progress
      ..status = DownloadStatus.downloading;
    curDownload.refresh();
  }

  void _onDone(int gen, BiliDownloadEntryInfo entry, [Object? error]) {
    if (_isTaskSuperseded(gen, entry)) {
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

    entry.downloadedBytes = entry.totalBytes;
    if (status == DownloadStatus.completed) {
      unawaited(_completeDownload(gen, entry));
    } else {
      if (status == DownloadStatus.failDownloadAudio) {
        SmartDialog.showToast('${entry.title} ${status.message}');
      }
      unawaited(_updateBiliDownloadEntryJson(entry).catchError((_) {}));
    }
  }

  void _onAudioDone(int gen, BiliDownloadEntryInfo entry, [Object? error]) {
    if (_isTaskSuperseded(gen, entry)) {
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
      unawaited(_completeDownload(gen, entry));
    }
  }

  Future<void> _completeDownload(int gen, BiliDownloadEntryInfo entry) async {
    if (_isTaskSuperseded(gen, entry) || _completingGen == gen) {
      return;
    }
    _completingGen = gen;
    try {
      entry
        ..downloadedBytes = entry.totalBytes
        ..isCompleted = true;
      await _updateBiliDownloadEntryJson(entry);
      if (_isTaskSuperseded(gen, entry)) {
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
      nextDownload();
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
    final downloadDir = Directory(entry.pageDirPath);
    // ignore: avoid_slow_async_io
    if (await downloadDir.exists()) {
      if (!await downloadDir.lengthGte(2)) {
        await downloadDir.tryDel(recursive: true);
      } else {
        final entryDir = Directory(entry.entryDirPath);
        // ignore: avoid_slow_async_io
        if (await entryDir.exists()) {
          await entryDir.tryDel(recursive: true);
        }
      }
    }
    if (refresh) {
      flagNotifier.refresh();
    }
  }

  Future<void> deletePage({
    required String pageDirPath,
    bool refresh = true,
  }) async {
    waitDownloadQueue.removeWhere((e) => e.pageDirPath == pageDirPath);
    if (curDownload.value?.pageDirPath == pageDirPath) {
      await cancelDownload(isDelete: true);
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
  }) async {
    _taskGen++;
    await _downloadLock.synchronized(
      () => _cancelCurrentDownload(isDelete: isDelete),
    );
    if (downloadNext) {
      nextDownload();
    }
  }

  Future<void> _cancelCurrentDownload({
    required bool isDelete,
    bool updateStatus = true,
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
    if (isDelete) {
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
