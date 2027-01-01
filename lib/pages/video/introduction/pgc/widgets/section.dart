import 'dart:async' show StreamSubscription;
import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/section.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart'
    hide EpisodeItem;
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

const double _itemExtent = 140;

class SectionPanel extends StatefulWidget {
  const SectionPanel({
    super.key,
    required this.pgcController,
    required this.showEpisodes,
    required this.onChangeEpisode,
  });

  final ShowEpisodes showEpisodes;
  final PgcIntroController pgcController;
  final OnChangePgcEpisode onChangeEpisode;

  @override
  State<SectionPanel> createState() => _SectionPanelState();
}

class _SectionPanelState extends State<SectionPanel> {
  int? _seasonId;
  int get _index => _pgcController.pvIndex;
  bool get _isSection => _pgcController.episodeType == .section;
  List<Section> _sections = const [];
  List<EpisodeItem> _episodes = const [];

  late final _pgcController = widget.pgcController;
  late final _videoDetailCtr = _pgcController.videoDetailCtr;
  int get _sectionIndex => _pgcController.sectionIndex;
  late final StreamSubscription<int> _listener;
  late final ScrollController _scrollController;
  late final ListController _sectionListController;
  late final ScrollController _sectionScrollController;

  late final bool _isVip;
  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = .of(context);
  }

  @override
  void didUpdateWidget(SectionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _initIfNeeded();
  }

  @override
  void dispose() {
    _listener.cancel();
    _scrollController.dispose();
    _sectionListController.dispose();
    _sectionScrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initIfNeeded();
    _isVip = Accounts.isVideoVip;

    _scrollController = ScrollController(keepScrollOffset: false);
    _listener = _videoDetailCtr.cid.listen(_onCidChanged);
    _sectionScrollController = ScrollController(keepScrollOffset: false);
    _sectionListController = ListController();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) {
        if (!mounted ||
            _sections.isEmpty ||
            !_sectionScrollController.hasClients ||
            !_sectionListController.isAttached) {
          return;
        }
        final targetIndex = _sectionIndex.clamp(0, _sections.length - 1);
        _sectionListController.jumpToItem(
          alignment: 0.25,
          index: targetIndex,
          scrollController: _sectionScrollController,
        );
      },
    );
    if (_index > 0) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToCurrent);
    }
  }

  void _jumpToCurrent([_, bool anim = false]) {
    if (!mounted || _episodes.isEmpty || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final scrollOffset = calcPageItemOffsetSeparated(
      index: _index,
      separator: 10,
      extent: _itemExtent,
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
    final sections = item.sections;
    if (sections == null || sections.isEmpty) {
      _sections = const [];
      _episodes = const [];
      return const (true, true);
    }
    _seasonId = _pgcController.seasonId;
    _sections = sections;
    final clampedIndex = _sectionIndex.clamp(0, _sections.length - 1);
    if (_pgcController.sectionIndex != clampedIndex) {
      _pgcController.sectionIndex = clampedIndex;
    }
    _episodes = _sections[clampedIndex].episodes ?? const [];
    return const (true, false);
  }

  void _onCidChanged(int cid) {
    final (bool seasonChanged, bool dispose) = _initIfNeeded();
    if (dispose || !mounted) return;
    setState(() {});
    if (seasonChanged) {
      _jumpToCurrent();
    } else if (_isSection) {
      _jumpToCurrent(null, true);
    }
  }

  void _updateSection(int sectionIndex) {
    if (_sectionIndex == sectionIndex ||
        sectionIndex < 0 ||
        sectionIndex >= _sections.length) {
      return;
    }
    _pgcController.sectionIndex = sectionIndex;
    _episodes = _sections[sectionIndex].episodes ?? const [];
    setState(() {});
    final episode = _episodes.getOrNull(_index);
    if (episode?.cid == _pgcController.cid.rawValue) {
      _jumpToCurrent();
    } else {
      _scrollController.jumpToTop();
    }
    if (_sectionScrollController.hasClients &&
        _sectionListController.isAttached) {
      _sectionListController.animateToItem(
        alignment: 0.25,
        index: () => _sectionIndex,
        scrollController: _sectionScrollController,
        duration: (_) => const Duration(milliseconds: 500),
        curve: (_) => Curves.easeInOut,
      );
    }
  }

  Widget _buildSection(int index) {
    final section = _sections[index];
    return Padding(
      padding: const .only(right: 30),
      child: GestureDetector(
        behavior: .translucent,
        onTap: () => _updateSection(index),
        child: Padding(
          padding: const .symmetric(vertical: 8),
          child: Text(
            section.title ?? (index + 1).toString(),
            style: TextStyle(
              height: 1,
              fontSize: 14,
              color: index == _sectionIndex
                  ? colorScheme.onSecondaryContainer
                  : colorScheme.outline,
            ),
            strutStyle: const .new(leading: 0, height: 1, fontSize: 14),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sections.isEmpty) {
      return const SizedBox.shrink();
    }
    final textScaler = MediaQuery.textScalerOf(context);
    final tabHeight = math.max(30.0, textScaler.scale(14) + 16);
    final cardHeight = 82.0 + 4.0 + math.max(39.0, textScaler.scale(35) + 6);
    return Column(
      children: [
        const SizedBox(height: 6),
        SizedBox(
          height: tabHeight,
          child: CustomScrollView(
            scrollDirection: .horizontal,
            controller: _sectionScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const .only(right: 50),
                sliver: SuperSliverList.builder(
                  addAutomaticKeepAlives: false,
                  itemCount: _sections.length,
                  listController: _sectionListController,
                  itemBuilder: (context, index) => _buildSection(index),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: cardHeight,
          child: ListView.separated(
            addAutomaticKeepAlives: false,
            padding: .zero,
            scrollDirection: .horizontal,
            controller: _scrollController,
            itemCount: _episodes.length,
            physics: const AlwaysScrollableScrollPhysics(),
            itemBuilder: (context, index) =>
                SizedBox(width: _itemExtent, child: _buildItem(index)),
            separatorBuilder: (context, index) => const SizedBox(width: 10),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(int index) {
    final item = _episodes[index];
    final color = item.cid == _pgcController.cid.rawValue
        ? colorScheme.primary
        : colorScheme.onSurface;
    return GestureDetector(
      behavior: .translucent,
      onTap: () {
        if (item.cid == null || item.cid == 0) {
          PiliScheme.videoPush(item.aid, item.bvid);
          return;
        }
        if (item.badge == '会员' && !_isVip) {
          SmartDialog.showToast('需要大会员');
        }
        widget.onChangeEpisode(item, episodeType: .section);
      },
      child: Column(
        spacing: 4,
        crossAxisAlignment: .stretch,
        children: [
          Stack(
            clipBehavior: .none,
            children: [
              NetworkImgLayer(
                src: item.cover,
                height: 82,
                width: _itemExtent,
                borderRadius: Style.borderRadius6,
              ),
              if (item.duration != null)
                PBadge(
                  text: DurationUtils.formatDuration(item.duration! ~/ 1000),
                  right: 4,
                  bottom: 4,
                  type: .gray,
                  size: .small,
                  padding: const .symmetric(horizontal: 2, vertical: 1),
                ),
              if (item.badge?.isNotEmpty ?? false)
                PBadge(
                  text: item.badge,
                  top: 4,
                  right: 4,
                  size: .small,
                  type: item.badgeType,
                  padding: const .symmetric(horizontal: 2, vertical: 1),
                ),
            ],
          ),
          Text.rich(
            TextSpan(
              text: item.title,
              children: item.longTitle?.isNotEmpty == true
                  ? [TextSpan(text: ' ${item.longTitle}')]
                  : null,
            ),
            maxLines: 2,
            overflow: .ellipsis,
            style: TextStyle(fontSize: 12.5, color: color, height: 1.3),
          ),
        ],
      ),
    );
  }
}
