import 'dart:async';
import 'dart:io' show File;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/member/profile_type.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/models_new/account_myinfo/data.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/app_sign.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mime/mime.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  LoadingState<AccountMyInfoData> _loadingState =
      LoadingState<AccountMyInfoData>.loading();
  late final TextEditingController _textController;
  late final _imagePicker = ImagePicker();
  AccountService accountService = Get.find<AccountService>();
  late ThemeData theme;
  bool _isUpdating = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _getInfo();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(title: const Text('账号资料')),
      body: _buildBody(),
    );
  }

  Future<void> _getInfo() async {
    Map<String, String> data = {
      'build': '2001100',
      'c_locale': 'zh_CN',
      'channel': 'master',
      'mobi_app': 'android_hd',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statistics,
    };
    try {
      final res = await Request().get(
        '${HttpString.appBaseUrl}/x/v2/account/myinfo',
        queryParameters: data,
      );
      if (!mounted) return;
      final resData = res.data;
      setState(() {
        if (resData is Map &&
            resData['code'] == 0 &&
            resData['data'] is Map<String, dynamic>) {
          AccountMyInfoData info = AccountMyInfoData.fromJson(
            resData['data'] as Map<String, dynamic>,
          );
          _loadingState = Success(info);
          if (info.face != null) {
            accountService.face.value = info.face!;
          }
          try {
            UserInfoData userInfo = Pref.userInfoCache!
              ..uname = info.name
              ..face = info.face;
            GStorage.userInfo.put('userInfoCache', userInfo);
          } catch (_) {}
          try {
            Get.find<MineController>().userInfo
              ..value.uname = info.name
              ..value.face = info.face
              ..refresh();
          } catch (_) {}
        } else {
          final msg = resData is Map ? resData['message']?.toString() : null;
          _loadingState = Error(msg ?? '获取账号资料失败');
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingState = Error(e.toString());
        });
      }
    }
  }

  Widget _buildBody() {
    final isPureBlack = theme.colorScheme.surface == Colors.black;
    final dividerColor = isPureBlack
        ? theme.colorScheme.outlineVariant.withValues(alpha: 0.14)
        : theme.dividerColor.withValues(alpha: 0.1);

    late final divider = Divider(
      height: 1,
      color: dividerColor,
    );

    late final divider1 = Divider(
      thickness: isPureBlack ? 8 : 16,
      color: dividerColor,
    );

    return switch (_loadingState) {
      Loading() => m3eLoading,
      Success(:final response) => CustomScrollView(
        slivers: [
          ViewSliverSafeArea.bottom(
            minBottom: 25,
            sliver: SliverList.list(
              children: [
                divider1,
                _item(
                  title: '头像',
                  widget: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: NetworkImgLayer(
                      width: 55,
                      height: 55,
                      type: .avatar,
                      src: response.face,
                    ),
                  ),
                  onTap: () => EasyThrottle.throttle(
                    'imagePicker',
                    const Duration(milliseconds: 500),
                    _pickImg,
                  ),
                ),
                divider,
                _item(
                  title: '昵称',
                  text: response.name ?? '',
                  onTap: () {
                    if ((response.coins ?? 0) < 6) {
                      SmartDialog.showToast('硬币不足');
                    } else {
                      _editDialog(
                        type: ProfileType.uname,
                        title: '昵称',
                        text: response.name ?? '',
                      );
                    }
                  },
                ),
                divider,
                _item(
                  title: '性别',
                  text: _sex(response.sex ?? 0),
                  onTap: () => showDialog(
                    context: context,
                    builder: (dialogContext) =>
                        _sexDialog(dialogContext, response.sex ?? 0),
                  ),
                ),
                divider,
                _item(
                  title: '出生年月',
                  text: response.birthday,
                  onTap: () {
                    final firstDate = DateTime(0001, 1, 1);
                    final lastDate = DateTime.now();
                    var initialDate =
                        DateTime.tryParse(response.birthday ?? '') ?? lastDate;
                    if (initialDate.isBefore(firstDate)) {
                      initialDate = firstDate;
                    } else if (initialDate.isAfter(lastDate)) {
                      initialDate = lastDate;
                    }
                    showDatePicker(
                      context: context,
                      initialDate: initialDate,
                      firstDate: firstDate,
                      lastDate: lastDate,
                    ).then((res) {
                      if (res != null) {
                        _update(
                          type: ProfileType.birthday,
                          datum: DateFormatUtils.longFormat.format(res),
                        );
                      }
                    });
                  },
                ),
                divider,
                _item(
                  title: '个性签名',
                  text: response.sign,
                  onTap: () => _editDialog(
                    type: ProfileType.sign,
                    title: '个性签名',
                    text: response.sign ?? '',
                  ),
                ),
                divider1,
                _item(
                  title: '头像挂件',
                  onTap: () => PageUtils.inAppWebview(
                    'https://www.bilibili.com/h5/mall/pendant/home',
                  ),
                ),
                divider1,
                _item(
                  title: 'UID',
                  needIcon: false,
                  text: response.mid.toString(),
                  onTap: () => Utils.copyText(response.mid.toString()),
                ),
                divider1,
                _item(
                  title: '哔哩哔哩认证',
                  onTap: () => PageUtils.inAppWebview(
                    'https://account.bilibili.com/official/mobile/home',
                  ),
                ),
                divider1,
              ],
            ),
          ),
        ],
      ),
      Error(:final errMsg) => scrollErrorWidget(
        errMsg: errMsg,
        onReload: _getInfo,
      ),
    };
  }

  Widget _sexDialog(BuildContext dialogContext, int current) {
    return SimpleDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        _sexDialogItem(dialogContext, 1, current, '男'),
        _sexDialogItem(dialogContext, 0, current, '保密'),
        _sexDialogItem(dialogContext, 2, current, '女'),
      ],
    );
  }

  Widget _sexDialogItem(
    BuildContext dialogContext,
    int sex,
    int current,
    String text,
  ) {
    return ListTile(
      dense: true,
      enabled: current != sex,
      title: Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14),
        ),
      ),
      trailing: current == sex ? const Icon(size: 22, Icons.check) : null,
      onTap: () {
        if (dialogContext.mounted) {
          Navigator.of(dialogContext).pop();
        }
        _update(type: ProfileType.sex, datum: sex);
      },
    );
  }

  void _editDialog({
    required ProfileType type,
    required String title,
    required String text,
  }) {
    _textController.text = text;
    final lines = type == ProfileType.uname ? 1 : 4;
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Text('修改$title'),
          content: TextField(
            controller: _textController,
            minLines: lines,
            maxLines: lines,
            autofocus: true,
            style: const TextStyle(fontSize: 14),
            textInputAction: type == ProfileType.sign
                ? TextInputAction.newline
                : null,
            inputFormatters: [
              LengthLimitingTextInputFormatter(
                type == ProfileType.uname ? 16 : 70,
              ),
            ],
            decoration: InputDecoration(
              hintText: text,
              hintStyle: TextStyle(
                fontSize: 14,
                color: theme.colorScheme.outline,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: Text(
                '取消',
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () {
                if (_textController.text == text) {
                  SmartDialog.showToast('与原$title相同');
                } else {
                  _update(type: type, dialogContext: dialogContext);
                }
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    ).whenComplete(_textController.clear);
  }

  Future<void> _update({
    required ProfileType type,
    dynamic datum,
    BuildContext? dialogContext,
  }) async {
    if (_isUpdating) return;
    final accessKey = Accounts.main.accessKey;
    if (accessKey == null || accessKey.isEmpty) {
      SmartDialog.showToast('请退出账号后重新登录');
      return;
    }
    final newValue = _textController.text;
    _isUpdating = true;
    try {
      final data = <String, String>{
        'access_key': accessKey,
        'build': '2001100',
        'c_locale': 'zh_CN',
        'channel': 'master',
        'mobi_app': 'android_hd',
        'platform': 'android',
        's_locale': 'zh_CN',
        'statistics': Constants.statistics,
        if (type == ProfileType.uname)
          'uname': newValue
        else if (type == ProfileType.sign)
          'user_sign': newValue
        else if (type == ProfileType.birthday)
          'birthday': datum
        else if (type == ProfileType.sex)
          'sex': datum.toString(),
      };
      AppSign.appSign(data);
      final res = await Request().post(
        '/x/member/app/${type.name}/update',
        data: data,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
        ),
      );
      final resData = res.data;
      if (resData is Map && resData['code'] == 0) {
        if (_loadingState case Success(response: final info)) {
          if (type == ProfileType.uname) {
            info
              ..name = newValue
              ..coins = (info.coins ?? 0) - 6;
            try {
              UserInfoData userInfo = Pref.userInfoCache!..uname = newValue;
              GStorage.userInfo.put('userInfoCache', userInfo);
            } catch (_) {}
            try {
              Get.find<MineController>().userInfo
                ..value.uname = newValue
                ..refresh();
            } catch (_) {}
          } else if (type == ProfileType.sign) {
            info.sign = newValue;
          } else if (type == ProfileType.birthday) {
            info.birthday = datum;
          } else if (type == ProfileType.sex) {
            info.sex = datum;
          }
        }
        SmartDialog.showToast('修改成功');
        if (mounted) {
          setState(() {});
        }
        if (dialogContext != null && dialogContext.mounted) {
          Navigator.of(dialogContext).pop();
        }
      } else {
        final msg = resData is Map ? resData['message']?.toString() : null;
        SmartDialog.showToast(msg ?? '修改失败');
      }
    } catch (e) {
      SmartDialog.showToast(e.toString());
    } finally {
      _isUpdating = false;
    }
  }

  String _sex(int sex) {
    return switch (sex) {
      0 => '保密',
      1 => '男',
      2 => '女',
      _ => '未知',
    };
  }

  Widget _item({
    required String title,
    Widget? widget,
    String? text,
    GestureTapCallback? onTap,
    bool needIcon = true,
  }) {
    return ListTile(
      onTap: onTap,
      dense: title != '头像',
      leading: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.normal,
        ),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (text != null)
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                  color: theme.colorScheme.outline,
                ),
              ),
            )
          else
            ?widget,
          if (needIcon)
            Icon(
              Icons.keyboard_arrow_right,
              color: theme.colorScheme.outline,
            )
          else
            const SizedBox(width: 24),
        ],
      ),
    );
  }

  Future<void> _pickImg() async {
    try {
      final pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (pickedFile != null) {
        String? imagePath = pickedFile.path;
        if (!mounted) {
          if (PlatformUtils.isMobile) {
            File(imagePath).tryDel();
          }
          return;
        }
        String? mimeType = (pickedFile.mimeType ?? lookupMimeType(imagePath))
            ?.split('/')
            .elementAtOrNull(1);
        if (mimeType == 'gif') {
          if (PlatformUtils.isMobile) {
            File(imagePath).tryDel();
          }
          SmartDialog.showToast('不能选GIF');
          return;
        }
        if (PlatformUtils.isMobile && !PlatformUtils.isOhos) {
          final croppedFile = await ImageCropper.platform.cropImage(
            sourcePath: imagePath,
            uiSettings: [
              AndroidUiSettings(
                toolbarTitle: '裁剪',
                toolbarColor: theme.colorScheme.secondaryContainer,
                toolbarWidgetColor: theme.colorScheme.onSecondaryContainer,
                statusBarLight: theme.isLight,
                aspectRatioPresets: const [CropAspectRatioPresetCustom()],
                lockAspectRatio: true,
                hideBottomControls: true,
                cropStyle: CropStyle.circle,
                initAspectRatio: const CropAspectRatioPresetCustom(),
              ),
              IOSUiSettings(
                title: '裁剪',
                aspectRatioPresets: const [CropAspectRatioPresetCustom()],
                cropStyle: CropStyle.circle,
                aspectRatioLockEnabled: true,
                resetAspectRatioEnabled: false,
                aspectRatioPickerButtonHidden: true,
              ),
            ],
          );
          File(imagePath).tryDel();
          imagePath = croppedFile?.path;
          if (!mounted) {
            if (imagePath != null) {
              File(imagePath).tryDel();
            }
            return;
          }
        }
        if (imagePath != null) {
          final uploadPath = imagePath;
          try {
            final res = await Request().post(
              '/x/member/web/face/update',
              queryParameters: {
                'csrf': Accounts.main.csrf,
              },
              data: FormData.fromMap({
                'dopost': 'save',
                'DisplayRank': 10000,
                'face': await MultipartFile.fromFile(uploadPath),
              }),
            );
            final resData = res.data;
            if (resData is Map && resData['code'] == 0) {
              SmartDialog.showToast('修改成功');
              if (mounted) {
                _refreshTimer?.cancel();
                _refreshTimer = Timer(const Duration(milliseconds: 500), () {
                  _refreshTimer = null;
                  if (mounted) {
                    _getInfo();
                  }
                });
              }
            } else {
              final msg =
                  resData is Map ? resData['message']?.toString() : null;
              SmartDialog.showToast(msg ?? '修改失败');
            }
          } finally {
            if (PlatformUtils.isMobile) {
              File(uploadPath).tryDel();
            }
          }
        }
      }
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }
}

class CropAspectRatioPresetCustom implements CropAspectRatioPresetData {
  const CropAspectRatioPresetCustom();

  @override
  (int, int) get data => const (1, 1);

  @override
  String get name => '1x1 (customized)';
}
