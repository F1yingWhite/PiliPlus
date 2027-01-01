import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class WebDavSettingPage extends StatefulWidget {
  const WebDavSettingPage({
    super.key,
    this.showAppBar = true,
  });

  final bool showAppBar;

  @override
  State<WebDavSettingPage> createState() => _WebDavSettingPageState();
}

class _WebDavSettingPageState extends State<WebDavSettingPage> {
  final _uriCtr = TextEditingController(text: Pref.webdavUri);
  final _usernameCtr = TextEditingController(text: Pref.webdavUsername);
  final _passwordCtr = TextEditingController(text: Pref.webdavPassword);
  final _directoryCtr = TextEditingController(text: Pref.webdavDirectory);
  bool _obscureText = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _uriCtr.dispose();
    _usernameCtr.dispose();
    _passwordCtr.dispose();
    _directoryCtr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showAppBar = widget.showAppBar;
    return SimpleScaffold(
      appBar: showAppBar ? AppBar(title: const Text('WebDAV 设置')) : null,
      body: ViewInsetsSafeArea(
        child: CustomScrollView(
          slivers: [
            ViewSliverSafeArea.bottom(
              minTop: 20,
              minLeft: 20,
              minRight: 20,
              left: showAppBar,
              right: showAppBar,
              sliver: SliverList.list(
                children: [
                  TextField(
                    controller: _uriCtr,
                    decoration: const InputDecoration(
                      labelText: '地址',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _usernameCtr,
                    decoration: const InputDecoration(
                      labelText: '用户',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _passwordCtr,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: '密码',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: _obscureText ? '显示密码' : '隐藏密码',
                        onPressed: () =>
                            setState(() => _obscureText = !_obscureText),
                        icon: _obscureText
                            ? const Icon(Icons.visibility)
                            : const Icon(Icons.visibility_off),
                      ),
                    ),
                    obscureText: _obscureText,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _directoryCtr,
                    decoration: const InputDecoration(
                      labelText: '路径',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            shape: const RoundedRectangleBorder(
                              borderRadius: Style.mdRadius,
                            ),
                          ),
                          onPressed: WebDav().backup,
                          child: const Text('备份设置'),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            shape: const RoundedRectangleBorder(
                              borderRadius: Style.mdRadius,
                            ),
                          ),
                          onPressed: () async {
                            final ok = await WebDav().restore();
                            if (ok && mounted) {
                              _uriCtr.text = Pref.webdavUri;
                              _usernameCtr.text = Pref.webdavUsername;
                              _passwordCtr.text = Pref.webdavPassword;
                              _directoryCtr.text = Pref.webdavDirectory;
                            }
                          },
                          child: const Text('恢复设置'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      fab: ViewSafeArea.bottom(
        right: showAppBar,
        minRight: kFloatingActionButtonMargin,
        minBottom: kFloatingActionButtonMargin,
        child: ViewInsetsSafeArea(
          child: FloatingActionButton(
            tooltip: '保存配置',
            child: const Icon(Icons.save),
            onPressed: () async {
              if (_isSaving) return;
              _isSaving = true;
              try {
                final uri = _uriCtr.text;
                await GStorage.setting.putAll({
                  SettingBoxKey.webdavUri: uri,
                  SettingBoxKey.webdavUsername: _usernameCtr.text,
                  SettingBoxKey.webdavPassword: _passwordCtr.text,
                  SettingBoxKey.webdavDirectory: _directoryCtr.text,
                });
                if (uri.trim().isEmpty) {
                  WebDav().resetClient();
                  return;
                }
                if (!mounted) {
                  return;
                }
                final res = await WebDav().init();
                if (!mounted) return;
                if (res.first) {
                  SmartDialog.showToast('配置成功');
                } else {
                  SmartDialog.showToast('配置失败: ${res.second}');
                }
              } catch (e) {
                if (mounted) {
                  SmartDialog.showToast('配置失败: ${e.toString()}');
                }
              } finally {
                _isSaving = false;
              }
            },
          ),
        ),
      ),
    );
  }
}
