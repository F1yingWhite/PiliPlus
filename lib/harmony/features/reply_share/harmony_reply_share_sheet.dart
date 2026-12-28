import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_card.dart';
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_exporter.dart';
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_model.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive HarmonyOS HDS Reply Share preview sheet.
///
/// Displays [HarmonyReplyShareCard] with multi-theme switching, optional
/// source/QR/meta toggles, high-DPI PNG capture via [RepaintBoundary], and
/// Copy Link / Save to Gallery / System Share actions.
class HarmonyReplyShareSheet extends StatefulWidget {
  const HarmonyReplyShareSheet({
    super.key,
    required this.data,
    this.initialTheme,
    this.customSaver,
    this.customSharer,
  });

  final HarmonyReplyShareData data;
  final HarmonyReplyShareTheme? initialTheme;
  final HarmonyPhotoSaver? customSaver;
  final HarmonyImageSharer? customSharer;

  /// Presents the sheet as a full-height modal bottom sheet with frosted glass
  /// chrome and HarmonyOS sheet transition rhythm.
  static Future<void> show(
    BuildContext context, {
    required HarmonyReplyShareData data,
    HarmonyReplyShareTheme? initialTheme,
    HarmonyPhotoSaver? customSaver,
    HarmonyImageSharer? customSharer,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8A000000),
      builder: (BuildContext ctx) => HarmonyReplyShareSheet(
        data: data,
        initialTheme: initialTheme,
        customSaver: customSaver,
        customSharer: customSharer,
      ),
    );
  }

  @override
  State<HarmonyReplyShareSheet> createState() => _HarmonyReplyShareSheetState();
}

class _HarmonyReplyShareSheetState extends State<HarmonyReplyShareSheet> {
  final GlobalKey _boundaryKey = GlobalKey();
  late HarmonyReplyShareTheme _selectedTheme;
  bool _showSource = true;
  bool _showQrFooter = true;
  bool _showMeta = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _selectedTheme =
        widget.initialTheme ?? HarmonyReplyShareTheme.editorialLight;
    _showSource = widget.data.hasSource;
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.data.shareLink));
    SmartDialog.showToast('已复制评论链接');
  }

  Future<void> _export({required bool share}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // Allow any theme/toggle frame to settle before rasterizing.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final pngBytes = await HarmonyReplyShareExporter.captureCardPng(
        _boundaryKey,
        pixelRatio: 3.0,
      );
      if (!mounted) return;
      final fileName = HarmonyReplyShareExporter.buildFileName(
        rpid: widget.data.rpid,
      );
      if (share) {
        final ok = await HarmonyReplyShareExporter.shareImage(
          pngBytes,
          fileName: fileName,
          shareText: widget.data.shareLink,
          customSharer: widget.customSharer,
        );
        if (!ok && mounted) {
          SmartDialog.showToast('无法打开分享面板，请重试');
        }
      } else {
        final ok = await HarmonyReplyShareExporter.saveToGallery(
          pngBytes,
          fileName: fileName,
          customSaver: widget.customSaver,
        );
        if (mounted) {
          SmartDialog.showToast(ok ? '已保存评论图片到相册' : '保存失败，请检查权限');
        }
      }
    } catch (e) {
      if (mounted) {
        SmartDialog.showToast('生成分享图片失败，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final glassOn = HarmonyPlatform.glassEnabled.value;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = (screenWidth - 32.0).clamp(280.0, 380.0);

    final sheetContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Drag handle & top header
        Padding(
          padding: const EdgeInsets.fromLTRB(20.0, 10.0, 12.0, 6.0),
          child: Column(
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: HarmonyTypographyTokens.muted(
                    isDark,
                  ).withValues(alpha: 0.45),
                  borderRadius: const BorderRadius.all(Radius.circular(2.0)),
                ),
                child: const SizedBox(width: 36.0, height: 4.0),
              ),
              const SizedBox(height: 10.0),
              Row(
                children: <Widget>[
                  Text(
                    '分享评论卡片',
                    style: TextStyle(
                      fontSize: HarmonyTypographyTokens.title,
                      fontWeight: FontWeight.w600,
                      color: HarmonyTypographyTokens.primary(isDark),
                    ),
                  ),
                  const Spacer(),
                  HarmonyPressable(
                    onTap: () => Navigator.of(context).maybePop(),
                    pressedScale: HarmonyMotionTokens.pressScaleIcon,
                    semanticLabel: '关闭',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: HarmonySurfaceTokens.insetBg(isDark),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(
                        width: 32.0,
                        height: 32.0,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18.0,
                          color: HarmonyTypographyTokens.secondary(isDark),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Scrollable card preview
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 12.0,
            ),
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.all(Radius.circular(24.0)),
                  boxShadow: HarmonySurfaceTokens.floatingShadow(isDark),
                ),
                child: RepaintBoundary(
                  key: _boundaryKey,
                  child: HarmonyReplyShareCard(
                    data: widget.data,
                    theme: _selectedTheme,
                    width: cardWidth,
                    showSource: _showSource,
                    showQrFooter: _showQrFooter,
                    showMeta: _showMeta,
                  ),
                ),
              ),
            ),
          ),
        ),

        // Theme & display toggle strip
        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 10.0),
          child: Column(
            children: <Widget>[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final themeOption in HarmonyReplyShareTheme.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: _buildThemeChip(
                          themeOption: themeOption,
                          selected: themeOption == _selectedTheme,
                          isDark: isDark,
                          accent: accent,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8.0),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    if (widget.data.hasSource) ...<Widget>[
                      _buildToggleChip(
                        label: '来源卡片',
                        active: _showSource,
                        isDark: isDark,
                        accent: accent,
                        onTap: () => setState(() => _showSource = !_showSource),
                      ),
                      const SizedBox(width: 8.0),
                    ],
                    _buildToggleChip(
                      label: '底部二维码',
                      active: _showQrFooter,
                      isDark: isDark,
                      accent: accent,
                      onTap: () =>
                          setState(() => _showQrFooter = !_showQrFooter),
                    ),
                    if (widget.data.timeDesc.isNotEmpty ||
                        widget.data.location.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8.0),
                      _buildToggleChip(
                        label: '时间与归属地',
                        active: _showMeta,
                        isDark: isDark,
                        accent: accent,
                        onTap: () => setState(() => _showMeta = !_showMeta),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        // Action row
        Padding(
          padding: EdgeInsets.fromLTRB(
            16.0,
            4.0,
            16.0,
            (bottomInset > 16.0 ? bottomInset : 16.0),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: _buildActionButton(
                  icon: Icons.link_rounded,
                  label: '复制链接',
                  isPrimary: false,
                  isDark: isDark,
                  accent: accent,
                  onTap: _busy ? null : _copyLink,
                ),
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.save_alt_rounded,
                  label: _busy ? '生成中…' : '保存图片',
                  isPrimary: false,
                  isDark: isDark,
                  accent: accent,
                  onTap: _busy ? null : () => _export(share: false),
                ),
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.share_rounded,
                  label: _busy ? '生成中…' : '分享图片',
                  isPrimary: true,
                  isDark: isDark,
                  accent: accent,
                  onTap: _busy ? null : () => _export(share: true),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    const sheetRadius = BorderRadius.vertical(
      top: Radius.circular(HarmonySurfaceTokens.radiusGroup),
    );
    final sheetBg = HarmonySurfaceTokens.sheetBg(isDark, glassOn: glassOn);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.90,
      ),
      child: ClipRRect(
        borderRadius: sheetRadius,
        child: glassOn
            ? BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: HarmonySurfaceTokens.dockBlurSigma,
                  sigmaY: HarmonySurfaceTokens.dockBlurSigma,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: sheetBg,
                    borderRadius: sheetRadius,
                    border: Border(
                      top: BorderSide(
                        color: HarmonySurfaceTokens.glassBorder(isDark),
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: sheetContent,
                ),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: sheetRadius,
                ),
                child: sheetContent,
              ),
      ),
    );
  }

  Widget _buildThemeChip({
    required HarmonyReplyShareTheme themeOption,
    required bool selected,
    required bool isDark,
    required Color accent,
  }) {
    final swatch = themeOption.palette.cardBg;
    return HarmonyPressable(
      onTap: () => setState(() => _selectedTheme = themeOption),
      pressedScale: HarmonyMotionTokens.pressScaleButton,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? HarmonySurfaceTokens.accentTint(accent, isDark)
              : HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
          border: Border.all(
            color: selected
                ? HarmonySurfaceTokens.accentBorder(accent, isDark)
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: 0.85,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 6.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: HarmonyTypographyTokens.muted(
                      isDark,
                    ).withValues(alpha: 0.5),
                    width: 0.75,
                  ),
                ),
                child: const SizedBox(width: 12.0, height: 12.0),
              ),
              const SizedBox(width: 6.0),
              Text(
                themeOption.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? accent
                      : HarmonyTypographyTokens.secondary(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToggleChip({
    required String label,
    required bool active,
    required bool isDark,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleButton,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active
              ? HarmonySurfaceTokens.accentTint(accent, isDark)
              : HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusChip),
          ),
          border: Border.all(
            color: active
                ? HarmonySurfaceTokens.accentBorder(accent, isDark)
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: 0.75,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                active ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 14.0,
                color: active
                    ? accent
                    : HarmonyTypographyTokens.metadata(isDark),
              ),
              const SizedBox(width: 4.0),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w500,
                  color: active
                      ? accent
                      : HarmonyTypographyTokens.secondary(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required bool isPrimary,
    required bool isDark,
    required Color accent,
    required VoidCallback? onTap,
  }) {
    final bg = isPrimary ? accent : HarmonySurfaceTokens.insetBg(isDark);
    final fg = isPrimary
        ? HarmonyColorUtil.onAccent(accent)
        : HarmonyTypographyTokens.primary(isDark);

    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleButton,
      child: Opacity(
        opacity: onTap == null ? 0.55 : 1.0,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.all(
              Radius.circular(HarmonySurfaceTokens.radiusControl),
            ),
            border: isPrimary
                ? null
                : Border.all(
                    color: HarmonySurfaceTokens.cardBorder(isDark),
                    width: 0.75,
                  ),
          ),
          child: SizedBox(
            height: 44.0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 18.0, color: fg),
                const SizedBox(width: 6.0),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
