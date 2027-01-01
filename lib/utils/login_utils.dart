import 'dart:async' show FutureOr, unawaited;
import 'dart:io' show Platform;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/main.dart'
    show
        ensureWebViewEnvironment,
        isWebViewEnvironmentInitialized,
        webViewEnvironment;
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/linux_cookie_manager.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart' show Digest;
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as web;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

abstract final class LoginUtils {
  static final _leadingDotsRe = RegExp(r'^\.+');

  static bool get _isLazyWebViewPlatform =>
      PlatformUtils.isOhos || Platform.isWindows;

  static bool _webViewActivated = false;
  static bool _webCookieDirty = Platform.isAndroid;
  static bool _needsClearBeforeSet = false;
  static Future<void>? _webViewReadyInFlight;

  static bool get isWebViewActivated => _webViewActivated;

  static bool get needsOhosWebCookieSync =>
      PlatformUtils.isOhos &&
      (_webCookieDirty || _webViewReadyInFlight != null) &&
      Accounts.main.isLogin;

  static bool get needsLazyWebViewInit {
    if (Platform.isWindows) {
      return !_webViewActivated ||
          _webViewReadyInFlight != null ||
          (_webCookieDirty && Accounts.main.isLogin);
    }
    if (Platform.isAndroid) {
      return Accounts.main.isLogin &&
          (_webCookieDirty || _webViewReadyInFlight != null);
    }
    return needsOhosWebCookieSync;
  }

  static void markOhosWebCookieDirty() {
    if (PlatformUtils.isOhos && Accounts.main.isLogin) {
      _webCookieDirty = true;
    }
  }

  static Future<void> ensureOhosWebCookieSynced() {
    if (!PlatformUtils.isOhos) return Future.value();
    return ensureWebViewReady();
  }

  static Future<void> ensureWebViewReady() async {
    if (!_isLazyWebViewPlatform && !Platform.isAndroid) return;
    if (Platform.isWindows) {
      final env = await ensureWebViewEnvironment();
      if (env == null) {
        if (isWebViewEnvironmentInitialized) {
          _webViewActivated = true;
          _webCookieDirty = false;
          _needsClearBeforeSet = false;
        }
        return;
      }
    }
    if (_isLazyWebViewPlatform) {
      _webViewActivated = true;
    }
    for (var pass = 0; pass < 3; pass++) {
      final existing = _webViewReadyInFlight;
      if (existing != null) {
        try {
          await existing;
        } catch (_) {}
        if (!_webCookieDirty || !Accounts.main.isLogin) return;
        continue;
      }
      if (!_webCookieDirty || !Accounts.main.isLogin) return;
      try {
        await setWebCookie(
          account: Accounts.main,
          force: true,
          clearBeforeSet: _needsClearBeforeSet,
        );
      } catch (_) {}
      if (!_webCookieDirty || !Accounts.main.isLogin) return;
    }
  }

  static FutureOr setWebCookie({
    Account? account,
    bool force = false,
    bool clearBeforeSet = false,
  }) {
    if (Platform.isLinux) return null;
    if (_isLazyWebViewPlatform && !force && !_webViewActivated) {
      _webCookieDirty = true;
      if (clearBeforeSet) {
        _needsClearBeforeSet = true;
      }
      return null;
    }
    final shouldClear = clearBeforeSet || _needsClearBeforeSet;
    _needsClearBeforeSet = false;
    if (_isLazyWebViewPlatform) {
      if (!Platform.isWindows) {
        _webViewActivated = true;
      }
      _webCookieDirty = false;
    }
    return _applyWebCookie(
      account: account,
      clearBeforeSet: shouldClear,
    );
  }

  static Future<void> _applyWebCookie({
    Account? account,
    bool clearBeforeSet = false,
  }) {
    final prev = _webViewReadyInFlight;
    late final Future<void> tracked;
    tracked = Future<void>.sync(() async {
      if (prev != null) {
        try {
          await prev;
        } catch (_) {}
      }
      try {
        await _applyWebCookieImpl(
          account: account,
          clearBeforeSet: clearBeforeSet,
        );
      } catch (_) {
        if ((_isLazyWebViewPlatform || Platform.isAndroid) &&
            Accounts.main.isLogin) {
          _webCookieDirty = true;
          if (clearBeforeSet) {
            _needsClearBeforeSet = true;
          }
        }
        rethrow;
      }
    }).whenComplete(() {
      if (identical(_webViewReadyInFlight, tracked)) {
        _webViewReadyInFlight = null;
      }
    });
    _webViewReadyInFlight = tracked;
    return tracked;
  }

  static Future<void> _applyWebCookieImpl({
    Account? account,
    bool clearBeforeSet = false,
  }) async {
    if (Platform.isWindows) {
      final env = await ensureWebViewEnvironment();
      if (env == null) {
        if (isWebViewEnvironmentInitialized) {
          _webViewActivated = true;
        } else if (Accounts.main.isLogin) {
          _webCookieDirty = true;
          if (clearBeforeSet) {
            _needsClearBeforeSet = true;
          }
        }
        return;
      }
      _webViewActivated = true;
    }
    final cookies = (account ?? Accounts.main).cookieJar.toList();
    final webManager = web.CookieManager.instance(
      webViewEnvironment: webViewEnvironment,
    );
    if (clearBeforeSet) {
      await webManager.deleteAllCookies().catchError((_) => false);
    }
    await Future.wait(
      cookies.map((cookie) async {
        final rawDomain = (cookie.domain ?? '').trim();
        final host = rawDomain.replaceFirst(_leadingDotsRe, '');
        final cookieUrl = 'https://${host.isNotEmpty ? host : 'bilibili.com'}';
        try {
          await webManager.setCookie(
            url: web.WebUri(cookieUrl),
            name: cookie.name,
            value: cookie.value,
            path: cookie.path ?? '/',
            domain: cookie.domain,
            isSecure: cookie.secure,
            isHttpOnly: cookie.httpOnly,
          );
        } catch (_) {}
      }),
    );
    if (Platform.isAndroid) {
      _webCookieDirty = false;
    }
  }

  static Future<void> onLoginMain() async {
    final account = Accounts.main;
    if (!account.isLogin) return;
    var res = await UserHttp.userInfo();
    if (!identical(Accounts.main, account)) return;
    final isUnauth = switch (res) {
      Success(:final response) => response.isLogin != true,
      _ => res.toString() == '账号未登录',
    };
    if (isUnauth &&
        account is LoginAccount &&
        account.accessKey != null &&
        account.refresh != null) {
      final refreshed = await account.refreshTokenIfNeeded(force: true);
      if (!identical(Accounts.main, account)) return;
      if (refreshed) {
        res = await UserHttp.userInfo();
        if (!identical(Accounts.main, account)) return;
      }
    }
    if (res case Success(:final response)) {
      if (response.isLogin == true) {
        RequestUtils.syncHistoryStatus();
        final cookieSync = setWebCookie(
          account: account,
          clearBeforeSet: true,
        );
        if (cookieSync is Future) {
          unawaited(cookieSync.catchError((_) {}));
        }
        final accountService = Get.find<AccountService>()
          ..face.value = response.face ?? '';

        if (accountService.isLogin.value) {
          accountService.isLogin.refresh();
        } else {
          accountService.isLogin.value = true;
        }

        SmartDialog.showToast('main登录成功');
        if (response != Pref.userInfoCache) {
          await GStorage.userInfo.put('userInfoCache', response);
        }
      } else if (identical(Accounts.main, account)) {
        await Accounts.deleteAll({account});
        SmartDialog.showNotify(
          msg: '登录失败，请检查cookie是否正确，账号未登录',
          notifyType: .warning,
        );
      }
    } else {
      // 获取用户信息失败
      final errMsg = res.toString();
      if (errMsg == '账号未登录') {
        if (identical(Accounts.main, account)) {
          await Accounts.deleteAll({account});
          SmartDialog.showNotify(
            msg: '登录失败，请检查cookie是否正确，$errMsg',
            notifyType: .warning,
          );
        }
      } else {
        SmartDialog.showToast(errMsg);
      }
    }
  }

  static Future<void> _clearWebCookies() async {
    if (Platform.isLinux) {
      await LinuxCookieManager.deleteAllCookies().catchError((_) {});
      return;
    }
    if (Platform.isWindows) {
      final env = await ensureWebViewEnvironment();
      if (env == null) {
        if (isWebViewEnvironmentInitialized) {
          _webViewActivated = true;
        }
        return;
      }
      _webViewActivated = true;
      await web.CookieManager.instance(
        webViewEnvironment: env,
      ).deleteAllCookies().catchError((_) => false);
      return;
    }
    await web.CookieManager.instance(
      webViewEnvironment: webViewEnvironment,
    ).deleteAllCookies().catchError((_) => false);
  }

  static Future<void> onLogoutMain() async {
    _webCookieDirty = false;
    _needsClearBeforeSet = false;
    Get.find<AccountService>()
      ..face.value = ''
      ..isLogin.value = false;

    while (true) {
      final inFlight = _webViewReadyInFlight;
      if (inFlight == null) break;
      try {
        await inFlight;
      } catch (_) {}
    }

    await Future.wait([
      _clearWebCookies(),
      GStorage.userInfo.delete('userInfoCache'),
    ]);
  }

  static String generateBuvid() {
    final md5Str = Digest(
      List.generate(16, (_) => Utils.random.nextInt(256)),
    ).toString().toUpperCase();
    return 'XY${md5Str[2]}${md5Str[12]}${md5Str[22]}$md5Str';
  }

  // static String getUUID() {
  //   return const Uuid().v4().replaceAll('-', '');
  // }

  // static String generateBuvid() {
  //   String uuid = getUUID() + getUUID();
  //   return 'XY${uuid.substring(0, 35).toUpperCase()}';
  // }

  static String genDeviceId() {
    // https://github.com/bilive/bilive_client/blob/2873de0532c54832f5464a4c57325ad9af8b8698/bilive/lib/app_client.ts#L62
    final time = DateTime.now();

    final List<int> bytes = [
      ...Iterable.generate(16, (_) => Utils.random.nextInt(256)),
      _dec2bcd(time.year ~/ 100),
      _dec2bcd(time.year % 100),
      _dec2bcd(time.month),
      _dec2bcd(time.day),
      _dec2bcd(time.hour),
      _dec2bcd(time.minute),
      _dec2bcd(time.second),
      ...Iterable.generate(8, (_) => Utils.random.nextInt(256)),
    ];
    final check = (bytes.sum & 0xFF).toRadixString(16).padLeft(2, '0');

    return Digest(bytes).toString() + check;
  }

  static int _dec2bcd(int dec) {
    assert(0 <= dec && dec < 100);
    return ((dec ~/ 10) << 4) | (dec % 10);
  }
}
