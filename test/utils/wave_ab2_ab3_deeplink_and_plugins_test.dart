import 'dart:io';

import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

// Directly import the HarmonyOS plugin implementations under ohos_plugins/ so
// both root `flutter analyze` and `.ohos_ephemeral` `flutter test` target the
// OHOS implementations rather than upstream pub-cache packages.
// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/flutter_volume_controller/lib/src/flutter_volume_controller_ohos.dart';
import '../../ohos_plugins/screen_brightness_platform_interface/lib/src/screen_brightness_ohos.dart';

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

Future<void> _emitEvent(String channelName, Object? payload) async {
  await _messenger.handlePlatformMessage(
    channelName,
    const StandardMethodCodec().encodeSuccessEnvelope(payload),
    (_) {},
  );
  await Future<void>.delayed(Duration.zero);
}

Future<void> _emitErrorEvent(
  String channelName, {
  String code = 'ERROR',
  String message = 'simulated native error',
}) async {
  await _messenger.handlePlatformMessage(
    channelName,
    const StandardMethodCodec().encodeErrorEnvelope(
      code: code,
      message: message,
    ),
    (_) {},
  );
  await Future<void>.delayed(Duration.zero);
}

Future<void> _emitEndOfStream(String channelName) async {
  await _messenger.handlePlatformMessage(channelName, null, (_) {});
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveTempDir;

  setUpAll(() async {
    hiveTempDir = await Directory.systemTemp.createTemp('piliplus_wave_ab2_');
    Hive.init(hiveTempDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    if (hiveTempDir.existsSync()) {
      hiveTempDir.deleteSync(recursive: true);
    }
  });

  const deviceChannel = MethodChannel('com.piliplus.harmony/device');
  const nativeChannel = MethodChannel('com.piliplus.harmony/native');
  const volumeEventMethodChannel = MethodChannel('com.piliplus.harmony/volume');

  tearDown(() {
    FlutterVolumeController.removeListener();
    _messenger
      ..setMockMethodCallHandler(deviceChannel, null)
      ..setMockMethodCallHandler(nativeChannel, null)
      ..setMockMethodCallHandler(volumeEventMethodChannel, null);
  });

  group('IdUtils Base58 & bounds (Wave AB2)', () {
    test(
      'bvRegex and bvRegexExact reject non-Base58 characters and match valid Base58',
      () {
        const invalidNonBase58 = <String>[
          'BV1000000000',
          'BV1O00000000',
          'BV1I00000000',
          'BV1l00000000',
          'BV1011111111',
          'BV1O11111111',
          'BV1I11111111',
          'BV1l11111111',
        ];

        for (final invalid in invalidNonBase58) {
          expect(
            IdUtils.bvRegex.hasMatch(invalid),
            isFalse,
            reason: 'bvRegex should reject $invalid',
          );
          expect(
            IdUtils.bvRegexExact.hasMatch(invalid),
            isFalse,
            reason: 'bvRegexExact should reject $invalid',
          );
        }

        const validBvs = <String>[
          'BV1xx411c7mD',
          'bv1xx411c7mD',
          'Bv1xx411c7mD',
          'bV1xx411c7mD',
        ];

        for (final valid in validBvs) {
          expect(
            IdUtils.bvRegex.hasMatch(valid),
            isTrue,
            reason: 'bvRegex should match $valid',
          );
          expect(
            IdUtils.bvRegexExact.hasMatch(valid),
            isTrue,
            reason: 'bvRegexExact should match $valid',
          );
        }

        expect(
          IdUtils.bvRegex.firstMatch('video/BV1xx411c7mD?p=1')?.group(0),
          'BV1xx411c7mD',
        );
        expect(
          IdUtils.bvRegexExact.hasMatch('video/BV1xx411c7mD'),
          isFalse,
        );
      },
    );

    test(
      'tryBv2av returns null for invalid inputs and valid positive int for valid BV; '
      'bv2av throws ArgumentError',
      () {
        const invalidInputs = <String>[
          'BV1000000000',
          'BV1O00000000',
          'BV1I00000000',
          'BV1l00000000',
          'BV1O11111111',
          'BV1xx',
          '',
          'BV1xx411c7mD1',
          'AV170001',
        ];

        for (final invalid in invalidInputs) {
          expect(
            IdUtils.tryBv2av(invalid),
            isNull,
            reason: 'tryBv2av should return null for "$invalid"',
          );
          expect(
            () => IdUtils.bv2av(invalid),
            throwsA(isA<ArgumentError>()),
            reason: 'bv2av should throw ArgumentError for "$invalid"',
          );
        }

        final aidUpper = IdUtils.tryBv2av('BV1xx411c7mD');
        final aidLower = IdUtils.tryBv2av('bv1xx411c7mD');
        expect(aidUpper, isNotNull);
        expect(aidUpper, greaterThan(0));
        expect(aidLower, aidUpper);
        expect(IdUtils.bv2av('BV1xx411c7mD'), aidUpper);
        expect(IdUtils.tryAv2bv(aidUpper!), 'BV1xx411c7mD');
      },
    );

    test(
      'tryAv2bv returns null for negative aid and aid >= MAX_AID, and round-trips valid aid',
      () {
        expect(IdUtils.tryAv2bv(-1), isNull);
        expect(IdUtils.tryAv2bv(-170001), isNull);
        expect(IdUtils.tryAv2bv(IdUtils.MAX_AID), isNull);
        expect(IdUtils.tryAv2bv(IdUtils.MAX_AID + 1), isNull);

        expect(() => IdUtils.av2bv(-1), throwsA(isA<ArgumentError>()));
        expect(
          () => IdUtils.av2bv(IdUtils.MAX_AID),
          throwsA(isA<ArgumentError>()),
        );

        final bv170001 = IdUtils.tryAv2bv(170001);
        expect(bv170001, isNotNull);
        expect(IdUtils.bvRegexExact.hasMatch(bv170001!), isTrue);
        expect(IdUtils.tryBv2av(bv170001), 170001);
        expect(IdUtils.av2bv(170001), bv170001);

        // Edge valid bounds: 0 and MAX_AID - 1.
        for (final aid in <int>[0, 1, IdUtils.MAX_AID - 1]) {
          final bv = IdUtils.tryAv2bv(aid);
          expect(bv, isNotNull, reason: 'tryAv2bv($aid) should succeed');
          expect(IdUtils.tryBv2av(bv!), aid);
        }
      },
    );

    test('matchAvorBv rejects non-Base58 BV strings cleanly', () {
      const invalidInputs = <String?>[
        null,
        '',
        'BV1000000000',
        'BV1O00000000',
        'BV1I00000000',
        'BV1l00000000',
        'https://www.bilibili.com/video/BV1O11111111',
        'https://www.bilibili.com/video/BV1I11111111',
        'https://www.bilibili.com/video/BV1l11111111',
        'av${IdUtils.MAX_AID}',
      ];

      for (final input in invalidInputs) {
        final res = IdUtils.matchAvorBv(input: input);
        expect(res.av, isNull, reason: 'av should be null for "$input"');
        expect(res.bv, isNull, reason: 'bv should be null for "$input"');
        expect(res.isNotEmpty, isFalse);
      }

      final validBv = IdUtils.matchAvorBv(
        input: 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
      );
      expect(validBv.av, isNull);
      expect(validBv.bv, 'BV1xx411c7mD');
      expect(validBv.isNotEmpty, isTrue);

      final validAv = IdUtils.matchAvorBv(input: 'av170001');
      expect(validAv.av, 170001);
      expect(validAv.bv, isNull);
      expect(validAv.isNotEmpty, isTrue);
    });
  });

  group('PiliScheme progress guards, host spoofing & whitespace (Wave AB2)', () {
    testWidgets(
      'routePush handles ?t=NaN, ?t=Infinity, ?t=-5, start_progress=-100 without UnsupportedError',
      (WidgetTester tester) async {
        addTearDown(Get.reset);

        final capturedVideoArgs = <Map<dynamic, dynamic>>[];

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: '/',
            getPages: <GetPage<dynamic>>[
              GetPage<dynamic>(
                name: '/',
                page: () => const SizedBox.shrink(),
              ),
              GetPage<dynamic>(
                name: '/videoV',
                page: () {
                  final args = Get.arguments;
                  if (args is Map) {
                    capturedVideoArgs.add(Map<dynamic, dynamic>.from(args));
                  }
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        );

        const nonFiniteOrNegativeQueries = <String>[
          'bilibili://video/170001?cid=12345&t=NaN',
          'bilibili://video/170001?cid=12345&t=Infinity',
          'bilibili://video/170001?cid=12345&t=-Infinity',
          'bilibili://video/170001?cid=12345&t=1e308',
          'bilibili://video/170001?cid=12345&t=-5',
          'bilibili://video/170001?cid=12345&start_progress=-100',
          'bilibili://video/170001?cid=12345&dm_progress=-500',
        ];

        for (final raw in nonFiniteOrNegativeQueries) {
          capturedVideoArgs.clear();
          final pushed = await PiliScheme.routePush(
            Uri.parse(raw),
            selfHandle: true,
          );
          await tester.pumpAndSettle();

          expect(pushed, isTrue, reason: 'Expected routePush true for $raw');
          expect(capturedVideoArgs, hasLength(1), reason: 'Route for $raw');
          expect(
            capturedVideoArgs.single['progress'],
            isNull,
            reason: 'Expected null progress for $raw',
          );
        }

        // Valid finite non-negative progress values continue to parse cleanly.
        final validCases = <(String, int)>[
          ('bilibili://video/170001?cid=12345&t=12.5', 12500),
          ('bilibili://video/170001?cid=12345&start_progress=4500', 4500),
          ('bilibili://video/170001?cid=12345&dm_progress=5000', 2000),
          ('bilibili://video/170001?cid=12345&dm_progress=1000', 0),
        ];

        for (final (raw, expectedProgress) in validCases) {
          capturedVideoArgs.clear();
          final pushed = await PiliScheme.routePush(
            Uri.parse(raw),
            selfHandle: true,
          );
          await tester.pumpAndSettle();

          expect(pushed, isTrue, reason: 'Expected routePush true for $raw');
          expect(capturedVideoArgs, hasLength(1));
          expect(
            capturedVideoArgs.single['progress'],
            expectedProgress,
            reason: 'Expected progress $expectedProgress for $raw',
          );
        }
      },
    );

    test(
      'routePush rejects lookalike spoofed hosts with selfHandle=true without misclassifying as bilibili.com',
      () async {
        const spoofedUrls = <String>[
          'https://bilibili.com.evil.org/video/BV1xx411c7mD',
          'https://not-bilibili.com/video/BV1xx411c7mD',
          'https://space.bilibili.com.attacker.net/12345',
          'https://live.bilibili.com.evil.org/12345',
          'https://b23.tv.evil.org/abcdef',
          'https://not-b23.tv/abcdef',
          'https://evil-bili2233.cn/abcdef',
        ];

        for (final raw in spoofedUrls) {
          final result = await PiliScheme.routePush(
            Uri.parse(raw),
            selfHandle: true,
          );
          expect(
            result,
            isFalse,
            reason: 'Spoofed host should not match internal route: $raw',
          );
        }
      },
    );

    testWidgets(
      'routePush falls back to webview (not videoV) for spoofed hosts when selfHandle=false',
      (WidgetTester tester) async {
        addTearDown(Get.reset);

        final visitedRoutes = <String>[];

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: '/',
            getPages: <GetPage<dynamic>>[
              GetPage<dynamic>(
                name: '/',
                page: () => const SizedBox.shrink(),
              ),
              GetPage<dynamic>(
                name: '/videoV',
                page: () {
                  visitedRoutes.add('/videoV');
                  return const SizedBox.shrink();
                },
              ),
              GetPage<dynamic>(
                name: '/webview',
                page: () {
                  visitedRoutes.add('/webview');
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        );

        const spoofedHosts = <String>[
          'https://bilibili.com.evil.org/video/BV1xx411c7mD',
          'https://not-bilibili.com/video/BV1xx411c7mD',
        ];

        for (final raw in spoofedHosts) {
          visitedRoutes.clear();
          final result = await PiliScheme.routePush(
            Uri.parse(raw),
            selfHandle: false,
          );
          await tester.pumpAndSettle();

          expect(result, isFalse, reason: 'Expected false for $raw');
          expect(
            visitedRoutes,
            orderedEquals(const <String>['/webview']),
            reason: 'Spoofed host $raw must fall back to /webview, not /videoV',
          );
        }
      },
    );

    testWidgets(
      'routePushFromUrl handles whitespace-only and padded URLs safely',
      (WidgetTester tester) async {
        addTearDown(Get.reset);

        final capturedVideoArgs = <Map<dynamic, dynamic>>[];

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: '/',
            getPages: <GetPage<dynamic>>[
              GetPage<dynamic>(
                name: '/',
                page: () => const SizedBox.shrink(),
              ),
              GetPage<dynamic>(
                name: '/videoV',
                page: () {
                  final args = Get.arguments;
                  if (args is Map) {
                    capturedVideoArgs.add(Map<dynamic, dynamic>.from(args));
                  }
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        );

        expect(await PiliScheme.routePushFromUrl('   '), isFalse);
        expect(await PiliScheme.routePushFromUrl('\t\n  '), isFalse);
        expect(await PiliScheme.routePushFromUrl(''), isFalse);
        expect(
          await PiliScheme.routePushFromUrl(
            '  https://bilibili.com.evil.org/video/BV1xx411c7mD  ',
            selfHandle: true,
          ),
          isFalse,
        );

        final paddedResult = await PiliScheme.routePushFromUrl(
          '  bilibili://video/170001?cid=12345&t=NaN  ',
          selfHandle: true,
        );
        await tester.pumpAndSettle();

        expect(paddedResult, isTrue);
        expect(capturedVideoArgs, hasLength(1));
        expect(capturedVideoArgs.single['progress'], isNull);
      },
    );
  });

  group('FlutterVolumeController OHOS NaN guards & stream recovery (Wave AB3)', () {
    test(
      'setVolume(NaN / Infinity / -Infinity) does not invoke native channel or poison cached volume',
      () async {
        final recordedSetVolumes = <Object?>[];
        var nativeChannelCalled = false;
        double? mockHostVolume;

        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) {
            if (call.method == 'setVolume') {
              recordedSetVolumes.add(call.arguments);
              return Future<Object?>.value();
            }
            if (call.method == 'getVolume') {
              return Future<Object?>.value(mockHostVolume);
            }
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(nativeChannel, (MethodCall call) {
            nativeChannelCalled = true;
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(
            volumeEventMethodChannel,
            (MethodCall call) => Future<Object?>.value(),
          );

        // Seed a known finite cached volume.
        await FlutterVolumeController.setVolume(0.65);
        expect(recordedSetVolumes, hasLength(1));
        recordedSetVolumes.clear();

        final listenerEvents = <double>[];
        FlutterVolumeController.addListener(
          listenerEvents.add,
          emitOnStart: false,
        );

        await FlutterVolumeController.setVolume(double.nan);
        await FlutterVolumeController.setVolume(double.infinity);
        await FlutterVolumeController.setVolume(double.negativeInfinity);
        await Future<void>.delayed(Duration.zero);

        expect(recordedSetVolumes, isEmpty);
        expect(nativeChannelCalled, isFalse);
        expect(listenerEvents, isEmpty);

        // Host returning null exposes cached _lastVolume directly.
        mockHostVolume = null;
        final cached = await FlutterVolumeController.getVolume();
        expect(cached, isNotNull);
        expect(cached!.isFinite, isTrue);
        expect(cached, closeTo(0.65, 1e-6));
      },
    );

    test(
      'getVolume and native volume EventChannel ignore NaN / Infinity without poisoning cache',
      () async {
        double? hostVolume = 0.42;

        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) {
            if (call.method == 'getVolume') {
              return Future<Object?>.value(hostVolume);
            }
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(
            volumeEventMethodChannel,
            (MethodCall call) => Future<Object?>.value(),
          );

        expect(await FlutterVolumeController.getVolume(), closeTo(0.42, 1e-6));

        // Non-finite host getVolume responses must not poison _lastVolume.
        hostVolume = double.nan;
        expect(await FlutterVolumeController.getVolume(), closeTo(0.42, 1e-6));
        hostVolume = double.infinity;
        expect(await FlutterVolumeController.getVolume(), closeTo(0.42, 1e-6));

        // Non-finite native EventChannel events must be dropped.
        final received = <double>[];
        FlutterVolumeController.addListener(received.add, emitOnStart: false);

        await _emitEvent(volumeEventMethodChannel.name, double.nan);
        await _emitEvent(volumeEventMethodChannel.name, double.infinity);
        await _emitEvent(
          volumeEventMethodChannel.name,
          double.negativeInfinity,
        );

        expect(received, isEmpty);
        hostVolume = null;
        expect(await FlutterVolumeController.getVolume(), closeTo(0.42, 1e-6));
      },
    );

    test(
      'native volume EventChannel recovers cleanly after onError and onDone',
      () async {
        var listenCalls = 0;

        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) {
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(volumeEventMethodChannel, (
            MethodCall call,
          ) {
            if (call.method == 'listen') {
              listenCalls++;
            }
            return Future<Object?>.value();
          });

        // Initial subscription.
        final firstEvents = <double>[];
        FlutterVolumeController.addListener(
          firstEvents.add,
          emitOnStart: false,
        );
        expect(listenCalls, 1);

        // Simulate native EventChannel error: should clear dead subscription.
        await _emitErrorEvent(volumeEventMethodChannel.name);

        // Re-adding a listener must re-subscribe to the native EventChannel.
        final afterErrorEvents = <double>[];
        FlutterVolumeController.addListener(
          afterErrorEvents.add,
          emitOnStart: false,
        );
        expect(listenCalls, 2);

        await _emitEvent(volumeEventMethodChannel.name, 0.33);
        expect(afterErrorEvents, orderedEquals(const <double>[0.33]));

        // Simulate native EventChannel end-of-stream (onDone).
        await _emitEndOfStream(volumeEventMethodChannel.name);

        // Re-adding a listener must re-subscribe again and deliver new events.
        final afterDoneEvents = <double>[];
        FlutterVolumeController.addListener(
          afterDoneEvents.add,
          emitOnStart: false,
        );
        expect(listenCalls, 3);

        await _emitEvent(volumeEventMethodChannel.name, 0.77);
        expect(afterDoneEvents, orderedEquals(const <double>[0.77]));
      },
    );
  });

  group('MethodChannelScreenBrightness OHOS NaN guards (Wave AB3)', () {
    test(
      'setSystemScreenBrightness(NaN / Infinity) and setApplicationScreenBrightness(NaN / Infinity) '
      'do not invoke native channel or poison cached brightness',
      () async {
        final brightness = MethodChannelScreenBrightness();
        addTearDown(() => brightness.setAutoReset(false));

        final recordedSets = <Object?>[];
        var nativeChannelCalled = false;
        double? mockHostBrightness;

        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) {
            if (call.method == 'setBrightness') {
              recordedSets.add(call.arguments);
              return Future<Object?>.value();
            }
            if (call.method == 'getBrightness') {
              return Future<Object?>.value(mockHostBrightness);
            }
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(nativeChannel, (MethodCall call) {
            nativeChannelCalled = true;
            return Future<Object?>.value();
          });

        final sysEvents = <double>[];
        final appEvents = <double>[];
        final sysSub = brightness.onSystemScreenBrightnessChanged.listen(
          sysEvents.add,
        );
        final appSub = brightness.onApplicationScreenBrightnessChanged.listen(
          appEvents.add,
        );
        addTearDown(sysSub.cancel);
        addTearDown(appSub.cancel);

        // Calling with non-finite values on a fresh instance must be a complete no-op.
        await brightness.setSystemScreenBrightness(double.nan);
        await brightness.setSystemScreenBrightness(double.infinity);
        await brightness.setSystemScreenBrightness(double.negativeInfinity);
        await brightness.setApplicationScreenBrightness(double.nan);
        await brightness.setApplicationScreenBrightness(double.infinity);
        await brightness.setApplicationScreenBrightness(double.negativeInfinity);
        await Future<void>.delayed(Duration.zero);

        expect(recordedSets, isEmpty);
        expect(nativeChannelCalled, isFalse);
        expect(sysEvents, isEmpty);
        expect(appEvents, isEmpty);
        expect(await brightness.hasApplicationScreenBrightnessChanged, isFalse);
        expect(await brightness.system, closeTo(0.5, 1e-6));
        expect(await brightness.application, closeTo(0.5, 1e-6));

        // Seed a valid finite brightness, then repeat non-finite calls.
        await brightness.setApplicationScreenBrightness(0.7);
        await Future<void>.delayed(Duration.zero);
        expect(recordedSets, hasLength(1));
        expect(appEvents, orderedEquals(const <double>[0.7]));
        recordedSets.clear();
        appEvents.clear();

        await brightness.setSystemScreenBrightness(double.nan);
        await brightness.setApplicationScreenBrightness(double.infinity);
        await Future<void>.delayed(Duration.zero);

        expect(recordedSets, isEmpty);
        expect(nativeChannelCalled, isFalse);
        expect(sysEvents, isEmpty);
        expect(appEvents, isEmpty);

        final appVal = await brightness.application;
        final sysVal = await brightness.system;
        expect(appVal.isFinite, isTrue);
        expect(appVal, closeTo(0.7, 1e-6));
        expect(sysVal.isFinite, isTrue);
        expect(sysVal, closeTo(0.7, 1e-6));
      },
    );

    test(
      'host getBrightness returning NaN / Infinity does not poison cached brightness',
      () async {
        final brightness = MethodChannelScreenBrightness();
        addTearDown(() => brightness.setAutoReset(false));

        double? mockHostBrightness = 0.62;
        _messenger.setMockMethodCallHandler(deviceChannel, (MethodCall call) {
          if (call.method == 'getBrightness') {
            return Future<Object?>.value(mockHostBrightness);
          }
          return Future<Object?>.value();
        });

        expect(await brightness.system, closeTo(0.62, 1e-6));

        mockHostBrightness = double.nan;
        final afterNan = await brightness.system;
        expect(afterNan.isFinite, isTrue);
        expect(afterNan, closeTo(0.62, 1e-6));

        mockHostBrightness = double.infinity;
        final afterInf = await brightness.application;
        expect(afterInf.isFinite, isTrue);
        expect(afterInf, closeTo(0.62, 1e-6));
      },
    );
  });
}
