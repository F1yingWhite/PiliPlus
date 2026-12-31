import 'dart:io' show Directory, File;

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/ohos/avmux_helper.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

BiliDownloadEntryInfo _makeEntry({
  int mediaType = 2,
  bool hasDashAudio = true,
  bool audioOnly = false,
  bool isCompleted = true,
  String title = '测试视频标题',
  String? typeTag = '80',
  int avid = 10001,
  String bvid = 'BV1xx411c7mD',
  int cid = 20002,
  String? part,
  int? ownerId,
  String? ownerName,
  EpInfo? ep,
  SourceInfo? source,
  String entryDirPath = '/tmp/entry',
  String pageDirPath = '/tmp/page',
}) {
  final entry = BiliDownloadEntryInfo(
    mediaType: mediaType,
    hasDashAudio: hasDashAudio,
    audioOnly: audioOnly,
    isCompleted: isCompleted,
    totalBytes: 4096,
    downloadedBytes: isCompleted ? 4096 : 1024,
    title: title,
    typeTag: typeTag,
    cover: 'https://i0.hdslb.com/bfs/archive/cover.jpg',
    videoQuality: 80,
    preferedVideoQuality: 80,
    qualityPithyDescription: '1080P',
    guessedTotalBytes: 4096,
    totalTimeMilli: 60000,
    danmakuCount: 12,
    avid: avid,
    bvid: bvid,
    ownerId: ownerId,
    ownerName: ownerName,
    pageData: ep == null
        ? PageInfo(
            cid: cid,
            page: 1,
            part: part,
            hasAlias: false,
            tid: 1,
          )
        : null,
    source: source,
    ep: ep,
  );
  return entry
    ..entryDirPath = entryDirPath
    ..pageDirPath = pageDirPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const avMuxChannel = MethodChannel('com.piliplus.harmony/avmux');
  const avMuxEvents = EventChannel('com.piliplus.harmony/avmux/events');
  const avMuxEventsMethodChannel = MethodChannel(
    'com.piliplus.harmony/avmux/events',
  );
  const mediaExportChannel = MethodChannel('com.piliplus.harmony/media_export');

  final recordedAvMuxCalls = <MethodCall>[];
  final recordedMediaExportCalls = <MethodCall>[];

  setUp(() {
    recordedAvMuxCalls.clear();
    recordedMediaExportCalls.clear();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(avMuxChannel, null)
      ..setMockMethodCallHandler(avMuxEventsMethodChannel, null)
      ..setMockMethodCallHandler(mediaExportChannel, null);
  });

  group('OhosExportTarget & OhosAvMuxHelper non-OHOS guards', () {
    test('OhosExportTarget defines gallery and file targets', () {
      expect(
        OhosExportTarget.values,
        const <OhosExportTarget>[
          OhosExportTarget.gallery,
          OhosExportTarget.file,
        ],
      );
    });

    test(
      'showExportSheet short-circuits safely on non-OHOS without channel calls',
      () {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            recordedAvMuxCalls.add(call);
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          )
          ..setMockMethodCallHandler(mediaExportChannel, (
            MethodCall call,
          ) async {
            recordedMediaExportCalls.add(call);
            return true;
          });

        final completedVideo = _makeEntry(isCompleted: true, audioOnly: false);
        final incompleteVideo = _makeEntry(isCompleted: false);
        final audioOnlyEntry = _makeEntry(isCompleted: true, audioOnly: true);

        if (!PlatformUtils.isOhos) {
          expect(
            () => OhosAvMuxHelper.showExportSheet(completedVideo),
            returnsNormally,
          );
          expect(
            () => OhosAvMuxHelper.showExportSheet(incompleteVideo),
            returnsNormally,
          );
          expect(
            () => OhosAvMuxHelper.showExportSheet(audioOnlyEntry),
            returnsNormally,
          );
          expect(recordedAvMuxCalls, isEmpty);
          expect(recordedMediaExportCalls, isEmpty);
        }
      },
    );

    test(
      'exportEntry short-circuits safely on non-OHOS for both targets and edge entries',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
            recordedAvMuxCalls.add(call);
            return null;
          })
          ..setMockMethodCallHandler(
            avMuxEventsMethodChannel,
            (MethodCall call) async => null,
          )
          ..setMockMethodCallHandler(mediaExportChannel, (
            MethodCall call,
          ) async {
            recordedMediaExportCalls.add(call);
            return true;
          });

        final entries = <BiliDownloadEntryInfo>[
          _makeEntry(mediaType: 1, hasDashAudio: false, isCompleted: true),
          _makeEntry(mediaType: 2, hasDashAudio: true, isCompleted: true),
          _makeEntry(mediaType: 2, isCompleted: false),
          _makeEntry(mediaType: 2, isCompleted: true, audioOnly: true),
          _makeEntry(mediaType: 2, isCompleted: true, typeTag: null),
          _makeEntry(mediaType: 2, isCompleted: true, typeTag: ''),
        ];

        if (!PlatformUtils.isOhos) {
          for (final entry in entries) {
            await expectLater(
              OhosAvMuxHelper.exportEntry(
                entry,
                target: OhosExportTarget.gallery,
              ),
              completes,
            );
            await expectLater(
              OhosAvMuxHelper.exportEntry(
                entry,
                target: OhosExportTarget.file,
              ),
              completes,
            );
          }

          // Concurrent invocations must also complete cleanly without locking.
          await expectLater(
            Future.wait(<Future<void>>[
              OhosAvMuxHelper.exportEntry(
                entries.first,
                target: OhosExportTarget.gallery,
              ),
              OhosAvMuxHelper.exportEntry(
                entries[1],
                target: OhosExportTarget.file,
              ),
            ]),
            completes,
          );

          expect(recordedAvMuxCalls, isEmpty);
          expect(recordedMediaExportCalls, isEmpty);
        }
      },
    );
  });

  group('HarmonyOS AvMux & MediaExport channel wire contract', () {
    test(
      'com.piliplus.harmony/avmux serializes startMux, validateMp4, and cancelMux',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(avMuxChannel, (MethodCall call) async {
              recordedAvMuxCalls.add(call);
              return null;
            });

        await avMuxChannel.invokeMethod<Object?>(
          'startMux',
          const <String, Object>{
            'jobId': 'mux-20002-1700000000000',
            'videoPath': '/cache/80/video.m4s',
            'audioPath': '/cache/80/audio.m4s',
            'outputPath': '/tmp/pili-avmux-20002-1700000000000.mp4',
          },
        );
        await avMuxChannel.invokeMethod<Object?>(
          'validateMp4',
          const <String, Object>{
            'path': '/tmp/pili-avmux-20002-1700000000000.mp4',
          },
        );
        await avMuxChannel.invokeMethod<void>(
          'cancelMux',
          const <String, Object>{'jobId': 'mux-20002-1700000000000'},
        );

        expect(
          recordedAvMuxCalls.map((c) => c.method).toList(),
          const <String>['startMux', 'validateMp4', 'cancelMux'],
        );

        final startArgs =
            recordedAvMuxCalls[0].arguments as Map<Object?, Object?>;
        expect(startArgs['jobId'], 'mux-20002-1700000000000');
        expect(startArgs['videoPath'], '/cache/80/video.m4s');
        expect(startArgs['audioPath'], '/cache/80/audio.m4s');
        expect(
          startArgs['outputPath'],
          '/tmp/pili-avmux-20002-1700000000000.mp4',
        );

        final validateArgs =
            recordedAvMuxCalls[1].arguments as Map<Object?, Object?>;
        expect(
          validateArgs['path'],
          '/tmp/pili-avmux-20002-1700000000000.mp4',
        );

        final cancelArgs =
            recordedAvMuxCalls[2].arguments as Map<Object?, Object?>;
        expect(cancelArgs['jobId'], 'mux-20002-1700000000000');
      },
    );

    test(
      'com.piliplus.harmony/avmux/events delivers completion and error payloads',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              avMuxEventsMethodChannel,
              (MethodCall call) async => null,
            );

        final received = <Map<Object?, Object?>>[];
        final sub = avMuxEvents.receiveBroadcastStream().listen((dynamic ev) {
          if (ev is Map<Object?, Object?>) {
            received.add(ev);
          }
        });
        addTearDown(sub.cancel);

        const codec = StandardMethodCodec();
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              avMuxEvents.name,
              codec.encodeSuccessEnvelope(const <String, Object>{
                'jobId': 'mux-1',
                'ok': true,
              }),
              (_) {},
            );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              avMuxEvents.name,
              codec.encodeSuccessEnvelope(const <String, Object>{
                'jobId': 'mux-2',
                'ok': false,
                'errorCode': 'MUX_CANCELLED',
                'message': 'cancelled by user',
              }),
              (_) {},
            );

        await Future<void>.delayed(Duration.zero);

        expect(received, hasLength(2));
        expect(received[0]['jobId'], 'mux-1');
        expect(received[0]['ok'], isTrue);
        expect(received[1]['jobId'], 'mux-2');
        expect(received[1]['ok'], isFalse);
        expect(received[1]['errorCode'], 'MUX_CANCELLED');
        expect(received[1]['message'], 'cancelled by user');
      },
    );

    test(
      'com.piliplus.harmony/media_export serializes exportFileWithPicker contract',
      () async {
        var nextResult = true;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(mediaExportChannel, (
              MethodCall call,
            ) async {
              recordedMediaExportCalls.add(call);
              return nextResult;
            });

        final saved = await mediaExportChannel.invokeMethod<bool>(
          'exportFileWithPicker',
          const <String, Object>{
            'sourcePath': '/tmp/pili-avmux-20002.mp4',
            'fileName': '测试视频标题.mp4',
            'suffix': '.mp4',
          },
        );
        nextResult = false;
        final cancelled = await mediaExportChannel.invokeMethod<bool>(
          'exportFileWithPicker',
          const <String, Object>{
            'sourcePath': '/tmp/pili-avmux-20002.mp4',
            'fileName': '测试视频标题.mp4',
            'suffix': '.mp4',
          },
        );

        expect(saved, isTrue);
        expect(cancelled, isFalse);
        expect(recordedMediaExportCalls, hasLength(2));
        final args =
            recordedMediaExportCalls.first.arguments as Map<Object?, Object?>;
        expect(args['sourcePath'], '/tmp/pili-avmux-20002.mp4');
        expect(args['fileName'], '测试视频标题.mp4');
        expect(args['suffix'], '.mp4');
      },
    );

    test(
      'unregistered avmux and media_export channels throw MissingPluginException',
      () async {
        await expectLater(
          avMuxChannel.invokeMethod<Object?>('validateMp4', const <String, Object>{
            'path': '/tmp/test.mp4',
          }),
          throwsA(isA<MissingPluginException>()),
        );
        await expectLater(
          mediaExportChannel.invokeMethod<bool>(
            'exportFileWithPicker',
            const <String, Object>{
              'sourcePath': '/tmp/test.mp4',
              'fileName': 'test.mp4',
              'suffix': '.mp4',
            },
          ),
          throwsA(isA<MissingPluginException>()),
        );
      },
    );
  });

  group('BiliDownloadEntryInfo.moreBtn & model helpers', () {
    testWidgets(
      'moreBtn excludes 导出 MP4 on non-OHOS for completed video entry and shows expected items',
      (tester) async {
        final entry = _makeEntry(
          isCompleted: true,
          audioOnly: false,
          ownerId: 42,
          ownerName: '测试UP',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) =>
                    Center(child: entry.moreBtn(Theme.of(context).colorScheme)),
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(Icons.more_vert_outlined));
        await tester.pumpAndSettle();

        expect(find.text('听音频'), findsOneWidget);
        expect(find.text('查看详情页'), findsOneWidget);
        if (!PlatformUtils.isOhos) {
          expect(find.text('导出 MP4'), findsNothing);
        } else {
          expect(find.text('导出 MP4'), findsOneWidget);
        }
        if (PlatformUtils.isDesktop) {
          expect(find.text('打开本地文件夹'), findsOneWidget);
          expect(find.text('复制缓存路径'), findsNothing);
        } else {
          expect(find.text('复制缓存路径'), findsOneWidget);
          expect(find.text('打开本地文件夹'), findsNothing);
        }
        expect(find.text('访问：测试UP'), findsOneWidget);
      },
    );

    testWidgets(
      'moreBtn excludes 导出 MP4 for incomplete and audio-only entries',
      (tester) async {
        for (final entry in <BiliDownloadEntryInfo>[
          _makeEntry(isCompleted: false, audioOnly: false),
          _makeEntry(isCompleted: true, audioOnly: true, ownerId: 99),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: entry.moreBtn(Theme.of(context).colorScheme),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.byIcon(Icons.more_vert_outlined));
          await tester.pumpAndSettle();

          expect(find.text('导出 MP4'), findsNothing);
          if (entry.ownerId != null && entry.ownerName == null) {
            expect(find.text('访问用户主页'), findsOneWidget);
          }

          // Dismiss menu before next iteration.
          await tester.tapAt(const Offset(5, 5));
          await tester.pumpAndSettle();
        }
      },
    );

    test(
      'showTitle, cid, pageId, sortKey, equality, and JSON round-trip work consistently',
      () {
        final withPart = _makeEntry(
          title: '总标题',
          part: 'P1 分P标题',
          cid: 111,
          avid: 555,
        );
        expect(withPart.showTitle, 'P1 分P标题');
        expect(withPart.cid, 111);
        expect(withPart.pageId, '555');
        expect(withPart.sortKey, 1);

        final emptyPart = _makeEntry(title: '总标题', part: '', cid: 111);
        expect(emptyPart.showTitle, '总标题');
        expect(emptyPart, equals(withPart));
        expect(emptyPart.hashCode, withPart.hashCode);

        final pgcEntry = _makeEntry(
          title: '番剧标题',
          source: SourceInfo(avId: 777, cid: 888),
          ep: EpInfo(
            avId: 777,
            page: 2,
            danmaku: 100,
            cover: '',
            episodeId: 999,
            index: '3',
            indexTitle: '第三话',
            from: 'bangumi',
            seasonType: 1,
            width: 1920,
            height: 1080,
            rotate: 0,
            sortIndex: 3,
          ),
        );
        expect(pgcEntry.cid, 888);
        expect(pgcEntry.sortKey, 3);
        expect(pgcEntry.showTitle, '3 第三话');

        final restored = BiliDownloadEntryInfo.fromJson(
          withPart.toJson(),
          withPart.entryDirPath,
        );
        expect(restored.cid, withPart.cid);
        expect(restored.title, withPart.title);
        expect(restored.typeTag, withPart.typeTag);
        expect(restored.mediaType, withPart.mediaType);
        expect(restored.hasDashAudio, withPart.hasDashAudio);
        expect(restored.isCompleted, withPart.isCompleted);
      },
    );
  });

  group('FileSource.fromEntry Type1 vs Type2 resolution', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync(
        'piliplus_avmux_file_source_',
      );
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test(
      'Type1 (mediaType == 1) resolves to 0.mp4 on disk with null audioSource',
      () {
        const typeTag = '32';
        final entryDir = Directory(p.join(tempRoot.path, 'entry_type1'))
          ..createSync(recursive: true);
        final mediaDir = Directory(p.join(entryDir.path, typeTag))
          ..createSync(recursive: true);
        final mp4File = File(p.join(mediaDir.path, PathUtils.videoNameType1))
          ..writeAsBytesSync(const <int>[0, 0, 0, 24, 102, 116, 121, 112]);

        final entry = _makeEntry(
          mediaType: 1,
          hasDashAudio: true, // ignored for Type1 MP4
          audioOnly: false,
          typeTag: typeTag,
          entryDirPath: entryDir.path,
        );

        final source = FileSource.fromEntry(entry);
        expect(source.dir, entryDir.path);
        expect(source.isMp4, isTrue);
        expect(source.videoSource, mp4File.path);
        expect(p.basename(source.videoSource), '0.mp4');
        expect(File(source.videoSource).existsSync(), isTrue);
        expect(source.audioSource, isNull);
      },
    );

    test(
      'Type2 (mediaType == 2, hasDashAudio == true) resolves to video.m4s and audio.m4s on disk',
      () {
        const typeTag = '80';
        final entryDir = Directory(p.join(tempRoot.path, 'entry_type2'))
          ..createSync(recursive: true);
        final mediaDir = Directory(p.join(entryDir.path, typeTag))
          ..createSync(recursive: true);
        final videoFile = File(p.join(mediaDir.path, PathUtils.videoNameType2))
          ..writeAsBytesSync(const <int>[1, 2, 3, 4]);
        final audioFile = File(p.join(mediaDir.path, PathUtils.audioNameType2))
          ..writeAsBytesSync(const <int>[5, 6, 7, 8]);

        final entry = _makeEntry(
          mediaType: 2,
          hasDashAudio: true,
          audioOnly: false,
          typeTag: typeTag,
          entryDirPath: entryDir.path,
        );

        final source = FileSource.fromEntry(entry);
        expect(source.dir, entryDir.path);
        expect(source.isMp4, isFalse);
        expect(source.videoSource, videoFile.path);
        expect(source.audioSource, audioFile.path);
        expect(p.basename(source.videoSource), 'video.m4s');
        expect(p.basename(source.audioSource!), 'audio.m4s');
        expect(File(source.videoSource).existsSync(), isTrue);
        expect(File(source.audioSource!).existsSync(), isTrue);
      },
    );

    test(
      'Type2 without DASH audio or audio-only resolves audioSource to null',
      () {
        const typeTag = '64';
        final entryDir = Directory(p.join(tempRoot.path, 'entry_type2_edge'))
          ..createSync(recursive: true);
        final mediaDir = Directory(p.join(entryDir.path, typeTag))
          ..createSync(recursive: true);
        final videoFile = File(p.join(mediaDir.path, PathUtils.videoNameType2))
          ..writeAsBytesSync(const <int>[9, 9]);

        final noDashAudio = _makeEntry(
          mediaType: 2,
          hasDashAudio: false,
          audioOnly: false,
          typeTag: typeTag,
          entryDirPath: entryDir.path,
        );
        final noDashSource = FileSource.fromEntry(noDashAudio);
        expect(noDashSource.isMp4, isFalse);
        expect(noDashSource.videoSource, videoFile.path);
        expect(noDashSource.audioSource, isNull);

        final audioOnlyEntry = _makeEntry(
          mediaType: 2,
          hasDashAudio: true,
          audioOnly: true,
          typeTag: typeTag,
          entryDirPath: entryDir.path,
        );
        final audioOnlySource = FileSource.fromEntry(audioOnlyEntry);
        expect(audioOnlySource.isMp4, isFalse);
        expect(audioOnlySource.videoSource, videoFile.path);
        expect(audioOnlySource.audioSource, isNull);
      },
    );
  });
}
