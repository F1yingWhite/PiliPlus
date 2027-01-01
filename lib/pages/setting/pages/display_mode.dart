import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

abstract final class DisplayModeHelper {
  static final _hzRegex = RegExp(
    r'@\s*(\d+(?:\.\d+)?)\s*Hz',
    caseSensitive: false,
  );

  static bool _isApplying = false;
  static bool _pendingReapply = false;

  static DisplayMode resolveSavedMode({
    required String? storageDisplay,
    required List<DisplayMode> supported,
    DisplayMode? active,
  }) {
    if (storageDisplay == null || storageDisplay.isEmpty) {
      return DisplayMode.auto;
    }
    final exact = supported.firstWhereOrNull(
      (e) => e.toString() == storageDisplay,
    );
    if (exact != null) {
      return exact;
    }
    if (storageDisplay == DisplayMode.auto.toString()) {
      return DisplayMode.auto;
    }
    final match = _hzRegex.firstMatch(storageDisplay);
    final savedHz = match != null ? double.tryParse(match.group(1)!) : null;
    if (savedHz != null && savedHz > 0) {
      if (active != null && active.width > 0 && active.height > 0) {
        DisplayMode? best;
        double bestDiff = double.infinity;
        for (final mode in supported) {
          if (mode == DisplayMode.auto) continue;
          if (mode.width == active.width && mode.height == active.height) {
            final diff = (mode.refreshRate - savedHz).abs();
            if (diff <= 1.5 && diff < bestDiff) {
              bestDiff = diff;
              best = mode;
            }
          }
        }
        if (best != null) {
          return best;
        }
      } else {
        DisplayMode? best;
        int bestPixels = -1;
        double bestDiff = double.infinity;
        for (final mode in supported) {
          if (mode == DisplayMode.auto) continue;
          final diff = (mode.refreshRate - savedHz).abs();
          if (diff > 1.5) continue;
          final pixels = mode.width * mode.height;
          if (pixels > bestPixels ||
              (pixels == bestPixels && diff < bestDiff)) {
            bestPixels = pixels;
            bestDiff = diff;
            best = mode;
          }
        }
        if (best != null) {
          return best;
        }
      }
    }
    return DisplayMode.auto;
  }

  static Future<void> applySavedMode() async {
    if (!Platform.isAndroid) return;
    if (_isApplying) {
      _pendingReapply = true;
      return;
    }
    _isApplying = true;
    try {
      do {
        _pendingReapply = false;
        try {
          final String? storageDisplay = GStorage.setting.get(
            SettingBoxKey.displayMode,
          );
          if (storageDisplay == null || storageDisplay.isEmpty) continue;
          final modes = await FlutterDisplayMode.supported;
          if (modes.isEmpty) continue;
          DisplayMode? active;
          try {
            active = await FlutterDisplayMode.active;
          } catch (_) {}
          final target = resolveSavedMode(
            storageDisplay: storageDisplay,
            supported: modes,
            active: active,
          );
          await FlutterDisplayMode.setPreferredMode(target);
        } catch (e) {
          if (kDebugMode) debugPrint('DisplayModeHelper.applySavedMode: $e');
        }
      } while (_pendingReapply);
    } finally {
      _isApplying = false;
    }
  }
}

class SetDisplayMode extends StatefulWidget {
  const SetDisplayMode({super.key});

  @override
  State<SetDisplayMode> createState() => _SetDisplayModeState();
}

class _SetDisplayModeState extends State<SetDisplayMode> {
  List<DisplayMode> modes = <DisplayMode>[];
  DisplayMode? active;
  DisplayMode? preferred;
  Timer? _refreshTimer;
  bool _isLoading = true;

  Box setting = GStorage.setting;

  @override
  void initState() {
    super.initState();
    init();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    super.dispose();
  }

  void _scheduleFetchAll() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 100), fetchAll);
  }

  // 获取所有的mode
  Future<void> fetchAll() async {
    if (!mounted) return;
    try {
      preferred = await FlutterDisplayMode.preferred;
      active = await FlutterDisplayMode.active;
      if (!mounted) return;
      setState(() {});
    } catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
  }

  // 初始化mode/手动设置
  Future<void> init() async {
    try {
      modes = await FlutterDisplayMode.supported;
    } catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
    if (!mounted) return;
    if (modes.isEmpty) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      active = await FlutterDisplayMode.active;
    } catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
    if (!mounted) return;

    final String? value = setting.get(SettingBoxKey.displayMode);
    preferred = DisplayModeHelper.resolveSavedMode(
      storageDisplay: value,
      supported: modes,
      active: active,
    );

    setState(() => _isLoading = false);

    try {
      await FlutterDisplayMode.setPreferredMode(preferred!);
    } catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
    if (mounted) _scheduleFetchAll();
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(title: const Text('屏幕帧率设置')),
      body: _isLoading
          ? m3eLoading
          : modes.isEmpty
          ? Center(
              child: Text(
                '当前设备不支持设置屏幕帧率',
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ViewSafeArea.horizontal(
                  minTop: 10,
                  minLeft: 25,
                  minBottom: 5,
                  child: Text(
                    '没有生效？重启app试试',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                Expanded(
                  child: RadioGroup(
                    onChanged: (newMode) async {
                      if (newMode == null) return;
                      preferred = newMode;
                      setState(() {});
                      setting.put(
                        SettingBoxKey.displayMode,
                        newMode.toString(),
                      );
                      try {
                        await FlutterDisplayMode.setPreferredMode(newMode);
                      } catch (e) {
                        if (kDebugMode) debugPrint(e.toString());
                      }
                      if (mounted) _scheduleFetchAll();
                    },
                    groupValue: preferred,
                    child: CustomScrollView(
                      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                      slivers: [
                        ViewSliverSafeArea.bottom(
                          sliver: SliverList.builder(
                            addAutomaticKeepAlives: false,
                            itemCount: modes.length,
                            itemBuilder: (context, index) {
                              final DisplayMode mode = modes[index];
                              return RadioListTile<DisplayMode>(
                                value: mode,
                                title: mode == DisplayMode.auto
                                    ? const Text('自动')
                                    : Text(
                                        '$mode${mode == active ? '  [系统]' : ''}',
                                      ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
