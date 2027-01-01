import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/dial_prefix.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/radio_widget.dart';
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/login/captcha_config.dart';
import 'package:PiliPlus/models/login/model.dart';
import 'package:PiliPlus/pages/login/geetest/geetest_webview_dialog.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

class LoginPageController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final TextEditingController telTextController = TextEditingController();
  final TextEditingController usernameTextController = TextEditingController();
  final TextEditingController passwordTextController = TextEditingController();
  final TextEditingController smsCodeTextController = TextEditingController();
  final TextEditingController cookieTextController = TextEditingController();

  late final codeInfo =
      LoadingState<({String authCode, String url})>.loading().obs;

  late final TabController tabController;

  late final CaptchaDataModel captchaData = CaptchaDataModel();
  late final RxInt qrCodeLeftTime = 180.obs;
  late final RxString statusQRCode = ''.obs;

  late var selectedCountryCodeId = Login.dialPrefix.first;
  late String captchaKey = '';
  late final RxInt smsSendCooldown = 0.obs;
  late int smsSendTimestamp = 0;

  // 定时器
  Timer? qrCodeTimer;
  Timer? smsSendCooldownTimer;

  bool _isReq = false;
  bool _isVerifyingCaptcha = false;
  bool _isSubmitting = false;
  bool _isSendingSms = false;
  bool _isRefreshingQr = false;
  int _qrRequestSeq = 0;

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(length: 4, vsync: this)
      ..addListener(_handleTabChange);
  }

  @override
  void onClose() {
    _qrRequestSeq++;
    tabController
      ..removeListener(_handleTabChange)
      ..dispose();
    qrCodeTimer?.cancel();
    qrCodeTimer = null;
    smsSendCooldownTimer?.cancel();
    smsSendCooldownTimer = null;
    telTextController.dispose();
    usernameTextController.dispose();
    passwordTextController.dispose();
    smsCodeTextController.dispose();
    cookieTextController.dispose();
    super.onClose();
  }

  Future<void> refreshQRCode() async {
    if (_isRefreshingQr || isClosed) return;
    _isRefreshingQr = true;
    try {
      final seq = ++_qrRequestSeq;
      qrCodeTimer?.cancel();
      qrCodeTimer = null;
      _isReq = false;
      statusQRCode.value = '';
      codeInfo.value = LoadingState.loading();
      final res = await LoginHttp.getHDcode();
      if (isClosed || seq != _qrRequestSeq) return;
      codeInfo.value = res;
      if (res case Success(:final response)) {
        qrCodeLeftTime.value = 180;
        qrCodeTimer = Timer.periodic(const Duration(milliseconds: 1000), (t) {
          if (isClosed || seq != _qrRequestSeq) {
            t.cancel();
            return;
          }
          final left = 180 - t.tick;
          if (left <= 0) {
            t.cancel();
            statusQRCode.value = '二维码已过期，请刷新';
            qrCodeLeftTime.value = 0;
            return;
          }
          qrCodeLeftTime.value = left;
          if (_isReq || tabController.index != 2) return;

          _pollQRCode(response.authCode, seq, t);
        });
      }
    } finally {
      _isRefreshingQr = false;
    }
  }

  Future<void> _pollQRCode(String authCode, int seq, Timer timer) async {
    _isReq = true;
    try {
      final value = await LoginHttp.codePoll(authCode);
      if (isClosed || seq != _qrRequestSeq || !timer.isActive) return;
      if (value is! Map) return;
      if (value['status'] == true) {
        timer.cancel();
        statusQRCode.value = '扫码成功';
        await setAccount(
          value['data'],
          value['data']['cookie_info']['cookies'],
        );
        if (!isClosed) Get.back();
      } else if (value['code'] == 86038) {
        timer.cancel();
        qrCodeLeftTime.value = 0;
        statusQRCode.value = '二维码已过期，请刷新';
      } else if (value['msg'] case final String msg when msg.isNotEmpty) {
        statusQRCode.value = msg;
      }
    } catch (_) {
      // Silently ignore transient network/polling errors and retry on next tick.
    } finally {
      if (seq == _qrRequestSeq) {
        _isReq = false;
      }
    }
  }

  void _handleTabChange() {
    if (tabController.indexIsChanging || _isRefreshingQr) return;
    if (tabController.index == 2) {
      if (qrCodeTimer == null || !qrCodeTimer!.isActive) {
        refreshQRCode();
      }
    }
  }

  // 申请极验验证码
  Future<void> getCaptcha(
    String geeGt,
    String geeChallenge,
    VoidCallback onSuccess, {
    bool canRefreshRegistration = false,
    String? recaptchaType,
  }) async {
    if (_isVerifyingCaptcha || isClosed) return;
    _isVerifyingCaptcha = true;
    var succeeded = false;
    final bool isV4 = recaptchaType == 'geetest4';
    try {
      captchaData
        ..validate = null
        ..seccode = null
        ..geetest = null;
      LoginCaptcha session = (
        gt: geeGt,
        challenge: geeChallenge,
        token: captchaData.token,
      );
      // v4 的 gt 不被 v3 的 gettype.php 识别，会误判 error_34，
      // 因此只对 v3 做「配置失效则整套刷新」的兜底（#3484）。
      if (Platform.isIOS && canRefreshRegistration && !isV4) {
        // Only SMS verification supports a new registration from preCapture.
        final resolved = await resolveLoginCaptcha(
          session,
          isUnavailable: LoginHttp.isGeetestConfigUnavailable,
          refresh: () async {
            if (isClosed) return null;
            final res = await LoginHttp.preCapture();
            return res['status'] == true
                ? parseLoginCaptcha(res['data'])
                : null;
          },
        );
        if (isClosed) return;
        if (resolved == null) {
          SmartDialog.showToast('验证码服务暂时不可用，请稍后重试或使用扫码登录');
          return;
        }
        session = resolved;
      }

      final res = await GeetestWebviewDialog.geetest(
        session.gt,
        session.challenge,
        isV4: isV4,
      );
      if (res == null || isClosed) {
        return;
      }
      if (isV4) {
        // 极验 v4：{lot_number, captcha_output, pass_token, gen_time}
        final lotNumber = res['lot_number'];
        final captchaOutput = res['captcha_output'];
        final passToken = res['pass_token'];
        final genTime = res['gen_time'];
        if (lotNumber is! String ||
            lotNumber.isEmpty ||
            captchaOutput is! String ||
            captchaOutput.isEmpty ||
            passToken is! String ||
            passToken.isEmpty ||
            genTime is! String ||
            genTime.isEmpty) {
          SmartDialog.showToast('验证结果不完整，请重试');
          return;
        }
        captchaData
          ..validate = null
          ..seccode = null
          ..token = session.token
          ..lotNumber = lotNumber
          ..captchaOutput = captchaOutput
          ..passToken = passToken
          ..genTime = genTime
          ..geetest = GeetestData(
            challenge: session.challenge,
            gt: session.gt,
          );
      } else {
        // 极验 v3：{geetest_challenge, geetest_validate, geetest_seccode}
        final v3Challenge = res['geetest_challenge'];
        final v3Validate = res['geetest_validate'];
        final v3Seccode = res['geetest_seccode'];
        if (v3Validate is! String ||
            v3Validate.isEmpty ||
            v3Seccode is! String ||
            v3Seccode.isEmpty) {
          SmartDialog.showToast('验证结果不完整，请重试');
          return;
        }
        captchaData
          ..lotNumber = null
          ..captchaOutput = null
          ..passToken = null
          ..genTime = null
          ..token = session.token
          ..validate = v3Validate
          ..seccode = v3Seccode
          ..geetest = GeetestData(
            challenge: v3Challenge is String && v3Challenge.isNotEmpty
                ? v3Challenge
                : session.challenge,
            gt: session.gt,
          );
      }
      succeeded = true;
      SmartDialog.showToast('验证成功');
    } catch (e) {
      if (!isClosed) {
        SmartDialog.showToast('加载验证码失败，请稍后重试或使用扫码登录');
      }
    } finally {
      _isVerifyingCaptcha = false;
    }
    if (succeeded && !isClosed) onSuccess();
  }

  static final _controlCharRegExp = RegExp(r'[\x00-\x1F\x7F]');

  static Map<String, String> _parseCookieMap(String rawCookie) {
    final sanitized = rawCookie.replaceAll(_controlCharRegExp, '');
    final cookieMap = <String, String>{};
    for (final raw in sanitized.split(';')) {
      final item = raw.trim();
      if (item.isEmpty) continue;
      final eqIndex = item.indexOf('=');
      if (eqIndex <= 0) continue;
      final key = item.substring(0, eqIndex).trim();
      if (key.isEmpty || key.contains(' ')) continue;
      final value = item.substring(eqIndex + 1).trim();
      cookieMap[key] = value;
    }
    return cookieMap;
  }

  static String validateCookie(String cookie) {
    final cookieMap = _parseCookieMap(cookie);
    return cookieMap.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  // cookie登录
  Future<void> loginByCookie() async {
    if (_isSubmitting || isClosed) return;
    if (cookieTextController.text.isEmpty) {
      SmartDialog.showToast('cookie不能为空');
      return;
    }
    final cookieMap = _parseCookieMap(cookieTextController.text);
    if (cookieMap.isEmpty) {
      SmartDialog.showToast('cookie格式无效');
      return;
    }
    _isSubmitting = true;
    try {
      final validCookies = <String, String>{};
      for (final entry in cookieMap.entries) {
        final key = entry.key;
        var value = entry.value;
        if (value.contains(',')) {
          value = value.replaceAll(',', '%2C');
        }
        try {
          Cookie(key, value);
          validCookies[key] = value;
        } catch (e) {
          if (key == 'SESSDATA' ||
              key == 'DedeUserID' ||
              key == 'bili_jct') {
            SmartDialog.showToast('登录失败: $e');
            return;
          }
        }
      }
      if (validCookies.isEmpty) {
        SmartDialog.showToast('cookie格式无效');
        return;
      }
      final cookieHeader = validCookies.entries
          .map((e) => '${e.key}=${e.value}')
          .join('; ');
      final result = await Request().get(
        "/x/member/web/account",
        options: Options(
          headers: {
            "cookie": cookieHeader,
          },
          extra: {'account': AnonymousAccount()},
        ),
      );
      if (isClosed) return;
      if (result.data is Map && result.data['code'] == 0) {
        try {
          final existingMid = int.tryParse(validCookies['DedeUserID'] ?? '');
          if (existingMid == null || existingMid <= 0) {
            final respData = result.data['data'];
            final respMid = respData is Map ? respData['mid']?.toString() : null;
            if (respMid != null && respMid.isNotEmpty) {
              Cookie('DedeUserID', respMid);
              validCookies['DedeUserID'] = respMid;
            }
          }
          final mid = int.tryParse(validCookies['DedeUserID'] ?? '');
          if (mid == null || mid <= 0) {
            SmartDialog.showToast('登录失败: 无法获取有效的账号 mid');
            return;
          }
          await _persistAndBindAccount(
            LoginAccount(
              cookieJar: BiliCookieJar.fromJson(validCookies),
            ),
          );
          if (isClosed) return;
          if (!Accounts.main.isLogin) {
            final ctx = Get.context;
            if (ctx != null && ctx.mounted) {
              await switchAccountDialog(ctx);
            }
          }
          if (isClosed) return;
          SmartDialog.showToast('登录成功');
          Get.back();
        } catch (e) {
          if (!isClosed) SmartDialog.showToast("登录失败: $e");
        }
      } else {
        SmartDialog.showToast("哔哩哔哩登录已失效，请重新登录");
      }
    } catch (e) {
      if (!isClosed) {
        SmartDialog.showToast("获取哔哩哔哩用户信息失败，可前往账号管理重试");
      }
    } finally {
      _isSubmitting = false;
    }
  }

  /// 风控 WebView 验证完成后，用 passport 域拿到的 cookie 直接建立账号。
  Future<void> _saveCookieAccount(Map<String, String> cookies) async {
    try {
      SmartDialog.showToast('正在保存身份信息');
      await _persistAndBindAccount(
        LoginAccount(
          cookieJar: BiliCookieJar.fromJson(cookies),
        ),
      );
      if (isClosed) return;
      if (!Accounts.main.isLogin) {
        final ctx = Get.context;
        if (ctx != null && ctx.mounted) {
          await switchAccountDialog(ctx);
        }
      }
      if (isClosed) return;
      SmartDialog.showToast('登录成功');
      Get.back();
    } catch (e) {
      if (!isClosed) SmartDialog.showToast('登录失败: $e');
    }
  }

  // app端密码登录
  Future<void> loginByPassword() async {
    if (_isSubmitting || isClosed) return;
    String username = usernameTextController.text;
    String password = passwordTextController.text;
    if (username.isEmpty || password.isEmpty) {
      SmartDialog.showToast('用户名或密码不能为空');
      return;
    }
    _isSubmitting = true;
    try {
      // if ((passwordFormKey.currentState as FormState).validate()) {
      final webKeyRes = await LoginHttp.getWebKey();
      if (isClosed) return;
      if (!webKeyRes['status']) {
        SmartDialog.showToast(webKeyRes['msg']);
        return;
      }
      String salt = webKeyRes['data']['hash'];
      String key = webKeyRes['data']['key'];
      final res = await LoginHttp.loginByPwd(
        username: username,
        password: password,
        key: key,
        salt: salt,
        geeValidate: captchaData.validate,
        geeSeccode: captchaData.seccode,
        geeChallenge: captchaData.geetest?.challenge,
        recaptchaToken: captchaData.token,
        lotNumber: captchaData.lotNumber,
        captchaOutput: captchaData.captchaOutput,
        passToken: captchaData.passToken,
        genTime: captchaData.genTime,
      );
      if (isClosed) return;
      if (res['status']) {
        final data = res['data'];
        if (data is! Map) {
          SmartDialog.showToast('登录异常，接口未返回数据：${res["msg"]}');
          return;
        }
        // 服务端风控二次验证（B 站 2026-11 起）：status=1 + scene=secLogin。
        // 与 status=2 不同：这里走 /x/safecenter/sec/verify 验证短信，再用
        // /x/passport-login/web/exchange_cookie 换登录 cookie（无需 request_id/source）。
        if (data['status'] == 1) {
          final String? riskUrl = data['url'] is String
              ? (data['url'] as String)
              : null;
          if (riskUrl == null || riskUrl.isEmpty) {
            SmartDialog.showToast('风控验证地址为空，请尝试扫码或 Cookie 登录');
            return;
          }
          final Uri? riskUri = Uri.tryParse(riskUrl);
          if (riskUri == null) {
            SmartDialog.showToast('风控验证地址无效，请尝试扫码或 Cookie 登录');
            return;
          }
          final String? tmpToken = riskUri.queryParameters['tmp_token'];
          final String scene = riskUri.queryParameters['scene'] ?? 'secLogin';
          final String source = riskUri.queryParameters['source'] ?? 'main_web';
          final String goUrl = riskUri.queryParameters['gourl'] ?? '';
          if (tmpToken == null || tmpToken.isEmpty) {
            SmartDialog.showToast('风控验证参数缺失，请尝试扫码或 Cookie 登录');
            return;
          }
          final safeCenterRes = await LoginHttp.safeCenterGetInfo(
            tmpCode: tmpToken,
          );
          if (isClosed) return;
          if (!safeCenterRes['status']) {
            SmartDialog.showToast(
              "获取安全验证信息失败，请尝试其它登录方式\n"
              "(${safeCenterRes['code']}) ${safeCenterRes['msg']}",
            );
            return;
          }
          final dynamic accountInfo = safeCenterRes['data']?['account_info'];
          if (accountInfo is! Map || accountInfo['tel_verify'] != true) {
            SmartDialog.showToast('当前账号未支持手机号验证，请尝试其它登录方式');
            return;
          }
          final String hindTel = "${accountInfo['hide_tel'] ?? '未能获取手机号'}";
          final dialogContext = Get.context;
          if (dialogContext == null || !dialogContext.mounted) return;

          final TextEditingController textFieldController =
              TextEditingController();
          String captchaKey = '';
          bool isSending = false;
          bool isVerifying = false;
          showDialog(
            context: dialogContext,
            builder: (context) => StatefulBuilder(
              onDispose: textFieldController.dispose,
              builder: (context, _) => AlertDialog(
                titlePadding: const EdgeInsets.only(
                  left: 16,
                  top: 18,
                  right: 16,
                  bottom: 12,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                actionsPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                title: const Text("本次登录需要验证您的手机号", textAlign: TextAlign.center),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(hindTel, style: const TextStyle(fontSize: 18)),
                    TextField(
                      style: const TextStyle(fontSize: 15),
                      controller: textFieldController,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        hintText: "请输入短信验证码",
                        hintStyle: const TextStyle(fontSize: 15),
                        suffixIcon: iconButton(
                          icon: const Icon(Icons.clear),
                          size: 40,
                          tooltip: '清空',
                          onPressed: textFieldController.clear,
                        ),
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                      ),
                    ),
                  ],
                ),
                actions: <Widget>[
                  TextButton(
                    child: const Text("发送验证码"),
                    onPressed: () async {
                      if (isSending || isClosed) return;
                      isSending = true;
                      var callbackStarted = false;
                      try {
                        // 设备/账号被信任时，风控短信可能不需要极验：先直接发一次
                        final directRes = await LoginHttp.safeCenterSmsCode(
                          smsType: scene,
                          tmpCode: tmpToken,
                          refererUrl: riskUrl,
                        );
                        if (isClosed) return;
                        if (directRes['status'] == true) {
                          final directData = directRes['data'];
                          final key = directData is Map
                              ? directData['captcha_key']?.toString()
                              : null;
                          if (key == null || key.isEmpty) {
                            SmartDialog.showToast('发送短信验证码异常，请重试');
                            return;
                          }
                          SmartDialog.showToast("短信验证码已发送，请查收");
                          captchaKey = key;
                          return;
                        }
                        final preCaptureRes = await LoginHttp.preCapture();
                        if (isClosed) return;
                        final preData = preCaptureRes['data'];
                        if (preCaptureRes['status'] != true || preData is! Map) {
                          SmartDialog.showToast(
                            "获取验证码失败，请尝试其它登录方式\n"
                            "(${preCaptureRes['code']}) ${preCaptureRes['msg']}",
                          );
                          return;
                        }
                        final String? geeGt = preData['gee_gt']?.toString();
                        final String? geeChallenge =
                            preData['gee_challenge']?.toString();
                        final String? recaptchaType =
                            preData['recaptcha_type']?.toString();
                        captchaData.token =
                            preData['recaptcha_token']?.toString();
                        if (!isGeeArgumentValid(geeGt, geeChallenge) ||
                            geeGt == null ||
                            geeChallenge == null) {
                          SmartDialog.showToast("获取极验参数为空，请尝试其它登录方式");
                          return;
                        }
                        await getCaptcha(
                          geeGt,
                          geeChallenge,
                          () async {
                            callbackStarted = true;
                            try {
                              final sendRes = await LoginHttp.safeCenterSmsCode(
                                smsType: scene,
                                tmpCode: tmpToken,
                                geeChallenge: captchaData.geetest?.challenge,
                                geeSeccode: captchaData.seccode,
                                geeValidate: captchaData.validate,
                                recaptchaToken: captchaData.token,
                                lotNumber: captchaData.lotNumber,
                                captchaOutput: captchaData.captchaOutput,
                                passToken: captchaData.passToken,
                                genTime: captchaData.genTime,
                                refererUrl: riskUrl,
                              );
                              if (isClosed) return;
                              if (sendRes['status'] != true) {
                                SmartDialog.showToast(
                                  "发送短信验证码失败，请尝试其它登录方式\n"
                                  "(${sendRes['code']}) ${sendRes['msg']}",
                                );
                                return;
                              }
                              final sendData = sendRes['data'];
                              final key = sendData is Map
                                  ? sendData['captcha_key']?.toString()
                                  : null;
                              if (key == null || key.isEmpty) {
                                SmartDialog.showToast('发送短信验证码异常，请重试');
                                return;
                              }
                              SmartDialog.showToast("短信验证码已发送，请查收");
                              captchaKey = key;
                            } finally {
                              isSending = false;
                            }
                          },
                          canRefreshRegistration: true,
                          recaptchaType: recaptchaType,
                        );
                      } finally {
                        if (!callbackStarted) {
                          isSending = false;
                        }
                      }
                    },
                  ),
                  TextButton(
                    onPressed: () {
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: Text(
                      "取消",
                      style: TextStyle(
                        color: ThemeUtils.theme.colorScheme.outline,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (isVerifying || isClosed) return;
                      final String code = textFieldController.text;
                      if (code.isEmpty) {
                        SmartDialog.showToast("请输入短信验证码");
                        return;
                      }
                      isVerifying = true;
                      try {
                        final verifyRes = await LoginHttp.safeCenterSecVerify(
                          verifyType: 'sms',
                          tmpCode: tmpToken,
                          captchaKey: captchaKey,
                          code: code,
                        );
                        if (isClosed) return;
                        if (!verifyRes['status']) {
                          SmartDialog.showToast(
                            "验证短信验证码失败，请尝试其它登录方式\n"
                            "(${verifyRes['code']}) ${verifyRes['msg']}",
                          );
                          return;
                        }
                        final verifyData = verifyRes['data'];
                        final dynamic verifyCode =
                            verifyData is Map ? verifyData['code'] : null;
                        if (verifyCode == null) {
                          SmartDialog.showToast('验证未返回登录凭证，请尝试其它登录方式');
                          return;
                        }
                        SmartDialog.showToast("验证成功，正在登录");
                        final cookieRes = await LoginHttp.webExchangeCookie(
                          source: source,
                          code: '$verifyCode',
                          goUrl: goUrl,
                        );
                        if (isClosed) return;
                        final rawCookies = cookieRes['cookies'];
                        if (cookieRes['status'] != true || rawCookies is! Map) {
                          SmartDialog.showToast(
                            "换取登录凭证失败，请尝试扫码或 Cookie 登录\n"
                            "${cookieRes['msg'] ?? ''}",
                          );
                          return;
                        }
                        if (context.mounted) Navigator.of(context).pop();
                        await _saveCookieAccount(
                          rawCookies.map(
                            (k, v) => MapEntry(k.toString(), v.toString()),
                          ),
                        );
                      } finally {
                        isVerifying = false;
                      }
                    },
                    child: const Text("确认"),
                  ),
                ],
              ),
            ),
          );
          return;
        }
        if (data['status'] == 2) {
          if (data['message'] case final String msg when msg.isNotEmpty) {
            SmartDialog.showToast(msg);
          }
          // return;
          //{"code":0,"message":"0","ttl":1,"data":{"status":2,"message":"本次登录环境存在风险, 需使用手机号进行验证或绑定","url":"https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=9e785433940891dfa78f033fb7928181&request_id=e5a6d6480df04097870be56c6e60f7ef&source=risk","token_info":null,"cookie_info":null,"sso":null,"is_new":false,"is_tourist":false}}
          final String? url = data['url'] is String
              ? (data['url'] as String)
              : null;
          if (url == null || url.isEmpty) {
            SmartDialog.showToast('风控验证地址为空，请尝试其它登录方式');
            return;
          }
          final Uri? currentUri = Uri.tryParse(url);
          if (currentUri == null) {
            SmartDialog.showToast('风控验证地址无效，请尝试其它登录方式');
            return;
          }
          final String? tmpToken = currentUri.queryParameters['tmp_token'];
          final String? requestId = currentUri.queryParameters['request_id'];
          final String? source = currentUri.queryParameters['source'];
          if (tmpToken == null ||
              tmpToken.isEmpty ||
              requestId == null ||
              requestId.isEmpty ||
              source == null ||
              source.isEmpty) {
            SmartDialog.showToast('风控验证参数缺失，请尝试其它登录方式');
            return;
          }
          final safeCenterRes = await LoginHttp.safeCenterGetInfo(
            tmpCode: tmpToken,
          );
          if (isClosed) return;
          //{"code":0,"message":"0","ttl":1,"data":{"account_info":{"hide_tel":"111*****111","hide_mail":"aaa*****aaaa.aaa","bind_mail":true,"bind_tel":true,"tel_verify":true,"mail_verify":true,"unneeded_check":false,"bind_safe_question":false,"mid":1111111},"member_info":{"nickname":"xxxxxxx","face":"https://i0.hdslb.com/bfs/face/xxxxxxx.jpg","realname_status":false},"sns_info":{"bind_google":false,"bind_fb":false,"bind_apple":false,"bind_qq":true,"bind_weibo":true,"bind_wechat":false},"account_safe":{"score":80}}}
          if (!safeCenterRes['status']) {
            SmartDialog.showToast(
              "获取安全验证信息失败，请尝试其它登录方式\n"
              "(${safeCenterRes['code']}) ${safeCenterRes['msg']}",
            );
            return;
          }
          final dynamic rawAccountInfo = safeCenterRes['data']?['account_info'];
          if (rawAccountInfo is! Map || rawAccountInfo['tel_verify'] != true) {
            SmartDialog.showToast("当前账号未支持手机号验证，请尝试其它登录方式");
            return;
          }
          final Map<String, String?> accountInfo = {
            "hindTel": rawAccountInfo["hide_tel"]?.toString(),
            "hindMail": rawAccountInfo["hide_mail"]?.toString(),
          };
          final dialogContext = Get.context;
          if (dialogContext == null || !dialogContext.mounted) return;

          final TextEditingController textFieldController =
              TextEditingController();
          String captchaKey = '';
          bool isSending = false;
          bool isVerifying = false;
          showDialog(
            context: dialogContext,
            builder: (context) => StatefulBuilder(
              onDispose: textFieldController.dispose,
              builder: (context, _) => AlertDialog(
                titlePadding: const .only(
                  left: 16,
                  top: 18,
                  right: 16,
                  bottom: 12,
                ),
                contentPadding: const .symmetric(horizontal: 16),
                actionsPadding: const .symmetric(horizontal: 16, vertical: 12),
                title: const Text("本次登录需要验证您的手机号", textAlign: .center),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      accountInfo['hindTel'] ?? '未能获取手机号',
                      style: const TextStyle(fontSize: 18),
                    ),
                    // 带有清空按钮的输入框
                    TextField(
                      style: const TextStyle(fontSize: 15),
                      controller: textFieldController,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        hintText: "请输入短信验证码",
                        hintStyle: const TextStyle(fontSize: 15),
                        suffixIcon: iconButton(
                          icon: const Icon(Icons.clear),
                          size: 40,
                          tooltip: '清空',
                          onPressed: textFieldController.clear,
                        ),
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                      ),
                    ),
                  ],
                ),
                actions: <Widget>[
                  TextButton(
                    child: const Text("发送验证码"),
                    onPressed: () async {
                      if (isSending || isClosed) return;
                      isSending = true;
                      var callbackStarted = false;
                      try {
                        final preCaptureRes = await LoginHttp.preCapture();
                        if (isClosed) return;
                        final preData = preCaptureRes['data'];
                        if (preCaptureRes['status'] != true || preData is! Map) {
                          SmartDialog.showToast(
                            "获取验证码失败，请尝试其它登录方式\n"
                            "(${preCaptureRes['code']}) ${preCaptureRes['msg']} ${preCaptureRes['data']}",
                          );
                          return;
                        }
                        final String? geeGt = preData['gee_gt']?.toString();
                        final String? geeChallenge =
                            preData['gee_challenge']?.toString();
                        final String? recaptchaType =
                            preData['recaptcha_type']?.toString();
                        captchaData.token =
                            preData['recaptcha_token']?.toString();
                        if (!isGeeArgumentValid(geeGt, geeChallenge) ||
                            geeGt == null ||
                            geeChallenge == null) {
                          SmartDialog.showToast(
                            "获取极验参数为空，请尝试其它登录方式\n"
                            "(${preCaptureRes['code']}) ${preCaptureRes['msg']} ${preCaptureRes['data']}",
                          );
                          return;
                        }

                        await getCaptcha(
                          geeGt,
                          geeChallenge,
                          () async {
                            callbackStarted = true;
                            try {
                              final safeCenterSendSmsCodeRes =
                                  await LoginHttp.safeCenterSmsCode(
                                    tmpCode: tmpToken,
                                    geeChallenge:
                                        captchaData.geetest?.challenge,
                                    geeSeccode: captchaData.seccode,
                                    geeValidate: captchaData.validate,
                                    recaptchaToken: captchaData.token,
                                    lotNumber: captchaData.lotNumber,
                                    captchaOutput: captchaData.captchaOutput,
                                    passToken: captchaData.passToken,
                                    genTime: captchaData.genTime,
                                    refererUrl: url,
                                  );
                              if (isClosed) return;
                              if (safeCenterSendSmsCodeRes['status'] != true) {
                                SmartDialog.showToast(
                                  "发送短信验证码失败，请尝试其它登录方式\n"
                                  "(${safeCenterSendSmsCodeRes['code']}) ${safeCenterSendSmsCodeRes['msg']}",
                                );
                                return;
                              }
                              final sendData = safeCenterSendSmsCodeRes['data'];
                              final key = sendData is Map
                                  ? sendData['captcha_key']?.toString()
                                  : null;
                              if (key == null || key.isEmpty) {
                                SmartDialog.showToast('发送短信验证码异常，请重试');
                                return;
                              }
                              SmartDialog.showToast("短信验证码已发送，请查收");
                              captchaKey = key;
                            } finally {
                              isSending = false;
                            }
                          },
                          canRefreshRegistration: true,
                          recaptchaType: recaptchaType,
                        );
                      } finally {
                        if (!callbackStarted) {
                          isSending = false;
                        }
                      }
                    },
                  ),
                  TextButton(
                    onPressed: () {
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: Text(
                      "取消",
                      style: TextStyle(
                        color: ThemeUtils.theme.colorScheme.outline,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (isVerifying || isClosed) return;
                      String? code = textFieldController.text;
                      if (code.isEmpty) {
                        SmartDialog.showToast("请输入短信验证码");
                        return;
                      }
                      isVerifying = true;
                      try {
                        final safeCenterSmsVerifyRes =
                            await LoginHttp.safeCenterSmsVerify(
                              code: code,
                              tmpCode: tmpToken,
                              requestId: requestId,
                              source: source,
                              captchaKey: captchaKey,
                              refererUrl: url,
                            );
                        if (isClosed) return;
                        if (!safeCenterSmsVerifyRes['status']) {
                          SmartDialog.showToast(
                            "验证短信验证码失败，请尝试其它登录方式\n"
                            "(${safeCenterSmsVerifyRes['code']}) ${safeCenterSmsVerifyRes['msg']}",
                          );
                          return;
                        }
                        final verifyData = safeCenterSmsVerifyRes['data'];
                        final verifyCode = verifyData is Map
                            ? verifyData['code']?.toString()
                            : null;
                        if (verifyCode == null || verifyCode.isEmpty) {
                          SmartDialog.showToast('验证未返回登录凭证，请尝试其它登录方式');
                          return;
                        }
                        SmartDialog.showToast("验证成功，正在登录");
                        final oauth2AccessTokenRes =
                            await LoginHttp.oauth2AccessToken(
                              code: verifyCode,
                            );
                        if (isClosed) return;
                        if (oauth2AccessTokenRes['status'] != true) {
                          SmartDialog.showToast(
                            "登录失败，请尝试其它登录方式\n"
                            "(${oauth2AccessTokenRes['code']}) ${oauth2AccessTokenRes['msg']}",
                          );
                          return;
                        }
                        final tokenData = oauth2AccessTokenRes['data'];
                        if (tokenData is! Map ||
                            tokenData['token_info'] is! Map ||
                            tokenData['cookie_info'] is! Map ||
                            tokenData['cookie_info']['cookies'] is! List) {
                          SmartDialog.showToast(
                            '登录异常，接口未返回身份信息，可能是因为账号风控，请尝试其它登录方式。\n${oauth2AccessTokenRes["msg"]}，\n $tokenData',
                          );
                          return;
                        }
                        if (context.mounted) Navigator.of(context).pop();
                        SmartDialog.showToast('正在保存身份信息');
                        TextInput.finishAutofillContext();
                        await setAccount(
                          tokenData['token_info'],
                          tokenData['cookie_info']['cookies'],
                        );
                        if (!isClosed) Get.back();
                      } finally {
                        isVerifying = false;
                      }
                    },
                    child: const Text("确认"),
                  ),
                ],
              ),
            ),
          );

          return;
        }
        if (data['token_info'] == null || data['cookie_info'] == null) {
          SmartDialog.showToast(
            '登录异常，接口未返回身份信息，可能是因为账号风控，请尝试其它登录方式。\n'
            '${res["msg"]}，\n $data',
          );
          return;
        }
        SmartDialog.showToast('正在保存身份信息');
        TextInput.finishAutofillContext();
        await setAccount(data['token_info'], data['cookie_info']['cookies']);
        if (!isClosed) Get.back();
      } else {
        // handle login result
        switch (res['code']) {
          case 0:
            // login success
            break;
          case -105:
            final dynamic rawUrl =
                res['data'] is Map ? res['data']['url'] : null;
            final String? captureUrl = rawUrl is String ? rawUrl : null;
            String? geeGt;
            String? geeChallenge;
            String? recaptchaType;
            if (captureUrl != null && captureUrl.isNotEmpty) {
              final Uri? captureUri = Uri.tryParse(captureUrl);
              if (captureUri != null) {
                captchaData.token = captureUri.queryParameters['recaptcha_token'];
                geeGt = captureUri.queryParameters['gee_gt'];
                geeChallenge = captureUri.queryParameters['gee_challenge'];
                recaptchaType = captureUri.queryParameters['recaptcha_type'];
              }
            }

            if (!isGeeArgumentValid(geeGt, geeChallenge)) {
              if (kDebugMode) {
                debugPrint(
                  '验证信息错误：${res["msg"]}\n返回内容：${res["data"]}，尝试另一个验证码接口',
                );
              }
              final preCaptureRes = await LoginHttp.preCapture();
              if (isClosed) return;
              if (preCaptureRes['status'] != true ||
                  preCaptureRes['data'] is! Map) {
                SmartDialog.showToast(
                  "获取验证码失败，请尝试其它登录方式\n"
                  "(${preCaptureRes['code']}) ${preCaptureRes['msg']} ${preCaptureRes['data']}",
                );
                return;
              }
              final preData = preCaptureRes['data'] as Map;
              geeGt = preData['gee_gt']?.toString();
              geeChallenge = preData['gee_challenge']?.toString();
              recaptchaType = preData['recaptcha_type']?.toString();
              captchaData.token = preData['recaptcha_token']?.toString();
            }

            if (!isGeeArgumentValid(geeGt, geeChallenge) ||
                geeGt == null ||
                geeChallenge == null) {
              SmartDialog.showToast("获取验证码失败，请尝试其它登录方式");
              return;
            }

            getCaptcha(
              geeGt,
              geeChallenge,
              loginByPassword,
              recaptchaType: recaptchaType,
            );
            break;
          default:
            SmartDialog.showToast(res['msg']);
            // login failed
            break;
        }
      }
      // }
    } finally {
      _isSubmitting = false;
    }
  }

  // 短信验证码登录
  Future<void> loginBySmsCode() async {
    if (_isSubmitting || isClosed) return;
    if (telTextController.text.isEmpty) {
      SmartDialog.showToast('手机号不能为空');
      return;
    }
    if (captchaKey.isEmpty) {
      SmartDialog.showToast('请先点击获取验证码');
      return;
    }
    if (smsCodeTextController.text.isEmpty) {
      SmartDialog.showToast('验证码不能为空');
      return;
    }
    if (DateTime.now().millisecondsSinceEpoch - smsSendTimestamp >
        1000 * 60 * 5) {
      SmartDialog.showToast('验证码已过期，请重新获取');
      return;
    }
    _isSubmitting = true;
    try {
      final webKeyRes = await LoginHttp.getWebKey();
      if (isClosed) return;
      if (!webKeyRes['status']) {
        SmartDialog.showToast(webKeyRes['msg']);
        return;
      }
      String key = webKeyRes['data']['key'];
      final res = await LoginHttp.loginBySms(
        tel: telTextController.text,
        code: smsCodeTextController.text,
        captchaKey: captchaKey,
        cid: selectedCountryCodeId.countryId,
        key: key,
      );
      if (isClosed) return;
      if (res['status']) {
        final data = res['data'];
        if (data is! Map ||
            data['token_info'] is! Map ||
            data['cookie_info'] is! Map ||
            data['cookie_info']['cookies'] is! List) {
          SmartDialog.showToast(
            '登录异常，接口未返回身份信息，可能是因为账号风控，请尝试其它登录方式。\n'
            '${res["msg"]}，\n $data',
          );
          return;
        }
        SmartDialog.showToast('正在保存身份信息');
        await setAccount(data['token_info'], data['cookie_info']['cookies']);
        if (!isClosed) Get.back();
      } else {
        SmartDialog.showToast(res['msg']);
      }
    } finally {
      _isSubmitting = false;
    }
  }

  // app端验证码
  Future<void> sendSmsCode() async {
    if (_isSendingSms || isClosed) return;
    if (telTextController.text.isEmpty) {
      SmartDialog.showToast('手机号不能为空');
      return;
    }
    _isSendingSms = true;
    try {
      final res = await LoginHttp.sendSmsCode(
        tel: telTextController.text,
        cid: selectedCountryCodeId.countryId,
        // deviceTouristId: guestId,
        geeValidate: captchaData.validate,
        geeSeccode: captchaData.seccode,
        geeChallenge: captchaData.geetest?.challenge,
        recaptchaToken: captchaData.token,
        lotNumber: captchaData.lotNumber,
        captchaOutput: captchaData.captchaOutput,
        passToken: captchaData.passToken,
        genTime: captchaData.genTime,
      );
      if (isClosed) return;
      if (res['status'] == true) {
        final resData = res['data'];
        final key = resData is Map ? resData['captcha_key']?.toString() : null;
        if (key == null || key.isEmpty) {
          SmartDialog.showToast('发送短信验证码异常，请重试');
          return;
        }
        SmartDialog.showToast('发送成功');
        smsSendTimestamp = DateTime.now().millisecondsSinceEpoch;
        smsSendCooldown.value = 60;
        captchaKey = key;
        smsSendCooldownTimer?.cancel();
        smsSendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (
          timer,
        ) {
          if (isClosed) {
            timer.cancel();
            return;
          }
          smsSendCooldown.value = 60 - timer.tick;
          if (smsSendCooldown <= 0) {
            smsSendCooldownTimer?.cancel();
            smsSendCooldownTimer = null;
            smsSendCooldown.value = 0;
          }
        });
      } else {
        // handle login result
        switch (res['code']) {
          case 0:
          case -105:
            String? captureUrl = res['data']?['recaptcha_url'];
            String? geeGt;
            String? geeChallenge;
            String? recaptchaType;
            if (captureUrl != null && captureUrl.isNotEmpty) {
              final Uri? captureUri = Uri.tryParse(captureUrl);
              if (captureUri == null) {
                SmartDialog.showToast('验证地址解析失败，正在尝试备用接口');
              } else {
                captchaData.token = captureUri.queryParameters['recaptcha_token'];
                geeGt = captureUri.queryParameters['gee_gt'];
                geeChallenge = captureUri.queryParameters['gee_challenge'];
                recaptchaType = captureUri.queryParameters['recaptcha_type'];
              }
            }

            if (!isGeeArgumentValid(geeGt, geeChallenge)) {
              if (kDebugMode) {
                debugPrint(
                  '验证信息错误：${res["msg"]}\n返回内容：${res["data"]}，尝试另一个验证码接口',
                );
              }
              final preCaptureRes = await LoginHttp.preCapture();
              if (isClosed) return;
              final preData = preCaptureRes['data'];
              if (preCaptureRes['status'] != true || preData is! Map) {
                SmartDialog.showToast(
                  "获取验证码失败，请尝试其它登录方式\n"
                  "(${preCaptureRes['code']}) ${preCaptureRes['msg']} ${preCaptureRes['data']}",
                );
                return;
              }
              geeGt = preData['gee_gt']?.toString();
              geeChallenge = preData['gee_challenge']?.toString();
              recaptchaType = preData['recaptcha_type']?.toString();
              captchaData.token = preData['recaptcha_token']?.toString();
            }

            if (!isGeeArgumentValid(geeGt, geeChallenge) ||
                geeGt == null ||
                geeChallenge == null) {
              SmartDialog.showToast("获取验证码失败，请尝试其它登录方式\n");
              return;
            }

            getCaptcha(
              geeGt,
              geeChallenge,
              sendSmsCode,
              canRefreshRegistration: true,
              recaptchaType: recaptchaType,
            );
            break;
          default:
            SmartDialog.showToast(res['msg']);
            break;
        }
      }
    } finally {
      _isSendingSms = false;
    }
  }

  bool isGeeArgumentValid(String? geeGt, String? geeChallenge) {
    return geeGt?.isNotEmpty == true &&
        geeChallenge?.isNotEmpty == true &&
        captchaData.token?.isNotEmpty == true;
  }

  Future<void> _persistAndBindAccount(LoginAccount account) async {
    if (account.mid != 0) {
      for (int i = 0; i < AccountType.values.length; i++) {
        if (Accounts.accountMode[i].mid == account.mid) {
          account.type.add(AccountType.values[i]);
          Accounts.accountMode[i] = account;
        }
      }
    }
    await account.onChange();
    if (identical(Accounts.main, account)) {
      await LoginUtils.onLoginMain();
    }
  }

  Future<void> setAccount(Map tokenInfo, List cookieInfo) async {
    final account = LoginAccount(
      cookieJar: BiliCookieJar.fromList(cookieInfo),
      accessKey: tokenInfo['access_token'],
      refresh: tokenInfo['refresh_token'],
    );
    await Future.wait([
      _persistAndBindAccount(account),
      AnonymousAccount().delete(),
    ]);
    if (Accounts.main.isLogin) {
      SmartDialog.showToast('登录成功');
    } else {
      SmartDialog.showToast('登录成功, 请先设置账号模式');
      if (!isClosed) {
        final ctx = Get.context;
        if (ctx != null && ctx.mounted) {
          await switchAccountDialog(ctx);
        }
      }
    }
  }

  static Future<void>? switchAccountDialog(BuildContext parentContext) {
    // if (Accounts.account.isEmpty) {
    //   SmartDialog.showToast('请先登录');
    //   return Get.toNamed('/loginPage');
    // }
    final selectAccount = List.of(Accounts.accountMode);
    final options = {
      AnonymousAccount(): '0',
      ...Accounts.account.toMap().map(
        (k, v) => MapEntry(v, k as String),
      ),
    };
    bool quickSelect = selectAccount.every((e) => e == selectAccount.first);
    return showDialog(
      context: parentContext,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: Row(
            crossAxisAlignment: .start,
            children: [
              Expanded(
                child: Text.rich(
                  style: const TextStyle(height: 1.5),
                  TextSpan(
                    children: [
                      const TextSpan(text: '账号切换'),
                      TextSpan(
                        text: '\nmid为0时使用匿名',
                        style: TextStyle(
                          fontSize: 14,
                          color: colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: .compact,
                  tapTargetSize: .shrinkWrap,
                ),
                onPressed: () {
                  quickSelect = !quickSelect;
                  (context as Element).markNeedsBuild();
                },
                child: Text(quickSelect ? '详细' : '快速'),
              ),
              IconButton(
                visualDensity: .compact,
                tooltip: '登录',
                onPressed: () async {
                  Get.back();
                  await Get.toNamed('/loginPage');
                  if (parentContext.mounted) {
                    switchAccountDialog(parentContext);
                  }
                },
                iconSize: 18,
                icon: Icon(Icons.login_outlined, color: colorScheme.secondary),
              ),
            ],
          ),
          titlePadding: const .only(left: 22, top: 16, right: 22, bottom: 3),
          contentPadding: const .symmetric(vertical: 5),
          actionsPadding: const .only(left: 16, right: 16, bottom: 10),
          content: SingleChildScrollView(
            child: AnimatedSize(
              curve: Curves.easeIn,
              alignment: .topCenter,
              duration: const Duration(milliseconds: 200),
              child: quickSelect
                  ? Builder(
                      builder: (context) => RadioGroup<Account>(
                        groupValue: selectAccount[0],
                        onChanged: (v) {
                          selectAccount.fillRange(0, selectAccount.length, v);
                          (context as Element).markNeedsBuild();
                        },
                        child: Column(
                          crossAxisAlignment: .start,
                          children: options.entries
                              .map((entry) => _buildAccount(entry, colorScheme))
                              .toList(),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: .start,
                      children: AccountType.values
                          .map(
                            (e) => Builder(
                              builder: (context) => RadioGroup<Account>(
                                groupValue: selectAccount[e.index],
                                onChanged: (v) {
                                  selectAccount[e.index] = v!;
                                  (context as Element).markNeedsBuild();
                                },
                                child: WrapRadioOptionsGroup<Account>(
                                  groupTitle: e.title,
                                  options: options,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text('取消', style: TextStyle(color: colorScheme.outline)),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                unawaited(_applyAccountModes(selectAccount, quickSelect));
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }

  static Future<void> _applyAccountModes(
    List<Account> selectAccount,
    bool quickSelect,
  ) async {
    for (final type in AccountType.values) {
      final index = type.index;
      final account = quickSelect ? selectAccount.first : selectAccount[index];
      if (account != Accounts.accountMode[index]) {
        try {
          await Accounts.set(type, account);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Accounts.set($type) failed: $e');
          }
        }
      }
    }
  }

  static Widget _buildAccount(
    MapEntry<Account, String> entry,
    ColorScheme colorScheme,
  ) {
    List<InlineSpan>? spans;
    final expiresIn = entry.key.expiresIn;
    if (expiresIn != null) {
      final remainInDays =
          (expiresIn - (DateTime.now().millisecondsSinceEpoch ~/ 1000)) ~/
          Duration.secondsPerDay;
      spans = [
        TextSpan(
          text:
              '\n${remainInDays < 0 ? '${remainInDays.abs()} 天前' : '$remainInDays 天后'}到期',
          style: TextStyle(
            height: 1.2,
            fontSize: 12,
            color: colorScheme.outline,
          ),
        ),
      ];
    }
    return RadioWidget<Account>(
      value: entry.key,
      title: Text.rich(TextSpan(text: entry.value, children: spans)),
      mainAxisSize: .max,
      padding: PlatformUtils.isDesktop
          ? const .only(left: 12)
          : const .only(left: 12, top: 2, bottom: 2),
    );
  }
}
