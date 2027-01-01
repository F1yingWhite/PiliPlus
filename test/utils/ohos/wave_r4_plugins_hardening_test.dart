import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Directly import the HarmonyOS plugin implementations under ohos_plugins/ so
// both root `flutter analyze` and `.ohos_ephemeral` `flutter test` target the
// OHOS implementations rather than upstream pub-cache packages.
// ignore_for_file: avoid_relative_lib_imports
import '../../../ohos_plugins/flutter_volume_controller/lib/src/flutter_volume_controller_ohos.dart';
import '../../../ohos_plugins/native_device_orientation/lib/src/native_device_orientation_ohos.dart';
import '../../../ohos_plugins/saver_gallery/lib/src/saver_gallery_ohos.dart';
import '../../../ohos_plugins/screen_brightness_platform_interface/lib/src/screen_brightness_ohos.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deviceChannel = MethodChannel('com.piliplus.harmony/device');
  const nativeChannel = MethodChannel('com.piliplus.harmony/native');
  const mediaExportChannel = MethodChannel('com.piliplus.harmony/media_export');
  const volumeEventMethodChannel = MethodChannel('com.piliplus.harmony/volume');
  const orientationEventMethodChannel = MethodChannel(
    'com.piliplus.harmony/orientation',
  );

  tearDown(() {
    FlutterVolumeController.removeListener();
    _messenger
      ..setMockMethodCallHandler(deviceChannel, null)
      ..setMockMethodCallHandler(nativeChannel, null)
      ..setMockMethodCallHandler(mediaExportChannel, null)
      ..setMockMethodCallHandler(volumeEventMethodChannel, null)
      ..setMockMethodCallHandler(orientationEventMethodChannel, null);
  });

  group('ScreenBrightnessOhos (MethodChannelScreenBrightness)', () {
    test(
      'concurrent resetApplicationScreenBrightness and setApplicationScreenBrightness(0.8) '
      'keeps 0.8 and prevents stale reset read from clobbering _lastKnownBrightness',
      () async {
        final brightness = MethodChannelScreenBrightness();
        addTearDown(() => brightness.setAutoReset(false));

        final staleGetBrightnessCompleter = Completer<double?>();
        var returnNullForSubsequentGets = false;
        final recordedSets = <double>[];

        _messenger.setMockMethodCallHandler(deviceChannel, (MethodCall call) {
          switch (call.method) {
            case 'setBrightness':
              final args = call.arguments as Map<Object?, Object?>;
              recordedSets.add((args['brightness'] as num).toDouble());
              return Future<Object?>.value();
            case 'getBrightness':
              if (returnNullForSubsequentGets) {
                return Future<Object?>.value();
              }
              return staleGetBrightnessCompleter.future;
          }
          return Future<Object?>.value();
        });

        final emitted = <double>[];
        final sub = brightness.onApplicationScreenBrightnessChanged.listen(
          emitted.add,
        );
        addTearDown(sub.cancel);

        // Start reset: setBrightness(-1.0) finishes immediately, then awaits getBrightness().
        final resetFuture = brightness.resetApplicationScreenBrightness();
        await Future<void>.delayed(Duration.zero);

        // While reset's getBrightness() is still in flight, set brightness to 0.8.
        await brightness.setApplicationScreenBrightness(0.8);

        // Now resolve the stale reset read with 0.25.
        returnNullForSubsequentGets = true;
        staleGetBrightnessCompleter.complete(0.25);
        await resetFuture;

        expect(recordedSets, orderedEquals(const <double>[-1.0, 0.8]));
        expect(await brightness.application, closeTo(0.8, 1e-6));
        expect(await brightness.hasApplicationScreenBrightnessChanged, isTrue);
        // Subsequent getBrightness returns null, so `system` returns _lastKnownBrightness.
        expect(await brightness.system, closeTo(0.8, 1e-6));
        expect(emitted, orderedEquals(const <double>[0.8]));
      },
    );

    test(
      'setApplicationScreenBrightness(0.8) during pending reset setBrightness(-1.0) '
      'skips stale follow-up getBrightness completely',
      () async {
        final brightness = MethodChannelScreenBrightness();
        addTearDown(() => brightness.setAutoReset(false));

        final resetSetCompleter = Completer<Object?>();
        var getBrightnessCalls = 0;

        _messenger.setMockMethodCallHandler(deviceChannel, (MethodCall call) {
          switch (call.method) {
            case 'setBrightness':
              final args = call.arguments as Map<Object?, Object?>;
              if ((args['brightness'] as num).toDouble() < 0) {
                return resetSetCompleter.future;
              }
              return Future<Object?>.value();
            case 'getBrightness':
              getBrightnessCalls++;
              return Future<Object?>.value(0.2);
          }
          return Future<Object?>.value();
        });

        final resetFuture = brightness.resetApplicationScreenBrightness();
        await Future<void>.delayed(Duration.zero);

        await brightness.setApplicationScreenBrightness(0.8);

        resetSetCompleter.complete();
        await resetFuture;

        expect(getBrightnessCalls, 0);
        expect(await brightness.application, closeTo(0.8, 1e-6));
        expect(await brightness.hasApplicationScreenBrightnessChanged, isTrue);
      },
    );
  });

  group('FlutterVolumeControllerOhos (FlutterVolumeController)', () {
    test(
      'getVolume() overlapping setVolume(0.6) does not overwrite _lastVolume with stale response',
      () async {
        final staleGetCompleter = Completer<double?>();
        var returnNullForSubsequentGets = false;

        _messenger.setMockMethodCallHandler(deviceChannel, (MethodCall call) {
          switch (call.method) {
            case 'getVolume':
              if (returnNullForSubsequentGets) {
                return Future<Object?>.value();
              }
              return staleGetCompleter.future;
            case 'setVolume':
              return Future<Object?>.value();
          }
          return Future<Object?>.value();
        });

        final staleGetFuture = FlutterVolumeController.getVolume();
        await Future<void>.delayed(Duration.zero);

        await FlutterVolumeController.setVolume(0.6);

        returnNullForSubsequentGets = true;
        staleGetCompleter.complete(0.2);
        final staleResult = await staleGetFuture;

        expect(staleResult, closeTo(0.6, 1e-6));
        // Subsequent getVolume returns null, exposing cached _lastVolume directly.
        expect(await FlutterVolumeController.getVolume(), closeTo(0.6, 1e-6));
      },
    );

    test(
      'addListener swap does not throw, suppresses stale emitOnStart, and routes updates cleanly',
      () async {
        final firstGetCompleter = Completer<double?>();
        var getCalls = 0;

        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) {
            switch (call.method) {
              case 'getVolume':
                getCalls++;
                if (getCalls == 1) {
                  return firstGetCompleter.future;
                }
                return Future<Object?>.value(0.4);
              case 'setVolume':
                return Future<Object?>.value();
            }
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(
            volumeEventMethodChannel,
            (MethodCall call) => Future<Object?>.value(),
          );

        final firstEvents = <double>[];
        final secondEvents = <double>[];

        final firstSub = FlutterVolumeController.addListener(
          firstEvents.add,
          emitOnStart: true,
        );
        expect(firstSub, isNotNull);

        // Immediately swap to a second listener while first emitOnStart is still pending.
        StreamSubscription<double>? secondSub;
        expect(
          () {
            secondSub = FlutterVolumeController.addListener(
              secondEvents.add,
              emitOnStart: true,
            );
          },
          returnsNormally,
        );
        expect(secondSub, isNotNull);

        firstGetCompleter.complete(0.15);
        await Future<void>.delayed(Duration.zero);

        expect(firstEvents, isEmpty);
        expect(secondEvents, orderedEquals(const <double>[0.4]));

        await FlutterVolumeController.setVolume(0.75);
        await Future<void>.delayed(Duration.zero);

        expect(firstEvents, isEmpty);
        expect(secondEvents, orderedEquals(const <double>[0.4, 0.75]));

        // Native volume event outside echo tolerance should reach only the new listener.
        await _emitEvent(volumeEventMethodChannel.name, 0.2);

        expect(firstEvents, isEmpty);
        expect(secondEvents, orderedEquals(const <double>[0.4, 0.75, 0.2]));

        FlutterVolumeController.removeListener();
      },
    );
  });

  group('NativeDeviceOrientationOhos (MethodChannelNativeDeviceOrientation)', () {
    test(
      'orientation() queries host instead of returning stale default before first native event arrives',
      () async {
        final plugin = MethodChannelNativeDeviceOrientation();
        var getOrientationCalls = 0;

        _messenger
          ..setMockMethodCallHandler(deviceChannel, (MethodCall call) {
            if (call.method == 'getOrientation') {
              getOrientationCalls++;
              return Future<Object?>.value('landscapeLeft');
            }
            return Future<Object?>.value();
          })
          ..setMockMethodCallHandler(
            orientationEventMethodChannel,
            (MethodCall call) => Future<Object?>.value(),
          );

        final received = <OrientationParams>[];
        final sub = plugin
            .onOrientationChanged(
              defaultOrientation: DeviceOrientation.portraitUp,
            )
            .listen(received.add);
        addTearDown(sub.cancel);

        // Native subscription is active, but no native event has arrived yet.
        final beforeEvent = await plugin.orientation(
          defaultOrientation: DeviceOrientation.portraitUp,
        );
        expect(beforeEvent, DeviceOrientation.landscapeLeft);
        expect(getOrientationCalls, 1);

        // Once a native event arrives, orientation(useSensor: true) serves the
        // live cached sensor orientation, while useSensor: false still queries host.
        await _emitEvent(
          orientationEventMethodChannel.name,
          const <String, Object?>{
            'orientation': 'landscapeRight',
            'isAutoRotate': true,
          },
        );
        expect(received, hasLength(1));

        final afterEventSensor = await plugin.orientation(
          useSensor: true,
          defaultOrientation: DeviceOrientation.portraitUp,
        );
        expect(afterEventSensor, DeviceOrientation.landscapeRight);
        expect(getOrientationCalls, 1);

        final afterEventDisplay = await plugin.orientation(
          useSensor: false,
          defaultOrientation: DeviceOrientation.portraitUp,
        );
        expect(afterEventDisplay, DeviceOrientation.landscapeLeft);
        expect(getOrientationCalls, 2);
      },
    );

    test(
      'malformed non-bool isAutoRotate in EventChannel payload does not throw or kill the stream',
      () async {
        final plugin = MethodChannelNativeDeviceOrientation();

        _messenger.setMockMethodCallHandler(
          orientationEventMethodChannel,
          (MethodCall call) => Future<Object?>.value(),
        );

        final received = <OrientationParams>[];
        final errors = <Object>[];
        var streamClosed = false;

        final sub = plugin
            .onOrientationChanged(checkIsAutoRotate: true)
            .listen(
              received.add,
              onError: errors.add,
              onDone: () => streamClosed = true,
            );
        addTearDown(sub.cancel);

        // Malformed string isAutoRotate
        await _emitEvent(
          orientationEventMethodChannel.name,
          const <String, Object?>{
            'orientation': 'landscapeLeft',
            'isAutoRotate': 'yes',
          },
        );
        // Malformed int isAutoRotate
        await _emitEvent(
          orientationEventMethodChannel.name,
          const <String, Object?>{
            'orientation': 2,
            'isAutoRotate': 1,
          },
        );
        // Subsequent valid event proves the stream survived intact
        await _emitEvent(
          orientationEventMethodChannel.name,
          const <String, Object?>{
            'orientation': 'landscapeRight',
            'isAutoRotate': true,
          },
        );

        expect(errors, isEmpty);
        expect(streamClosed, isFalse);
        expect(
          received,
          orderedEquals(const <OrientationParams>[
            OrientationParams(
              orientation: DeviceOrientation.landscapeLeft,
              isAutoRotate: null,
            ),
            OrientationParams(
              orientation: DeviceOrientation.portraitDown,
              isAutoRotate: null,
            ),
            OrientationParams(
              orientation: DeviceOrientation.landscapeRight,
              isAutoRotate: true,
            ),
          ]),
        );
      },
    );
  });

  group('SaverGallery (saver_gallery_ohos)', () {
    late Directory tempDir;
    late File sampleVideo;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('wave_r5_saver_gallery_');
      sampleVideo = File('${tempDir.path}${Platform.pathSeparator}clip.mp4')
        ..writeAsBytesSync(const <int>[0x00, 0x00, 0x00, 0x18]);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'Chinese "用户取消" PlatformException returns user-cancel without falling through to exportFileWithPicker',
      () async {
        final calledMethods = <String>[];
        _messenger.setMockMethodCallHandler(mediaExportChannel, (
          MethodCall call,
        ) {
          calledMethods.add(call.method);
          if (call.method == 'saveFileToGallery') {
            return Future<Object?>.error(
              PlatformException(code: 'SAVE_FAILED', message: '用户取消'),
            );
          }
          if (call.method == 'exportFileWithPicker') {
            return Future<Object?>.value(true);
          }
          return Future<Object?>.value();
        });

        final result = await SaverGallery.saveFile(
          filePath: sampleVideo.path,
          fileName: 'clip.mp4',
        );

        expect(result.isSuccess, isFalse);
        expect(result.errorMessage, '用户取消');
        expect(
          calledMethods,
          orderedEquals(const <String>['saveFileToGallery']),
        );
      },
    );

    test(
      'PlatformException(code: "14000011") without cancel text is NOT misclassified as user-cancel and falls through to exportFileWithPicker',
      () async {
        final calledMethods = <String>[];
        _messenger.setMockMethodCallHandler(mediaExportChannel, (
          MethodCall call,
        ) {
          calledMethods.add(call.method);
          if (call.method == 'saveFileToGallery') {
            return Future<Object?>.error(
              PlatformException(
                code: '14000011',
                message: 'System inner error',
              ),
            );
          }
          if (call.method == 'exportFileWithPicker') {
            return Future<Object?>.value(true);
          }
          return Future<Object?>.value();
        });

        final result = await SaverGallery.saveFile(
          filePath: sampleVideo.path,
          fileName: 'clip.mp4',
        );

        expect(result.isSuccess, isTrue);
        expect(
          calledMethods,
          orderedEquals(const <String>[
            'saveFileToGallery',
            'exportFileWithPicker',
          ]),
        );
      },
    );

    test(
      'non-cancel video PlatformException still falls through to exportFileWithPicker',
      () async {
        final calledMethods = <String>[];
        _messenger.setMockMethodCallHandler(mediaExportChannel, (
          MethodCall call,
        ) {
          calledMethods.add(call.method);
          if (call.method == 'saveFileToGallery') {
            return Future<Object?>.error(
              PlatformException(
                code: 'UNSUPPORTED_CONTAINER',
                message: 'Container not supported by Photos',
              ),
            );
          }
          if (call.method == 'exportFileWithPicker') {
            return Future<Object?>.value(true);
          }
          return Future<Object?>.value();
        });

        final result = await SaverGallery.saveFile(
          filePath: sampleVideo.path,
          fileName: 'clip.mp4',
        );

        expect(result.isSuccess, isTrue);
        expect(
          calledMethods,
          orderedEquals(const <String>[
            'saveFileToGallery',
            'exportFileWithPicker',
          ]),
        );
      },
    );
  });
}
