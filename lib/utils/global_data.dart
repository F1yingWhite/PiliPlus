import 'dart:ui' as ui;

import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

class GlobalData {
  late int imgQuality = Pref.picQuality;

  num? coins;

  void afterCoin(num coin) {
    if (coins != null) {
      coins = coins! - coin;
    }
  }

  late Set<int> blackMids = Pref.blackMids;

  late bool dynamicsWaterfallFlow = Pref.dynamicsWaterfallFlow;

  late bool showMedal = Pref.showMedal;

  late bool horizontalScreen = Pref.horizontalScreen;

  void refreshHorizontalScreen() {
    final stored = GStorage.setting.get(SettingBoxKey.horizontalScreen);
    if (stored is bool) {
      horizontalScreen = stored;
      return;
    }
    final views = ui.PlatformDispatcher.instance.views;
    final view = views.isEmpty ? null : views.first;
    if (view != null) {
      final dpr = view.devicePixelRatio;
      if (dpr > 0 && !view.physicalSize.isEmpty) {
        horizontalScreen = (view.physicalSize / dpr).shortestSide >= 600;
        return;
      }
      final display = view.display;
      final displayDpr = display.devicePixelRatio;
      if (displayDpr > 0 && !display.size.isEmpty) {
        horizontalScreen = (display.size / displayDpr).shortestSide >= 600;
        return;
      }
    }
    horizontalScreen = Pref.horizontalScreen;
  }

  // 私有构造函数
  GlobalData._();

  // 单例实例
  static final GlobalData _instance = GlobalData._();

  // 获取全局实例
  factory GlobalData() => _instance;
}

extension IterableExt<E> on Iterable<E> {
  Iterable<E> whereNotBlocked(Object? /* mid */ Function(E element) test) =>
      where((e) => !GlobalData().blackMids.contains(test(e)));
}
