import 'package:PiliPlus/utils/ohos/pip_helper.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel('com.piliplus.harmony/pip');
  const eventChannel = EventChannel('com.piliplus.harmony/pip/events');
  const eventMethodChannel = MethodChannel('com.piliplus.harmony/pip/events');

  final recordedCalls = <MethodCall>[];

  setUp(recordedCalls.clear);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(methodChannel, null)
      ..setMockMethodCallHandler(eventMethodChannel, null);
  });

  group('OhosPipHelper', () {
    test('starts with isAvailable=false and isActive=false', () {
      expect(OhosPipHelper.isAvailable, isFalse);
      expect(OhosPipHelper.isActive, isFalse);
    });

    test(
      'init, enter (valid and null dimensions), updateState, and stop '
      'behave safely on current platform',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(methodChannel, (MethodCall call) async {
            recordedCalls.add(call);
            switch (call.method) {
              case 'isSupported':
                return true;
              case 'enterPip':
                return true;
              case 'updatePipState':
              case 'stopPip':
                return null;
            }
            return null;
          })
          ..setMockMethodCallHandler(
            eventMethodChannel,
            (MethodCall call) async => null,
          );

        await OhosPipHelper.init();

        final enteredWithSize = await OhosPipHelper.enter(
          width: 1920,
          height: 1080,
          isLive: false,
          isPlaying: true,
        );
        final enteredWithNullSize = await OhosPipHelper.enter(
          width: null,
          height: null,
          autoEnter: true,
          isLive: true,
          isPlaying: false,
        );
        await OhosPipHelper.updateState(isPlaying: false, isLive: true);
        await OhosPipHelper.stop();

        if (!PlatformUtils.isOhos) {
          // On non-OHOS hosts, OhosPipHelper short-circuits before touching
          // HarmonyOS platform channels.
          expect(recordedCalls, isEmpty);
          expect(OhosPipHelper.isAvailable, isFalse);
          expect(OhosPipHelper.isActive, isFalse);
          expect(enteredWithSize, isFalse);
          expect(enteredWithNullSize, isFalse);
        } else {
          expect(OhosPipHelper.isAvailable, isTrue);
          expect(enteredWithSize, isTrue);
          expect(enteredWithNullSize, isTrue);
          expect(OhosPipHelper.isActive, isFalse);
          expect(
            recordedCalls.map((c) => c.method),
            <String>[
              'isSupported',
              'enterPip',
              'enterPip',
              'updatePipState',
              'stopPip',
            ],
          );
          final firstEnter =
              recordedCalls[1].arguments as Map<Object?, Object?>;
          expect(firstEnter['width'], 1920);
          expect(firstEnter['height'], 1080);
          expect(firstEnter['autoEnter'], isFalse);
          expect(firstEnter['isLive'], isFalse);
          expect(firstEnter['isPlaying'], isTrue);

          final secondEnter =
              recordedCalls[2].arguments as Map<Object?, Object?>;
          expect(secondEnter['width'], 0);
          expect(secondEnter['height'], 0);
          expect(secondEnter['autoEnter'], isTrue);
          expect(secondEnter['isLive'], isTrue);
          expect(secondEnter['isPlaying'], isFalse);
        }
      },
    );

    test(
      'handles MissingPluginException gracefully without throwing',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              methodChannel,
              (MethodCall call) =>
                  Future<Object?>.error(MissingPluginException('pip plugin missing')),
            );

        await expectLater(OhosPipHelper.init(), completes);
        await expectLater(
          OhosPipHelper.enter(width: 1280, height: 720, isPlaying: true),
          completion(isFalse),
        );
        await expectLater(
          OhosPipHelper.enter(width: null, height: null),
          completion(isFalse),
        );
        await expectLater(
          OhosPipHelper.updateState(isPlaying: true, isLive: false),
          completes,
        );
        await expectLater(OhosPipHelper.stop(), completes);
        expect(OhosPipHelper.isActive, isFalse);
      },
    );
  });

  group('HarmonyOS PiP MethodChannel & EventChannel wire contract', () {
    test(
      'serializes enterPip with valid width/height, null fallback to 0, '
      'updatePipState, and stopPip payloads',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
              recordedCalls.add(call);
              if (call.method == 'isSupported' || call.method == 'enterPip') {
                return true;
              }
              return null;
            });

        final supported = await methodChannel.invokeMethod<bool>('isSupported');
        final enterValid = await methodChannel.invokeMethod<bool>(
          'enterPip',
          const <String, Object>{
            'width': 1920,
            'height': 1080,
            'autoEnter': false,
            'isLive': false,
            'isPlaying': true,
          },
        );
        final enterNull = await methodChannel.invokeMethod<bool>(
          'enterPip',
          const <String, Object>{
            'width': 0,
            'height': 0,
            'autoEnter': true,
            'isLive': true,
            'isPlaying': false,
          },
        );
        await methodChannel.invokeMethod<void>(
          'updatePipState',
          const <String, Object>{
            'isPlaying': false,
            'isLive': true,
          },
        );
        await methodChannel.invokeMethod<void>('stopPip');

        expect(supported, isTrue);
        expect(enterValid, isTrue);
        expect(enterNull, isTrue);
        expect(
          recordedCalls.map((c) => c.method).toList(),
          <String>[
            'isSupported',
            'enterPip',
            'enterPip',
            'updatePipState',
            'stopPip',
          ],
        );

        final validArgs = recordedCalls[1].arguments as Map<Object?, Object?>;
        expect(validArgs['width'], 1920);
        expect(validArgs['height'], 1080);
        expect(validArgs['isPlaying'], isTrue);

        final nullArgs = recordedCalls[2].arguments as Map<Object?, Object?>;
        expect(nullArgs['width'], 0);
        expect(nullArgs['height'], 0);
        expect(nullArgs['autoEnter'], isTrue);

        final updateArgs = recordedCalls[3].arguments as Map<Object?, Object?>;
        expect(updateArgs['isPlaying'], isFalse);
        expect(updateArgs['isLive'], isTrue);
      },
    );

    test(
      'EventChannel delivers closed state callback payloads to Dart listener',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              eventMethodChannel,
              (MethodCall call) async => null,
            );

        final received = <dynamic>[];
        final sub = eventChannel.receiveBroadcastStream().listen(received.add);
        addTearDown(sub.cancel);

        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              eventChannel.name,
              const StandardMethodCodec().encodeSuccessEnvelope(
                const <String, Object>{'event': 'closed'},
              ),
              (_) {},
            );

        await Future<void>.delayed(Duration.zero);

        expect(received, hasLength(1));
        expect(received.single, isA<Map<Object?, Object?>>());
        expect((received.single as Map<Object?, Object?>)['event'], 'closed');
      },
    );

    test(
      'MethodChannel throws MissingPluginException when unregistered',
      () async {
        await expectLater(
          methodChannel.invokeMethod<bool>('isSupported'),
          throwsA(isA<MissingPluginException>()),
        );
      },
    );
  });
}
