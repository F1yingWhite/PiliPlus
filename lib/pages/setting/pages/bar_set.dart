import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/reorder_mixin.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/models/common/enum_with_label.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class BarSetPage extends StatefulWidget {
  const BarSetPage({super.key});

  @override
  State<BarSetPage> createState() => _BarSetPageState();
}

class _BarSetPageState extends State<BarSetPage> with ReorderMixin {
  late final String key;
  late final String title;
  late final List<Pair<EnumWithLabel, bool>> list;
  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    key = args['key'] is String ? args['key'] as String : '';
    title = args['title'] is String ? args['title'] as String : '';
    final rawCache = key.isNotEmpty ? GStorage.setting.get(key) : null;
    final List? cache = rawCache is List ? rawCache : null;
    final rawBars = args['defaultBars'];
    final defaultBars = rawBars is List
        ? rawBars.whereType<EnumWithLabel>()
        : const <EnumWithLabel>[];
    list = defaultBars
        .map((e) => Pair(first: e, second: cache?.contains(e.index) ?? true))
        .toList();
    if (cache != null && cache.isNotEmpty) {
      final cacheIndex = {for (int i = 0; i < cache.length; i++) cache[i]: i};
      list.sort((a, b) {
        final indexA = cacheIndex[a.first.index] ?? cacheIndex.length;
        final indexB = cacheIndex[b.first.index] ?? cacheIndex.length;
        return indexA.compareTo(indexB);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewPad = MediaQuery.viewPaddingOf(context);
    padding = .only(top: 10, right: 34, bottom: viewPad.bottom);
  }

  void saveEdit() {
    if (key.isEmpty || list.isEmpty) return;
    final selected = list
        .where((e) => e.second)
        .map((e) => e.first.index)
        .toList();
    if (selected.isEmpty) {
      SmartDialog.showToast('请至少保留一项');
      return;
    }
    GStorage.setting.put(key, selected);
    SmartDialog.showToast('保存成功，下次启动时生效');
  }

  Future<void> onReset() async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: const Text('提示'),
      content: Text(
        title.isNotEmpty ? '确定将$title重置为默认布局？' : '确定重置为默认布局？',
      ),
    );
    if (!confirmed || !mounted) return;
    Get.back();
    if (key.isNotEmpty) {
      GStorage.setting.delete(key);
      SmartDialog.showToast('重置成功，下次启动时生效');
    }
  }

  void onReorderItem(int oldIndex, int newIndex) {
    list.insert(newIndex, list.removeAt(oldIndex));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (key.isEmpty || list.isEmpty) {
      return SimpleScaffold(
        appBar: AppBar(title: Text('$title编辑')),
        body: const Center(child: Text('参数无效')),
      );
    }
    return SimpleScaffold(
      appBar: AppBar(
        title: Text('$title编辑'),
        actions: [
          TextButton(onPressed: onReset, child: const Text('重置')),
          TextButton(onPressed: saveEdit, child: const Text('保存')),
          const SizedBox(width: 12),
        ],
      ),
      body: ViewSafeArea.horizontal(
        child: ReorderableListView(
          onReorderItem: onReorderItem,
          proxyDecorator: proxyDecorator,
          footer: Padding(
            padding: padding,
            child: const Align(
              alignment: Alignment.centerRight,
              child: Text('*长按拖动排序'),
            ),
          ),
          children: list
              .map(
                (e) => CheckboxListTile(
                  key: ValueKey(e.hashCode),
                  value: e.second,
                  onChanged: (bool? value) {
                    e.second = value!;
                    setState(() {});
                  },
                  title: Text(e.first.label),
                  secondary: const Icon(Icons.drag_indicator_rounded),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
