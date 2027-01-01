part of 'view.dart';

final _dmSpotsCache = Expando<List<FlSpot>>('dmSpots');

Widget buildDmChart(
  Color color,
  List<double> dmTrend,
  VideoDetailController videoDetailController, [
  double offset = 0,
]) {
  if (dmTrend.isEmpty) {
    return const SizedBox.shrink();
  }
  final spots = _dmSpotsCache[dmTrend] ??= List<FlSpot>.generate(
    dmTrend.length,
    (index) => FlSpot(
      index.toDouble(),
      dmTrend[index],
    ),
    growable: false,
  );
  return IgnorePointer(
    child: Container(
      height: 12,
      margin: EdgeInsets.only(
        bottom:
            videoDetailController.viewPointList.isNotEmpty &&
                videoDetailController.showVP.value
            ? 19.25 + offset
            : 4.25 + offset,
      ),
      child: RepaintBoundary(
        child: LineChart(
          LineChartData(
            titlesData: const FlTitlesData(show: false),
            lineTouchData: const LineTouchData(enabled: false),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            minX: 0,
            maxX: math.max(1.0, (dmTrend.length - 1).toDouble()),
            minY: 0,
            maxY: math.max(1.0, dmTrend.max),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                barWidth: 1,
                color: color,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(
                  show: true,
                  color: color.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
          duration: Duration.zero,
        ),
      ),
    ),
  );
}

const _kBarMargin = 20.0;

Widget buildSeekPreviewWidget(
  PlPlayerController plPlayerController,
  ValueGetter<Size> getSize,
  ValueGetter<bool> isMounted,
) {
  return Obx(
    () {
      if (!plPlayerController.showPreview.value) {
        return const SizedBox.shrink();
      }

      try {
        final size = getSize();
        final maxWidth = size.width;
        final maxHeight = size.height;

        final data = plPlayerController.videoShot?.dataOrNull;
        if (data == null) {
          return const SizedBox.shrink();
        }

        final double scale = PlatformUtils.isDesktop
            ? maxHeight > maxWidth
                  ? 3
                  : 4
            : plPlayerController.isFullScreen.value &&
                  !plPlayerController.isVertical
            ? 4
            : 3;
        double height = 27 * scale;
        final compatHeight = maxHeight - 140;
        if (compatHeight > 50) {
          height = math.min(height, compatHeight);
        }

        final int imgXLen = data.imgXLen;
        final int imgYLen = data.imgYLen;
        final int totalPerImage = data.totalPerImage;
        if (data.image.isEmpty ||
            totalPerImage <= 0 ||
            imgXLen <= 0 ||
            imgYLen <= 0) {
          return const SizedBox.shrink();
        }
        double imgXSize = data.imgXSize;
        double imgYSize = data.imgYSize;

        return Obx(
          () {
            final index = plPlayerController.previewIndex.value;
            if (index == null || index < 0) {
              return const SizedBox.shrink();
            }
            int pageIndex = (index ~/ totalPerImage).clamp(
              0,
              data.image.length - 1,
            );
            int align = index % totalPerImage;
            int x = align % imgXLen;
            int y = align ~/ imgXLen;
            final url = data.image[pageIndex];

            final dx = plPlayerController.hoverDx;
            final hovering = dx != null;
            final position = hovering
                ? DurationUtils.formatDuration(
                    plPlayerController.seekPosition.value,
                  )
                : null;

            final child = ClipRRect(
              borderRadius: Style.mdRadius,
              child: VideoShotImage(
                controller: plPlayerController,
                url: url,
                x: x,
                y: y,
                imgXLen: imgXLen,
                imgYLen: imgYLen,
                imgXSize: imgXSize,
                imgYSize: imgYSize,
                height: height,
                onSetSize: (xSize, ySize) => data
                  ..imgXSize = imgXSize = xSize
                  ..imgYSize = imgYSize = ySize,
                position: position,
              ),
            );

            if (hovering) {
              final width = imgYSize > 0 ? height * imgXSize / imgYSize : 0.0;
              final maxLeft = math.max(
                _kBarMargin,
                maxWidth - width - _kBarMargin,
              );
              final left = clampDouble(
                dx - width / 2 + _kBarMargin,
                _kBarMargin,
                maxLeft,
              );

              return Positioned(
                left: left,
                bottom: 80,
                child: child,
              );
            }
            return Center(child: child);
          },
        );
      } catch (e) {
        if (kDebugMode) rethrow;
        return const SizedBox.shrink();
      }
    },
  );
}

class VideoShotImage extends StatefulWidget {
  const VideoShotImage({
    super.key,
    required this.controller,
    required this.url,
    required this.x,
    required this.y,
    int imgXLen = 10,
    int imgYLen = 10,
    required this.imgXSize,
    required this.imgYSize,
    required this.height,
    required this.onSetSize,
    this.position,
  }) : imgXLen = imgXLen > 0 ? imgXLen : 10,
       imgYLen = imgYLen > 0 ? imgYLen : 10;

  final PlPlayerController controller;
  final String url;
  final int x;
  final int y;
  final int imgXLen;
  final int imgYLen;
  final double imgXSize;
  final double imgYSize;
  final double height;
  final Function(double imgXSize, double imgYSize) onSetSize;
  final String? position;

  @override
  State<VideoShotImage> createState() => _VideoShotImageState();
}

Future<ui.Image?> _getImg(String url) async {
  final cacheKey = Utils.getFileName(url, fileExt: false);
  try {
    final fileInfo = await CacheManager.manager.getSingleFile(
      ImageUtils.safeThumbnailUrl(url),
      key: cacheKey,
      headers: Constants.baseHeaders,
    );
    return await _loadImg(fileInfo.path);
  } catch (_) {
    return null;
  }
}

Future<ui.Image?> _loadImg(String path) async {
  final codec = await ui.instantiateImageCodecFromBuffer(
    await ImmutableBuffer.fromFilePath(path),
  );
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

class _VideoShotImageState extends State<VideoShotImage> {
  late Size _size;
  late Rect _srcRect;
  late Rect _dstRect;
  late RRect _rrect;
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _initSize();
    _loadImg();
  }

  void _initSizeIfNeeded() {
    if (_size.width.isNaN) {
      _initSize();
    }
  }

  void _replaceImage(ui.Image? next) {
    if (identical(_image, next)) return;
    _image?.dispose();
    _image = next;
  }

  void _initSize() {
    if (widget.imgXSize <= 0 || widget.imgYSize <= 0) {
      if (_image != null && _image!.width > 0 && _image!.height > 0) {
        final imgXSize = _image!.width / widget.imgXLen;
        final imgYSize = _image!.height / widget.imgYLen;
        final height = widget.height;
        final width = height * imgXSize / imgYSize;
        _setRect(width, height);
        _setSrcRect(imgXSize, imgYSize);
        widget.onSetSize(imgXSize, imgYSize);
      } else {
        _setRect(double.nan, double.nan);
        _setSrcRect(widget.imgXSize, widget.imgYSize);
      }
    } else {
      final height = widget.height;
      final width = height * widget.imgXSize / widget.imgYSize;
      _setRect(width, height);
      _setSrcRect(widget.imgXSize, widget.imgYSize);
    }
  }

  void _setRect(double width, double height) {
    _size = Size(width, height);
    _dstRect = Rect.fromLTRB(0, 0, width, height);
    _rrect = RRect.fromRectAndRadius(_dstRect, const Radius.circular(10));
  }

  void _setSrcRect(double imgXSize, double imgYSize) {
    _srcRect = Rect.fromLTWH(
      widget.x * imgXSize,
      widget.y * imgYSize,
      imgXSize,
      imgYSize,
    );
  }

  Future<void> _loadImg() async {
    final controller = widget.controller;
    final url = widget.url;
    final cache = controller.previewCache;
    _replaceImage(controller.getPreviewImage(url));
    if (_image != null) {
      _initSizeIfNeeded();
    } else if (!cache.containsKey(url)) {
      final gen = controller.previewGen;
      cache[url] = null;
      final image = await _getImg(url);
      if (image != null) {
        if (!mounted || gen != controller.previewGen) {
          image.dispose();
          if (gen == controller.previewGen && cache[url] == null) {
            cache.remove(url);
          }
          return;
        }
        final keepForWidget = widget.url == url;
        if (!controller.storePreviewImage(
          url,
          image,
          gen,
          retainHandle: keepForWidget,
        )) {
          if (keepForWidget) {
            image.dispose();
          }
          return;
        }
        if (keepForWidget) {
          _replaceImage(image);
          _initSizeIfNeeded();
          setState(() {});
        }
      } else {
        if (gen == controller.previewGen && cache[url] == null) {
          cache.remove(url);
        }
      }
    }
  }

  @override
  void didUpdateWidget(VideoShotImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _loadImg();
    }
    if (oldWidget.height != widget.height ||
        oldWidget.imgXSize != widget.imgXSize ||
        oldWidget.imgYSize != widget.imgYSize ||
        oldWidget.imgXLen != widget.imgXLen ||
        oldWidget.imgYLen != widget.imgYLen) {
      _initSize();
    } else if (oldWidget.x != widget.x || oldWidget.y != widget.y) {
      _setSrcRect(widget.imgXSize, widget.imgYSize);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    super.dispose();
  }

  late final _imgPaint = Paint()..filterQuality = FilterQuality.medium;
  late final _borderPaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = kPreviewStroke;

  @override
  Widget build(BuildContext context) {
    if (_image != null && !_image!.debugDisposed && _size.isFinite) {
      return CroppedImage(
        size: _size,
        image: _image!,
        srcRect: _srcRect,
        dstRect: _dstRect,
        rrect: _rrect,
        imgPaint: _imgPaint,
        borderPaint: _borderPaint,
        position: widget.position,
      );
    }
    return const SizedBox.shrink();
  }
}

const double _triangleHeight = 5.6;

class _DanmakuTip extends SingleChildRenderObjectWidget {
  const _DanmakuTip({this.offset = 0, super.child});

  final double offset;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDanmakuTip(offset: offset);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDanmakuTip renderObject,
  ) {
    renderObject.offset = offset;
  }
}

class _RenderDanmakuTip extends RenderProxyBox {
  _RenderDanmakuTip({
    required this._offset,
  });

  static final Paint _fillPaint = Paint()
    ..color = const Color(0xB3000000)
    ..style = PaintingStyle.fill;
  static final Paint _strokePaint = Paint()
    ..color = const Color(0x7EFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.25;

  double _offset;
  double get offset => _offset;
  set offset(double value) {
    if (_offset == value) return;
    _offset = value;
    _cachedPath = null;
    markNeedsPaint();
  }

  Path? _cachedPath;
  Size? _cachedSize;

  Path _getPath(Size size) {
    if (_cachedPath != null && _cachedSize == size) {
      return _cachedPath!;
    }
    _cachedSize = size;
    final radius = size.height / 2;
    const triangleBase = _triangleHeight * 2 / 3;

    final dx = size.width / 2 + _offset;
    final minX = radius + triangleBase;
    final maxX = size.width - minX;
    final triangleCenterX = minX <= maxX
        ? dx.clamp(minX, maxX)
        : size.width / 2;
    return _cachedPath = Path()
      // triangle (exceed)
      ..moveTo(triangleCenterX - triangleBase, 0)
      ..lineTo(triangleCenterX, -_triangleHeight)
      ..lineTo(triangleCenterX + triangleBase, 0)
      // top
      ..lineTo(size.width - radius, 0)
      // right
      ..arcToPoint(
        Offset(size.width - radius, size.height),
        radius: Radius.circular(radius),
      )
      // bottom
      ..lineTo(radius, size.height)
      // left
      ..arcToPoint(
        Offset(radius, 0),
        radius: Radius.circular(radius),
      )
      ..close();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final path = _getPath(size);

    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..drawPath(path, _fillPaint)
      ..drawPath(path, _strokePaint)
      ..restore();

    super.paint(context, offset);
  }
}

class _VideoTime extends LeafRenderObjectWidget {
  const _VideoTime({
    required this.position,
    required this.duration,
  });

  final String position;
  final String duration;

  static final double _fontSize = PlatformUtils.isDesktop ? 12 : 10;

  @override
  _RenderVideoTime createRenderObject(BuildContext context) => _RenderVideoTime(
    fontSize: MediaQuery.textScalerOf(context).scale(_fontSize),
    position: position,
    duration: duration,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderVideoTime renderObject,
  ) {
    renderObject
      ..fontSize = MediaQuery.textScalerOf(context).scale(_fontSize)
      ..position = position
      ..duration = duration;
  }
}

class _RenderVideoTime extends RenderBox {
  _RenderVideoTime({
    required this._fontSize,
    required this._position,
    required this._duration,
  });

  double _fontSize;
  set fontSize(double value) {
    if (_fontSize == value) return;
    _fontSize = value;
    _cache?.dispose();
    _cache = null;
    _positionCache?.dispose();
    _positionCache = null;
    markNeedsLayout();
  }

  String _duration;
  set duration(String value) {
    if (_duration == value) return;
    _duration = value;
    final paragraph = _buildParagraph(_durationColor, _duration, _fontSize);
    if (paragraph.maxIntrinsicWidth != _cache?.maxIntrinsicWidth) {
      markNeedsLayout();
    } else {
      markNeedsPaint();
      markNeedsSemanticsUpdate();
    }
    _cache?.dispose();
    _cache = paragraph;
  }

  String _position;
  set position(String value) {
    if (_position == value) return;
    _position = value;
    _positionCache?.dispose();
    _positionCache = null;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  static const _positionColor = Colors.white;
  static const _durationColor = Color(0xFFD0D0D0);

  ui.Paragraph? _cache;
  ui.Paragraph? _positionCache;

  static ui.Paragraph _buildParagraph(
    Color color,
    String time,
    double fontSize,
  ) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              fontSize: fontSize,
              height: 1.4,
              fontFamily: 'Monospace',
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: color,
              fontSize: fontSize,
              height: 1.4,
              fontFamily: 'Monospace',
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          )
          ..addText(time);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: .infinity));
  }

  @override
  ui.Size computeDryLayout(covariant BoxConstraints constraints) {
    final paragraph = _cache ??= _buildParagraph(
      _durationColor,
      _duration,
      _fontSize,
    );
    return Size(paragraph.maxIntrinsicWidth, paragraph.height * 2);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..textDirection = .ltr
      ..label = '播放进度 $_position，总时长 $_duration';
  }

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  void paint(PaintingContext context, ui.Offset offset) {
    final durationPara = _cache ??= _buildParagraph(
      _durationColor,
      _duration,
      _fontSize,
    );
    final posPara = _positionCache ??= _buildParagraph(
      _positionColor,
      _position,
      _fontSize,
    );
    context.canvas
      ..drawParagraph(
        posPara,
        Offset(
          offset.dx +
              durationPara.maxIntrinsicWidth -
              posPara.maxIntrinsicWidth,
          offset.dy,
        ),
      )
      ..drawParagraph(
        durationPara,
        Offset(offset.dx, offset.dy + posPara.height),
      );
  }

  @override
  void dispose() {
    _cache?.dispose();
    _cache = null;
    _positionCache?.dispose();
    _positionCache = null;
    super.dispose();
  }

  @override
  bool get isRepaintBoundary => true;
}
