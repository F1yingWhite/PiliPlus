// 内容
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/common/widgets/managed_rich_text.dart';
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/widgets/rich_node_panel.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/selectable_region_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'package:PiliPlus/common/widgets/context_menu/dyn_menu_helper.dart';

Widget content(
  BuildContext context, {
  required int floor,
  required ThemeData theme,
  required DynamicItemModel item,
  required bool isSave,
  required bool isDetail,
}) {
  return _DynamicContentPanel(
    floor: floor,
    theme: theme,
    item: item,
    isSave: isSave,
    isDetail: isDetail,
  );
}

class _DynamicContentPanel extends StatefulWidget {
  const _DynamicContentPanel({
    required this.floor,
    required this.theme,
    required this.item,
    required this.isSave,
    required this.isDetail,
  });

  final int floor;
  final ThemeData theme;
  final DynamicItemModel item;
  final bool isSave;
  final bool isDetail;

  @override
  State<_DynamicContentPanel> createState() => _DynamicContentPanelState();
}

class _DynamicContentPanelState extends State<_DynamicContentPanel> {
  TextSpan? _cachedRichNodes;
  bool _hasBuiltRichNodes = false;
  List<ImageModel>? _cachedPicArr;

  static List<ImageModel>? _buildPicArr(DynamicItemModel item) {
    final pics = item.modules.moduleDynamic?.major?.opus?.pics;
    if (pics == null || pics.isEmpty) {
      return null;
    }
    return pics
        .map(
          (pic) => ImageModel(
            width: pic.width,
            height: pic.height,
            url: pic.url ?? '',
            liveUrl: pic.liveUrl,
          ),
        )
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _cachedPicArr = _buildPicArr(widget.item);
  }

  @override
  void didUpdateWidget(covariant _DynamicContentPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final itemChanged = !identical(oldWidget.item, widget.item);
    if (itemChanged ||
        oldWidget.theme.colorScheme.primary !=
            widget.theme.colorScheme.primary ||
        oldWidget.theme.colorScheme.surface !=
            widget.theme.colorScheme.surface ||
        oldWidget.theme.brightness != widget.theme.brightness ||
        oldWidget.floor != widget.floor ||
        oldWidget.isDetail != widget.isDetail ||
        oldWidget.isSave != widget.isSave) {
      _cachedRichNodes = null;
      _hasBuiltRichNodes = false;
    }
    if (itemChanged) {
      _cachedPicArr = _buildPicArr(widget.item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final item = widget.item;
    final floor = widget.floor;
    final isDetail = widget.isDetail;
    final isSave = widget.isSave;

    if (!_hasBuiltRichNodes) {
      _cachedRichNodes = richNode(
        context,
        theme: theme,
        floor: floor,
        isDetail: isDetail,
        isSave: isSave,
        item: item,
      );
      _hasBuiltRichNodes = true;
    }

    final richNodes = _cachedRichNodes;
    final picArr = _cachedPicArr;
    final moduleDynamic = item.modules.moduleDynamic;
    final text =
        moduleDynamic?.desc?.text ?? moduleDynamic?.major?.opus?.summary?.text;
    return Padding(
      padding: floor == 1
          ? const EdgeInsets.fromLTRB(12, 0, 12, 6)
          : const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (moduleDynamic?.topic case final topic?)
            GestureDetector(
              onTap: topic.id == null
                  ? null
                  : () => Get.toNamed(
                      '/dynTopic',
                      parameters: {
                        'id': topic.id!.toString(),
                        'name': topic.name ?? '',
                      },
                    ),
              child: Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          size: 18,
                          CustomIcons.topic_tag,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    TextSpan(text: topic.name ?? ''),
                  ],
                ),
                style: TextStyle(
                  fontSize: floor != 1
                      ? 14
                      : isDetail && !isSave
                      ? 16
                      : 15,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          if (richNodes != null)
            isDetail && floor == 1
                ? ManagedRichText.selection(
                    richNodes,
                    style: isSave
                        ? const TextStyle(fontSize: 15)
                        : const TextStyle(fontSize: 16),
                    contextMenuBuilder: text == null || text.isEmpty
                        ? null
                        : (_, state) => dynTextMenuBuilder(
                            state,
                            text,
                            item.modules.moduleDynamic,
                          ),
                  )
                : ManagedRichText.more(
                    style: floor == 1
                        ? const TextStyle(fontSize: 15)
                        : const TextStyle(fontSize: 14),
                    richNodes,
                    maxLines: isSave ? null : 6,
                    onShowMore: () =>
                        PageUtils.pushDynDetail(item, isPush: true),
                    primary: theme.colorScheme.primary,
                  ),
          if (picArr != null)
            ImageGridView(
              fullScreen: true,
              picArr: picArr,
            ),
        ],
      ),
    );
  }
}
