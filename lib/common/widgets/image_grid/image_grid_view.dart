/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image_grid/image_grid_builder.dart';
import 'package:PiliPlus/common/widgets/image_viewer/gallery_viewer.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:material_ui/material_ui.dart';

class ImageModel {
  ImageModel({
    required num? width,
    required num? height,
    required this.url,
    this.liveUrl,
  }) {
    this.width = width == null || width == 0 ? 1 : width;
    this.height = height == null || height == 0 ? 1 : height;
  }

  late num width;
  late num height;
  String url;
  String? liveUrl;
  bool? _isLongPic;
  bool? _isWidePic;
  bool? _isLivePhoto;

  bool get isLongPic =>
      _isLongPic ??= (height / width) > Style.imgMaxRatio && width > 100;
  bool get isWidePic =>
      _isWidePic ??= (width / height) > Style.imgMaxRatio && height > 100;
  bool get isLivePhoto =>
      _isLivePhoto ??= enableLivePhoto && liveUrl?.isNotEmpty == true;

  static bool enableLivePhoto = Pref.enableLivePhoto;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is ImageModel) {
      return url == other.url &&
          width == other.width &&
          height == other.height &&
          liveUrl == other.liveUrl;
    }
    return false;
  }

  @override
  int get hashCode => Object.hash(url, width, height, liveUrl);
}

class ImageGridView extends StatefulWidget {
  const ImageGridView({
    super.key,
    required this.picArr,
    this.onViewImage,
    this.fullScreen = false,
    this.heroTagPrefix,
  });

  final List<ImageModel> picArr;
  final VoidCallback? onViewImage;
  final bool fullScreen;
  final String? heroTagPrefix;

  static bool horizontalPreview = Pref.horizontalPreview;
  static final _regex = RegExp(r'/videoV|/dynamicDetail$|/articlePage');
  static bool enableImgMenu = Pref.enableImgMenu;

  @override
  State<ImageGridView> createState() => _ImageGridViewState();

  static BorderRadius _borderRadius(
    int col,
    int length,
    int index, {
    Radius r = Style.imgRadius,
  }) {
    if (length == 1) return Style.mdRadius;

    final bool hasUp = index - col >= 0;
    final bool hasDown = index + col < length;

    final bool isRowStart = index % col == 0;
    final bool isRowEnd = index % col == col - 1 || index == length - 1;

    return BorderRadius.only(
      topLeft: !hasUp && isRowStart ? r : Radius.zero,
      topRight: !hasUp && isRowEnd ? r : Radius.zero,
      bottomLeft: !hasDown && isRowStart ? r : Radius.zero,
      bottomRight: !hasDown && isRowEnd ? r : Radius.zero,
    );
  }

  static const int _kMaxLongPicPixels = 1048576; // Hard 4.0 MB RGBA ceiling
  static const double _kOhosMaxImageDpr = 2.25;

  static Widget _buildCappedImage(
    BuildContext context, {
    required ImageModel item,
    required double width,
    required double height,
    required BorderRadius borderRadius,
    required Widget placeHolder,
  }) {
    final rawDpr = MediaQuery.devicePixelRatioOf(context);
    final dpr = PlatformUtils.isOhos && rawDpr > _kOhosMaxImageDpr
        ? _kOhosMaxImageDpr
        : rawDpr;
    final int cappedW;
    final int cappedH;
    if (item.isLongPic) {
      final reqW = math
          .min((width * dpr).ceil(), item.width.ceil())
          .clamp(64, 720);
      final minW = math.min(120, reqW);
      cappedW = math.min(
        reqW,
        math
            .sqrt(_kMaxLongPicPixels * item.width / item.height)
            .floor()
            .clamp(minW, reqW),
      );
      cappedH = math.max(
        1,
        math.min(
          item.height.ceil(),
          (_kMaxLongPicPixels / cappedW).floor(),
        ),
      );
    } else {
      final reqH = math
          .min((height * dpr).ceil(), item.height.ceil())
          .clamp(64, 720);
      final minH = math.min(120, reqH);
      cappedH = math.min(
        reqH,
        math
            .sqrt(_kMaxLongPicPixels * item.height / item.width)
            .floor()
            .clamp(minH, reqH),
      );
      cappedW = math.max(
        1,
        math.min(
          item.width.ceil(),
          (_kMaxLongPicPixels / cappedH).floor(),
        ),
      );
    }

    Widget image = Image(
      image: ResizeImage(
        CachedNetworkImageProvider(
          ImageUtils.thumbnailUrl(item.url, quality: 10),
        ),
        width: cappedW,
        height: cappedH,
        policy: ResizeImagePolicy.fit,
      ),
      width: width,
      height: height,
      fit: BoxFit.cover,
      alignment: item.isLongPic ? Alignment.topCenter : Alignment.center,
      gaplessPlayback: true,
      filterQuality: FilterQuality.low,
      colorBlendMode: NetworkImgLayer.reduce ? BlendMode.modulate : null,
      color: NetworkImgLayer.reduce ? NetworkImgLayer.reduceLuxColor : null,
      frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) {
          return child;
        }
        return placeHolder;
      },
      errorBuilder: (_, _, _) => placeHolder,
    );
    if (borderRadius != BorderRadius.zero) {
      image = ClipRRect(borderRadius: borderRadius, child: image);
    }
    return image;
  }

  static Widget _buildPlaceholder(
    BuildContext context,
    double width,
    double height,
  ) {
    final colorScheme = ColorScheme.of(context);
    final isDark = colorScheme.brightness == Brightness.dark;
    final placeholderColor = isDark && colorScheme.surface == Colors.black
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
        : colorScheme.onInverseSurface.withValues(alpha: 0.4);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: placeholderColor),
      child: Image.asset(
        Assets.loading,
        width: width,
        height: height,
        cacheWidth: width.cacheSize(context),
      ),
    );
  }
}

class _ImageGridViewState extends State<ImageGridView> {
  static int _heroTagSeq = 0;
  late final String _fallbackHeroTag;

  @override
  void initState() {
    super.initState();
    _fallbackHeroTag = '${++_heroTagSeq}';
  }

  String get _heroTag => widget.heroTagPrefix ?? _fallbackHeroTag;

  void _onTap(BuildContext context, int index) {
    final picArr = widget.picArr;
    final imgList = picArr.map(
      (item) {
        bool isLive = item.isLivePhoto;
        return SourceModel(
          sourceType: isLive ? .livePhoto : .networkImage,
          url: item.url,
          liveUrl: isLive ? item.liveUrl : null,
          width: isLive ? item.width.toInt() : null,
          height: isLive ? item.height.toInt() : null,
          isLongPic: item.isLongPic,
        );
      },
    ).toList();
    if (ImageGridView.horizontalPreview &&
        !widget.fullScreen &&
        Get.currentRoute.startsWith(ImageGridView._regex) &&
        !MediaQuery.isPortraitOf(context)) {
      final scaffoldState = MiniScaffold.maybeOf(context);
      if (scaffoldState != null) {
        widget.onViewImage?.call();
        scaffoldState.showBottomSheet(
          constraints: const BoxConstraints(),
          (context) => GalleryViewer(
            sources: imgList,
            initIndex: index,
            quality: GlobalData().imgQuality,
            hideSystemBar: false,
          ),
          enableDrag: false,
        );
        return;
      }
    }
    PageUtils.imageView(
      initialPage: index,
      imgList: imgList,
      tag: _heroTag,
    );
  }

  void _showMenu(BuildContext context, int index, Offset offset) {
    HapticFeedback.mediumImpact();
    final picArr = widget.picArr;
    final item = picArr[index];
    showMenu(
      context: context,
      position: PageUtils.menuPosition(offset),
      items: [
        if (PlatformUtils.isMobile)
          PopupMenuItem(
            height: 42,
            onTap: () => ImageUtils.onShareImg(item.url),
            child: const Text('分享', style: TextStyle(fontSize: 14)),
          ),
        PopupMenuItem(
          height: 42,
          onTap: () => ImageUtils.downloadImg([item.url]),
          child: const Text('保存图片', style: TextStyle(fontSize: 14)),
        ),
        if (PlatformUtils.isDesktop)
          PopupMenuItem(
            height: 42,
            onTap: () => PageUtils.launchURL(item.url),
            child: const Text('网页打开', style: TextStyle(fontSize: 14)),
          ),
        if (picArr.length > 1)
          PopupMenuItem(
            height: 42,
            onTap: () =>
                ImageUtils.downloadImg(picArr.map((item) => item.url).toList()),
            child: const Text('保存全部', style: TextStyle(fontSize: 14)),
          ),
        if (item.isLivePhoto)
          PopupMenuItem(
            height: 42,
            onTap: () => ImageUtils.downloadLivePhoto(
              url: item.url,
              liveUrl: item.liveUrl!,
              width: item.width.toInt(),
              height: item.height.toInt(),
            ),
            child: Text(
              '保存${Platform.isIOS ? '实况' : '视频'}',
              style: const TextStyle(fontSize: 14),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final picArr = widget.picArr;
    final heroTag = _heroTag;
    return Padding(
      padding: const .only(top: 6),
      child: ImageGridBuilder(
        picArr: picArr,
        heroTagPrefix: heroTag,
        onTap: (index) => _onTap(context, index),
        onSecondaryTapUp: ImageGridView.enableImgMenu && PlatformUtils.isDesktop
            ? (index, offset) => _showMenu(context, index, offset)
            : null,
        onLongPressStart: ImageGridView.enableImgMenu && PlatformUtils.isMobile
            ? (index, offset) => _showMenu(context, index, offset)
            : null,
        builder: (BuildContext context, ImageGridInfo info) {
          final width = info.size.width;
          final height = info.size.height;
          late final placeHolder = ImageGridView._buildPlaceholder(
            context,
            width,
            height,
          );
          return List.generate(picArr.length, (index) {
            void onTap() => _onTap(context, index);
            final item = picArr[index];
            final borderRadius = ImageGridView._borderRadius(
              info.column,
              picArr.length,
              index,
            );
            Widget child = Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if ((item.isLongPic || item.isWidePic) &&
                    item.url.isNotEmpty &&
                    width > 0 &&
                    height > 0 &&
                    item.width > 0 &&
                    item.height > 0)
                  ImageGridView._buildCappedImage(
                    context,
                    item: item,
                    width: width,
                    height: height,
                    borderRadius: borderRadius,
                    placeHolder: placeHolder,
                  )
                else
                  NetworkImgLayer(
                    src: item.url,
                    width: width,
                    height: height,
                    borderRadius: borderRadius,
                    alignment: item.isLongPic ? .topCenter : .center,
                    isCacheWidth: item.width <= item.height,
                    placeHolder: () => placeHolder,
                  ),
                if (item.isLivePhoto)
                  const PBadge(text: 'Live', right: 8, bottom: 8, type: .gray)
                else if (item.isLongPic)
                  const PBadge(text: '长图', right: 8, bottom: 8),
              ],
            );
            if (!item.isLongPic &&
                picArr.indexWhere((e) => !e.isLongPic && e.url == item.url) ==
                    index) {
              child = Hero(tag: '${item.url}$heroTag', child: child);
            }
            child = Semantics(
              label: '图片，第 ${index + 1} 张，共 ${picArr.length} 张',
              button: true,
              onTap: onTap,
              child: child,
            );
            return LayoutId(id: index, child: child);
          });
        },
      ),
    );
  }
}
