import 'dart:async';

import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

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
      setting.put(SettingBoxKey.displayMode, preferred.toString());
      setState(() {});
    } catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
  }

  // 初始化mode/手动设置
  Future<void> init() async {
    try {
      modes = await FlutterDisplayMode.supported;
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
    if (!mounted || modes.isEmpty) return;

    final value = setting.get(SettingBoxKey.displayMode);
    if (value != null) {
      preferred = modes.firstWhereOrNull((e) => e.toString() == value);
    }

    preferred ??= DisplayMode.auto;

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
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ViewSafeArea.horizontal(
            minTop: 10,
            minLeft: 25,
            minBottom: 5,
            child: Text(
              '没有生效？重启app试试',
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          Expanded(
            child: RadioGroup(
              onChanged: (newMode) async {
                if (newMode == null) return;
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
                      itemCount: modes.length,
                      itemBuilder: (context, index) {
                        final DisplayMode mode = modes[index];
                        return RadioListTile<DisplayMode>(
                          value: mode,
                          title: mode == DisplayMode.auto
                              ? const Text('自动')
                              : Text('$mode${mode == active ? '  [系统]' : ''}'),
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
