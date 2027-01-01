import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:dlna_dart/dlna.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DLNAPage extends StatefulWidget {
  const DLNAPage({super.key});

  @override
  State<DLNAPage> createState() => _DLNAPageState();
}

class _DLNAPageState extends State<DLNAPage> {
  static final RegExp _xmlControlCharRe = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F]',
  );

  final _searcher = DLNAManager();
  final Map<String, DLNADevice> _deviceList = {};
  late final _url = Get.parameters['url'] ?? '';
  late final _title = (Get.parameters['title'] ?? '').replaceAll(
    _xmlControlCharRe,
    '',
  );

  Timer? _timer;
  StreamSubscription<Map<String, DLNADevice>>? _deviceSub;
  Completer<void>? _searchDone;
  bool _isSearching = false;
  PermissionStatus? _permissionStatus;
  String? _searchError;
  DLNADevice? _lastDevice;
  String? _lastDeviceKey;
  String? _castingKey;

  @override
  void initState() {
    super.initState();
    _onSearch(isInit: true);
  }

  void _stopSearch() {
    _timer?.cancel();
    _timer = null;
    _deviceSub?.cancel();
    _deviceSub = null;
    if (_searchDone case final done? when !done.isCompleted) {
      done.complete();
    }
    _searchDone = null;
    _searcher.stop();
  }

  Future<void> _onSearch({bool isInit = false}) async {
    if (_isSearching) return;
    _isSearching = true;
    _permissionStatus = null;
    _searchError = null;
    if (!isInit && mounted) {
      _lastDevice = null;
      _lastDeviceKey = null;
      _castingKey = null;
      _deviceList.clear();
      setState(() {});
    }
    try {
      // PiliPlus targets API 37; older systems do not require this permission.
      if (Platform.isAndroid && DeviceUtils.sdkInt >= 37) {
        final status = await Permission.accessLocalNetwork.request();
        if (!mounted) return;
        _permissionStatus = status;
        if (!status.isGranted) return;
      }
      DeviceManager deviceManager;
      if (!Platform.isWindows) {
        try {
          deviceManager = await _searcher.start(reusePort: true);
        } catch (_) {
          if (!mounted) return;
          deviceManager = await _searcher.start();
        }
      } else {
        deviceManager = await _searcher.start();
      }
      if (!mounted) return;
      final done = _searchDone = Completer<void>();
      void finish() {
        if (!done.isCompleted) done.complete();
      }

      _timer = Timer(const Duration(seconds: 20), () {
        _searcher.stop();
        finish();
      });
      _deviceSub = deviceManager.devices.stream.listen(
        (deviceList) {
          if (mounted) {
            _deviceList
              ..clear()
              ..addAll(deviceList);
            setState(() {});
          }
        },
        onError: (_) => finish(),
        onDone: finish,
        cancelOnError: true,
      );
      await done.future;
    } catch (_) {
      _searchError = '搜索设备失败，请检查网络后重试';
    } finally {
      _stopSearch();
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      } else {
        _isSearching = false;
      }
    }
  }

  @override
  void dispose() {
    _stopSearch();
    _lastDevice = null;
    _lastDeviceKey = null;
    _castingKey = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('投屏'),
        actions: [
          IconButton(
            tooltip: '搜索',
            onPressed: _onSearch,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        slivers: [
          if (_isSearching) linearLoading,
          ViewSliverSafeArea.all(sliver: _buildBody(colorScheme)),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme colorScheme) {
    if (!_isSearching && _deviceList.isEmpty) {
      if (_permissionStatus case final status? when !status.isGranted) {
        final permanentlyDenied = status.isPermanentlyDenied;
        return HttpError(
          errMsg: permanentlyDenied
              ? '局域网权限未授权，请在系统设置中允许附近的设备，返回后点击搜索'
              : '需要局域网权限才能搜索投屏设备',
          btnText: permanentlyDenied ? '前往设置' : '授予权限',
          onReload: permanentlyDenied ? openAppSettings : _onSearch,
        );
      }
      return HttpError(
        errMsg: _searchError ?? '没有设备',
        onReload: _onSearch,
      );
    }
    if (_deviceList.isNotEmpty) {
      final keys = _deviceList.keys.toList();
      return SliverList.builder(
        addAutomaticKeepAlives: false,
        itemCount: keys.length,
        itemBuilder: (context, index) {
          final key = keys[index];
          final device = _deviceList[key]!;
          final isCurr = key == _lastDeviceKey;
          return ListTile(
            title: Text(
              device.info.friendlyName,
              style: isCurr ? TextStyle(color: colorScheme.primary) : null,
            ),
            subtitle: Text(key),
            onTap: () async {
              if (_castingKey == key) return;
              if (_url.isEmpty) {
                SmartDialog.showToast('无效的投屏地址');
                return;
              }
              final prevDevice = _lastDevice;
              final prevKey = _lastDeviceKey;
              var pausedPrev = false;
              _castingKey = key;
              _lastDevice = device;
              _lastDeviceKey = key;
              setState(() {});
              try {
                await device
                    .setUrl(_url, title: _title)
                    .timeout(const Duration(seconds: 10));
                if (!mounted || _lastDeviceKey != key) return;
                if (prevDevice != null &&
                    !identical(prevDevice, device) &&
                    prevKey != key) {
                  pausedPrev = true;
                  unawaited(prevDevice.pause().catchError((_) => ''));
                }
                await device.play().timeout(const Duration(seconds: 10));
              } catch (_) {
                if (mounted && _lastDeviceKey == key) {
                  if (pausedPrev) {
                    _lastDevice = null;
                    _lastDeviceKey = null;
                  } else {
                    _lastDevice = prevDevice;
                    _lastDeviceKey = prevKey;
                  }
                  setState(() {});
                  SmartDialog.showToast('投屏失败，请检查设备连接');
                }
              } finally {
                if (_castingKey == key) {
                  _castingKey = null;
                }
              }
            },
          );
        },
      );
    }
    return const SliverToBoxAdapter();
  }
}
