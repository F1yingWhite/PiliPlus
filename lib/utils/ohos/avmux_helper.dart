import 'dart:async'
    show
        Completer,
        FutureExtensions,
        StreamSubscription,
        TimeoutException,
        Timer,
        unawaited;
import 'dart:io' show Directory, File;

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:saver_gallery/saver_gallery.dart';

enum OhosExportTarget { gallery, file }

class _ExportProgressState {
  const _ExportProgressState({
    required this.stage,
    this.progress,
    this.canCancel = false,
    this.cancelling = false,
  });

  final String stage;
  final double? progress;
  final bool canCancel;
  final bool cancelling;
}

/// HarmonyOS (OHOS) zero-FFmpeg native MP4 export helper backed by
/// `BiliAvMuxPlugin` (`com.piliplus.harmony/avmux`) and
/// `BiliMediaExportPlugin` (`com.piliplus.harmony/media_export`).
abstract final class OhosAvMuxHelper {
  static const _avMuxChannel = MethodChannel('com.piliplus.harmony/avmux');
  static const _avMuxEvents = EventChannel('com.piliplus.harmony/avmux/events');
  static const _mediaExportChannel = MethodChannel(
    'com.piliplus.harmony/media_export',
  );

  static const _sheetDialogTag = 'ohos_avmux_export_sheet';
  static const _progressDialogTag = 'ohos_avmux_export_progress';
  static const _tempPrefix = 'pili-avmux-';
  static const _staleTempAge = Duration(minutes: 10);
  static const _cancelGuardTimeout = Duration(seconds: 5);
  static const _stallWatchdogTimeout = Duration(seconds: 120);
  static const _overallMuxTimeout = Duration(minutes: 10);
  static const _startMuxTimeout = Duration(seconds: 30);
  static const _validateTimeout = Duration(seconds: 120);
  static const _maxBaseNameRunes = 80;

  static final _invalidFileNameChars = RegExp(r'[\\/:*?"<>|\r\n\t\x00-\x1f]+');
  static final _multiSpace = RegExp(r'\s+');
  static final _mp4Suffix = RegExp(r'\.mp4$', caseSensitive: false);

  static bool _exporting = false;

  static void showExportSheet(BiliDownloadEntryInfo entry) {
    if (!PlatformUtils.isOhos) return;
    if (_exporting) {
      SmartDialog.showToast('正在导出中，请稍候');
      return;
    }
    if (!entry.isCompleted) {
      SmartDialog.showToast('视频尚未下载完成');
      return;
    }
    if (entry.audioOnly) {
      SmartDialog.showToast('纯音频缓存暂不支持导出 MP4');
      return;
    }

    SmartDialog.show<void>(
      tag: _sheetDialogTag,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return AlertDialog(
          title: const Text('导出 MP4'),
          contentPadding: const EdgeInsets.only(top: 12, bottom: 4),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: colorScheme.primary,
                ),
                title: const Text('导出 MP4 到相册'),
                onTap: () {
                  SmartDialog.dismiss<void>(tag: _sheetDialogTag);
                  unawaited(
                    exportEntry(entry, target: OhosExportTarget.gallery),
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.folder_outlined,
                  color: colorScheme.primary,
                ),
                title: const Text('导出 MP4 到文件'),
                onTap: () {
                  SmartDialog.dismiss<void>(tag: _sheetDialogTag);
                  unawaited(
                    exportEntry(entry, target: OhosExportTarget.file),
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => SmartDialog.dismiss<void>(tag: _sheetDialogTag),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );
  }

  static Future<void> exportEntry(
    BiliDownloadEntryInfo entry, {
    required OhosExportTarget target,
  }) async {
    if (!PlatformUtils.isOhos) return;
    if (_exporting) {
      SmartDialog.showToast('正在导出中，请稍候');
      return;
    }
    _exporting = true;

    Timer? progressTimer;
    Timer? cancelGuardTimer;
    Timer? stallWatchdogTimer;
    Timer? overallTimeoutTimer;
    StreamSubscription<dynamic>? eventSub;
    Completer<Map<Object?, Object?>>? completionCompleter;
    ValueNotifier<_ExportProgressState>? progressNotifier;
    var progressDisposed = false;
    var progressDialogShown = false;
    var muxActive = false;
    var userCancelled = false;
    var createdTempFile = false;
    String? activeJobId;
    String? tempOutputPath;
    VoidCallback? cancelHandler;

    void cancelMuxTimers() {
      progressTimer?.cancel();
      progressTimer = null;
      cancelGuardTimer?.cancel();
      cancelGuardTimer = null;
      stallWatchdogTimer?.cancel();
      stallWatchdogTimer = null;
      overallTimeoutTimer?.cancel();
      overallTimeoutTimer = null;
    }

    void updateProgress(_ExportProgressState next) {
      if (!progressDisposed && progressNotifier != null) {
        progressNotifier.value = next;
      }
    }

    void showProgressDialog() {
      if (progressDialogShown || progressNotifier == null) return;
      final notifier = progressNotifier;
      progressDialogShown = true;
      SmartDialog.show<void>(
        tag: _progressDialogTag,
        clickMaskDismiss: false,
        backType: SmartBackType.block,
        builder: (context) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          return ValueListenableBuilder<_ExportProgressState>(
            valueListenable: notifier,
            builder: (context, state, _) {
              final pct = state.progress != null
                  ? '${(state.progress! * 100).round()}%'
                  : null;
              return AlertDialog(
                title: const Text('导出 MP4'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            state.stage,
                            style: TextStyle(
                              fontSize: 14,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (pct != null)
                          Text(
                            pct,
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    RepaintBoundary(
                      child: LinearProgressIndicator(
                        value: state.progress,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
                actions: [
                  if (state.canCancel)
                    TextButton(
                      onPressed: state.cancelling
                          ? null
                          : () => cancelHandler?.call(),
                      child: Text(state.cancelling ? '正在取消...' : '取消'),
                    ),
                ],
              );
            },
          );
        },
      );
    }

    try {
      if (!entry.isCompleted) {
        SmartDialog.showToast('视频尚未下载完成');
        return;
      }
      if (entry.audioOnly) {
        SmartDialog.showToast('纯音频缓存暂不支持导出 MP4');
        return;
      }
      if (entry.typeTag == null || entry.typeTag!.isEmpty) {
        SmartDialog.showToast('缓存元数据不完整，无法导出');
        return;
      }

      final safeFileName = _buildSafeFileName(entry);
      await _sweepStaleTempFiles();

      final source = FileSource.fromEntry(entry);
      progressNotifier = ValueNotifier<_ExportProgressState>(
        const _ExportProgressState(stage: '准备导出...'),
      );

      final String mp4Path;
      if (source.isMp4) {
        final videoFile = File(source.videoSource);
        // ignore: avoid_slow_async_io
        if (!await videoFile.exists()) {
          SmartDialog.showToast('缓存视频文件不存在');
          return;
        }
        mp4Path = source.videoSource;
        createdTempFile = false;

        final validateJobId =
            'validate-${entry.cid}-${DateTime.now().millisecondsSinceEpoch}';
        activeJobId = validateJobId;
        cancelHandler = () {
          if (userCancelled) return;
          userCancelled = true;
          updateProgress(
            const _ExportProgressState(
              stage: '正在取消...',
              canCancel: true,
              cancelling: true,
            ),
          );
          unawaited(_invokeCancelMux(validateJobId));
        };

        updateProgress(
          const _ExportProgressState(
            stage: '正在校验 MP4...',
            canCancel: true,
          ),
        );
        showProgressDialog();

        try {
          await _avMuxChannel
              .invokeMethod<Object?>(
                'validateMp4',
                <String, Object>{
                  'path': mp4Path,
                  'jobId': validateJobId,
                },
              )
              .timeout(_validateTimeout);
        } on TimeoutException {
          unawaited(_invokeCancelMux(validateJobId));
          SmartDialog.showToast(
            _mapMuxError('MUX_TIMEOUT', null, isValidate: true),
          );
          return;
        } on PlatformException catch (e) {
          if (userCancelled || e.code == 'MUX_CANCELLED') {
            SmartDialog.showToast(_mapMuxError('MUX_CANCELLED', e.message));
          } else {
            SmartDialog.showToast(
              _mapMuxError(e.code, e.message, isValidate: true),
            );
          }
          return;
        } on MissingPluginException {
          SmartDialog.showToast(_mapMuxError('MUX_UNAVAILABLE', null));
          return;
        }
        if (userCancelled) {
          SmartDialog.showToast(_mapMuxError('MUX_CANCELLED', null));
          return;
        }
      } else {
        final audioSource = source.audioSource;
        if (audioSource == null || audioSource.isEmpty) {
          SmartDialog.showToast('该缓存缺少独立音频轨道，暂不支持导出 MP4');
          return;
        }
        final videoFile = File(source.videoSource);
        final audioFile = File(audioSource);
        // ignore: avoid_slow_async_io
        if (!await videoFile.exists() || !await audioFile.exists()) {
          SmartDialog.showToast('缓存音视频文件不完整，请重新下载');
          return;
        }

        var expectedBytes = 0;
        try {
          expectedBytes = await videoFile.length() + await audioFile.length();
        } catch (_) {
          expectedBytes = entry.totalBytes;
        }
        if (expectedBytes <= 0) {
          expectedBytes = entry.totalBytes;
        }

        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final outputPath = path.join(
          tmpDirPath,
          '$_tempPrefix${entry.cid}-$nowMs.mp4',
        );
        tempOutputPath = outputPath;
        createdTempFile = true;

        final jobId = 'mux-${entry.cid}-$nowMs';
        activeJobId = jobId;
        completionCompleter = Completer<Map<Object?, Object?>>();
        completionCompleter.future.ignore();

        eventSub = _avMuxEvents.receiveBroadcastStream().listen(
          (dynamic event) {
            if (event is Map && event['jobId'] == jobId) {
              muxActive = false;
              if (!completionCompleter!.isCompleted) {
                completionCompleter.complete(
                  Map<Object?, Object?>.from(event),
                );
              }
            }
          },
          onError: (Object error) {
            muxActive = false;
            if (!completionCompleter!.isCompleted) {
              completionCompleter.completeError(error);
            }
          },
          onDone: () {
            if (!completionCompleter!.isCompleted) {
              muxActive = false;
              completionCompleter.completeError(
                StateError('mux event stream closed'),
              );
            }
          },
        );

        cancelHandler = () {
          if (userCancelled) return;
          userCancelled = true;
          updateProgress(
            _ExportProgressState(
              stage: '正在取消...',
              progress: progressNotifier?.value.progress,
              canCancel: true,
              cancelling: true,
            ),
          );
          stallWatchdogTimer?.cancel();
          stallWatchdogTimer = null;
          overallTimeoutTimer?.cancel();
          overallTimeoutTimer = null;
          unawaited(_invokeCancelMux(jobId));
          final completer = completionCompleter;
          if (completer != null && !completer.isCompleted) {
            cancelGuardTimer?.cancel();
            cancelGuardTimer = Timer(_cancelGuardTimeout, () {
              muxActive = false;
              if (!completer.isCompleted) {
                completer.complete(const <Object?, Object?>{
                  'ok': false,
                  'errorCode': 'MUX_CANCELLED',
                });
              }
            });
          }
        };

        updateProgress(
          const _ExportProgressState(
            stage: '正在封装 MP4...',
            progress: 0.0,
            canCancel: true,
          ),
        );
        showProgressDialog();

        try {
          await _avMuxChannel
              .invokeMethod<Object?>(
                'startMux',
                <String, Object>{
                  'jobId': jobId,
                  'videoPath': source.videoSource,
                  'audioPath': audioSource,
                  'outputPath': outputPath,
                },
              )
              .timeout(_startMuxTimeout);
          muxActive = !completionCompleter.isCompleted;
        } on TimeoutException {
          unawaited(_invokeCancelMux(jobId));
          SmartDialog.showToast(_mapMuxError('MUX_TIMEOUT', null));
          return;
        } on PlatformException catch (e) {
          SmartDialog.showToast(_mapMuxError(e.code, e.message));
          return;
        } on MissingPluginException {
          SmartDialog.showToast(_mapMuxError('MUX_UNAVAILABLE', null));
          return;
        }

        if (userCancelled && muxActive) {
          unawaited(_invokeCancelMux(jobId));
        }

        void triggerMuxTimeout() {
          muxActive = false;
          unawaited(_invokeCancelMux(jobId));
          final completer = completionCompleter;
          if (completer != null && !completer.isCompleted) {
            completer.complete(const <Object?, Object?>{
              'ok': false,
              'errorCode': 'MUX_TIMEOUT',
            });
          }
        }

        void resetStallWatchdog() {
          stallWatchdogTimer?.cancel();
          if (userCancelled ||
              progressDisposed ||
              (completionCompleter?.isCompleted ?? true)) {
            stallWatchdogTimer = null;
            return;
          }
          stallWatchdogTimer = Timer(_stallWatchdogTimeout, triggerMuxTimeout);
        }

        if (!userCancelled && !completionCompleter.isCompleted) {
          resetStallWatchdog();
          overallTimeoutTimer = Timer(_overallMuxTimeout, triggerMuxTimeout);
        }

        var polling = false;
        var lastWrittenBytes = 0;
        final outFile = File(outputPath);
        progressTimer = Timer.periodic(
          const Duration(milliseconds: 250),
          (_) async {
            if (polling || userCancelled || progressDisposed) return;
            polling = true;
            try {
              // ignore: avoid_slow_async_io
              if (await outFile.exists()) {
                if (userCancelled || progressDisposed) return;
                final written = await outFile.length();
                if (written > lastWrittenBytes) {
                  lastWrittenBytes = written;
                  resetStallWatchdog();
                }
                if (expectedBytes > 0 && !userCancelled && !progressDisposed) {
                  final ratio = (written / expectedBytes).clamp(0.0, 0.96);
                  updateProgress(
                    _ExportProgressState(
                      stage: '正在封装 MP4...',
                      progress: ratio,
                      canCancel: true,
                    ),
                  );
                }
              }
            } catch (_) {
            } finally {
              polling = false;
            }
          },
        );

        final Map<Object?, Object?> completion;
        try {
          completion = await completionCompleter.future;
        } on PlatformException catch (e) {
          SmartDialog.showToast(_mapMuxError(e.code, e.message));
          return;
        } catch (e) {
          SmartDialog.showToast(_mapMuxError(null, e.toString()));
          return;
        } finally {
          cancelMuxTimers();
          muxActive = false;
        }

        final ok = completion['ok'] == true;
        if (!ok) {
          final errorCode = completion['errorCode'] as String?;
          final message = completion['message'] as String?;
          if (userCancelled || errorCode == 'MUX_CANCELLED') {
            SmartDialog.showToast(_mapMuxError('MUX_CANCELLED', message));
          } else {
            SmartDialog.showToast(_mapMuxError(errorCode, message));
          }
          return;
        }
        if (userCancelled) {
          SmartDialog.showToast(_mapMuxError('MUX_CANCELLED', null));
          return;
        }

        // Native Mux() already ran ValidateMuxedOutputHeader(); skip redundant
        // full-file validateMp4 pass to avoid doubling export disk I/O.
        mp4Path = outputPath;
      }

      if (progressDialogShown) {
        progressDialogShown = false;
        await SmartDialog.dismiss<void>(tag: _progressDialogTag);
      }

      switch (target) {
        case OhosExportTarget.gallery:
          final saveRes = await SaverGallery.saveFile(
            filePath: mp4Path,
            fileName: safeFileName,
            skipIfExists: false,
          );
          if (saveRes.isSuccess) {
            SmartDialog.showToast('已导出 MP4 到相册');
          } else if (_isCancelledMessage(saveRes.errorMessage)) {
            SmartDialog.showToast('已取消导出');
          } else {
            final detail = saveRes.errorMessage;
            SmartDialog.showToast(
              detail != null && detail.isNotEmpty
                  ? '导出到相册失败：$detail'
                  : '导出到相册失败',
            );
          }
        case OhosExportTarget.file:
          try {
            final saved =
                await _mediaExportChannel.invokeMethod<bool>(
                  'exportFileWithPicker',
                  <String, Object>{
                    'sourcePath': mp4Path,
                    'fileName': safeFileName,
                    'suffix': '.mp4',
                  },
                ) ??
                false;
            if (saved) {
              SmartDialog.showToast('已导出 MP4 到文件');
            } else {
              SmartDialog.showToast('已取消导出');
            }
          } on PlatformException catch (e) {
            final detail = e.message;
            SmartDialog.showToast(
              detail != null && detail.isNotEmpty
                  ? '导出文件失败：$detail'
                  : '导出文件失败',
            );
          } on MissingPluginException {
            SmartDialog.showToast('当前设备暂不支持文件导出');
          }
      }
    } catch (e) {
      SmartDialog.showToast('导出失败：$e');
    } finally {
      cancelMuxTimers();
      if (muxActive && activeJobId != null) {
        await _invokeCancelMux(activeJobId);
        if (completionCompleter != null && !completionCompleter.isCompleted) {
          try {
            await completionCompleter.future.timeout(
              const Duration(seconds: 5),
            );
          } catch (_) {}
        }
        muxActive = false;
      }
      await eventSub?.cancel();
      eventSub = null;
      if (progressDialogShown) {
        progressDialogShown = false;
        try {
          await SmartDialog.dismiss<void>(tag: _progressDialogTag);
        } catch (_) {}
      }
      progressDisposed = true;
      progressNotifier?.dispose();
      if (createdTempFile && tempOutputPath != null) {
        try {
          final tmpFile = File(tempOutputPath);
          // ignore: avoid_slow_async_io
          if (await tmpFile.exists()) {
            await tmpFile.delete();
          }
        } catch (_) {}
      }
      _exporting = false;
    }
  }

  static Future<void> _invokeCancelMux(String jobId) async {
    try {
      await _avMuxChannel.invokeMethod<void>(
        'cancelMux',
        <String, Object>{'jobId': jobId},
      );
    } catch (_) {}
  }

  static String _buildSafeFileName(BiliDownloadEntryInfo entry) {
    final rawTitle = entry.title.trim();
    final rawShow = entry.showTitle.trim();
    final combined = rawShow.isEmpty || rawShow == rawTitle
        ? rawTitle
        : rawTitle.isEmpty
        ? rawShow
        : '$rawTitle - $rawShow';

    var base = combined
        .replaceAll(_invalidFileNameChars, ' ')
        .replaceAll(_multiSpace, ' ')
        .replaceAll(_mp4Suffix, '')
        .trim();

    while (base.startsWith('.')) {
      base = base.substring(1).trim();
    }
    while (base.endsWith('.')) {
      base = base.substring(0, base.length - 1).trim();
    }

    if (base.isEmpty) {
      base = 'bilibili_${entry.cid}';
    } else if (base.runes.length > _maxBaseNameRunes) {
      base = String.fromCharCodes(base.runes.take(_maxBaseNameRunes)).trim();
      while (base.endsWith('.')) {
        base = base.substring(0, base.length - 1).trim();
      }
      if (base.isEmpty) {
        base = 'bilibili_${entry.cid}';
      }
    }

    return '$base.mp4';
  }

  static Future<void> _sweepStaleTempFiles() async {
    try {
      final dir = Directory(tmpDirPath);
      // ignore: avoid_slow_async_io
      if (!await dir.exists()) return;
      final cutoff = DateTime.now().subtract(_staleTempAge);
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = path.basename(entity.path);
        if (!name.startsWith(_tempPrefix) || !name.endsWith('.mp4')) {
          continue;
        }
        try {
          // ignore: avoid_slow_async_io
          if ((await entity.lastModified()).isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  static bool _isCancelledMessage(String? message) {
    if (message == null) return false;
    return message.toLowerCase().contains('cancel') ||
        message.contains('取消');
  }

  static String _mapMuxError(
    String? code,
    String? detail, {
    bool isValidate = false,
  }) {
    switch (code) {
      case 'MUX_CANCELLED':
        return '已取消导出';
      case 'MUX_TIMEOUT':
        return isValidate ? 'MP4 校验超时，请重试' : '封装 MP4 超时，请重试';
      case 'MUX_SPACE':
        return '存储空间不足，无法导出 MP4';
      case 'MUX_CODEC':
        return '视频编码格式暂不支持直接封装 MP4';
      case 'MUX_TRACKS':
        return '音视频轨道异常，无法封装 MP4';
      case 'MUX_INPUT':
        return isValidate ? 'MP4 校验失败，文件可能已损坏' : '缓存文件读取失败或已损坏';
      case 'MUX_PACKET':
        return '音视频数据包异常，封装失败';
      case 'MUX_TIMESTAMPS':
        return '音视频时间戳异常，封装失败';
      case 'MUX_PATH':
        return '文件路径无效，无法导出';
      case 'MUX_BUSY':
        return '已有导出任务正在进行，请稍候';
      case 'MUX_UNAVAILABLE':
        return '当前设备暂不支持原生 MP4 封装';
      default:
        final prefix = isValidate ? 'MP4 校验失败' : '封装 MP4 失败';
        return detail != null && detail.isNotEmpty ? '$prefix：$detail' : prefix;
    }
  }
}
