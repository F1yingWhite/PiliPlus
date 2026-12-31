import 'dart:async' show StreamSubscription;
import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/new_ep.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart'
    hide EpisodeItem;
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_svg/svg.dart';
import 'package:material_ui/material_ui.dart';

class EpisodePanel extends StatefulWidget {
  const EpisodePanel({
    super.key,
    required this.pgcController,
    required this.showEpisodes,
    required this.onChangeEpisode,
  });

  final ShowEpisodes showEpisodes;
  final PgcIntroController pgcController;
  final OnChangePgcEpisode onChangeEpisode;

  @override
  State<EpisodePanel> createState() => _EpisodePanelState();
}

class _EpisodePanelState extends State<EpisodePanel> {
  int? _seasonId;
  int get _index => _pgcController.episodeIndex;
  bool get _isEpisode => _pgcController.episodeType == .episode;

  NewEp? _newEp;
  List<EpisodeItem> _episodes = const [];
  late final isPugv = _episodes.isNotEmpty && _episodes.first.from == 'pugv';

  late final _pgcController = widget.pgcController;
  late final _videoDetailCtr = _pgcController.videoDetailCtr;
  late final StreamSubscription<int> _listener;
  late final ScrollController _scrollController;

  late final bool _isVip;
  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = .of(context);
  }

  @override
  void didUpdateWidget(EpisodePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _initIfNeeded();
  }

  @override
  void dispose() {
    _listener.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initIfNeeded();
    _isVip = Accounts.isVideoVip;

    _scrollController = ScrollController(keepScrollOffset: false);
    _listener = _videoDetailCtr.cid.listen(_onCidChanged);
    if (_index > 0) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToCurrent);
    }
  }

  void _jumpToCurrent([_, bool anim = false]) {
    if (!mounted || _episodes.isEmpty || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final scrollOffset = calcPageItemOffset(
      index: _index,
      itemCount: _episodes.length,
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

  (bool seasonChanged, bool dispose) _initIfNeeded() {
    if (_seasonId == _pgcController.seasonId) return const (false, false);
    final item = _pgcController.pgcItem;
    final episodes = item.episodes;
    if (episodes == null || episodes.isEmpty) {
      _episodes = const [];
      _newEp = null;
      return const (true, true);
    }
    _seasonId = _pgcController.seasonId;
    _episodes = episodes;
    _newEp = item.newEp;
    return const (true, false);
  }

  void _onCidChanged(int cid) {
    final (bool seasonChanged, bool dispose) = _initIfNeeded();
    if (dispose || !mounted) return;
    setState(() {});
    if (seasonChanged) {
      _jumpToCurrent();
    } else if (_isEpisode) {
      _jumpToCurrent(null, true);
    }
  }

  Widget _currEpisodeTitle() {
    if (_index < 0 || _index >= _episodes.length) {
      return const SizedBox.shrink();
    }
    final currEpisode = _episodes[_index];
    return Text(
      ' 正在播放：${currEpisode.longTitle ?? currEpisode.title ?? ''}',
      overflow: .ellipsis,
      style: TextStyle(fontSize: 12, color: colorScheme.outline),
    );
  }

  @override
  Widget build(BuildContext context) {
    final newEpTitle = _newEp?.title;
    final textScaler = MediaQuery.textScalerOf(context);
    final itemHeight = math.max(60.0, textScaler.scale(44) + 20);
    return Column(
      children: [
        Padding(
          padding: const .only(top: 5, bottom: 3),
          child: Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              const Text('合集 '),
              if (_isEpisode && _index >= 0 && _index < _episodes.length)
                Expanded(child: _currEpisodeTitle()),
              const SizedBox(width: 10),
              SizedBox(
                height: 40,
                child: TextButton(
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(.zero),
                  ),
                  onPressed: () =>
                      widget.showEpisodes(type: .pgc, episodeType: .episode),
                  child: Text(
                    _newEp?.desc?.contains('连载') == true && newEpTitle != null
                        ? '连载中，更新至${Utils.isStringNumeric(newEpTitle) ? '第$newEpTitle话' : newEpTitle}'
                        : _newEp?.desc ?? '查看全部',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: itemHeight,
          child: ListView.builder(
            padding: .zero,
            itemExtent: kPageItemExtent,
            scrollDirection: .horizontal,
            controller: _scrollController,
            itemCount: _episodes.length,
            physics: const AlwaysScrollableScrollPhysics(),
            addAutomaticKeepAlives: false,
            itemBuilder: (context, index) => _buildItem(index, itemHeight),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(int index, double itemHeight) {
    final item = _episodes[index];
    final isCurr = index == _index;
    final hasLongTitle = item.longTitle?.isNotEmpty == true;
    final color = isCurr ? colorScheme.primary : colorScheme.onSurface;
    final isPureBlack = colorScheme.surface == Colors.black;
    return Container(
      width: kPageItemExtent,
      height: itemHeight,
      margin: index != _episodes.length - 1 ? const .only(right: 10) : null,
      child: Material(
        color: isPureBlack
            ? colorScheme.surfaceContainerHigh
            : colorScheme.onInverseSurface,
        shape: RoundedRectangleBorder(
          borderRadius: const .all(.circular(6)),
          side: isPureBlack
              ? BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                  width: 0.5,
                )
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: const .all(.circular(6)),
          onTap: () {
            if (isCurr) return;
            if (item.badge == '会员' && !_isVip) {
              SmartDialog.showToast('需要大会员');
            }
            widget.onChangeEpisode(item, episodeType: .episode);
          },
          child: Padding(
            padding: const .symmetric(vertical: 8, horizontal: 10),
            child: Column(
              spacing: 3,
              crossAxisAlignment: .start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        maxLines: hasLongTitle ? 1 : 2,
                        TextSpan(
                          children: [
                            if (isCurr)
                              WidgetSpan(
                                alignment: .middle,
                                child: Padding(
                                  padding: const .only(right: 6),
                                  child: Image.asset(
                                    Assets.livingStatic,
                                    color: colorScheme.primary,
                                    height: 12,
                                    cacheHeight: 12.cacheSize(context),
                                    semanticLabel: "正在播放：",
                                  ),
                                ),
                              ),
                            TextSpan(
                              text: item.title ?? '第${index + 1}话',
                              style: TextStyle(
                                fontSize: 13,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (item.badge?.isNotEmpty == true) ...[
                      const SizedBox(width: 2),
                      if (item.badge == '会员')
                        SvgPicture.asset(
                          Assets.vipIcon,
                          height: 16,
                          semanticsLabel: "大会员",
                        )
                      else
                        Text(
                          item.badge!,
                          style: TextStyle(
                            fontSize: 11,
                            color: switch (item.badge) {
                              '限免' => colorScheme.freeColor,
                              '预告' => colorScheme.onSurfaceVariant,
                              _ => colorScheme.primary,
                            },
                          ),
                        ),
                    ],
                  ],
                ),
                if (hasLongTitle)
                  Text(
                    isPugv ? (item.title ?? '') : item.longTitle!,
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: TextStyle(fontSize: 13, color: color),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
