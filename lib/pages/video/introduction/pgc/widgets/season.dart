import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
import 'package:material_ui/material_ui.dart';

class SeasonPanel extends StatelessWidget {
  const SeasonPanel({
    super.key,
    required this.pgcController,
    required this.onSeasonChanged,
  });

  final VoidCallback onSeasonChanged;
  final PgcIntroController pgcController;

  ScrollController get _scrollController {
    if (pgcController.seasonController != null) {
      return pgcController.seasonController!;
    }
    if (pgcController.seasonIndex > 0) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToCurrent);
    }
    return pgcController.seasonController = ScrollController(
      keepScrollOffset: false,
    );
  }

  void _jumpToCurrent([_, bool anim = false]) {
    final controller = pgcController.seasonController;
    final seasons = pgcController.pgcItem.seasons;
    if (pgcController.isClosed ||
        seasons == null ||
        seasons.isEmpty ||
        controller == null ||
        !controller.hasClients) {
      return;
    }
    final position = controller.position;
    final scrollOffset = calcPageItemOffset(
      index: pgcController.seasonIndex.clamp(0, seasons.length - 1),
      itemCount: seasons.length,
      viewportDimension: position.viewportDimension,
    );
    if (anim) {
      position.animateTo(
        scrollOffset,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    } else {
      position.jumpTo(scrollOffset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final seasons = pgcController.pgcItem.seasons;
    if (seasons == null || seasons.isEmpty) {
      return const SizedBox.shrink();
    }
    final controller = _scrollController;
    final colorScheme = ColorScheme.of(context);
    final isPureBlack = colorScheme.surface == Colors.black;
    return SizedBox(
      height: 40,
      child: ListView.builder(
        padding: .zero,
        itemExtent: kPageItemExtent,
        controller: controller,
        itemCount: seasons.length,
        scrollDirection: .horizontal,
        physics: const AlwaysScrollableScrollPhysics(),
        addAutomaticKeepAlives: false,
        itemBuilder: (context, index) {
          final item = seasons[index];
          final isCurr = index == pgcController.seasonIndex;
          return Container(
            width: kPageItemExtent,
            margin: index != seasons.length - 1 ? const .only(right: 10) : null,
            child: Material(
              color: isPureBlack
                  ? colorScheme.surfaceContainerHigh
                  : colorScheme.onInverseSurface,
              shape: RoundedRectangleBorder(
                borderRadius: const .all(.circular(6)),
                side: isPureBlack
                    ? BorderSide(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.2,
                        ),
                        width: 0.5,
                      )
                    : BorderSide.none,
              ),
              child: InkWell(
                borderRadius: const .all(.circular(6)),
                onTap: () {
                  final seasonId = item.seasonId;
                  if (isCurr ||
                      pgcController.changingSeason ||
                      seasonId == null) {
                    return;
                  }
                  pgcController.changeSeason(seasonId, index).then((res) {
                    if (context.mounted && res) {
                      onSeasonChanged();
                      _jumpToCurrent(null, true);
                    }
                  });
                },
                child: Padding(
                  padding: const .symmetric(horizontal: 8),
                  child: Align(
                    alignment: .centerLeft,
                    child: Text(
                      item.seasonTitle ?? '',
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: TextStyle(
                        height: 1,
                        fontSize: 13,
                        color: isCurr
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                      strutStyle: const .new(height: 1, fontSize: 13),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
