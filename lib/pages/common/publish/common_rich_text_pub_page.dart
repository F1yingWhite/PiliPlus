import 'dart:io' show File, HttpException;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/button/toolbar_icon_button.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/text_field.dart';
import 'package:PiliPlus/http/loading_state.dart' show Error;
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models/common/publish_panel_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart'
    show PicModel, FilePicModel, OpusPicModel;
import 'package:PiliPlus/models_new/dynamic/dyn_mention/item.dart';
import 'package:PiliPlus/models_new/emote/emote.dart' as e;
import 'package:PiliPlus/models_new/live/live_emote/emoticon.dart';
import 'package:PiliPlus/pages/common/publish/common_publish_page.dart';
import 'package:PiliPlus/pages/dynamics_mention/view.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart'
    hide CacheManager;
import 'package:dio/dio.dart' show CancelToken, DioException;
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

abstract class CommonRichTextPubPage
    extends CommonPublishPage<List<RichTextItem>> {
  const CommonRichTextPubPage({
    super.key,
    this.items,
    this.pics,
    super.onSave,
    super.autofocus,
    super.panelType,
    super.imageLengthLimit,
  });

  final List<RichTextItem>? items;
  final List<PicModel>? pics;
}

abstract class CommonRichTextPubPageState<T extends CommonRichTextPubPage>
    extends CommonPublishPageState<T> {
  final key = GlobalKey<RichTextFieldState>();
  late final imagePicker = ImagePicker();
  late final RxList<PicModel> imageList;
  CancelToken? _uploadCancelToken;
  int get limit => widget.imageLengthLimit;

  @override
  late final RichTextEditingController editController;

  @override
  void initPubState() {
    editController = RichTextEditingController(
      items: widget.items,
      onMention: onMention,
    );
    imageList = RxList<PicModel>(widget.pics ?? <PicModel>[]);
    if (editController.rawText.trim().isNotEmpty || imageList.isNotEmpty) {
      enablePublish.value = true;
    }
  }

  @override
  void onChanged(String value) {
    enablePublish.value = value.trim().isNotEmpty || imageList.isNotEmpty;
  }

  @override
  void dispose() {
    _uploadCancelToken?.cancel();
    _uploadCancelToken = null;
    if (PlatformUtils.isMobile) {
      for (final img in imageList) {
        if (img is FilePicModel) {
          File(img.path).tryDel();
        }
      }
    }
    imageList.close();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    editController.richStyle = null;
    super.didChangeDependencies();
  }

  Widget buildImage(int index, double height) {
    final color = Theme.of(
      context,
    ).colorScheme.secondaryContainer.withValues(alpha: 0.5);

    void onClear() {
      if (index < 0 || index >= imageList.length) return;
      final image = imageList.removeAt(index);
      if (PlatformUtils.isMobile) {
        if (image is FilePicModel) {
          File(image.path).tryDel();
        }
      }
      if (imageList.isEmpty && editController.rawText.trim().isEmpty) {
        enablePublish.value = false;
      }
    }

    final hitSize = height >= 80 ? 40.0 : height / 2;
    Widget buildActionBtn({
      required String tooltip,
      required IconData icon,
      required VoidCallback onPressed,
      required AlignmentGeometry alignment,
    }) {
      return SizedBox.square(
        dimension: hitSize,
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          alignment: alignment,
          onPressed: onPressed,
          icon: Padding(
            padding: const EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
              ),
              child: SizedBox.square(
                dimension: 24,
                child: Icon(icon, size: 14),
              ),
            ),
          ),
        ),
      );
    }

    final image = imageList[index];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: () => PageUtils.imageView(
            imgList: imageList
                .map(
                  (img) => switch (img) {
                    FilePicModel e => SourceModel(
                      url: e.path,
                      sourceType: .fileImage,
                    ),
                    OpusPicModel e => SourceModel(
                      url: e.url ?? '',
                      sourceType: .networkImage,
                    ),
                  },
                )
                .toList(),
            initialPage: index,
          ),
          onLongPress: () {
            Feedback.forLongPress(context);
            onClear();
          },
          onSecondaryTap: PlatformUtils.isMobile ? null : onClear,
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 42),
              child: switch (image) {
                FilePicModel e => Image.file(
                  File(e.path),
                  height: height,
                  filterQuality: .low,
                  cacheHeight: height.cacheSize(context),
                ),
                OpusPicModel e => () {
                  final rawDpr = MediaQuery.devicePixelRatioOf(context);
                  final effectiveDpr = PlatformUtils.isOhos
                      ? rawDpr.clamp(1.0, 2.25)
                      : rawDpr;
                  final Widget img = CachedNetworkImage(
                    imageUrl: ImageUtils.thumbnailUrl(e.url ?? ''),
                    height: height,
                    filterQuality: .low,
                    isCacheWidth: false,
                    fadeInDuration: .zero,
                    fadeOutDuration: .zero,
                    placeholder: (_, _) => const SizedBox(width: 42),
                  );
                  if (effectiveDpr != rawDpr) {
                    return MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        devicePixelRatio: effectiveDpr,
                      ),
                      child: img,
                    );
                  }
                  return img;
                }(),
              },
            ),
          ),
        ),
        if (!PlatformUtils.isOhos && (kDebugMode || PlatformUtils.isMobile))
          Positioned(
            bottom: 0,
            right: 0,
            child: buildActionBtn(
              tooltip: '编辑图片',
              icon: Icons.edit,
              onPressed: () => onCropImage(index, image),
              alignment: Alignment.bottomRight,
            ),
          ),
        Positioned(
          top: 0,
          right: 0,
          child: buildActionBtn(
            tooltip: '移除图片',
            icon: Icons.clear,
            onPressed: onClear,
            alignment: Alignment.topRight,
          ),
        ),
      ],
    );
  }

  Future<void> onCropImage(int index, PicModel image) async {
    String? path;
    switch (image) {
      case FilePicModel e:
        path = e.path;
      case OpusPicModel e:
        final url = e.url;
        if (url == null || url.isEmpty) return;
        SmartDialog.showLoading();
        try {
          path = (await CacheManager.manager.getSingleFile(
            url.http2https,
          )).path;
        } catch (err) {
          if (mounted) SmartDialog.showToast(err.toString());
          return;
        } finally {
          await SmartDialog.dismiss(status: SmartStatus.loading);
        }
    }
    if (!mounted || path.isEmpty) return;
    late final colorScheme = ColorScheme.of(context);
    final CroppedFile? croppedFile;
    try {
      croppedFile = await ImageCropper.platform.cropImage(
        sourcePath: path,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: '裁剪',
            toolbarColor: colorScheme.secondaryContainer,
            toolbarWidgetColor: colorScheme.onSecondaryContainer,
            statusBarLight: colorScheme.isLight,
          ),
          IOSUiSettings(title: '裁剪'),
        ],
      );
    } catch (e) {
      if (mounted) SmartDialog.showToast(e.toString());
      return;
    }
    if (croppedFile != null) {
      final targetIndex = imageList.indexOf(image);
      if (!mounted || targetIndex == -1) {
        File(croppedFile.path).tryDel();
        return;
      }
      if (image is FilePicModel) {
        File(image.path).tryDel();
      }
      imageList[targetIndex] = FilePicModel(path: croppedFile.path);
    }
  }

  void onPickImageThrottle([VoidCallback? callback]) {
    EasyThrottle.throttle(
      'imagePicker',
      const Duration(milliseconds: 500),
      () => _onPickImage(callback),
    );
  }

  Future<void> _onPickImage([VoidCallback? callback]) async {
    try {
      final pickedFiles = await imagePicker.pickMultiImage(
        limit: limit,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (!mounted) {
        if (PlatformUtils.isMobile) {
          for (final file in pickedFiles) {
            File(file.path).tryDel();
          }
        }
        return;
      }
      if (pickedFiles.isNotEmpty) {
        for (int i = 0; i < pickedFiles.length; i++) {
          if (imageList.length == limit) {
            if (PlatformUtils.isMobile) {
              for (final file in pickedFiles.sublist(i)) {
                File(file.path).tryDel();
              }
            }
            SmartDialog.showToast('最多选择$limit张图片');
            break;
          } else {
            imageList.add(FilePicModel(path: pickedFiles[i].path));
          }
        }
        callback?.call();
      }
    } catch (e) {
      if (mounted) SmartDialog.showToast(e.toString());
    }
  }

  void onChooseEmote(dynamic emote, double? width, double? height) {
    if (emote is e.Emote) {
      final text = emote.text;
      if (text == null) return;
      if (width == null) {
        onInsertText(
          text,
          .emoji,
          rawText: text,
        );
      } else {
        final url = emote.url;
        if (url == null) return;
        onInsertText(
          Style.placeHolder,
          .emoji,
          rawText: text,
          emote: Emote(
            url: url,
            width: width,
            height: height,
          ),
        );
      }
    } else if (emote is Emoticon) {
      final emoji = emote.emoji;
      final url = emote.url;
      if (emoji == null || url == null || width == null) return;
      onInsertText(
        Style.placeHolder,
        .emoji,
        rawText: emoji,
        emote: Emote(
          url: url,
          width: width,
          height: height,
        ),
      );
    }
  }

  List<Map<String, dynamic>>? getRichContent() {
    if (editController.items.isEmpty) return null;
    final list = <Map<String, dynamic>>[];
    for (final e in editController.items) {
      switch (e.type) {
        case .text || .composing || .common || .latex:
          list.add({
            "raw_text": e.text,
            "type": 1,
            "biz_id": "",
          });
        case .at:
          list
            ..add({
              "raw_text": '@${e.rawText}',
              "type": 2,
              "biz_id": e.id,
            })
            ..add({
              "raw_text": ' ',
              "type": 1,
              "biz_id": "",
            });
        case .emoji:
          list.add({
            "raw_text": e.rawText,
            "type": 9,
            "biz_id": "",
          });
        case .vote:
          list
            ..add({
              "raw_text": e.rawText,
              "type": 4,
              "biz_id": e.id,
            })
            ..add({
              "raw_text": ' ',
              "type": 1,
              "biz_id": "",
            });
      }
    }
    return list;
  }

  late double _mentionOffset = 0;
  MentionItem? get topMentionItem => null;
  Future<void>? onMention([bool fromClick = false]) async {
    final res = await DynMentionPanel.onDynMention(
      context,
      offset: _mentionOffset,
      onCachePos: (offset) => _mentionOffset = offset,
      top: topMentionItem,
    );
    if (!mounted) return;
    if (res != null) {
      if (res is MentionItem) {
        _onInsertUser(res, fromClick);
      } else if (res is Set<MentionItem>) {
        for (final e in res) {
          _onInsertUser(e..checked = false, fromClick);
          fromClick = true;
        }
        res.clear();
      }
    }
  }

  void _onInsertUser(MentionItem e, bool fromClick) {
    onInsertText(
      '@${e.name} ',
      .at,
      rawText: e.name,
      id: e.uid,
      fromClick: fromClick,
    );
  }

  void onInsertText(
    String text,
    RichTextType type, {
    String? rawText,
    Emote? emote,
    String? id,
    bool? fromClick,
  }) {
    if (text.isEmpty) {
      return;
    }

    enablePublish.value = true;

    final oldValue = editController.value;
    final selection = oldValue.selection;

    if (selection.isValid || oldValue.text.isNotEmpty) {
      final TextEditingDelta delta;

      if (!selection.isValid) {
        final offset = oldValue.text.length;
        delta = RichTextEditingDeltaInsertion(
          oldText: oldValue.text,
          textInserted: text,
          insertionOffset: offset,
          selection: TextSelection.collapsed(
            offset: offset + text.length,
          ),
          composing: TextRange.empty,
          rawText: rawText,
          type: type,
          emote: emote,
          id: id,
        );
      } else if (selection.isCollapsed) {
        if (type == .at && fromClick == false && selection.start > 0) {
          delta = RichTextEditingDeltaReplacement(
            oldText: oldValue.text,
            replacementText: text,
            replacedRange: TextRange(
              start: selection.start - 1,
              end: selection.end,
            ),
            selection: TextSelection.collapsed(
              offset: selection.start - 1 + text.length,
            ),
            composing: TextRange.empty,
            rawText: rawText,
            type: type,
            emote: emote,
            id: id,
          );
        } else {
          delta = RichTextEditingDeltaInsertion(
            oldText: oldValue.text,
            textInserted: text,
            insertionOffset: selection.start,
            selection: TextSelection.collapsed(
              offset: selection.start + text.length,
            ),
            composing: TextRange.empty,
            rawText: rawText,
            type: type,
            emote: emote,
            id: id,
          );
        }
      } else {
        delta = RichTextEditingDeltaReplacement(
          oldText: oldValue.text,
          replacementText: text,
          replacedRange: selection,
          selection: TextSelection.collapsed(
            offset: selection.start + text.length,
          ),
          composing: TextRange.empty,
          rawText: rawText,
          type: type,
          emote: emote,
          id: id,
        );
      }

      final newValue = delta.apply(oldValue);

      if (oldValue == newValue) {
        return;
      }

      editController
        ..syncRichText(delta)
        ..value = newValue;
    } else {
      editController.items
        ..clear()
        ..add(
          RichTextItem(
            type: type,
            text: text,
            rawText: rawText,
            range: TextRange(
              start: 0,
              end: text.length,
            ),
            emote: emote,
            id: id,
          ),
        );
      editController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }

    key.currentState?.scheduleShowCaretOnScreen(withAnimation: true);
  }

  @override
  void onSave() => widget.onSave?.call(editController.items);

  Widget get emojiBtn => Obx(
    () {
      final isEmoji = panelType.value == PanelType.emoji;
      return ToolbarIconButton(
        tooltip: isEmoji ? '输入' : '表情',
        onPressed: () => updatePanelType(isEmoji ? .keyboard : .emoji),
        icon: isEmoji
            ? const Icon(Icons.keyboard, size: 22)
            : const Icon(Icons.emoji_emotions, size: 22),
        selected: isEmoji,
      );
    },
  );

  Widget get atBtn => ToolbarIconButton(
    onPressed: () => onMention(true),
    icon: const Icon(Icons.alternate_email, size: 22),
    tooltip: '@',
    selected: false,
  );

  Widget get moreBtn => Obx(
    () {
      final isMore = panelType.value == PanelType.more;
      return ToolbarIconButton(
        tooltip: isMore ? '输入' : '更多',
        onPressed: () => updatePanelType(isMore ? .keyboard : .more),
        icon: isMore
            ? const Icon(Icons.keyboard, size: 22)
            : const Icon(Icons.add_circle_outline, size: 22),
        selected: isMore,
      );
    },
  );

  @override
  Future<void> onPublish() async {
    feedBack();
    List<Map<String, dynamic>>? pictures;
    if (imageList.isNotEmpty) {
      SmartDialog.showLoading(msg: '正在上传图片...');
      final cancelToken = CancelToken();
      _uploadCancelToken = cancelToken;
      try {
        pictures = await Future.wait<Map<String, dynamic>>(
          imageList.map((img) async {
            switch (img) {
              case FilePicModel e:
                final result = await MsgHttp.uploadBfs(
                  path: e.path,
                  category: 'daily',
                  biz: 'new_dyn',
                  cancelToken: cancelToken,
                );
                final data = result.data;
                return {
                  'img_width': data.imageWidth,
                  'img_height': data.imageHeight,
                  'img_size': data.imgSize,
                  'img_src': data.imageUrl,
                };
              case OpusPicModel e:
                return e.toJson();
            }
          }),
          eagerError: true,
        );
        SmartDialog.dismiss(status: SmartStatus.loading);
      } catch (e) {
        if (!cancelToken.isCancelled) {
          cancelToken.cancel();
        }
        SmartDialog.dismiss(status: SmartStatus.loading);
        if (mounted) {
          final msg = switch (e) {
            Error() => e.toString(),
            DioException() => e.message ?? e.toString(),
            HttpException() => e.message,
            _ => e.toString(),
          };
          SmartDialog.showToast(msg.isNotEmpty ? msg : '图片上传失败');
        }
        return;
      } finally {
        if (identical(_uploadCancelToken, cancelToken)) {
          _uploadCancelToken = null;
        }
      }
    }
    if (!mounted) return;
    return onCustomPublish(pictures: pictures);
  }
}
