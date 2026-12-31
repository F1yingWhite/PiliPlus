// code from cached_network_svg_image;

import 'dart:async' show unawaited;
import 'dart:developer';

import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class CachedNetworkSVGImage extends StatefulWidget {
  CachedNetworkSVGImage(
    this._url, {
    Key? key,
    this._cacheKey,
    this._placeholder,
    this._errorBuilder,
    this._width,
    this._height,
    this._headers,
    this._fit = BoxFit.contain,
    this._alignment = Alignment.center,
    this._matchTextDirection = false,
    this._allowDrawingOutsideViewBox = false,
    this._semanticsLabel,
    this._excludeFromSemantics = false,
    this._theme = const SvgTheme(),
    this._colorFilter,
    this._placeholderBuilder,
  }) : super(key: key ?? ValueKey(_cacheKey ?? _url));

  final String _url;
  final String? _cacheKey;
  final Widget? _placeholder;
  final WidgetBuilder? _errorBuilder;
  final double? _width;
  final double? _height;
  final Map<String, String>? _headers;
  final BoxFit _fit;
  final AlignmentGeometry _alignment;
  final bool _matchTextDirection;
  final bool _allowDrawingOutsideViewBox;
  final String? _semanticsLabel;
  final bool _excludeFromSemantics;
  final SvgTheme _theme;
  final ColorFilter? _colorFilter;
  final WidgetBuilder? _placeholderBuilder;

  @override
  State<CachedNetworkSVGImage> createState() => _CachedNetworkSVGImageState();

  static String _generateKeyFromUrl(String url) => url.split('?').first;
}

class _CachedNetworkSVGImageState extends State<CachedNetworkSVGImage> {
  bool _isLoading = true;
  bool _isError = false;
  bool _initialized = false;
  int _loadGen = 0;
  String? _svgString;
  late String _cacheKey;
  double? height;
  late TextScaler textScaler;

  static final _sizeRegExp = RegExp(r'height="([\d\.]+)([c-x]{2})?"');
  static final _svgTagRegExp = RegExp('<svg', caseSensitive: false);

  @override
  void initState() {
    super.initState();
    _cacheKey =
        widget._cacheKey ??
        CachedNetworkSVGImage._generateKeyFromUrl(widget._url);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    textScaler = MediaQuery.textScalerOf(context);
    if (!_initialized) {
      _initialized = true;
      _loadImage();
    }
  }

  @override
  void didUpdateWidget(CachedNetworkSVGImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._url != oldWidget._url ||
        widget._cacheKey != oldWidget._cacheKey) {
      _cacheKey =
          widget._cacheKey ??
          CachedNetworkSVGImage._generateKeyFromUrl(widget._url);
      _isLoading = true;
      _isError = false;
      _svgString = null;
      height = null;
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    final gen = ++_loadGen;
    final url = widget._url;
    final cacheKey = _cacheKey;
    try {
      final file = await CacheManager.manager.getSingleFile(
        url,
        key: cacheKey,
        headers: widget._headers ?? const {},
      );
      if (!mounted || gen != _loadGen) return;
      final String svg;
      try {
        svg = await file.readAsString();
      } catch (_) {
        unawaited(CacheManager.manager.removeFile(cacheKey).catchError((_) {}));
        rethrow;
      }
      if (!mounted || gen != _loadGen) return;
      if (!_svgTagRegExp.hasMatch(svg)) {
        unawaited(CacheManager.manager.removeFile(cacheKey).catchError((_) {}));
        throw const FormatException('Invalid SVG content');
      }
      _svgString = svg;
      if (widget._width == null && widget._height == null) {
        final match = _sizeRegExp.firstMatch(svg);
        if (match != null) {
          double? h = double.tryParse(match.group(1)!);
          if (h != null && h.isFinite && h > 0) {
            final suffix = match.group(2);
            if (suffix != null) {
              h *= switch (suffix) {
                'em' => textScaler.scale(widget._theme.fontSize),
                'ex' => textScaler.scale(widget._theme.xHeight),
                'pt' => 1.25,
                'pc' => 15.0,
                'mm' => 3.543307,
                'cm' => 35.43307,
                'in' => 90.0,
                _ => 1.0,
              };
            }
            height = h;
          }
        }
      }

      _isLoading = false;

      _setState();
    } catch (e) {
      if (kDebugMode) log('CachedNetworkSVGImage: $e');
      if (!mounted || gen != _loadGen) return;

      _isError = true;
      _isLoading = false;

      _setState();
    }
  }

  void _setState() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget._width,
      height: widget._height,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _buildImage(),
      ),
    );
  }

  Widget _buildImage() {
    if (_isLoading) return _buildPlaceholderWidget();

    if (_isError) return _buildErrorWidget();

    return _buildSVGImage();
  }

  Widget _buildPlaceholderWidget() => Center(
    key: const ValueKey('loading'),
    child: widget._placeholder,
  );

  Widget _buildErrorWidget() => Center(
    key: const ValueKey('error'),
    child: widget._errorBuilder?.call(context),
  );

  Widget _buildSVGImage() {
    if (_svgString == null) {
      return Center(
        key: const ValueKey('svg_placeholder'),
        child: widget._placeholderBuilder?.call(context),
      );
    }

    return SvgPicture.string(
      _svgString!,
      key: ValueKey('svg_$_cacheKey'),
      fit: widget._fit,
      width: widget._width,
      height: widget._height ?? height,
      alignment: widget._alignment,
      matchTextDirection: widget._matchTextDirection,
      allowDrawingOutsideViewBox: widget._allowDrawingOutsideViewBox,
      semanticsLabel: widget._semanticsLabel,
      excludeFromSemantics: widget._excludeFromSemantics,
      colorFilter: widget._colorFilter,
      placeholderBuilder: widget._placeholderBuilder,
      theme: widget._theme,
    );
  }
}
