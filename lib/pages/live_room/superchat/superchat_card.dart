import 'dart:async' show Timer;

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/pages/member/widget/medal_widget.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/selectable_region_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/screenshot.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'package:PiliPlus/common/widgets/context_menu/live_menu_helper.dart';

class SuperChatCard extends StatefulWidget {
  const SuperChatCard({
    super.key,
    required this.item,
    this.onRemove,
    this.persistentSC = false,
    this.onReport,
    this.opacity = 1.0,
  });

  final SuperChatItem item;
  final VoidCallback? onRemove;
  final bool persistentSC;
  final VoidCallback? onReport;
  final double opacity;

  @override
  State<SuperChatCard> createState() => _SuperChatCardState();
}

class _SuperChatCardState extends State<SuperChatCard> {
  Timer? _timer;
  ValueNotifier<int>? _remains;
  late SuperChatItem item;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(SuperChatCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.item != oldWidget.item ||
        widget.persistentSC != oldWidget.persistentSC) {
      _init();
    }
  }

  void _closeRemains() {
    _remains?.dispose();
    _remains = null;
  }

  void _init() {
    item = widget.item;
    _cancelTimer();
    _closeRemains();
    if (widget.persistentSC) return;
    if (item.expired) {
      _remove();
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final offset = item.endTime - now;
    if (offset > 0) {
      _remains = ValueNotifier<int>(offset);
      _startTimer();
    } else {
      _remove();
    }
  }

  void _remove() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _cancelTimer();
      _timer = Timer(const Duration(seconds: 1), _onRemove);
    });
  }

  void _onRemove() {
    if (!mounted) return;
    item.expired = true;
    widget.onRemove?.call();
  }

  void _callback(_) {
    final remains = _remains;
    if (remains == null) {
      _cancelTimer();
      return;
    }
    final val = remains.value;
    if (val > 0) {
      remains.value = val - 1;
    } else {
      _cancelTimer();
      _onRemove();
    }
  }

  void _startTimer() {
    _cancelTimer();
    _timer = Timer.periodic(const Duration(seconds: 1), _callback);
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _cancelTimer();
    _closeRemains();
    super.dispose();
  }

  void _showMenu(Offset offset, SuperChatItem item) {
    final flag = _timer != null;
    if (flag) {
      _cancelTimer();
    }
    showMenu(
      context: context,
      position: PageUtils.menuPosition(offset),
      items: [
        PopupMenuItem(
          height: 38,
          onTap: () => Get.toNamed('/member?mid=${item.uid}'),
          child: Text(
            '访问: ${item.userInfo.uname}',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () => Utils.copyText(item.message),
          child: const Text(
            '复制 SC 文本',
            style: TextStyle(fontSize: 13),
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () => Utils.copyText(Utils.jsonEncoder.convert(item.toJson())),
          child: const Text(
            '复制 SC 信息',
            style: TextStyle(fontSize: 13),
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () {
            if (!mounted) return;
            _screenShot(context, item);
          },
          child: const Text(
            '保存为图片',
            style: TextStyle(fontSize: 13),
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: widget.onReport,
          child: const Text(
            '举报',
            style: TextStyle(fontSize: 13),
          ),
        ),
      ],
    ).whenComplete(() {
      if (flag &&
          mounted &&
          !widget.persistentSC &&
          _remains != null &&
          _timer == null) {
        _startTimer();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return _build(
      item: item,
      remains: _remains,
      showMenu: _showMenu,
      bgCacheHeight: _kTopHeight.cacheSize(context),
      opacity: widget.opacity.clamp(0.0, 1.0),
    );
  }
}

Color _applyOpacity(Color color, double opacity) =>
    opacity >= 1.0 ? color : color.withValues(alpha: color.a * opacity);

Widget _build({
  required SuperChatItem item,
  Function(Offset, SuperChatItem)? showMenu,
  ValueNotifier<int>? remains,
  int? bgCacheHeight,
  double opacity = 1.0,
}) {
  final bottomColor = _applyOpacity(
    ColourUtils.parseColor(item.backgroundBottomColor),
    opacity,
  );
  final border = BorderSide(color: bottomColor);

  Widget name = Text(
    item.userInfo.uname,
    maxLines: 1,
    overflow: .ellipsis,
    style: TextStyle(
      color: _applyOpacity(
        ColourUtils.parseColor(item.userInfo.nameColor),
        opacity,
      ),
    ),
  );
  if (item.medalInfo case final medal?) {
    try {
      name = Row(
        spacing: 5,
        children: [
          opacity >= 1.0
              ? MedalWidget.fromMedalInfo(
                  medal: medal,
                  padding: MedalWidget.mediumPadding,
                )
              : MedalWidget(
                  medalName: medal.name!,
                  level: medal.level!,
                  backgroundColor: _applyOpacity(
                    ColourUtils.parseMedalColor(medal.v2MedalColorStart!),
                    opacity,
                  ),
                  nameColor: _applyOpacity(
                    ColourUtils.parseColor(medal.v2MedalColorText!),
                    opacity,
                  ),
                  padding: MedalWidget.mediumPadding,
                ),
          Flexible(child: name),
        ],
      );
    } catch (e, s) {
      if (kDebugMode) {
        Utils.reportError(e, s);
      }
    }
  }

  Widget price = Text("￥${item.price}", style: TextStyle(color: bottomColor));
  Widget? remains_;
  if (remains != null) {
    remains_ = RepaintBoundary(
      child: ValueListenableBuilder<int>(
        valueListenable: remains,
        builder: (_, value, _) => Text(
          value.toString(),
          style: TextStyle(
            fontSize: 14,
            color: bottomColor.withValues(alpha: bottomColor.a * 0.78),
          ),
        ),
      ),
    );
  } else {
    price = Row(
      crossAxisAlignment: .end,
      mainAxisAlignment: .spaceBetween,
      spacing: 4,
      children: [
        price,
        Flexible(
          child: Text(
            DateFormatUtils.format(
              item.startSime,
              format: DateFormatUtils.longFormatDs,
            ),
            maxLines: 1,
            overflow: .ellipsis,
            style: TextStyle(color: bottomColor, fontSize: 13.5),
          ),
        ),
      ],
    );
  }

  Widget top = Container(
    decoration: BoxDecoration(
      borderRadius: const .vertical(top: .circular(8)),
      color: _applyOpacity(
        ColourUtils.parseColor(item.backgroundColor),
        opacity,
      ),
      border: Border(top: border, left: border, right: border),
      image: item.backgroundImage == null
          ? null
          : DecorationImage(
              alignment: .topRight,
              opacity: opacity,
              image: ResizeImage.resizeIfNeeded(
                null,
                bgCacheHeight,
                CachedNetworkImageProvider(
                  ImageUtils.safeThumbnailUrl(item.backgroundImage),
                ),
              ),
            ),
    ),
    constraints: const BoxConstraints(minHeight: _kTopHeight),
    padding: const EdgeInsets.all(_kTopPadding),
    child: Row(
      spacing: 12,
      children: [
        _avatar(item.userInfo.face, item.userInfo.faceFrame, opacity: opacity),
        Expanded(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [name, price],
          ),
        ),
        ?remains_,
      ],
    ),
  );

  final Widget msg;

  final style = TextStyle(
    color: _applyOpacity(
      ColourUtils.parseColor(item.messageFontColor),
      opacity,
    ),
    // decoration: widget.persistentSC && item.deleted
    //     ? .lineThrough
    //     : null,
    // decorationThickness: 1.5,
    // decorationStyle: .double,
    // decorationColor: Colors.white,
  );

  if (showMenu != null) {
    void showMenu_(TapUpDetails e) => showMenu(e.globalPosition, item);
    top = GestureDetector(
      onTapUp: showMenu_,
      onSecondaryTapUp: PlatformUtils.isDesktop ? showMenu_ : null,
      child: top,
    );
    msg = TextSelectionTheme(
      data: TextSelectionThemeData(
        selectionColor: Color.lerp(bottomColor, Colors.black, .26),
        selectionHandleColor: Color.lerp(
          bottomColor,
          Colors.white,
          .26,
        ),
      ),
      child: SelectionText(
        item.message,
        contextMenuBuilder: scMenuBuilder,
        style: style,
      ),
    );
  } else {
    msg = Text(item.message, style: style);
  }

  return Column(
    mainAxisSize: .min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      top,
      Container(
        decoration: BoxDecoration(
          borderRadius: const .vertical(bottom: .circular(8)),
          color: bottomColor,
        ),
        padding: const .all(8),
        child: msg,
      ),
    ],
  );
}

const _kAvatarSize = 45.0;
const _kTopPadding = 8.0;
const _kTopHeight = _kAvatarSize + 2 * _kTopPadding;

Widget _avatar(String face, String? faceFrame, {double opacity = 1.0}) {
  final Color? color = opacity < 1.0
      ? Color.fromRGBO(255, 255, 255, opacity)
      : null;
  final BlendMode? colorBlendMode = opacity < 1.0 ? BlendMode.modulate : null;
  final avatar = NetworkImgLayer(
    src: face,
    width: _kAvatarSize,
    height: _kAvatarSize,
    type: .avatar,
    color: color,
    colorBlendMode: colorBlendMode,
  );
  if (faceFrame != null && faceFrame.isNotEmpty) {
    const ratio = 1.16;
    const pendantSize = _kAvatarSize * ratio;
    const offset = ((1 - ratio) * _kAvatarSize) / 2;
    return Stack(
      clipBehavior: .none,
      alignment: .center,
      children: [
        avatar,
        Positioned(
          top: offset,
          child: NetworkImgLayer(
            type: .emote,
            width: pendantSize,
            height: pendantSize,
            src: faceFrame,
            color: color,
            colorBlendMode: colorBlendMode,
            placeHolder: () => null,
          ),
        ),
      ],
    );
  }
  return avatar;
}

Future<void> _screenShot(BuildContext context, SuperChatItem item) async {
  final image = await Screenshot.screenshot(
    context,
    Material(
      type: .transparency,
      child: _build(
        item: item,
        bgCacheHeight: (_kTopHeight * 3).round(),
      ),
    ),
    constraints: const BoxConstraints(maxWidth: 400),
    pixelRatio: 3,
    future: Future.pause, // wait for asset async loaded
  );
  try {
    final bytes = await image.toByteData(format: .png);
    if (bytes == null) return;
    final picName =
        'Bili_SuperChat_${item.roomid}_${item.userInfo.uname}_￥${item.price}_${item.id}';
    ImageUtils.saveByteImg(
      bytes: bytes.buffer.asUint8List(),
      fileName: picName,
    );
  } finally {
    image.dispose();
  }
}
