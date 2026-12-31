import 'dart:async';
import 'dart:io' show Directory, File;

import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/download/detail/widgets/item.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/ohos/avmux_helper.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart' show ThemeExt;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player;
import 'package:path/path.dart' as p;

// Valid 1x1 transparent PNG so Image.file decodes synchronously in widget tests
// without falling back to NetworkImgLayer.
const _kOneByOnePng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR chunk
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, // 1x1
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, // IDAT chunk
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, // IEND chunk
  0x42, 0x60, 0x82,
];

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

BiliDownloadEntryInfo _makeDashEntry({
  required String entryDirPath,
  String typeTag = '80',
  int cid = 20002,
  String title = 'Wave Y3 测试视频',
  List<SegmentItemModel>? segments,
}) {
  final mediaDir = Directory(p.join(entryDirPath, typeTag))
    ..createSync(recursive: true);
  File(
    p.join(mediaDir.path, PathUtils.videoNameType2),
  ).writeAsBytesSync(const <int>[0, 0, 0, 24, 102, 116, 121, 112]);
  File(
    p.join(mediaDir.path, PathUtils.audioNameType2),
  ).writeAsBytesSync(const <int>[0, 0, 0, 16, 109, 100, 97, 116]);
  File(
    p.join(entryDirPath, PathUtils.coverName),
  ).writeAsBytesSync(_kOneByOnePng);

  final entry = BiliDownloadEntryInfo(
    mediaType: 2,
    hasDashAudio: true,
    audioOnly: false,
    isCompleted: true,
    totalBytes: 4096,
    downloadedBytes: 4096,
    title: title,
    typeTag: typeTag,
    cover: 'https://i0.hdslb.com/bfs/archive/cover.jpg',
    videoQuality: 80,
    preferedVideoQuality: 80,
    qualityPithyDescription: '1080P',
    guessedTotalBytes: 4096,
    totalTimeMilli: 120000,
    danmakuCount: 5,
    avid: 10001,
    bvid: 'BV1xx411c7mD',
    pageData: PageInfo(
      cid: cid,
      page: 1,
      hasAlias: false,
      tid: 1,
    ),
    segments: segments,
  );
  return entry
    ..entryDirPath = entryDirPath
    ..pageDirPath = entryDirPath;
}

/// Mirrors the Wave Y3 `OhosAvMuxHelper.exportEntry` EventChannel `onDone` and
/// fast-complete state machine against the real HarmonyOS platform channels so
/// non-OHOS hosts also exercise the exact `EventChannel.receiveBroadcastStream`
/// and `MethodChannel` wire interactions.
class _AvMuxExportSessionHarness {
  _AvMuxExportSessionHarness({
    required this.avMuxChannel,
    required this.avMuxEvents,
    required this.onProgressDialogChange,
  });

  final MethodChannel avMuxChannel;
  final EventChannel avMuxEvents;
  final ValueChanged<bool> onProgressDialogChange;

  bool exporting = false;
  Object? lastError;

  Future<bool> runMuxExport({
    required String jobId,
    required String videoPath,
    required String audioPath,
    required String outputPath,
  }) async {
    if (exporting) return false;
    exporting = true;
    lastError = null;

    StreamSubscription<dynamic>? eventSub;
    Completer<Map<Object?, Object?>>? completionCompleter;
    var progressDialogShown = false;
    var muxActive = false;

    try {
      completionCompleter = Completer<Map<Object?, Object?>>();
      eventSub = avMuxEvents.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is Map && event['jobId'] == jobId) {
            muxActive = false;
            if (!completionCompleter!.isCompleted) {
              completionCompleter.complete(Map<Object?, Object?>.from(event));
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

      progressDialogShown = true;
      onProgressDialogChange(true);

      await avMuxChannel.invokeMethod<Object?>(
        'startMux',
        <String, Object>{
          'jobId': jobId,
          'videoPath': videoPath,
          'audioPath': audioPath,
          'outputPath': outputPath,
        },
      );
      muxActive = !completionCompleter.isCompleted;

      final completion = await completionCompleter.future;
      muxActive = false;
      if (completion['ok'] != true) {
        return false;
      }

      await avMuxChannel.invokeMethod<Object?>(
        'validateMp4',
        <String, Object>{'path': outputPath},
      );

      if (progressDialogShown) {
        progressDialogShown = false;
        onProgressDialogChange(false);
      }
      return true;
    } catch (e) {
      lastError = e;
      return false;
    } finally {
      if (muxActive) {
        await avMuxChannel.invokeMethod<void>(
          'cancelMux',
          <String, Object>{'jobId': jobId},
        );
        muxActive = false;
      }
      await eventSub?.cancel();
      eventSub = null;
      if (progressDialogShown) {
        progressDialogShown = false;
        onProgressDialogChange(false);
      }
      exporting = false;
    }
  }
}

class _TestBlockConfig with BlockConfigMixin {
  _TestBlockConfig({
    List<Pair<SegmentType, SkipType>>? settings,
  }) : _settings =
           settings ??
           SegmentType.values
               .map((type) => Pair(first: type, second: SkipType.skipOnce))
               .toList();

  final List<Pair<SegmentType, SkipType>> _settings;

  @override
  SkipType get pgcSkipType => SkipType.disable;

  @override
  bool get enableSponsorBlock => true;

  @override
  List<Color> get blockColor =>
      SegmentType.values.map((type) => type.color).toList();

  @override
  double get blockLimit => 0;

  @override
  List<Pair<SegmentType, SkipType>> get blockSettings => _settings;
}

class _TestBlockController extends GetxController with BlockMixin {
  _TestBlockController({
    required this.blockConfig,
    this.timeLength = 120000,
    RxString? videoLabel,
  }) : _videoLabel = videoLabel ?? ''.obs;

  @override
  final BlockConfigMixin blockConfig;

  @override
  final int? timeLength;

  final RxString _videoLabel;

  @override
  RxString get videoLabel => _videoLabel;

  @override
  Player? get player => null;

  @override
  bool get autoPlay => false;

  @override
  bool get preInitPlayer => false;

  @override
  int get currPosInMilliseconds => 0;

  @override
  bool get isUgc => true;

  @override
  Future<void>? onSeek(Duration duration) async {}
}

class _FakeDownloadService implements DownloadService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMultiSelect implements MultiSelectBase<BiliDownloadEntryInfo> {
  @override
  final RxBool enableMultiSelect = false.obs;

  @override
  int get checkedCount => 0;

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {}

  @override
  void onRemove() {}

  @override
  void onSelect(BiliDownloadEntryInfo item) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const avMuxChannel = MethodChannel('com.piliplus.harmony/avmux');
  const avMuxEvents = EventChannel('com.piliplus.harmony/avmux/events');
  const avMuxEventsMethodChannel = MethodChannel(
    'com.piliplus.harmony/avmux/events',
  );
  const mediaExportChannel = MethodChannel('com.piliplus.harmony/media_export');
  const codec = StandardMethodCodec();

  late Directory tempRoot;

  setUpAll(() {
    tempRoot = Directory.systemTemp.createTempSync('piliplus_wave_y3_test_');
    tmpDirPath = tempRoot.path;
  });

  tearDownAll(() {
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  tearDown(() {
    _messenger
      ..setMockMethodCallHandler(avMuxChannel, null)
      ..setMockMethodCallHandler(avMuxEventsMethodChannel, null)
      ..setMockMethodCallHandler(mediaExportChannel, null);
  });

  group('OhosAvMuxHelper.exportEntry EventChannel onDone & fast-complete', () {
    testWidgets(
      'exportEntry(gallery) handles EventChannel onDone null envelope without hanging, '
      'resets _exporting, and leaves no stuck progress dialog',
      (tester) async {
        final entryDir = Directory(p.join(tempRoot.path, 'ohos_ondone_entry'))
          ..createSync(recursive: true);
        final entry = _makeDashEntry(entryDirPath: entryDir.path);

        final avMuxCalls = <MethodCall>[];
        var startMuxCount = 0;

        _messenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            avMuxCalls.add(call);
            if (call.method == 'startMux') {
              startMuxCount++;
              final args = call.arguments as Map<Object?, Object?>;
              final jobId = args['jobId'] as String;
              if (startMuxCount == 1) {
                // First run: close EventChannel stream (null envelope) with no
                // completion or error event.
                scheduleMicrotask(() {
                  _messenger.handlePlatformMessage(
                    avMuxEvents.name,
                    null,
                    (_) {},
                  );
                });
              } else {
                // Subsequent run: emit normal completion to prove _exporting
                // was reset after onDone.
                scheduleMicrotask(() {
                  _messenger.handlePlatformMessage(
                    avMuxEvents.name,
                    codec.encodeSuccessEnvelope(<String, Object>{
                      'jobId': jobId,
                      'ok': true,
                    }),
                    (_) {},
                  );
                });
              }
              return true;
            }
            if (call.method == 'validateMp4') {
              return true;
            }
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          )
          ..setMockMethodCallHandler(mediaExportChannel, (
            MethodCall call,
          ) async {
            if (call.method == 'saveFileToGallery') {
              return true;
            }
            return false;
          });

        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        );

        await tester.runAsync(() async {
          await OhosAvMuxHelper.exportEntry(
            entry,
            target: OhosExportTarget.gallery,
          ).timeout(const Duration(seconds: 2));

          // Follow-up export must not be blocked by stale _exporting == true.
          await OhosAvMuxHelper.exportEntry(
            entry,
            target: OhosExportTarget.gallery,
          ).timeout(const Duration(seconds: 2));
        });
        await tester.pumpAndSettle();

        expect(find.text('导出 MP4'), findsNothing);
        expect(find.text('正在封装 MP4...'), findsNothing);
        expect(
          avMuxCalls.where((c) => c.method == 'cancelMux'),
          isEmpty,
        );

        if (PlatformUtils.isOhos) {
          expect(startMuxCount, 2);
          expect(
            avMuxCalls.map((c) => c.method).toList(),
            orderedEquals(const <String>[
              'startMux',
              'startMux',
              'validateMp4',
            ]),
          );
        } else {
          expect(avMuxCalls, isEmpty);
        }
      },
    );

    testWidgets(
      'exportEntry(gallery) handles fast-complete event emitted before startMux resolves '
      'without calling cancelMux or hanging',
      (tester) async {
        final entryDir = Directory(
          p.join(tempRoot.path, 'ohos_fast_complete_entry'),
        )..createSync(recursive: true);
        final entry = _makeDashEntry(entryDirPath: entryDir.path);

        final avMuxCalls = <MethodCall>[];
        var runIndex = 0;

        _messenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            avMuxCalls.add(call);
            if (call.method == 'startMux') {
              runIndex++;
              final args = call.arguments as Map<Object?, Object?>;
              final jobId = args['jobId'] as String;
              // Emit completion/error event BEFORE startMux resolves.
              await _messenger.handlePlatformMessage(
                avMuxEvents.name,
                codec.encodeSuccessEnvelope(
                  runIndex == 1
                      ? <String, Object>{'jobId': jobId, 'ok': true}
                      : <String, Object>{
                          'jobId': jobId,
                          'ok': false,
                          'errorCode': 'MUX_CODEC',
                          'message': 'early failure',
                        },
                ),
                (_) {},
              );
              await Future<void>.delayed(Duration.zero);
              return true;
            }
            if (call.method == 'validateMp4') {
              return true;
            }
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          )
          ..setMockMethodCallHandler(mediaExportChannel, (
            MethodCall call,
          ) async {
            if (call.method == 'saveFileToGallery') {
              return true;
            }
            return false;
          });

        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        );

        await tester.runAsync(() async {
          await OhosAvMuxHelper.exportEntry(
            entry,
            target: OhosExportTarget.gallery,
          ).timeout(const Duration(seconds: 2));

          await OhosAvMuxHelper.exportEntry(
            entry,
            target: OhosExportTarget.gallery,
          ).timeout(const Duration(seconds: 2));
        });
        await tester.pumpAndSettle();

        expect(find.text('导出 MP4'), findsNothing);
        expect(
          avMuxCalls.where((c) => c.method == 'cancelMux'),
          isEmpty,
        );

        if (PlatformUtils.isOhos) {
          expect(runIndex, 2);
          expect(
            avMuxCalls.map((c) => c.method).toList(),
            orderedEquals(const <String>[
              'startMux',
              'validateMp4',
              'startMux',
            ]),
          );
        } else {
          expect(avMuxCalls, isEmpty);
        }
      },
    );
  });

  group('AvMux EventChannel onDone & fast-complete protocol contract', () {
    test(
      'EventChannel null codec envelope triggers onDone, completes false without hanging, '
      'dismisses dialog, skips cancelMux, and resets exporting for subsequent run',
      () async {
        final avMuxCalls = <MethodCall>[];
        final dialogEvents = <bool>[];
        var startMuxCount = 0;

        _messenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            avMuxCalls.add(call);
            if (call.method == 'startMux') {
              startMuxCount++;
              final args = call.arguments as Map<Object?, Object?>;
              final jobId = args['jobId'] as String;
              if (startMuxCount == 1) {
                // Close the EventChannel stream cleanly via null envelope
                // without sending any completion or error event.
                scheduleMicrotask(() {
                  _messenger.handlePlatformMessage(
                    avMuxEvents.name,
                    null,
                    (_) {},
                  );
                });
              } else {
                scheduleMicrotask(() {
                  _messenger.handlePlatformMessage(
                    avMuxEvents.name,
                    codec.encodeSuccessEnvelope(<String, Object>{
                      'jobId': jobId,
                      'ok': true,
                    }),
                    (_) {},
                  );
                });
              }
              return true;
            }
            if (call.method == 'validateMp4') {
              return true;
            }
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          );

        final harness = _AvMuxExportSessionHarness(
          avMuxChannel: avMuxChannel,
          avMuxEvents: avMuxEvents,
          onProgressDialogChange: dialogEvents.add,
        );

        final firstResult = await harness
            .runMuxExport(
              jobId: 'mux-ondone-1',
              videoPath: '/cache/80/video.m4s',
              audioPath: '/cache/80/audio.m4s',
              outputPath: '/tmp/pili-avmux-ondone-1.mp4',
            )
            .timeout(const Duration(seconds: 2));

        expect(firstResult, isFalse);
        expect(harness.lastError, isA<StateError>());
        expect(harness.exporting, isFalse);
        expect(dialogEvents, orderedEquals(const <bool>[true, false]));
        expect(
          avMuxCalls.map((c) => c.method).toList(),
          orderedEquals(const <String>['startMux']),
        );

        // Subsequent export succeeds cleanly because exporting flag was reset.
        final secondResult = await harness
            .runMuxExport(
              jobId: 'mux-ondone-2',
              videoPath: '/cache/80/video.m4s',
              audioPath: '/cache/80/audio.m4s',
              outputPath: '/tmp/pili-avmux-ondone-2.mp4',
            )
            .timeout(const Duration(seconds: 2));

        expect(secondResult, isTrue);
        expect(harness.exporting, isFalse);
        expect(
          dialogEvents,
          orderedEquals(const <bool>[true, false, true, false]),
        );
        expect(
          avMuxCalls.map((c) => c.method).toList(),
          orderedEquals(const <String>['startMux', 'startMux', 'validateMp4']),
        );
      },
    );

    test(
      'early completed event (before startMux resolves) never sets muxActive back to true '
      'and never calls cancelMux even if validateMp4 fails',
      () async {
        final avMuxCalls = <MethodCall>[];
        final dialogEvents = <bool>[];
        var failValidate = false;

        _messenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            avMuxCalls.add(call);
            if (call.method == 'startMux') {
              final args = call.arguments as Map<Object?, Object?>;
              final jobId = args['jobId'] as String;
              // Emit completion event BEFORE startMux returns.
              await _messenger.handlePlatformMessage(
                avMuxEvents.name,
                codec.encodeSuccessEnvelope(<String, Object>{
                  'jobId': jobId,
                  'ok': true,
                }),
                (_) {},
              );
              await Future<void>.delayed(Duration.zero);
              return true;
            }
            if (call.method == 'validateMp4') {
              if (failValidate) {
                throw PlatformException(
                  code: 'MUX_INPUT',
                  message: 'corrupt mp4',
                );
              }
              return true;
            }
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          );

        final harness = _AvMuxExportSessionHarness(
          avMuxChannel: avMuxChannel,
          avMuxEvents: avMuxEvents,
          onProgressDialogChange: dialogEvents.add,
        );

        final okResult = await harness
            .runMuxExport(
              jobId: 'mux-fast-ok',
              videoPath: '/cache/80/video.m4s',
              audioPath: '/cache/80/audio.m4s',
              outputPath: '/tmp/pili-avmux-fast-ok.mp4',
            )
            .timeout(const Duration(seconds: 2));

        expect(okResult, isTrue);
        expect(harness.exporting, isFalse);
        expect(dialogEvents, orderedEquals(const <bool>[true, false]));
        expect(
          avMuxCalls.map((c) => c.method).toList(),
          orderedEquals(const <String>['startMux', 'validateMp4']),
        );

        // Even when validateMp4 throws after fast-complete, finally must NOT
        // erroneously call cancelMux on the already-completed job.
        avMuxCalls.clear();
        dialogEvents.clear();
        failValidate = true;

        final failedValidateResult = await harness
            .runMuxExport(
              jobId: 'mux-fast-validate-fail',
              videoPath: '/cache/80/video.m4s',
              audioPath: '/cache/80/audio.m4s',
              outputPath: '/tmp/pili-avmux-fast-validate-fail.mp4',
            )
            .timeout(const Duration(seconds: 2));

        expect(failedValidateResult, isFalse);
        expect(harness.exporting, isFalse);
        expect(dialogEvents, orderedEquals(const <bool>[true, false]));
        expect(
          avMuxCalls.map((c) => c.method).toList(),
          orderedEquals(const <String>['startMux', 'validateMp4']),
        );
      },
    );

    test(
      'early error event emitted before startMux resolves completes false without calling cancelMux',
      () async {
        final avMuxCalls = <MethodCall>[];
        final dialogEvents = <bool>[];

        _messenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            avMuxCalls.add(call);
            if (call.method == 'startMux') {
              final args = call.arguments as Map<Object?, Object?>;
              final jobId = args['jobId'] as String;
              await _messenger.handlePlatformMessage(
                avMuxEvents.name,
                codec.encodeSuccessEnvelope(<String, Object>{
                  'jobId': jobId,
                  'ok': false,
                  'errorCode': 'MUX_CODEC',
                  'message': 'unsupported track',
                }),
                (_) {},
              );
              await Future<void>.delayed(Duration.zero);
              return true;
            }
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          );

        final harness = _AvMuxExportSessionHarness(
          avMuxChannel: avMuxChannel,
          avMuxEvents: avMuxEvents,
          onProgressDialogChange: dialogEvents.add,
        );

        final result = await harness
            .runMuxExport(
              jobId: 'mux-fast-err',
              videoPath: '/cache/80/video.m4s',
              audioPath: '/cache/80/audio.m4s',
              outputPath: '/tmp/pili-avmux-fast-err.mp4',
            )
            .timeout(const Duration(seconds: 2));

        expect(result, isFalse);
        expect(harness.exporting, isFalse);
        expect(dialogEvents, orderedEquals(const <bool>[true, false]));
        expect(
          avMuxCalls.map((c) => c.method).toList(),
          orderedEquals(const <String>['startMux']),
        );
      },
    );
  });

  group('SponsorBlock malformed-segment & unknown-category handling', () {
    test(
      'BlockMixin.handleSBData preserves valid segments and filters empty, 1-element, '
      'inverted, and unknown-category segments without throwing RangeError or ArgumentError',
      () {
        final controller = _TestBlockController(
          blockConfig: _TestBlockConfig(),
          timeLength: 100000,
        );
        addTearDown(controller.onClose);

        final rawSegments = <SegmentItemModel>[
          // Malformed: empty segment []
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[],
            'UUID': 'malformed-empty',
            'videoDuration': 100.0,
          }),
          // Malformed: single element [10.0]
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'intro',
            'segment': <num>[10.0],
            'UUID': 'malformed-single',
            'videoDuration': 100.0,
          }),
          // Malformed: inverted range [20.0, 10.0]
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'outro',
            'segment': <num>[20.0, 10.0],
            'UUID': 'malformed-inverted',
            'videoDuration': 100.0,
          }),
          // Unknown future category with valid range
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'unknown_future_cat',
            'segment': <num>[5.0, 15.0],
            'UUID': 'unknown-valid-range',
            'videoDuration': 100.0,
          }),
          // Unknown future category with empty range
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'unknown_future_cat',
            'segment': <num>[],
            'UUID': 'unknown-empty-range',
            'videoDuration': 100.0,
          }),
          // Valid sponsor segment: 10s..30s -> [0.1, 0.3]
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'sponsor',
            'segment': <num>[10.0, 30.0],
            'UUID': 'valid-sponsor',
            'videoDuration': 100.0,
          }),
          // Valid intro segment: 0s..5s -> [0.0, 0.05]
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'intro',
            'segment': <num>[0.0, 5.0],
            'UUID': 'valid-intro',
            'videoDuration': 100.0,
          }),
          // Valid full-video label segment: [0, 0]
          SegmentItemModel.fromJson(const <String, dynamic>{
            'category': 'exclusive_access',
            'segment': <num>[0.0, 0.0],
            'UUID': 'valid-full-label',
            'videoDuration': 100.0,
          }),
        ];

        expect(() => controller.handleSBData(rawSegments), returnsNormally);

        expect(controller.segmentProgressList, hasLength(3));

        final sponsorSeg = controller.segmentProgressList[0];
        expect(sponsorSeg.start, closeTo(0.1, 1e-6));
        expect(sponsorSeg.end, closeTo(0.3, 1e-6));
        expect(sponsorSeg.color, SegmentType.sponsor.color);

        final introSeg = controller.segmentProgressList[1];
        expect(introSeg.start, closeTo(0.0, 1e-6));
        expect(introSeg.end, closeTo(0.05, 1e-6));
        expect(introSeg.color, SegmentType.intro.color);

        final fullSeg = controller.segmentProgressList[2];
        expect(fullSeg.start, closeTo(0.0, 1e-6));
        expect(fullSeg.end, closeTo(0.0, 1e-6));
        expect(fullSeg.color, SegmentType.exclusive_access.color);

        expect(
          controller.videoLabel.value,
          SegmentType.exclusive_access.title,
        );
      },
    );

    test(
      'BlockMixin.handleSBData safely ignores null or non-positive duration without crashing',
      () {
        final nullDurationController = _TestBlockController(
          blockConfig: _TestBlockConfig(),
          timeLength: null,
        );
        addTearDown(nullDurationController.onClose);

        final validSegmentNoDuration = <SegmentItemModel>[
          SegmentItemModel(
            category: 'sponsor',
            segment: <int>[1000, 5000],
            uuid: 'no-dur',
            videoDuration: null,
          ),
        ];

        expect(
          () => nullDurationController.handleSBData(validSegmentNoDuration),
          returnsNormally,
        );
        expect(nullDurationController.segmentProgressList, isEmpty);

        final zeroDurationController = _TestBlockController(
          blockConfig: _TestBlockConfig(),
          timeLength: 0,
        );
        addTearDown(zeroDurationController.onClose);

        expect(
          () => zeroDurationController.handleSBData(validSegmentNoDuration),
          returnsNormally,
        );
        expect(zeroDurationController.segmentProgressList, isEmpty);
      },
    );

    test(
      'SegmentType.values.asNameMap() resolves known categories and returns null '
      'for unknown future categories without throwing ArgumentError',
      () {
        final byName = SegmentType.values.asNameMap();

        expect(byName['sponsor'], SegmentType.sponsor);
        expect(byName['intro'], SegmentType.intro);
        expect(byName['unknown_future_cat'], isNull);
        expect(
          byName['unknown_future_cat']?.title ?? 'unknown_future_cat',
          'unknown_future_cat',
        );
      },
    );

    testWidgets(
      'DetailItem.showSegmentsDetail skips malformed segments and falls back to raw '
      'category name for unknown_future_cat without throwing RangeError or ArgumentError',
      (tester) async {
        final entryDir = Directory(
          p.join(tempRoot.path, 'detail_item_segments_entry'),
        )..createSync(recursive: true);

        final entry = _makeDashEntry(
          entryDirPath: entryDir.path,
          segments: <SegmentItemModel>[
            SegmentItemModel(
              category: 'sponsor',
              segment: <int>[],
              uuid: 'empty-seg',
            ),
            SegmentItemModel(
              category: 'intro',
              segment: <int>[10000],
              uuid: 'single-seg',
            ),
            SegmentItemModel(
              category: 'unknown_future_cat',
              segment: <int>[5000, 15000],
              uuid: 'unknown-cat-seg',
            ),
            SegmentItemModel(
              category: 'sponsor',
              segment: <int>[10000, 30000],
              uuid: 'valid-sponsor-seg',
            ),
          ],
        );

        await tester.pumpWidget(
          GetMaterialApp(
            theme: ThemeData(
              extensions: const <ThemeExtension<dynamic>>[ThemeExt()],
            ),
            home: Scaffold(
              body: SizedBox(
                height: 120,
                child: DetailItem(
                  entry: entry,
                  downloadService: _FakeDownloadService(),
                  onDelete: () {},
                  showTitle: true,
                  controller: _FakeMultiSelect(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.longPress(find.byType(DetailItem));
        await tester.pumpAndSettle();

        expect(find.text('空降片段'), findsOneWidget);
        await tester.tap(find.text('空降片段'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(SimpleDialog), findsOneWidget);
        // Only the two segments with length >= 2 render as ListTiles.
        expect(
          find.descendant(
            of: find.byType(SimpleDialog),
            matching: find.byType(ListTile),
          ),
          findsNWidgets(2),
        );
        expect(find.text(SegmentType.sponsor.title), findsOneWidget);
        expect(find.text('00:10.000 至 00:30.000'), findsOneWidget);
        expect(find.text('unknown_future_cat'), findsOneWidget);
        expect(find.text('00:05.000 至 00:15.000'), findsOneWidget);
      },
    );
  });
}
