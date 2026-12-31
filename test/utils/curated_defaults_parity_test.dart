import 'dart:io';

import 'package:PiliPlus/pages/setting/models/dm_settings.dart';
import 'package:PiliPlus/pages/setting/models/dyn_settings.dart';
import 'package:PiliPlus/pages/setting/models/extra_settings.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/models/play_settings.dart';
import 'package:PiliPlus/pages/setting/models/reply_settings.dart';
import 'package:PiliPlus/pages/setting/models/style_settings.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

Map<String, SwitchModel> _collectSwitchModels(Iterable<SettingsModel> models) {
  final result = <String, SwitchModel>{};
  for (final model in models) {
    switch (model) {
      case SwitchModel():
        result[model.setKey] = model;
      case SplitModel(:final switchModel):
        result[switchModel.setKey] = switchModel;
      case NormalModel() || PopupModel():
        break;
    }
  }
  return result;
}

File? _resolvePlaySettingsSourceFile() {
  const candidates = <String>[
    'lib/pages/setting/models/play_settings.dart',
    '../lib/pages/setting/models/play_settings.dart',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) {
      return file;
    }
  }
  return null;
}

bool? _extractSourceDefaultVal(String source, String settingKeyName) {
  final pattern = RegExp(
    'setKey:\\s*SettingBoxKey\\.$settingKeyName\\b[\\s\\S]{0,120}?defaultVal:\\s*(true|false)\\b',
  );
  final match = pattern.firstMatch(source);
  if (match == null) return null;
  return match.group(1) == 'true';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-curated-defaults-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.video.clear();
    await GStorage.localCache.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Curated Pref defaults', () {
    test('all 14 curated ON defaults return true on clean storage', () {
      final expectedOn = <String, bool>{
        'autoPlayEnable': Pref.autoPlayEnable,
        'feedBackEnable': Pref.feedBackEnable,
        'mergeDanmaku': Pref.mergeDanmaku,
        'showDmChart': Pref.showDmChart,
        'enableOnlineTotal': Pref.enableOnlineTotal,
        'enableAi': Pref.enableAi,
        'antiGoodsDyn': Pref.antiGoodsDyn,
        'antiGoodsReply': Pref.antiGoodsReply,
        'continuePlayInBackground': Pref.continuePlayInBackground,
        'autoPiP': Pref.autoPiP,
        'enableSponsorBlock': Pref.enableSponsorBlock,
        'mainTabBarView': Pref.mainTabBarView,
        'enableImgMenu': Pref.enableImgMenu,
        'silentDownImg': Pref.silentDownImg,
      };

      expect(expectedOn, hasLength(14));
      for (final entry in expectedOn.entries) {
        expect(
          entry.value,
          isTrue,
          reason: 'Expected Pref.${entry.key} default to be true',
        );
      }
    });

    test('all 9 curated OFF defaults return false on clean storage', () {
      final expectedOff = <String, bool>{
        'autoUpdate': Pref.autoUpdate,
        'showArgueMsg': Pref.showArgueMsg,
        'enableSearchRcmd': Pref.enableSearchRcmd,
        'preInitPlayer': Pref.preInitPlayer,
        'enableWordRe': Pref.enableWordRe,
        'showHotRcmd': Pref.showHotRcmd,
        'enableHttp2': Pref.enableHttp2,
        'setSystemBrightness': Pref.setSystemBrightness,
        'enableQuickDouble': Pref.enableQuickDouble,
      };

      expect(expectedOff, hasLength(9));
      for (final entry in expectedOff.entries) {
        expect(
          entry.value,
          isFalse,
          reason: 'Expected Pref.${entry.key} default to be false',
        );
      }
    });
  });

  group('UI SwitchModel / SplitModel defaultVal parity with Pref', () {
    test('all unconditional curated settings match Pref defaults in UI models', () {
      final playMap = _collectSwitchModels(playSettings);
      final extraMap = _collectSwitchModels(extraSettings);
      final dmMap = _collectSwitchModels(dmSettings);
      final dynMap = _collectSwitchModels(dynSettings);
      final replyMap = _collectSwitchModels(replySettings);
      final styleMap = _collectSwitchModels(styleSettings);

      final allSwitchModels = <String, SwitchModel>{
        ...playMap,
        ...extraMap,
        ...dmMap,
        ...dynMap,
        ...replyMap,
        ...styleMap,
      };

      final unconditionalCurated = <String, ({String name, bool prefValue})>{
        // playSettings
        SettingBoxKey.autoPlayEnable: (
          name: 'autoPlayEnable',
          prefValue: Pref.autoPlayEnable,
        ),
        SettingBoxKey.showDmChart: (
          name: 'showDmChart',
          prefValue: Pref.showDmChart,
        ),
        SettingBoxKey.enableOnlineTotal: (
          name: 'enableOnlineTotal',
          prefValue: Pref.enableOnlineTotal,
        ),
        SettingBoxKey.showArgueMsg: (
          name: 'showArgueMsg',
          prefValue: Pref.showArgueMsg,
        ),
        SettingBoxKey.preInitPlayer: (
          name: 'preInitPlayer',
          prefValue: Pref.preInitPlayer,
        ),
        SettingBoxKey.enableQuickDouble: (
          name: 'enableQuickDouble',
          prefValue: Pref.enableQuickDouble,
        ),
        // extraSettings
        SettingBoxKey.feedBackEnable: (
          name: 'feedBackEnable',
          prefValue: Pref.feedBackEnable,
        ),
        SettingBoxKey.enableAi: (
          name: 'enableAi',
          prefValue: Pref.enableAi,
        ),
        SettingBoxKey.enableSponsorBlock: (
          name: 'enableSponsorBlock',
          prefValue: Pref.enableSponsorBlock,
        ),
        SettingBoxKey.enableImgMenu: (
          name: 'enableImgMenu',
          prefValue: Pref.enableImgMenu,
        ),
        SettingBoxKey.silentDownImg: (
          name: 'silentDownImg',
          prefValue: Pref.silentDownImg,
        ),
        SettingBoxKey.autoUpdate: (
          name: 'autoUpdate',
          prefValue: Pref.autoUpdate,
        ),
        SettingBoxKey.enableSearchRcmd: (
          name: 'enableSearchRcmd',
          prefValue: Pref.enableSearchRcmd,
        ),
        SettingBoxKey.showHotRcmd: (
          name: 'showHotRcmd',
          prefValue: Pref.showHotRcmd,
        ),
        SettingBoxKey.enableHttp2: (
          name: 'enableHttp2',
          prefValue: Pref.enableHttp2,
        ),
        // dmSettings
        SettingBoxKey.mergeDanmaku: (
          name: 'mergeDanmaku',
          prefValue: Pref.mergeDanmaku,
        ),
        // dynSettings
        SettingBoxKey.antiGoodsDyn: (
          name: 'antiGoodsDyn',
          prefValue: Pref.antiGoodsDyn,
        ),
        // replySettings
        SettingBoxKey.antiGoodsReply: (
          name: 'antiGoodsReply',
          prefValue: Pref.antiGoodsReply,
        ),
        SettingBoxKey.enableWordRe: (
          name: 'enableWordRe',
          prefValue: Pref.enableWordRe,
        ),
        // styleSettings
        SettingBoxKey.mainTabBarView: (
          name: 'mainTabBarView',
          prefValue: Pref.mainTabBarView,
        ),
      };

      expect(unconditionalCurated, hasLength(20));

      for (final entry in unconditionalCurated.entries) {
        final model = allSwitchModels[entry.key];
        expect(
          model,
          isNotNull,
          reason:
              'Missing SwitchModel/SplitModel for ${entry.value.name} (${entry.key})',
        );
        expect(
          model!.defaultVal,
          equals(entry.value.prefValue),
          reason:
              'UI defaultVal mismatch for ${entry.value.name}: '
              'SwitchModel.defaultVal=${model.defaultVal} vs '
              'Pref.${entry.value.name}=${entry.value.prefValue}',
        );
      }
    });

    test('enableSponsorBlock SplitModel.switchModel.defaultVal matches Pref', () {
      final sponsorSplit = extraSettings
          .whereType<SplitModel>()
          .where((m) => m.switchModel.setKey == SettingBoxKey.enableSponsorBlock)
          .toList();

      expect(sponsorSplit, hasLength(1));
      expect(sponsorSplit.single.switchModel.defaultVal, isTrue);
      expect(
        sponsorSplit.single.switchModel.defaultVal,
        equals(Pref.enableSponsorBlock),
      );
    });

    test(
      'platform-gated curated playSettings switches match Pref defaults',
      () {
        final playMap = _collectSwitchModels(playSettings);
        final playSource = _resolvePlaySettingsSourceFile()?.readAsStringSync();

        final platformGated = <String, ({String keyName, bool prefValue})>{
          SettingBoxKey.continuePlayInBackground: (
            keyName: 'continuePlayInBackground',
            prefValue: Pref.continuePlayInBackground,
          ),
          SettingBoxKey.autoPiP: (
            keyName: 'autoPiP',
            prefValue: Pref.autoPiP,
          ),
          SettingBoxKey.setSystemBrightness: (
            keyName: 'setSystemBrightness',
            prefValue: Pref.setSystemBrightness,
          ),
        };

        for (final entry in platformGated.entries) {
          final runtimeModel = playMap[entry.key];
          if (runtimeModel != null) {
            expect(
              runtimeModel.defaultVal,
              equals(entry.value.prefValue),
              reason:
                  'Runtime SwitchModel.defaultVal mismatch for ${entry.value.keyName}',
            );
          } else {
            expect(
              playSource,
              isNotNull,
              reason:
                  'play_settings.dart must be readable when ${entry.value.keyName} is platform-gated',
            );
            final sourceDefault = _extractSourceDefaultVal(
              playSource!,
              entry.value.keyName,
            );
            expect(
              sourceDefault,
              equals(entry.value.prefValue),
              reason:
                  'play_settings.dart SwitchModel.defaultVal mismatch for ${entry.value.keyName}',
            );
          }
        }
      },
    );
  });
}
