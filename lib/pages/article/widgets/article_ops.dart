import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_reverse.dart';
import 'package:PiliPlus/models_new/article/article_view/ops.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

class ArticleOpus extends StatelessWidget {
  const ArticleOpus({
    super.key,
    required this.reverse,
    required this._ops,
  });

  final bool reverse;
  final List<ArticleOps>? _ops;

  @override
  Widget build(BuildContext context) {
    if (_ops == null || _ops.isEmpty) {
      return const SliverToBoxAdapter();
    }

    final capOhosDpr =
        PlatformUtils.isOhos && MediaQuery.devicePixelRatioOf(context) > 2.25;

    return SliverListReverse.separated(
      reverse: reverse,
      itemCount: _ops.length,
      itemBuilder: (context, index) {
        try {
          final item = _ops[index];
          switch (item.insert) {
            case String e:
              return Text(e);
            case Insert(:final card):
              if (card != null) {
                if (card.url?.isNotEmpty == true) {
                  Widget image = CachedNetworkImage(
                    gaplessPlayback: true,
                    imageUrl: ImageUtils.thumbnailUrl(
                      card.url,
                      quality: 60,
                    ),
                  );
                  if (capOhosDpr) {
                    image = MediaQuery(
                      data: const MediaQueryData(devicePixelRatio: 2.25),
                      child: image,
                    );
                  }
                  final child = GestureDetector(
                    onTap: () {
                      switch (item.attributes?.clazz) {
                        case 'article-card card':
                          final id = card.id;
                          if (id != null) {
                            final articleId = id.startsWith('cv')
                                ? id.substring(2)
                                : id;
                            if (articleId.isNotEmpty) {
                              ArticlePage.toArticlePage(
                                id: articleId,
                                type: .read,
                              );
                            }
                          }
                        case 'video-card card':
                          if (card.id != null) {
                            PiliScheme.videoPush(null, card.id);
                          }
                        case 'vote-card card':
                          if (card.id case final id?) {
                            final voteId = int.tryParse(id);
                            if (voteId != null) {
                              showVoteDialog(context, voteId);
                            }
                          }
                      }
                    },
                    child: ClipRRect(
                      borderRadius: Style.mdRadius,
                      child: image,
                    ),
                  );
                  if (card.width != null &&
                      card.width! > 0 &&
                      card.height != null &&
                      card.height! > 0) {
                    return AspectRatio(
                      aspectRatio: card.width! / card.height!,
                      child: child,
                    );
                  }
                  return child;
                }
              }
          }
          return Text(item.attributes.toString());
        } catch (e) {
          return Text(e.toString());
        }
      },
      separatorBuilder: (context, index) => const SizedBox(height: 10),
    );
  }
}
