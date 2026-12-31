import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

class ActionPanel extends StatelessWidget {
  const ActionPanel({
    super.key,
    required this.item,
  });
  final DynamicItemModel item;

  static final _iconScaleTween = Tween<double>(begin: 0.78, end: 1.0);
  static final _countScaleTween = Tween<double>(begin: 0.85, end: 1.0);
  static final _likingDynIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final moduleStat = item.modules.moduleStat;
    if (moduleStat == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final outline = theme.colorScheme.outline;
    final forward = moduleStat.forward;
    final comment = moduleStat.comment;
    final like = moduleStat.like;
    final btnStyle = TextButton.styleFrom(
      tapTargetSize: .padded,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      foregroundColor: outline,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        Expanded(
          child: Builder(
            builder: (context) {
              return TextButton.icon(
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => RepostPanel(
                    item: item,
                    onSuccess: () {
                      if (forward != null) {
                        forward.count = (forward.count ?? 0) + 1;
                      }
                      if (context.mounted) {
                        (context as Element?)?.markNeedsBuild();
                      }
                    },
                    replyInfo: item.basic?.replyInfo,
                    mentionItem: item.modules.moduleAuthor?.mentionItem,
                  ),
                ),
                icon: Icon(
                  FontAwesomeIcons.shareFromSquare,
                  size: 16,
                  color: outline,
                  semanticLabel: "转发",
                ),
                style: btnStyle,
                label: Text(
                  forward?.count != null
                      ? NumUtils.numFormat(forward!.count)
                      : '转发',
                ),
              );
            },
          ),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: () => PageUtils.pushDynDetail(
              item,
              isPush: true,
              viewComment: true,
            ),
            icon: Icon(
              FontAwesomeIcons.comment,
              size: 16,
              color: outline,
              semanticLabel: "评论",
            ),
            style: btnStyle,
            label: Text(
              comment?.count != null
                  ? NumUtils.numFormat(comment!.count)
                  : '评论',
            ),
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              final isLiked = like?.status ?? false;
              final likeIcon = Icon(
                isLiked
                    ? FontAwesomeIcons.solidThumbsUp
                    : FontAwesomeIcons.thumbsUp,
                key: ValueKey<bool>(isLiked),
                size: 16,
                color: isLiked ? primary : outline,
                semanticLabel: isLiked ? '已赞' : '点赞',
              );
              return TextButton.icon(
                onPressed: like == null || item.idStr == null
                    ? null
                    : () async {
                        final dynId = item.idStr!;
                        if (!_likingDynIds.add(dynId)) return;
                        try {
                          await RequestUtils.onLikeDynamic(
                            item,
                            isLiked,
                            () {
                              if (context.mounted) {
                                (context as Element?)?.markNeedsBuild();
                              }
                            },
                          );
                        } finally {
                          _likingDynIds.remove(dynId);
                        }
                      },
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutBack,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: _iconScaleTween.animate(animation),
                      child: child,
                    ),
                  ),
                  child: likeIcon,
                ),
                style: btnStyle,
                label: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: _countScaleTween.animate(animation),
                      child: child,
                    ),
                  ),
                  child: Text(
                    like?.count != null
                        ? NumUtils.numFormat(like!.count)
                        : '点赞',
                    key: ValueKey<int?>(like?.count),
                    style: TextStyle(color: isLiked ? primary : outline),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
