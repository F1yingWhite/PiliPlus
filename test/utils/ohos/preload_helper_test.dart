import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/utils/ohos/preload_helper.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const playerChannel = MethodChannel('com.piliplus.harmony/player');
  final recordedCalls = <MethodCall>[];

  setUp(() {
    recordedCalls.clear();
    OhosPreloadHelper.clearPrefetchedPlayUrl();
  });

  tearDown(() {
    OhosPreloadHelper.clearPrefetchedPlayUrl();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(playerChannel, null);
  });

  group('OhosPreloadHelper 1-slot PlayUrlModel prefetch cache', () {
    test(
      'cachePrefetchedPlayUrl + takePrefetchedPlayUrl hit returns exact model '
      'and consumes the slot',
      () {
        final model = PlayUrlModel(
          quality: 80,
          format: 'mp4',
          timeLength: 120000,
        );

        OhosPreloadHelper.cachePrefetchedPlayUrl(1001, model);
        final firstTake = OhosPreloadHelper.takePrefetchedPlayUrl(1001);
        final secondTake = OhosPreloadHelper.takePrefetchedPlayUrl(1001);

        if (PlatformUtils.isOhos) {
          expect(identical(firstTake, model), isTrue);
          expect(secondTake, isNull);
        } else {
          // On non-OHOS hosts, OhosPreloadHelper short-circuits as a no-op.
          expect(firstTake, isNull);
          expect(secondTake, isNull);
        }
      },
    );

    test(
      'cache miss on mismatched cid returns null without evicting cached entry',
      () {
        final model = PlayUrlModel(quality: 112, format: 'dash');

        OhosPreloadHelper.cachePrefetchedPlayUrl(2001, model);

        final miss = OhosPreloadHelper.takePrefetchedPlayUrl(2002);
        expect(miss, isNull);

        final hitAfterMiss = OhosPreloadHelper.takePrefetchedPlayUrl(2001);
        if (PlatformUtils.isOhos) {
          expect(identical(hitAfterMiss, model), isTrue);
          // Slot is consumed after matching take.
          expect(OhosPreloadHelper.takePrefetchedPlayUrl(2001), isNull);
        } else {
          expect(hitAfterMiss, isNull);
        }
      },
    );

    test('overwriting the single slot with a newer cid replaces older entry', () {
      final older = PlayUrlModel(quality: 64, format: 'dash');
      final newer = PlayUrlModel(quality: 116, format: 'dash');

      OhosPreloadHelper.cachePrefetchedPlayUrl(3001, older);
      OhosPreloadHelper.cachePrefetchedPlayUrl(3002, newer);

      expect(OhosPreloadHelper.takePrefetchedPlayUrl(3001), isNull);

      final takenNewer = OhosPreloadHelper.takePrefetchedPlayUrl(3002);
      if (PlatformUtils.isOhos) {
        expect(identical(takenNewer, newer), isTrue);
        expect(OhosPreloadHelper.takePrefetchedPlayUrl(3002), isNull);
      } else {
        expect(takenNewer, isNull);
      }
    });

    test('clearPrefetchedPlayUrl clears the cached entry cleanly', () {
      final model = PlayUrlModel(quality: 80, format: 'dash');

      OhosPreloadHelper.cachePrefetchedPlayUrl(4001, model);
      OhosPreloadHelper.clearPrefetchedPlayUrl();

      expect(OhosPreloadHelper.takePrefetchedPlayUrl(4001), isNull);

      // Idempotent when called on an already-empty cache.
      OhosPreloadHelper.clearPrefetchedPlayUrl();
      expect(OhosPreloadHelper.takePrefetchedPlayUrl(4001), isNull);
    });
  });

  group('OhosPreloadHelper native channel & non-OHOS safety', () {
    test(
      'preloadMedia returns false and cancelPreload completes cleanly when '
      '!PlatformUtils.isOhos',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (MethodCall call) async {
              recordedCalls.add(call);
              if (call.method == 'preloadMedia') {
                return true;
              }
              return null;
            });

        final preloadResult = await OhosPreloadHelper.preloadMedia(
          videoUrl: 'https://cdn.example.com/ep2_video.m4s',
          audioUrl: 'https://cdn.example.com/ep2_audio.m4s',
          videoBackups: const <String>['https://bak.example.com/ep2_video.m4s'],
          audioBackups: const <String>['https://bak.example.com/ep2_audio.m4s'],
          headers: const <String, String>{
            'Referer': 'https://www.bilibili.com',
          },
          proxy: 'http://127.0.0.1:8888',
          cacheProfile: 'vod',
          exactStart: true,
          startSeconds: 5.5,
          hwdec: 'auto-safe',
        );
        final emptyUrlResult = await OhosPreloadHelper.preloadMedia(
          videoUrl: '',
        );
        await expectLater(OhosPreloadHelper.cancelPreload(), completes);

        expect(emptyUrlResult, isFalse);

        if (!PlatformUtils.isOhos) {
          expect(preloadResult, isFalse);
          expect(recordedCalls, isEmpty);
        } else {
          expect(preloadResult, isTrue);
          expect(
            recordedCalls.map((c) => c.method).toList(),
            <String>['preloadMedia', 'cancelPreload'],
          );
          final args = recordedCalls.first.arguments as Map<Object?, Object?>;
          expect(args['videoUrl'], 'https://cdn.example.com/ep2_video.m4s');
          expect(args['audioUrl'], 'https://cdn.example.com/ep2_audio.m4s');
          expect(args['videoBackups'], <String>[
            'https://bak.example.com/ep2_video.m4s',
          ]);
          expect(args['audioBackups'], <String>[
            'https://bak.example.com/ep2_audio.m4s',
          ]);
          expect(args['proxy'], 'http://127.0.0.1:8888');
          expect(args['cacheProfile'], 'vod');
          expect(args['exactStart'], isTrue);
          expect(args['startSeconds'], closeTo(5.5, 0.001));
          expect(args['hwdec'], 'auto-safe');
        }
      },
    );

    test(
      'preloadMedia and cancelPreload handle MissingPluginException and '
      'PlatformException without throwing',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              playerChannel,
              (MethodCall call) => Future<Object?>.error(
                MissingPluginException('missing ${call.method}'),
              ),
            );

        await expectLater(
          OhosPreloadHelper.preloadMedia(
            videoUrl: 'https://cdn.example.com/video.m4s',
          ),
          completion(isFalse),
        );
        await expectLater(OhosPreloadHelper.cancelPreload(), completes);

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              playerChannel,
              (MethodCall call) => Future<Object?>.error(
                PlatformException(code: 'PRELOAD_ERR', message: 'failed'),
              ),
            );

        await expectLater(
          OhosPreloadHelper.preloadMedia(
            videoUrl: 'https://cdn.example.com/video.m4s',
          ),
          completion(isFalse),
        );
        await expectLater(OhosPreloadHelper.cancelPreload(), completes);
      },
    );
  });
}
