import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_model.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

/// Faithful Flutter port of `biliharmony`'s `ReplyShareCard.ets`.
///
/// Exact poster layout proportions (`380vp` base width, `24/26/24/22` padding,
/// `24vp` corner radius):
/// - Header (`50vp`): circular avatar (`50x50`) + bold `18sp` author + `UP主`
///   pink badge + `13sp` subtitle (`发表了评论` / optional metadata)
/// - Body (`19sp`, `32vp` line height): inline emotes (`18vp` / `30vp`) +
///   linked mentions/BV/URL/timestamps
/// - Attachments: 3-column grid (`10vp` horizontal / `6vp` vertical gap)
/// - Optional `UP主觉得很赞` tinted badge
/// - Source content card (`86vp`, `104x66` cover, 2-line title, `UP` pill)
/// - Footer: hairline divider, brand logo, scan hint + date, framed `88x88` QR
/// - Bottom right caption (`来自哔哩哔哩` or pagination marker)
class HarmonyReplyShareCard extends StatelessWidget {
  const HarmonyReplyShareCard({
    super.key,
    required this.data,
    this.theme = HarmonyReplyShareTheme.editorialLight,
    this.width = defaultCardWidth,
    this.showSource = true,
    this.showQrFooter = true,
    this.showMeta = false,
    this.shareDate,
  });

  static const double defaultCardWidth = 380.0;

  final HarmonyReplyShareData data;
  final HarmonyReplyShareTheme theme;
  final double width;
  final bool showSource;
  final bool showQrFooter;
  final bool showMeta;
  final DateTime? shareDate;

  String _formattedShareDate() {
    final now = shareDate ?? DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}/$m/$d';
  }

  @override
  Widget build(BuildContext context) {
    final palette = theme.palette;
    final parts = HarmonyReplyContentParser.parse(data);
    final effectiveWidth = width.clamp(280.0, 520.0);
    final pictureSize = (effectiveWidth - 68.0) / 3.0;

    return Container(
      width: effectiveWidth,
      padding: const EdgeInsets.fromLTRB(24.0, 26.0, 24.0, 22.0),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: const BorderRadius.all(Radius.circular(24.0)),
        border: Border.all(color: palette.cardBorder, width: 0.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildHeader(palette),
          const SizedBox(height: 20.0),
          _buildRichBody(parts, palette),
          if (data.pictures.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16.0),
            _buildAttachments(pictureSize, palette),
          ],
          if (data.upLiked) ...<Widget>[
            const SizedBox(height: 12.0),
            _buildUpLikedBadge(palette),
          ],
          if (showSource && data.hasSource) ...<Widget>[
            const SizedBox(height: 18.0),
            _buildSourceCard(palette),
          ],
          if (showQrFooter) ...<Widget>[
            const SizedBox(height: 14.0),
            _buildFooter(effectiveWidth, palette),
          ],
          const SizedBox(height: 6.0),
          SizedBox(
            width: double.infinity,
            height: 20.0,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                data.pageTotal > 1
                    ? '第 ${data.pageNumber} / ${data.pageTotal} 页'
                    : '来自哔哩哔哩',
                style: TextStyle(
                  fontSize: 10.0,
                  color: palette.mutedText,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(HarmonyReplySharePalette palette) {
    final subtitleParts = <String>['发表了评论'];
    if (showMeta && data.timeDesc.isNotEmpty) {
      subtitleParts.add(data.timeDesc);
    }
    if (showMeta && data.location.isNotEmpty) {
      subtitleParts.add(data.location);
    }

    return SizedBox(
      height: 50.0,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 50.0,
            height: 50.0,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: palette.avatarBorder, width: 1.5),
            ),
            child: ClipOval(
              child: data.avatar.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: data.avatar,
                      width: 50.0,
                      height: 50.0,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Image.asset(
                        Assets.avatarPlaceHolder,
                        width: 50.0,
                        height: 50.0,
                        fit: BoxFit.cover,
                      ),
                    )
                  : Image.asset(
                      Assets.avatarPlaceHolder,
                      width: 50.0,
                      height: 50.0,
                      fit: BoxFit.cover,
                    ),
            ),
          ),
          const SizedBox(width: 12.0),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        data.uname.isNotEmpty ? data.uname : '哔哩哔哩用户',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18.0,
                          fontWeight: FontWeight.w700,
                          color: palette.primaryText,
                          height: 1.2,
                        ),
                      ),
                    ),
                    if (data.isUpAuthor) ...<Widget>[
                      const SizedBox(width: 6.0),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.brandTintBg,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(6.0),
                          ),
                          border: Border.all(
                            color: palette.brandTintBorder,
                            width: 0.5,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.0,
                            vertical: 2.0,
                          ),
                          child: Text(
                            'UP主',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: palette.brandAccent,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4.0),
                Text(
                  subtitleParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.0,
                    color: palette.mutedText,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRichBody(
    List<HarmonyReplyPart> parts,
    HarmonyReplySharePalette palette,
  ) {
    final baseStyle = TextStyle(
      fontSize: 19.0,
      height: 32.0 / 19.0,
      color: palette.primaryText,
    );

    if (parts.isEmpty) {
      return Text(data.content, style: baseStyle);
    }

    final spans = <InlineSpan>[];
    for (final part in parts) {
      if (part.isImage) {
        final emoteSize = part.imageSize > 1 ? 30.0 : 18.0;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: CachedNetworkImage(
                imageUrl: part.imageUrl,
                width: emoteSize,
                height: emoteSize,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Text(
                  part.imageLabel.isNotEmpty ? part.imageLabel : '[表情]',
                  style: baseStyle,
                ),
              ),
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: part.text,
            style: part.linked
                ? baseStyle.copyWith(color: palette.linkColor)
                : baseStyle,
          ),
        );
      }
    }

    return Text.rich(TextSpan(children: spans), style: baseStyle);
  }

  Widget _buildAttachments(
    double pictureSize,
    HarmonyReplySharePalette palette,
  ) {
    final rows = <Widget>[];
    for (int i = 0; i < data.pictures.length; i += 3) {
      final rowPics = data.pictures.sublist(
        i,
        math.min(i + 3, data.pictures.length),
      );
      if (rows.isNotEmpty) {
        rows.add(const SizedBox(height: 6.0));
      }
      rows.add(
        Row(
          children: <Widget>[
            for (int col = 0; col < rowPics.length; col++) ...<Widget>[
              if (col > 0) const SizedBox(width: 10.0),
              Container(
                width: pictureSize,
                height: pictureSize,
                decoration: BoxDecoration(
                  color: palette.attachmentSlotBg,
                  borderRadius: const BorderRadius.all(Radius.circular(10.0)),
                  border: Border.all(color: palette.cardBorder, width: 0.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: CachedNetworkImage(
                  imageUrl: rowPics[col],
                  width: pictureSize,
                  height: pictureSize,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.broken_image_outlined,
                    size: 24.0,
                    color: palette.mutedText,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }

  Widget _buildUpLikedBadge(HarmonyReplySharePalette palette) {
    return SizedBox(
      height: 20.0,
      child: Align(
        alignment: Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.brandTintBg,
            borderRadius: const BorderRadius.all(Radius.circular(6.0)),
            border: Border.all(color: palette.brandTintBorder, width: 0.5),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
            child: Text(
              'UP主觉得很赞',
              style: TextStyle(
                fontSize: 11.0,
                fontWeight: FontWeight.w500,
                color: palette.brandAccent,
                height: 1.15,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSourceCard(HarmonyReplySharePalette palette) {
    return Container(
      width: double.infinity,
      height: 86.0,
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: palette.sourceBg,
        borderRadius: const BorderRadius.all(Radius.circular(12.0)),
        border: Border.all(color: palette.sourceBorder, width: 0.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (data.sourceCover.isNotEmpty) ...<Widget>[
            Container(
              width: 104.0,
              height: 66.0,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(8.0)),
                border: Border.all(color: palette.sourceBorder, width: 0.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: CachedNetworkImage(
                imageUrl: data.sourceCover,
                width: 104.0,
                height: 66.0,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: palette.attachmentSlotBg,
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    size: 24.0,
                    color: palette.mutedText,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12.0),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  data.sourceTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: palette.primaryText,
                    height: 1.28,
                  ),
                ),
                if (data.sourceUpName.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6.0),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.upPillBg,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(4.0),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.0,
                            vertical: 1.0,
                          ),
                          child: Text(
                            'UP',
                            style: TextStyle(
                              fontSize: 9.0,
                              fontWeight: FontWeight.w500,
                              color: palette.sourceSubText,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5.0),
                      Expanded(
                        child: Text(
                          data.sourceUpName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.0,
                            color: palette.sourceSubText,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(double cardWidth, HarmonyReplySharePalette palette) {
    final logoWidth = math.min(96.0, (cardWidth - 48.0) * 0.27);
    final qrPayload = data.shareLink.isNotEmpty
        ? data.shareLink
        : 'https://www.bilibili.com';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Divider(height: 12.0, thickness: 0.5, color: palette.divider),
        SizedBox(
          height: 88.0,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Image.asset(
                Assets.logo2,
                width: logoWidth,
                height: 42.0,
                fit: BoxFit.contain,
                color: palette.brandAccent,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8.0, right: 10.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        data.scanHint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.0,
                          fontWeight: FontWeight.w500,
                          color: palette.secondaryText,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3.0),
                      Text(
                        '分享于 ${_formattedShareDate()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.0,
                          color: palette.mutedText,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 88.0,
                height: 88.0,
                padding: const EdgeInsets.all(6.0),
                decoration: BoxDecoration(
                  color: palette.qrFrameBg,
                  borderRadius: const BorderRadius.all(Radius.circular(10.0)),
                  border: Border.all(color: palette.qrFrameBorder, width: 0.5),
                ),
                child: PrettyQrView.data(
                  data: qrPayload,
                  decoration: PrettyQrDecoration(
                    shape: PrettyQrSquaresSymbol(color: palette.qrColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
