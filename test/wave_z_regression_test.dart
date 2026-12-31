import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/skeleton/space_opus.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/tcp/live.dart';
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:archive/archive.dart';
import 'package:brotli/brotli.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' hide NavigationIndicator;

class _FakeHttpClientAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{
          'b_3': 'TEST_BUVID3',
          'b_4': 'TEST_BUVID4',
        },
      }),
      200,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ThemeData _buildLightTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.pink,
      brightness: Brightness.light,
    ),
  );
}

ThemeData _buildDarkTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.pink,
      brightness: Brightness.dark,
    ),
  );
}

bool _isNonZeroRgb(Color color) {
  return color.r > 0 || color.g > 0 || color.b > 0;
}

Uint8List _encodeFrame({
  required int protocolVer,
  required int operationCode,
  required List<int> body,
  int seq = 1,
}) {
  final header = PackageHeader(
    protocolVer: protocolVer,
    operationCode: operationCode,
    seq: seq,
  ).toBytes(body.length);
  final builder = BytesBuilder(copy: false)
    ..add(header)
    ..add(body);
  return builder.toBytes();
}

Uint8List _encodeJsonFrame(
  Map<String, Object?> payload, {
  int protocolVer = 0,
  int operationCode = 5,
  int seq = 1,
}) {
  return _encodeFrame(
    protocolVer: protocolVer,
    operationCode: operationCode,
    body: utf8.encode(jsonEncode(payload)),
    seq: seq,
  );
}

/// Generates a deterministic incompressible-ish ASCII string so that zlib and
/// brotli payloads reliably cross their isolate-offloading thresholds.
String _highEntropyPayload(int length, {required int seed}) {
  const alphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_';
  final rng = math.Random(seed);
  final codes = List<int>.generate(
    length,
    (_) => alphabet.codeUnitAt(rng.nextInt(alphabet.length)),
  );
  return String.fromCharCodes(codes);
}

/// Builds a compressed outer packet (`protocolVer == 2` for zlib or `3` for
/// brotli) whose total byte length is guaranteed to be `>= minOuterBytes`.
Uint8List _buildLargeCompressedPacket({
  required int protocolVer,
  required int minOuterBytes,
  required List<String> tags,
}) {
  assert(protocolVer == 2 || protocolVer == 3);
  var chunkSize = 1200;
  while (true) {
    final inner = BytesBuilder(copy: false);
    for (var i = 0; i < tags.length; i++) {
      inner.add(
        _encodeJsonFrame(<String, Object?>{
          'cmd': tags[i],
          'pad': _highEntropyPayload(chunkSize, seed: 1000 + i * 37 + chunkSize),
        }),
      );
    }
    final rawInner = inner.toBytes();
    final compressed = protocolVer == 2
        ? zlib.encode(rawInner)
        : brotli.encode(rawInner);
    final outer = _encodeFrame(
      protocolVer: protocolVer,
      operationCode: 5,
      body: compressed,
    );
    if (outer.length >= minOuterBytes) {
      return outer;
    }
    chunkSize *= 2;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-wave-z-test-');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-z-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
    });
    Request();
    originalAdapter = Request.dio.httpClientAdapter;
    Request.dio.httpClientAdapter = _FakeHttpClientAdapter();
  });

  tearDownAll(() async {
    Request.dio.httpClientAdapter = originalAdapter;
    await GStorage.close();
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Wave Z1: OLED / Light Theme & Skeletons', () {
    test(
      'ThemeUtils.darkenTheme preserves pure black surface and softens inverseSurface / onInverseSurface',
      () {
        final baseDark = _buildDarkTheme();
        final oled = ThemeUtils.darkenTheme(baseDark);

        expect(oled.colorScheme.surface, Colors.black);
        expect(oled.scaffoldBackgroundColor, Colors.black);
        expect(oled.canvasColor, Colors.black);

        // Exact softened darkening factors (0.15 and 0.22) preserve legibility.
        expect(
          oled.colorScheme.inverseSurface,
          baseDark.colorScheme.inverseSurface.darken(0.15),
        );
        expect(
          oled.colorScheme.onInverseSurface,
          baseDark.colorScheme.onInverseSurface.darken(0.22),
        );

        // Distinctly brighter than pure black (and brighter than harsh 0.5 darken).
        expect(_isNonZeroRgb(oled.colorScheme.inverseSurface), isTrue);
        expect(_isNonZeroRgb(oled.colorScheme.onInverseSurface), isTrue);
        expect(
          oled.colorScheme.inverseSurface.computeLuminance(),
          greaterThan(0.05),
        );
        expect(
          oled.colorScheme.onInverseSurface.computeLuminance(),
          greaterThan(0.0),
        );
        expect(
          oled.colorScheme.inverseSurface.computeLuminance(),
          greaterThan(
            baseDark.colorScheme.inverseSurface.darken(0.5).computeLuminance(),
          ),
        );
        expect(
          oled.colorScheme.onInverseSurface.computeLuminance(),
          greaterThan(
            baseDark.colorScheme.onInverseSurface
                .darken(0.5)
                .computeLuminance(),
          ),
        );
      },
    );

    test(
      'Skeleton.blockColor returns surfaceContainerHigh for Pure Black OLED and onInverseSurface for Light/Dark',
      () {
        final lightScheme = _buildLightTheme().colorScheme;
        final darkScheme = _buildDarkTheme().colorScheme;
        final oledScheme = ThemeUtils.darkenTheme(_buildDarkTheme()).colorScheme;

        expect(oledScheme.surface, Colors.black);
        expect(lightScheme.surface, isNot(Colors.black));
        expect(darkScheme.surface, isNot(Colors.black));

        expect(
          Skeleton.blockColor(oledScheme),
          oledScheme.surfaceContainerHigh,
        );
        expect(_isNonZeroRgb(Skeleton.blockColor(oledScheme)), isTrue);

        expect(
          Skeleton.blockColor(lightScheme),
          lightScheme.onInverseSurface,
        );
        expect(
          Skeleton.blockColor(darkScheme),
          darkScheme.onInverseSurface,
        );
      },
    );

    testWidgets(
      'SpaceOpusSkeleton caches its aspect ratio stably across setState and theme rebuilds',
      (WidgetTester tester) async {
        final lightTheme = _buildLightTheme();
        final darkTheme = _buildDarkTheme();
        final oledTheme = ThemeUtils.darkenTheme(darkTheme);

        late StateSetter rebuildParent;
        var currentTheme = lightTheme;
        var tick = 0;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              rebuildParent = setState;
              return MaterialApp(
                theme: currentTheme,
                themeAnimationDuration: Duration.zero,
                home: Scaffold(
                  body: Column(
                    children: <Widget>[
                      Text('tick:$tick'),
                      const SizedBox(
                        width: 200,
                        child: SpaceOpusSkeleton(),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );

        expect(tester.takeException(), isNull);

        double readAspectRatio() {
          final aspect = tester.widget<AspectRatio>(
            find.descendant(
              of: find.byType(SpaceOpusSkeleton),
              matching: find.byType(AspectRatio),
            ),
          );
          return aspect.aspectRatio;
        }

        Color? readTopBlockColor() {
          final decorated = tester.widget<DecoratedBox>(
            find.descendant(
              of: find.descendant(
                of: find.byType(SpaceOpusSkeleton),
                matching: find.byType(AspectRatio),
              ),
              matching: find.byType(DecoratedBox),
            ),
          );
          return (decorated.decoration as BoxDecoration).color;
        }

        final initialRatio = readAspectRatio();
        // Range: 1 / (0.68 + 0.82) .. 1 / 0.68.
        expect(initialRatio, greaterThanOrEqualTo(1 / 1.5 - 1e-9));
        expect(initialRatio, lessThanOrEqualTo(1 / 0.68 + 1e-9));
        expect(readTopBlockColor(), Skeleton.blockColor(lightTheme.colorScheme));

        // Multiple setState rebuilds must keep the exact same cached aspectRatio.
        for (var i = 1; i <= 5; i++) {
          rebuildParent(() {
            tick = i;
          });
          await tester.pump();
          expect(find.text('tick:$i'), findsOneWidget);
          expect(readAspectRatio(), initialRatio);
        }

        // Theme rebuilds (Light -> Dark -> Pure Black OLED) must update block
        // color without re-rolling the cached aspectRatio.
        rebuildParent(() {
          currentTheme = darkTheme;
        });
        await tester.pump();
        expect(readAspectRatio(), initialRatio);
        expect(readTopBlockColor(), Skeleton.blockColor(darkTheme.colorScheme));

        rebuildParent(() {
          currentTheme = oledTheme;
        });
        await tester.pump();
        expect(readAspectRatio(), initialRatio);
        expect(readTopBlockColor(), Skeleton.blockColor(oledTheme.colorScheme));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FloatingNavigationBar renders cleanly in Light and Pure Black OLED with non-zero outline and indicator contrast',
      (WidgetTester tester) async {
        final lightTheme = _buildLightTheme();
        final oledTheme = ThemeUtils.darkenTheme(_buildDarkTheme());

        for (final entry in <(String, ThemeData, double, double)>[
          ('Light', lightTheme, 0.45, 0.70),
          ('OLED', oledTheme, 0.30, 0.45),
        ]) {
          final (label, theme, expectedOutlineAlpha, expectedIndicatorAlpha) =
              entry;
          var selected = 0;

          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              themeAnimationDuration: Duration.zero,
              home: Scaffold(
                body: Center(
                  child: FloatingNavigationBar(
                    selectedIndex: selected,
                    onDestinationSelected: (int index) => selected = index,
                    destinations: const <Widget>[
                      FloatingNavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: 'Home',
                      ),
                      FloatingNavigationDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: 'Mine',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull, reason: 'Render error in $label');

          // Inspect outer pill DecoratedBox outline and background.
          final outerDecoratedBox = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: find.byType(FloatingNavigationBar),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final outerDecoration =
              outerDecoratedBox.decoration as ShapeDecoration;
          final pillShape = outerDecoration.shape as RoundedSuperellipseBorder;

          expect(pillShape.side.width, greaterThan(0), reason: label);
          expect(
            pillShape.side.color.a,
            closeTo(expectedOutlineAlpha, 0.02),
            reason: '$label outline alpha',
          );
          expect(_isNonZeroRgb(pillShape.side.color), isTrue, reason: label);
          expect(outerDecoration.color, isNotNull, reason: label);

          // Inspect indicator contrast on the active destination.
          final indicators = tester
              .widgetList<NavigationIndicator>(
                find.byType(NavigationIndicator),
              )
              .toList();
          expect(indicators, hasLength(2), reason: label);
          for (final indicator in indicators) {
            final color = indicator.color;
            expect(color, isNotNull, reason: '$label indicator color');
            expect(
              color!.a,
              closeTo(expectedIndicatorAlpha, 0.02),
              reason: '$label indicator alpha',
            );
            expect(_isNonZeroRgb(color), isTrue, reason: label);
            expect(
              color,
              isNot(outerDecoration.color),
              reason: '$label indicator should contrast with pill background',
            );
          }

          // Tapping the second destination triggers callback cleanly.
          await tester.tap(find.text('Mine'));
          await tester.pump();
          expect(selected, 1, reason: '$label tap selection');
          expect(tester.takeException(), isNull, reason: label);
        }
      },
    );
  });

  group('Wave Z3: Isolate Offloading & Iterative Framing', () {
    late LiveMessageStream stream;

    setUp(() {
      stream = LiveMessageStream(
        streamToken: 'wave-z-token',
        roomId: 2002,
        uid: 99,
        servers: const <String>[],
      );
    });

    tearDown(() {
      stream.close();
    });

    test(
      'iterative _processingData handles malformed/truncated sub-packet headers cleanly without RangeError or stack overflow',
      () {
        final received = <dynamic>[];
        stream.addEventListener(received.add);

        // 1) Valid sub-frame followed by truncated sub-frame (totalSize > remaining).
        final truncatedTrailer = ByteData(20)
          ..setUint32(0, 128, Endian.big)
          ..setUint16(4, 16, Endian.big)
          ..setUint16(6, 0, Endian.big)
          ..setUint32(8, 5, Endian.big)
          ..setUint32(12, 1, Endian.big);
        final validPlusTruncated = BytesBuilder(copy: false)
          ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'BEFORE_TRUNC'}))
          ..add(truncatedTrailer.buffer.asUint8List());
        expect(
          () => stream.onData(validPlusTruncated.toBytes()),
          returnsNormally,
        );

        // 2) Valid sub-frame followed by totalSize < headerSize (8 < 16).
        final totalLessThanHeader = ByteData(16)
          ..setUint32(0, 8, Endian.big)
          ..setUint16(4, 16, Endian.big)
          ..setUint16(6, 0, Endian.big)
          ..setUint32(8, 5, Endian.big)
          ..setUint32(12, 1, Endian.big);
        final validPlusShortTotal = BytesBuilder(copy: false)
          ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'BEFORE_SHORT'}))
          ..add(totalLessThanHeader.buffer.asUint8List());
        expect(
          () => stream.onData(validPlusShortTotal.toBytes()),
          returnsNormally,
        );

        // 3) Valid sub-frame followed by totalSize == 0 (must break, never loop).
        final zeroTotalSize = ByteData(16)
          ..setUint32(0, 0, Endian.big)
          ..setUint16(4, 16, Endian.big)
          ..setUint16(6, 0, Endian.big)
          ..setUint32(8, 5, Endian.big)
          ..setUint32(12, 1, Endian.big);
        final validPlusZeroTotal = BytesBuilder(copy: false)
          ..add(_encodeJsonFrame(const <String, Object?>{'cmd': 'BEFORE_ZERO'}))
          ..add(zeroTotalSize.buffer.asUint8List());
        expect(
          () => stream.onData(validPlusZeroTotal.toBytes()),
          returnsNormally,
        );

        // 4) Standalone malformed headers.
        expect(() => stream.onData(zeroTotalSize.buffer.asUint8List()), returnsNormally);
        expect(
          () => stream.onData(totalLessThanHeader.buffer.asUint8List()),
          returnsNormally,
        );
        expect(
          () => stream.onData(truncatedTrailer.buffer.asUint8List()),
          returnsNormally,
        );

        // 5) Many concatenated sub-frames decoded iteratively without stack overflow.
        const batchCount = 500;
        final largeBatch = BytesBuilder(copy: false);
        for (var i = 0; i < batchCount; i++) {
          largeBatch.add(_encodeJsonFrame(<String, Object?>{'cmd': 'SEQ_$i'}));
        }
        expect(() => stream.onData(largeBatch.toBytes()), returnsNormally);

        expect(received, hasLength(3 + batchCount));
        expect((received[0] as Map)['cmd'], 'BEFORE_TRUNC');
        expect((received[1] as Map)['cmd'], 'BEFORE_SHORT');
        expect((received[2] as Map)['cmd'], 'BEFORE_ZERO');
        expect((received[3] as Map)['cmd'], 'SEQ_0');
        expect((received.last as Map)['cmd'], 'SEQ_${batchCount - 1}');
      },
    );

    test(
      'large zlib packet (>= 4096 bytes) decodes via compute() and preserves strict FIFO ordering before subsequent small packet',
      () async {
        final received = <String>[];
        final done = Completer<void>();

        stream.addEventListener((dynamic msg) {
          final cmd = (msg as Map)['cmd'] as String;
          received.add(cmd);
          if (cmd == 'SMALL_AFTER_ZLIB' && !done.isCompleted) {
            done.complete();
          }
        });

        final largeZlib = _buildLargeCompressedPacket(
          protocolVer: 2,
          minOuterBytes: 4096,
          tags: const <String>['ZLIB_1', 'ZLIB_2'],
        );
        expect(largeZlib.length, greaterThanOrEqualTo(4096));

        final smallUncompressed = _encodeJsonFrame(
          const <String, Object?>{'cmd': 'SMALL_AFTER_ZLIB'},
          protocolVer: 0,
        );

        stream
          ..onData(largeZlib)
          ..onData(smallUncompressed);

        // Because largeZlib went through async compute(), neither the large
        // packet nor the queued trailing small packet has dispatched synchronously.
        expect(received, isEmpty);

        await done.future.timeout(const Duration(seconds: 10));

        expect(
          received,
          const <String>['ZLIB_1', 'ZLIB_2', 'SMALL_AFTER_ZLIB'],
        );
      },
    );

    test(
      'large brotli packet (>= 2048 bytes) decodes via compute() and preserves strict FIFO ordering before subsequent small packets',
      () async {
        final received = <String>[];
        final done = Completer<void>();

        stream.addEventListener((dynamic msg) {
          final cmd = (msg as Map)['cmd'] as String;
          received.add(cmd);
          if (cmd == 'SMALL_AFTER_BROTLI_2' && !done.isCompleted) {
            done.complete();
          }
        });

        final largeBrotli = _buildLargeCompressedPacket(
          protocolVer: 3,
          minOuterBytes: 2048,
          tags: const <String>['BROTLI_1', 'BROTLI_2'],
        );
        expect(largeBrotli.length, greaterThanOrEqualTo(2048));

        final small1 = _encodeJsonFrame(
          const <String, Object?>{'cmd': 'SMALL_AFTER_BROTLI_1'},
          protocolVer: 0,
        );
        final small2 = _encodeJsonFrame(
          const <String, Object?>{'cmd': 'SMALL_AFTER_BROTLI_2'},
          protocolVer: 1,
        );

        stream
          ..onData(largeBrotli)
          ..onData(small1)
          ..onData(small2);

        expect(received, isEmpty);

        await done.future.timeout(const Duration(seconds: 10));

        expect(
          received,
          const <String>[
            'BROTLI_1',
            'BROTLI_2',
            'SMALL_AFTER_BROTLI_1',
            'SMALL_AFTER_BROTLI_2',
          ],
        );
      },
    );

    test(
      'ConfigArchive.export is async, produces valid ZIP bytes decodable by ZipDecoder, and round-trips with ConfigArchive.import',
      () async {
        // Seed deterministic state across setting, video, blacklist, and search.
        await GStorage.setting.put('waveZKey', 'waveZValue');
        await GStorage.video.put('waveZVideoBitrate', 4200);
        final seededBlackMids = <int>{10001, 20002};
        GlobalData().blackMids
          ..clear()
          ..addAll(seededBlackMids);
        Pref.blackMids = Set<int>.of(seededBlackMids);
        await GStorage.historyWord.put('cacheList', <String>['flutter', 'ohos']);

        // Export asynchronously via OutputMemoryStream.
        final out = OutputMemoryStream();
        final Future<void> exportFuture = ConfigArchive.export(out);
        expect(exportFuture, isA<Future<void>>());
        await exportFuture;
        final zipBytes = out.getBytes();
        out.closeSync();

        expect(zipBytes, isNotEmpty);

        // Verify valid ZIP structure with ZipDecoder.
        final decodedArchive = ZipDecoder().decodeBytes(zipBytes);
        final fileNames = decodedArchive.files.map((ArchiveFile f) => f.name).toSet();
        expect(
          fileNames,
          containsAll(<String>[
            ConfigArchive.metaFileName,
            ConfigArchive.settingFileName,
            ConfigArchive.accountFileName,
            ConfigArchive.blacklistFileName,
            ConfigArchive.searchFileName,
          ]),
        );

        final metaFile = decodedArchive.find(ConfigArchive.metaFileName)!;
        final metaJson =
            jsonDecode(utf8.decode(metaFile.content)) as Map<String, dynamic>;
        expect(metaJson['type'], 'data_archive');
        expect(metaJson['formatVersion'], isA<int>());

        final settingFile = decodedArchive.find(ConfigArchive.settingFileName)!;
        final settingJson =
            jsonDecode(utf8.decode(settingFile.content)) as Map<String, dynamic>;
        expect((settingJson['setting'] as Map)['waveZKey'], 'waveZValue');
        expect((settingJson['video'] as Map)['waveZVideoBitrate'], 4200);

        // Mutate state, then import exported ZIP and verify full round-trip restore.
        await GStorage.setting.delete('waveZKey');
        await GStorage.video.delete('waveZVideoBitrate');
        GlobalData().blackMids.clear();
        Pref.blackMids = <int>{};
        await GStorage.historyWord.put('cacheList', <String>['cleared']);

        var warningCalls = 0;
        final importErrorLog = await ConfigArchive.import(
          zipBytes,
          onWarning: (_) async {
            warningCalls++;
            return true;
          },
        );

        expect(warningCalls, 0);
        expect(importErrorLog, isEmpty);
        expect(GStorage.setting.get('waveZKey'), 'waveZValue');
        expect(GStorage.video.get('waveZVideoBitrate'), 4200);
        expect(Pref.blackMids, containsAll(<int>[10001, 20002]));
        expect(GlobalData().blackMids, containsAll(<int>[10001, 20002]));
        expect(
          GStorage.historyWord.get('cacheList'),
          const <String>['flutter', 'ohos'],
        );
      },
    );

    test(
      'ConfigArchive.import rejects invalid archive missing meta.json with UnsupportedError',
      () async {
        final emptyArchive = Archive()
          ..addFile(ArchiveFile.string('unrelated.txt', 'hello'));
        final raw = ZipEncoder().encode(emptyArchive);
        final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);

        await expectLater(
          ConfigArchive.import(bytes, onWarning: (_) async => true),
          throwsA(isA<UnsupportedError>()),
        );
      },
    );
  });

  group('Wave Z4: feed_back.dart haptic feedback helpers', () {
    final recordedCalls = <MethodCall>[];

    setUp(() {
      recordedCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            recordedCalls.add(call);
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    test(
      'feedBack(), feedBackLight(), feedBackMedium(), and feedBackSelection() execute cleanly without throwing',
      () async {
        final originalEnable = enableFeedback;
        try {
          enableFeedback = true;
          expect(feedBack, returnsNormally);
          expect(feedBackLight, returnsNormally);
          expect(feedBackMedium, returnsNormally);
          expect(feedBackSelection, returnsNormally);

          // Allow platform channel calls to flush.
          await Future<void>.delayed(Duration.zero);
          expect(
            recordedCalls
                .where((MethodCall c) => c.method == 'HapticFeedback.vibrate')
                .length,
            greaterThanOrEqualTo(4),
          );

          recordedCalls.clear();
          enableFeedback = false;
          expect(feedBack, returnsNormally);
          expect(feedBackLight, returnsNormally);
          expect(feedBackMedium, returnsNormally);
          expect(feedBackSelection, returnsNormally);

          await Future<void>.delayed(Duration.zero);
          expect(recordedCalls, isEmpty);
        } finally {
          enableFeedback = originalEnable;
        }
      },
    );
  });
}
