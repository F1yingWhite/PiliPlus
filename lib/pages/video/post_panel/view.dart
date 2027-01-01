import 'dart:async';
import 'dart:math';

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/post_panel/popup_menu_text.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PostPanel extends CommonSlidePage {
  const PostPanel({
    super.key,
    super.enableSlide,
    required this.videoDetailController,
    required this.plPlayerController,
  });

  final VideoDetailController videoDetailController;
  final PlPlayerController plPlayerController;

  static final _durationRegExp = RegExp(r'[\d:.]+');
  static final _durationInputFormatters = [
    FilteringTextInputFormatter.allow(_durationRegExp),
  ];

  @override
  State<PostPanel> createState() => _PostPanelState();

  static void updateSegment({
    required bool isFirst,
    required PostSegmentModel item,
    required double value,
  }) {
    if (isFirst) {
      item.segment.first = value;
    } else {
      item.segment.second = value;
    }
    if (item.category == SegmentType.poi_highlight ||
        item.actionType == ActionType.full) {
      item.segment.second = value;
    }
  }

  static Widget segmentWidget(
    ThemeData theme, {
    required PostSegmentModel item,
    required double Function() currentPos, // get real-time pos
    required double videoDuration,
  }) {
    Widget segment(bool isFirst) => Builder(
      builder: (context) {
        String value = DurationUtils.formatDuration(
          isFirst ? item.segment.first : item.segment.second,
        );
        return Wrap(
          spacing: 5,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${isFirst ? '开始' : '结束'}: $value',
            ),
            iconButton(
              context: context,
              size: 40,
              iconSize: 18,
              tooltip: '设为当前',
              icon: const Icon(Icons.my_location),
              onPressed: () {
                updateSegment(
                  isFirst: isFirst,
                  item: item,
                  value: currentPos(),
                );
                (context as Element).markNeedsBuild();
              },
            ),
            iconButton(
              context: context,
              size: 40,
              iconSize: 18,
              tooltip: isFirst ? '视频开头' : '视频结尾',
              icon: isFirst
                  ? const Icon(Icons.first_page)
                  : const Icon(Icons.last_page),
              onPressed: () {
                updateSegment(
                  isFirst: isFirst,
                  item: item,
                  value: isFirst ? 0 : videoDuration,
                );
                (context as Element).markNeedsBuild();
              },
            ),
            iconButton(
              context: context,
              size: 40,
              iconSize: 18,
              tooltip: '编辑',
              icon: const Icon(Icons.edit),
              onPressed: () async {
                String initV = value;
                final String? res;
                final textField = TextFormField(
                  initialValue: value,
                  autofocus: true,
                  textInputAction: .done,
                  onChanged: (value) => initV = value,
                  decoration: PlatformUtils.isMobile
                      ? const InputDecoration(
                          border: .none,
                          isDense: true,
                          contentPadding: .zero,
                        )
                      : null,
                  onFieldSubmitted: (value) => Get.back(result: initV),
                  inputFormatters: _durationInputFormatters,
                );
                if (PlatformUtils.isDesktop || MediaQuery.isTabletOf(context)) {
                  res = await showDialog<String>(
                    context: context,
                    builder: (context) => AlertDialog(
                      content: textField,
                      title: Text(
                        '${isFirst ? '开始' : '结束'}: ',
                        style: const TextStyle(fontSize: 16),
                      ),
                      contentPadding: const .fromLTRB(24, 6, 24, 16),
                      actions: [
                        TextButton(
                          onPressed: Get.back,
                          child: Text(
                            '取消',
                            style: TextStyle(color: theme.colorScheme.outline),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Get.back(result: initV),
                          child: const Text('确定'),
                        ),
                      ],
                    ),
                  );
                } else {
                  res = await showModalBottomSheet<String>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    constraints: const BoxConstraints(maxWidth: 450),
                    builder: (context) {
                      final colorScheme = ColorScheme.of(context);
                      return Padding(
                        padding: const .symmetric(horizontal: 16, vertical: 10),
                        child: ViewInsetsSafeArea(
                          child: SafeArea(
                            bottom: true,
                            child: Row(
                              spacing: 10,
                              mainAxisSize: .min,
                              children: [
                                Text('${isFirst ? '开始' : '结束'}: '),
                                Expanded(child: textField),
                                iconButton(
                                  size: 40,
                                  iconSize: 20,
                                  tooltip: '取消',
                                  onPressed: Get.back,
                                  iconColor: colorScheme.outline,
                                  bgColor: colorScheme.surface == Colors.black
                                      ? colorScheme.surfaceContainerHigh
                                      : colorScheme.onInverseSurface,
                                  icon: const Icon(Icons.clear),
                                ),
                                iconButton(
                                  size: 40,
                                  iconSize: 20,
                                  tooltip: '确定',
                                  onPressed: () => Get.back(result: initV),
                                  iconColor: colorScheme.onSecondaryContainer,
                                  bgColor: colorScheme.secondaryContainer,
                                  icon: const Icon(Icons.check),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }
                if (res != null) {
                  try {
                    List<num> split = res
                        .split(':')
                        .reversed
                        .map(num.parse)
                        .toList();
                    double duration = 0;
                    for (int i = 0; i < split.length; i++) {
                      duration += split[i] * pow(60, i);
                    }
                    if (duration <= videoDuration) {
                      updateSegment(
                        isFirst: isFirst,
                        item: item,
                        value: duration,
                      );
                      if (context.mounted) {
                        (context as Element).markNeedsBuild();
                      }
                    }
                  } catch (e) {
                    if (kDebugMode) debugPrint(e.toString());
                  }
                }
              },
            ),
          ],
        );
      },
    );

    if (item.category != SegmentType.poi_highlight) {
      return Wrap(
        runSpacing: 8,
        spacing: 16,
        children: [segment(true), segment(false)],
      );
    }
    return segment(true);
  }
}

class _PostPanelState extends State<PostPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  late final VideoDetailController videoDetailController =
      widget.videoDetailController;
  late final PlPlayerController plPlayerController = widget.plPlayerController;
  late final List<PostSegmentModel> list = videoDetailController.postList;
  StreamSubscription<Duration>? _previewPosSub;
  Timer? _previewTimer;
  bool _isPosting = false;

  void _cancelPreview() {
    _previewTimer?.cancel();
    _previewTimer = null;
    _previewPosSub?.cancel();
    _previewPosSub = null;
  }

  @override
  void dispose() {
    _cancelPreview();
    super.dispose();
  }

  double get videoDuration => plPlayerController.durationInMilliseconds / 1000;

  double currentPos() => plPlayerController.positionInMilliseconds / 1000;

  @override
  Widget buildPage() {
    return SimpleScaffold(
      appBar: SizedBox(
        height: 48,
        child: Row(
          children: [
            const SizedBox(width: 16),
            const Expanded(child: Text('提交片段', style: TextStyle(fontSize: 16))),
            iconButton(
              size: 40,
              iconSize: 20,
              context: context,
              tooltip: '添加片段',
              onPressed: () {
                setState(() {
                  list.insert(
                    0,
                    PostSegmentModel(
                      segment: Pair(
                        first: 0,
                        second: currentPos(),
                      ),
                      category: SegmentType.sponsor,
                      actionType: ActionType.skip,
                    ),
                  );
                });
              },
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 8),
            iconButton(
              size: 40,
              iconSize: 20,
              context: context,
              tooltip: '关闭',
              onPressed: Get.back,
              icon: const Icon(Icons.close),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      body: enableSlide ? slideList() : buildList(),
      fab: list.isEmpty
          ? null
          : ViewSafeArea.bottom(
              minRight: kFloatingActionButtonMargin,
              minBottom: kFloatingActionButtonMargin,
              child: FloatingActionButton(
                tooltip: '提交',
                onPressed: _isPosting
                    ? null
                    : () => showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('确定无误再提交'),
                          actions: [
                            TextButton(
                              onPressed: Get.back,
                              child: Text(
                                '取消',
                                style: TextStyle(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _isPosting ? null : _onPost,
                              child: const Text('确定提交'),
                            ),
                          ],
                        ),
                      ),
                child: const Icon(Icons.check),
              ),
            ),
    );
  }

  late Key _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = PrimaryScrollController.of(context);
    _key = ValueKey(controller.hashCode);
  }

  @override
  Widget buildList() {
    if (list.isEmpty) {
      return scrollableError;
    }
    return CustomScrollView(
      key: _key,
      physics: const AlwaysScrollableScrollPhysics(),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      slivers: [
        ViewSliverSafeArea.bottom(
          minBottom: 88,
          sliver: SliverList.builder(
            itemCount: list.length,
            addAutomaticKeepAlives: false,
            itemBuilder: (context, index) {
              return _buildItem(index, list[index]);
            },
          ),
        ),
      ],
    );
  }

  Future<void> _onPost() async {
    if (_isPosting) return;
    _isPosting = true;
    if (mounted) setState(() {});
    Get.back();
    try {
      final res = await SponsorBlock.postSkipSegments(
        bvid: videoDetailController.bvid,
        cid: videoDetailController.cid.value,
        videoDuration: videoDuration,
        segments: List.of(list),
      );
      if (!mounted) return;

      if (res case Success(:final response)) {
        Get.back();
        SmartDialog.showToast('提交成功');
        list.clear();
        videoDetailController.handleSBData(response);
        if (videoDetailController.blockListener == null) {
          videoDetailController.initSkip();
        }
      } else {
        SmartDialog.showToast('提交失败: $res');
      }
    } finally {
      _isPosting = false;
      if (mounted) setState(() {});
    }
  }

  Widget _buildItem(int index, PostSegmentModel item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 5,
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface == Colors.black
            ? theme.colorScheme.surfaceContainerHigh
            : theme.colorScheme.onInverseSurface,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Builder(
        builder: (context) => Column(
          spacing: 8,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                iconButton(
                  context: context,
                  size: 40,
                  iconSize: 18,
                  tooltip: '预览',
                  icon: const Icon(Icons.preview_outlined),
                  onPressed: () async {
                    final player = plPlayerController.videoPlayerController;
                    if (player != null) {
                      final start = (item.segment.first * 1000).round();
                      Future<void> seekTo() => plPlayerController.seekTo(
                        Duration(
                          milliseconds: (item.segment.second * 1000).round(),
                        ),
                      );
                      if (start <= 0) {
                        seekTo();
                        if (!player.state.playing) {
                          await plPlayerController.play();
                        }
                        return;
                      }
                      final seek = max(0, start - 2000);
                      await plPlayerController.seekTo(
                        Duration(milliseconds: seek),
                      );
                      if (!mounted) return;
                      if (!player.state.playing) {
                        await plPlayerController.play();
                        if (!mounted) return;
                      }
                      if (start > seek) {
                        _cancelPreview();
                        final duration = Duration(milliseconds: start);
                        _previewPosSub = player.stream.position.listen(
                          (pos) {
                            if (pos >= duration) {
                              seekTo();
                              _cancelPreview();
                            }
                          },
                          cancelOnError: true,
                        );
                        _previewTimer = Timer(
                          const Duration(seconds: 10),
                          _cancelPreview,
                        );
                      } else {
                        seekTo();
                      }
                    }
                  },
                ),
                iconButton(
                  context: context,
                  size: 40,
                  iconSize: 18,
                  tooltip: '移除',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    setState(() {
                      list.removeAt(index);
                    });
                  },
                ),
              ],
            ),
            if (item.actionType != ActionType.full)
              PostPanel.segmentWidget(
                theme,
                item: item,
                currentPos: currentPos,
                videoDuration: videoDuration,
              ),
            Wrap(
              runSpacing: 8,
              spacing: 16,
              children: [
                PopupMenuText(
                  title: '分类',
                  value: () => item.category,
                  onSelected: (e) {
                    bool flag = false;
                    if (item.category == SegmentType.exclusive_access ||
                        item.category == SegmentType.poi_highlight) {
                      flag = true;
                    }
                    item.category = e;
                    List<ActionType> constraintList = e.toActionType;
                    if (!constraintList.contains(item.actionType)) {
                      item.actionType = constraintList.first;
                      flag = true;
                    }
                    switch (e) {
                      case SegmentType.poi_highlight:
                        PostPanel.updateSegment(
                          isFirst: false,
                          item: item,
                          value: item.segment.first,
                        );
                        break;
                      case SegmentType.exclusive_access:
                        PostPanel.updateSegment(
                          isFirst: true,
                          item: item,
                          value: 0,
                        );
                        break;
                      default:
                    }
                    if (flag) {
                      (context as Element).markNeedsBuild();
                    }
                    return flag;
                  },
                  itemBuilder: (context) => SegmentType.values
                      .map(
                        (e) => PopupMenuItem(value: e, child: Text(e.title)),
                      )
                      .toList(),
                  getSelectTitle: (category) => category.title,
                ),
                PopupMenuText(
                  title: '行为类别',
                  value: () => item.actionType,
                  onSelected: (e) {
                    bool flag = false;
                    if (item.actionType == ActionType.full) {
                      flag = true;
                    }
                    item.actionType = e;
                    if (e == ActionType.full) {
                      flag = true;
                      PostPanel.updateSegment(
                        isFirst: true,
                        item: item,
                        value: 0,
                      );
                    }
                    if (flag) {
                      (context as Element).markNeedsBuild();
                    }
                    return flag;
                  },
                  itemBuilder: (context) => ActionType.values
                      .map(
                        (e) => PopupMenuItem(
                          enabled: item.category.toActionType.contains(e),
                          value: e,
                          child: Text(e.title),
                        ),
                      )
                      .toList(),
                  getSelectTitle: (i) => i.title,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
