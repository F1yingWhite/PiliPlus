import 'package:PiliPlus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/managed_rich_text.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class AiConclusionPanel extends CommonSlidePage {
  final AiConclusionResult item;
  final String? heroTag;

  const AiConclusionPanel({
    super.key,
    required this.item,
    this.heroTag,
  });

  @override
  State<AiConclusionPanel> createState() => _AiDetailState();

  static Widget buildContent(
    BuildContext context,
    ThemeData theme,
    AiConclusionResult res, {
    Key? key,
    bool tap = true,
    String? heroTag,
  }) {
    final outline = res.outline;
    final hasOutline = outline != null && outline.isNotEmpty;
    return SelectionArea(
      child: CustomScrollView(
        key: key,
        shrinkWrap: !tap,
        physics: const AlwaysScrollableScrollPhysics(),
        scrollCacheExtent: tap ? const ScrollCacheExtent.pixels(600) : null,
        slivers: [
          if (res.summary?.isNotEmpty == true) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  res.summary!,
                  style: const TextStyle(fontSize: 15, height: 1.5),
                ),
              ),
            ),
            if (hasOutline)
              SliverToBoxAdapter(
                child: Divider(
                  height: 20,
                  color: theme.dividerColor.withValues(alpha: 0.1),
                  thickness: 6,
                ),
              ),
          ],
          if (hasOutline)
            ViewSliverSafeArea.only(
              minLeft: 14,
              minRight: 14,
              bottom: tap,
              minBottom: tap ? 100 : 0,
              sliver: SliverList.builder(
                addAutomaticKeepAlives: false,
                itemCount: outline.length,
                itemBuilder: (context, index) {
                  final item = outline[index];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (index != 0) const SizedBox(height: 10),
                      Text(
                        item.title ?? '',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: theme.bold,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...?item.partOutline?.map(
                        (item) {
                          final timestamp = item.timestamp;
                          return Wrap(
                            children: [
                              ManagedRichText(
                                TextSpan(
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: theme.colorScheme.onSurface,
                                    height: 1.5,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: DurationUtils.formatDuration(
                                        timestamp,
                                      ),
                                      style: tap && timestamp != null
                                          ? TextStyle(
                                              color: theme.colorScheme.primary,
                                            )
                                          : null,
                                      recognizer: tap && timestamp != null
                                          ? (NoDeadlineTapGestureRecognizer()
                                              ..onTap = () {
                                                try {
                                                  final rawTag =
                                                      heroTag ??
                                                      (Get.arguments is Map
                                                          ? Get.arguments['heroTag']
                                                          : null);
                                                  final tag = rawTag is String
                                                      ? rawTag
                                                      : null;
                                                  Get.find<
                                                    VideoDetailController
                                                  >(
                                                    tag: tag,
                                                  ).plPlayerController.seekTo(
                                                    Duration(
                                                      seconds: timestamp,
                                                    ),
                                                  );
                                                } catch (_) {}
                                              })
                                          : null,
                                    ),
                                    const TextSpan(text: ' '),
                                    TextSpan(text: item.content ?? ''),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            )
          else if (tap)
            const ViewSliverSafeArea.bottom(),
        ],
      ),
    );
  }
}

class _AiDetailState extends State<AiConclusionPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  @override
  Widget buildPage() {
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          GestureDetector(
            onTap: Get.back,
            child: SizedBox(
              height: 35,
              child: Center(
                child: Container(
                  width: 32,
                  height: 3,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: const BorderRadius.all(Radius.circular(3)),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: enableSlide ? slideList() : buildList(),
          ),
        ],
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
    return AiConclusionPanel.buildContent(
      context,
      theme,
      widget.item,
      key: _key,
      heroTag: widget.heroTag,
    );
  }
}
