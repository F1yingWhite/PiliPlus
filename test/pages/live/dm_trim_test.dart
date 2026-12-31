import 'dart:io';

import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/utils/extension/rx_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-dm-trim-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  LiveRoomController createController({bool showDanmaku = true}) {
    Get.routing.args = 10001;
    final controller = LiveRoomController('dm_trim_hero')
      ..autoScroll = false;
    controller.plPlayerController.showDanmaku = showDanmaku;
    return controller;
  }

  group('LiveRoomController _LiveDMTrimMixin', () {
    test('handles empty list cleanly without trimming', () {
      final controller = createController();
      expect(controller.messages, isEmpty);
      expect(controller.trimDmIndex, 0);

      controller.addDm('first');
      expect(controller.messages.length, 1);
      expect(controller.messages.first, 'first');
      expect(controller.trimDmIndex, 0);
    });

    test('does not trim below and at the 550-message threshold', () {
      final controller = createController(showDanmaku: false);

      // Seed 549 messages; adding #550 checks trimCount=549 (<= 550).
      controller.messages.addAll(List<dynamic>.generate(549, (i) => 'm$i'));
      controller.addDm('m549');
      expect(controller.messages.length, 550);
      expect(controller.trimDmIndex, 0);

      // Adding #551 checks trimCount=550 (NOT > 550), so still no trim.
      controller.addDm('m550');
      expect(controller.messages.length, 551);
      expect(controller.trimDmIndex, 0);
      expect(controller.messages.first, 'm0');
    });

    test(
      'trims once active count exceeds 550 when showDanmaku is false',
      () {
        final controller = createController(showDanmaku: false);
        controller.messages.addAll(List<dynamic>.generate(551, (i) => 'm$i'));

        // trimCount = 551 > 550, endIndex = 551 - 500 = 51.
        controller.addDm('m551');

        expect(controller.trimDmIndex, 51);
        expect(controller.messages.length, 552);
        for (var i = 0; i < 51; i++) {
          expect(controller.messages[i], isNull, reason: 'index $i trimmed');
        }
        expect(controller.messages[51], 'm51');
        expect(controller.messages.last, 'm551');
      },
    );

    test(
      'respects _kSafeTrimIndex (200) guard when showDanmaku is true',
      () {
        final controller = createController(showDanmaku: true);
        controller.messages.addAll(List<dynamic>.generate(551, (i) => 'm$i'));

        // endIndex = 551 - 500 = 51.
        // chatSimpleIndex - endIndex == 200 is NOT > 200 -> should NOT trim.
        controller
          ..chatSimpleIndex = 251
          ..addDm('m551');
        expect(controller.trimDmIndex, 0);
        expect(controller.messages.first, 'm0');

        // Now length == 552, endIndex = 52.
        // chatSimpleIndex = 253 => 253 - 52 == 201 > 200 -> MUST trim [0, 52).
        controller
          ..chatSimpleIndex = 253
          ..addDm('m552');
        expect(controller.trimDmIndex, 52);
        for (var i = 0; i < 52; i++) {
          expect(controller.messages[i], isNull);
        }
        expect(controller.messages[52], 'm52');
        expect(controller.messages.last, 'm552');
      },
    );

    test(
      'forces trim at hard cap (> 1500 active messages) even when '
      'chatSimpleIndex is 0 and showDanmaku is true',
      () {
        final controller = createController(showDanmaku: true)
          ..chatSimpleIndex = 0;
        controller.messages.addAll(List<dynamic>.generate(1500, (i) => 'm$i'));

        // trimCount = 1500 (NOT > 1500) -> does not trim yet.
        controller.addDm('m1500');
        expect(controller.trimDmIndex, 0);
        expect(controller.messages.length, 1501);

        // trimCount = 1501 > 1500 -> forced trim to endIndex = 1501 - 500 = 1001.
        controller.addDm('m1501');
        expect(controller.trimDmIndex, 1001);
        expect(controller.messages.length, 1502);
        expect(controller.messages[0], isNull);
        expect(controller.messages[1000], isNull);
        expect(controller.messages[1001], 'm1001');
        expect(controller.messages.last, 'm1501');
      },
    );

    test('handles large batch overflow and subsequent incremental trims', () {
      final controller = createController(showDanmaku: true)
        ..chatSimpleIndex = 0;

      // Batch overflow: 2200 messages inserted at once.
      controller.messages.addAll(List<dynamic>.generate(2200, (i) => 'b$i'));
      controller.addDm('b2200');

      // endIndex = 2200 - 500 = 1700.
      expect(controller.trimDmIndex, 1700);
      expect(controller.messages.length, 2201);
      expect(controller.messages[1699], isNull);
      expect(controller.messages[1700], 'b1700');

      // Add another 550 messages (active = 2751 - 1700 = 1051 > 550).
      // With showDanmaku disabled, incremental trim advances _trimDmIndex.
      controller.plPlayerController.showDanmaku = false;
      controller.messages.addAll(List<dynamic>.generate(550, (i) => 'c$i'));
      controller.addDm('c550');

      // Before adding c550: length = 2751, endIndex = 2751 - 500 = 2251.
      expect(controller.trimDmIndex, 2251);
      expect(controller.messages[2250], isNull);
      expect(controller.messages[2251], 'c50');
      expect(controller.messages.last, 'c550');
    });
  });

  group('RxListExt.fillRangeOnly', () {
    test('nulls only [start, end) without triggering reactive notifications', () {
      final list = <dynamic>['a', 'b', 'c', 'd', 'e'].obs;
      var notifyCount = 0;
      final sub = list.listen((_) => notifyCount++);
      addTearDown(sub.cancel);

      list.fillRangeOnly(1, 4);

      expect(notifyCount, 0);
      expect(list.rawValue, <dynamic>['a', null, null, null, 'e']);
    });
  });
}
