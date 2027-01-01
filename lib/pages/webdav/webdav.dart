import 'dart:convert';
import 'dart:io' show InternetAddress, InternetAddressType, Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart' show DioException;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

final class _WebDavException implements Exception {
  final String message;

  const _WebDavException(this.message);

  @override
  String toString() => message;
}

typedef _WebDavConfig = ({
  String uri,
  String username,
  String password,
  String directory,
});

class WebDav {
  _WebDavConfig? _clientConfig;
  webdav.Client? _client;
  bool _isBusy = false;

  WebDav._internal();
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  void resetClient() {
    _client = null;
    _clientConfig = null;
  }

  _WebDavConfig _getConfig() {
    String directory = Pref.webdavDirectory.trim();
    if (!directory.endsWith('/')) {
      directory += '/';
    }
    return (
      uri: Pref.webdavUri.trim(),
      username: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: '$directory${Constants.appName}',
    );
  }

  static bool _isPrivateIpv4(List<int> b) {
    if (b.length != 4) return false;
    final b0 = b[0];
    final b1 = b[1];
    return b0 == 10 ||
        (b0 == 172 && b1 >= 16 && b1 <= 31) ||
        (b0 == 192 && b1 == 168) ||
        (b0 == 169 && b1 == 254) ||
        b0 == 127;
  }

  static bool _isLocalNetworkHost(String host) {
    var h = host.trim().toLowerCase();
    if (h.isEmpty) return false;
    if (h.startsWith('[') && h.endsWith(']') && h.length > 2) {
      h = h.substring(1, h.length - 1);
    }
    final zoneIdx = h.indexOf('%');
    if (zoneIdx != -1) {
      h = h.substring(0, zoneIdx);
    }
    if (h.endsWith('.')) {
      h = h.substring(0, h.length - 1);
    }
    if (h.isEmpty) return false;

    final addr = InternetAddress.tryParse(h);
    if (addr != null) {
      final bytes = addr.rawAddress;
      if (addr.type == InternetAddressType.IPv4) {
        return _isPrivateIpv4(bytes);
      }
      if (addr.type == InternetAddressType.IPv6 && bytes.length == 16) {
        if (addr.isLoopback) return true;
        // ULA fc00::/7
        if ((bytes[0] & 0xfe) == 0xfc) return true;
        // Link-local fe80::/10
        if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return true;
        // IPv4-mapped IPv6 ::ffff:a.b.c.d
        var isV4Mapped = bytes[10] == 0xff && bytes[11] == 0xff;
        for (var i = 0; isV4Mapped && i < 10; i++) {
          if (bytes[i] != 0) isV4Mapped = false;
        }
        if (isV4Mapped) {
          return _isPrivateIpv4(bytes.sublist(12));
        }
      }
      return false;
    }

    return h == 'local' || h.endsWith('.local') || !h.contains('.');
  }

  static bool _shouldTryAlternateBackup(Object error) {
    if (error is DioException) {
      final code = error.response?.statusCode;
      return code != null &&
          code >= 400 &&
          code < 500 &&
          code != 401 &&
          code != 403;
    }
    return false;
  }

  static String _getPlatformSuffix() {
    if (PlatformUtils.isDesktop) {
      return 'desktop';
    }
    if (Platform.isAndroid) {
      final size = PiliAndroidHelper.maxScreenSize();
      if (size != null && size.$1 > 0 && size.$2 > 0) {
        return math.min(size.$1, size.$2) >= 600 ? 'pad' : 'phone';
      }
    }
    final views = ui.PlatformDispatcher.instance.views;
    final view = views.isEmpty ? null : views.first;
    if (view != null) {
      final display = view.display;
      final dpr = display.devicePixelRatio;
      if (dpr > 0 && !display.size.isEmpty) {
        return (display.size / dpr).shortestSide >= 600 ? 'pad' : 'phone';
      }
    }
    return DeviceUtils.platformName;
  }

  Future<webdav.Client> _connect(
    _WebDavConfig config, {
    bool force = false,
  }) async {
    final uri = config.uri.trim();
    if (uri.isEmpty) {
      throw const FormatException('WebDAV 地址不能为空');
    }
    if (Platform.isAndroid && DeviceUtils.sdkInt >= 37) {
      final host = Uri.tryParse(uri)?.host;
      if (host != null && _isLocalNetworkHost(host)) {
        final status = await Permission.accessLocalNetwork.request();
        if (!status.isGranted) {
          throw _WebDavException(
            status.isPermanentlyDenied
                ? '本地网络权限已被拒绝，请在系统设置中授予权限后再连接局域网 WebDAV'
                : '需要本地网络权限才能连接局域网 WebDAV',
          );
        }
      }
    }
    final cachedClient = _client;
    if (!force && cachedClient != null && _clientConfig == config) {
      return cachedClient;
    }

    final client =
        webdav.newClient(
            uri,
            user: config.username,
            password: config.password,
          )
          ..setHeaders({'accept-charset': 'utf-8'})
          ..setConnectTimeout(12000)
          ..setReceiveTimeout(12000)
          ..setSendTimeout(12000);

    await client.mkdirAll(config.directory);
    _clientConfig = config;
    _client = client;
    return client;
  }

  Future<Pair<bool, String?>> init() async {
    if (_isBusy) {
      return Pair(first: false, second: 'WebDAV 操作正在进行中，请稍后再试');
    }
    _isBusy = true;
    try {
      await _connect(_getConfig(), force: true);

      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: e.toString());
    } finally {
      _isBusy = false;
    }
  }

  String _getFileName([String? suffix]) {
    return 'piliplus_settings_${suffix ?? _getPlatformSuffix()}.json';
  }

  Future<void> backup() async {
    if (_isBusy) {
      SmartDialog.showToast('WebDAV 操作正在进行中，请稍后再试');
      return;
    }
    _isBusy = true;
    try {
      await GStorage.ensureVideoBox();
      // Keep the payload bound to the same settings snapshot as the connection.
      final config = _getConfig();
      final data = GStorage.exportAllSettings();
      final webdav.Client client;
      try {
        client = await _connect(config);
      } catch (e) {
        SmartDialog.showToast('备份失败，请检查配置: $e');
        return;
      }
      try {
        final path = '${config.directory}/${_getFileName()}';
        try {
          await client.copy(path, '$path.bak', true);
        } catch (_) {
          // Best-effort backup of previous remote file; ignore when file does
          // not exist yet or the WebDAV server does not support COPY.
        }
        await client.write(path, utf8.encode(data));
        SmartDialog.showToast('备份成功');
      } catch (e) {
        SmartDialog.showToast('备份失败: $e');
      }
    } finally {
      _isBusy = false;
    }
  }

  Future<bool> restore() async {
    if (_isBusy) {
      SmartDialog.showToast('WebDAV 操作正在进行中，请稍后再试');
      return false;
    }
    _isBusy = true;
    try {
      await GStorage.ensureVideoBox();
      final localWebdavUri = Pref.webdavUri;
      final localWebdavUsername = Pref.webdavUsername;
      final localWebdavPassword = Pref.webdavPassword;
      final localWebdavDirectory = Pref.webdavDirectory;
      final config = _getConfig();
      final webdav.Client client;
      try {
        client = await _connect(config);
      } catch (e) {
        SmartDialog.showToast('恢复失败，请检查配置: $e');
        return false;
      }
      try {
        final primarySuffix = _getPlatformSuffix();
        final primaryPath =
            '${config.directory}/${_getFileName(primarySuffix)}';
        List<int> data;
        try {
          data = await client.read(primaryPath);
        } catch (primaryError) {
          final alternateSuffix = switch (primarySuffix) {
            'phone' => 'pad',
            'pad' => 'phone',
            _ => null,
          };
          if (alternateSuffix == null ||
              !_shouldTryAlternateBackup(primaryError)) {
            rethrow;
          }
          final alternatePath =
              '${config.directory}/${_getFileName(alternateSuffix)}';
          try {
            data = await client.read(alternatePath);
          } catch (_) {
            throw primaryError;
          }
        }
        await GStorage.importAllSettings(utf8.decode(data));
        if (Pref.webdavUri.trim().isEmpty &&
            localWebdavUri.trim().isNotEmpty) {
          await GStorage.setting.putAll({
            SettingBoxKey.webdavUri: localWebdavUri,
            SettingBoxKey.webdavUsername: localWebdavUsername,
            SettingBoxKey.webdavPassword: localWebdavPassword,
            SettingBoxKey.webdavDirectory: localWebdavDirectory,
          });
        }
        ConfigArchive.syncAfterImport();
        resetClient();
        SmartDialog.showToast('恢复成功');
        return true;
      } catch (e) {
        SmartDialog.showToast('恢复失败: $e');
        return false;
      }
    } finally {
      _isBusy = false;
    }
  }
}
