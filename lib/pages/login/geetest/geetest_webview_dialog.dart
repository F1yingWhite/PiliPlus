import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Platform;

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/plugin/linux_webview.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 极验验证码弹窗，同时支持 v3（fullpage）与 v4（gcaptcha4）。
///
/// 历史坑：
/// - v4 的 gt4.js 含中文，iOS WKWebView 的 loadHTMLString 会被当 UTF-16，
///   子资源继承 UTF-16 导致脚本静默不加载（WebKit bug 137756）。
///   解决：验证码脚本一律由 Dart 通过 evaluateJavascript 注入。
/// - 极验 token 与页面 origin 绑定：origin 必须是 passport.bilibili.com，
///   否则 pass_token 会被服务端判定无效（-105）。
///   loadHTMLString / initialData 的 baseUrl 不会改变 origin（实测仍是
///   about:blank），因此必须真实导航到该域名的页面。
/// - text/plain 载体上 callHandler 会静默失效、console 也可能丢，
///   因此结果不依赖任何 JS->Dart 回调，而是由 Dart 主动轮询
///   window.__piliGt（step / result / error）。
/// - 注入前必须确认 location.host 已经是 passport.bilibili.com，
///   否则注入到 about:blank 等于白做。
class GeetestWebviewDialog extends StatefulWidget {
  const GeetestWebviewDialog(
    this.gt,
    this.challenge, {
    super.key,
    this.isV4 = true,
  });

  final String gt;
  final String challenge;
  final bool isV4;

  @override
  State<GeetestWebviewDialog> createState() => _GeetestWebviewDialogState();

  static Future<Map<String, dynamic>?> geetest(
    String gt,
    String challenge, {
    bool isV4 = true,
  }) {
    final context = Get.context;
    if (context == null) return Future.value(null);
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => GeetestWebviewDialog(gt, challenge, isV4: isV4),
    );
  }
}

class _GeetestWebviewDialogState extends State<GeetestWebviewDialog> {
  static final _validParamRegex = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  static bool _isValidParam(String value) => _validParamRegex.hasMatch(value);

  static String _safeJsString(String value) =>
      jsonEncode(value).replaceAll('</', r'<\/');

  bool get _hasValidParams =>
      _isValidParam(widget.gt) && _isValidParam(widget.challenge);

  bool _done = false;
  bool _loading = true;
  bool _isProbing = false;
  bool _fallbackTriggered = false;
  String? _loadError;
  String _lastStep = '';
  String _lastHost = '';
  int _injectAttempts = 0;
  DateTime _lastInjectAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;
  Timer? _timeoutTimer;
  InAppWebViewController? _webViewController;
  late bool _webViewReady = !LoginUtils.needsLazyWebViewInit;

  @override
  void initState() {
    super.initState();
    if (!_hasValidParams) {
      _loading = false;
      _loadError = '验证码参数无效';
      return;
    }
    if (!_webViewReady) {
      unawaited(
        LoginUtils.ensureWebViewReady().whenComplete(() {
          if (mounted) {
            setState(() => _webViewReady = true);
          }
        }),
      );
    }
  }

  static const _v4JsUri = 'https://static.geetest.com/v4/gt4.js';
  static const _v3JsUri =
      'https://static.geetest.com/static/js/fullpage.0.0.0.js';
  static const _v3ConfigUri = 'https://api.geetest.com/gettype.php';

  // 真实导航载体：28 字节、text/plain、origin=passport.bilibili.com。
  static const _carrierUri = 'https://passport.bilibili.com/robots.txt';

  static const String _probeJs = '''
(function(){
  try {
    return JSON.stringify({
      host: location.host,
      href: location.href,
      ready: document.readyState,
      gt: window.__piliGt || null
    });
  } catch (e) { return 'null'; }
})();
''';

  // ---------- 注入脚本（iOS：真实载体 origin 就绪后 evaluateJavascript 执行） ----------

  String _injectV4() =>
      '''
(function(){
  if (window.__piliGt) { return; }
  var S = window.__piliGt = { step: 'inject-start', t: Date.now(), result: null, error: null };
  function setStep(s){ S.step = s; S.t = Date.now(); }
  function fail(m){ S.error = String(m); setStep('fail'); }
  window.onerror = function(m, src, line, col){ fail('jserror ' + m + ' @' + line + ':' + col); return false; };
  window.onunhandledrejection = function(e){ fail('reject ' + (e && e.reason)); };
  if (location.host !== 'passport.bilibili.com') { fail('wrong-origin ' + location.host); return; }
  setStep('inject-start ' + location.host + ' ' + document.characterSet);
  try {
    document.documentElement.innerHTML = '<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no"><style>html,body{margin:0;padding:0;background:#fff}#cap{width:100%;min-height:340px;display:flex;align-items:center;justify-content:center}#E{color:#e63946;font-size:14px;padding:12px;text-align:center}</style></head><body><div id="cap"></div><div id="E"></div></body>';
    setStep('dom-rebuilt ' + document.characterSet);
  } catch(e){ fail('dom-rebuild ' + e); }
  var s = document.createElement('script');
  s.charset = 'UTF-8';
  s.src = '$_v4JsUri';
  s.onload = function(){
    setStep('script-onload typeof=' + (typeof initGeetest4));
    if (typeof initGeetest4 !== 'function') { fail('initGeetest4 missing'); return; }
    try {
      initGeetest4({captchaId:${_safeJsString(widget.gt)}, product:'bind', protocol:'https://', language:'zho', hideBar:[]}, function(c){
        setStep('init-callback');
        try { c.appendTo('#cap'); } catch(e){ fail('append ' + e); return; }
        setStep('appended');
        c.onSuccess(function(){
          try { S.result = c.getValidate(); setStep('success'); } catch(e){ fail('getValidate ' + e); }
        });
        c.onError(function(e){ fail('gt-error ' + JSON.stringify(e || {})); });
        c.onClose(function(){ S.closed = true; setStep('closed'); });
        c.onReady(function(){ setStep('ready'); });
        try { c.showCaptcha(); } catch(e){ fail('showCaptcha ' + e); }
        setStep('showCaptcha-called');
      });
    } catch(e){ fail('init-throw ' + e); }
  };
  s.onerror = function(){ fail('script-onerror'); };
  document.head.appendChild(s);
  setStep('script-appended');
})();
''';

  String _injectV3() =>
      '''
(function(){
  if (window.__piliGt) { return; }
  var S = window.__piliGt = { step: 'inject-start', t: Date.now(), result: null, error: null };
  function setStep(s){ S.step = s; S.t = Date.now(); }
  function fail(m){ S.error = String(m); setStep('fail'); }
  window.onerror = function(m, src, line, col){ fail('jserror ' + m + ' @' + line + ':' + col); return false; };
  if (location.host !== 'passport.bilibili.com') { fail('wrong-origin ' + location.host); return; }
  setStep('inject-start ' + location.host);
  try {
    document.documentElement.innerHTML = '<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no"><style>html,body{margin:0;padding:0;background:#fff}#E{color:#e63946;font-size:14px;padding:12px;text-align:center}</style></head><body><div id="E"></div></body>';
    setStep('dom-rebuilt');
  } catch(e){ fail('dom-rebuild ' + e); }
  var ts = Date.now();
  window['geetest_' + ts] = function(d){
    setStep('config-jsonp ' + (d && d.status));
    if (!d || d.status !== 'success') { fail('config-bad ' + JSON.stringify(d || {})); return; }
    var cfg = Object.assign({gt:${_safeJsString(widget.gt)}, challenge:${_safeJsString(widget.challenge)}, offline:false, new_captcha:true, product:'bind', width:'100%', https:true, protocol:'https://'}, d.data || {});
    try {
      var obj = Geetest(cfg);
      obj.onSuccess(function(){ S.result = obj.getValidate(); setStep('success'); });
      obj.onError(function(o){ fail('gt-error ' + JSON.stringify(o || {})); });
      obj.onClose(function(){ S.closed = true; setStep('closed'); });
      obj.onReady(function(){ setStep('ready'); obj.verify(); });
      setStep('geetest-created');
    } catch(e){ fail('geetest-throw ' + e); }
  };
  var s1 = document.createElement('script'); s1.charset = 'UTF-8'; s1.src = '$_v3JsUri';
  s1.onload = function(){
    setStep('fullpage-onload');
    var s2 = document.createElement('script'); s2.charset = 'UTF-8';
    s2.src = ${_safeJsString('$_v3ConfigUri?gt=${Uri.encodeQueryComponent(widget.gt)}&callback=geetest_')} + ts;
    s2.onerror = function(){ fail('config-onerror'); };
    document.head.appendChild(s2);
    setStep('config-appended');
  };
  s1.onerror = function(){ fail('script-onerror'); };
  document.head.appendChild(s1);
  setStep('script-appended');
})();
''';

  // ---------- Linux 用的静态 HTML ----------

  static String _htmlV4(String gt) {
    final safeGtJs = _safeJsString(gt);
    return '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<style>html,body{margin:0;padding:0;background:#fff}#cap{width:100%;min-height:320px;display:flex;align-items:center;justify-content:center}#E{color:#e63946;text-align:center;padding:16px}</style>'
        '</head><body><div id="cap"></div><div id="E"></div><script>'
        'R=(n,o)=>window.PiliPlus.postMessage(n+":"+JSON.stringify(o));'
        'window.onerror=function(m,s,l,c,e){R("jserror",String(m)+" @ "+l+":"+c);return false;};'
        'function boot(){R("log","gt4 loaded");'
        'if(typeof initGeetest4!=="function"){document.getElementById("E").textContent="验证码脚本加载失败";return;}'
        'initGeetest4({captchaId:$safeGtJs,product:"bind",protocol:"https://",language:"zho",hideBar:[]},function(c){'
        'c.appendTo("#cap");c.onSuccess(function(){R("success",c.getValidate());});'
        'c.onError(function(e){R("error",e);});c.onClose(function(){R("close",{});});c.showCaptcha();});}'
        '</script><script src="$_v4JsUri" onload="boot()" onerror="document.getElementById(\'E\').textContent=\'验证码脚本加载失败\'"></script>'
        '</body></html>';
  }

  static String _htmlV3(String gt, String challenge) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final safeGtJs = _safeJsString(gt);
    final safeChallengeJs = _safeJsString(challenge);
    final encodedGt = Uri.encodeQueryComponent(gt);
    return '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head>'
        '<style>#E{color:red;text-align:center;padding:16px}</style>'
        '<body><div id="E"></div><script>'
        'R=(n,o)=>window.PiliPlus.postMessage(n+":"+JSON.stringify(o));'
        'var C,S,T,t;'
        'T=()=>{if(C&&S&&!t){t=Geetest(C).onSuccess(()=>R("success",t.getValidate())).onError(o=>R("error",o)).onClose(o=>R("close",o));t.onReady(()=>t.verify())}};'
        'geetest_$ts=(d)=>{if(!d||d.status!="success"){R("error",JSON.stringify(d));return};'
        'C=Object.assign({gt:$safeGtJs,challenge:$safeChallengeJs,offline:false,new_captcha:true,product:"bind",width:"100%",https:true,protocol:"https://"},d.data);T()};'
        'G=()=>{S=1;T()};'
        'E=()=>{document.getElementById("E").textContent="验证码加载失败";R("error","v3 script load failed")};'
        '</script>'
        '<script src="$_v3JsUri" onload="G()" onerror="E()"></script>'
        '<script src="$_v3ConfigUri?gt=$encodedGt&callback=geetest_$ts" onerror="E()"></script>'
        '</body></html>';
  }

  Future<void> _inject(InAppWebViewController ctr, String how) async {
    if (_done || !_hasValidParams) return;
    _injectAttempts++;
    _lastInjectAt = DateTime.now();
    try {
      await ctr.evaluateJavascript(
        source: widget.isV4 ? _injectV4() : _injectV3(),
      );
    } catch (_) {}
  }

  Timer? _fallbackTimer;

  void _failLoad(String message) {
    if (_done) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadError = message;
    });
  }

  void _startPolling(InAppWebViewController ctr) {
    _pollTimer?.cancel();
    _fallbackTimer?.cancel();
    _timeoutTimer?.cancel();
    _fallbackTriggered = false;
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _probe(ctr),
    );
    _fallbackTimer = Timer(const Duration(seconds: 5), () {
      if (_done || !mounted) return;
      if (_lastHost != 'passport.bilibili.com') {
        _fallbackTriggered = true;
        unawaited(
          ctr
              .loadUrl(
                urlRequest: URLRequest(
                  url: WebUri('https://passport.bilibili.com/'),
                ),
              )
              .catchError((_) {}),
        );
      }
    });
    _timeoutTimer = Timer(const Duration(seconds: 15), () {
      if (_done || !mounted || !_loading) return;
      _failLoad('验证码加载超时，请重试');
    });
  }

  void _setLoading(bool loading) {
    if (!loading) {
      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      _fallbackTimer?.cancel();
      _fallbackTimer = null;
    }
    if (_loading == loading || !mounted) return;
    setState(() => _loading = loading);
  }

  Future<void> _probe(InAppWebViewController ctr) async {
    if (_done || !mounted || _isProbing) return;
    _isProbing = true;
    String? raw;
    try {
      final dynamic r = await ctr.evaluateJavascript(source: _probeJs);
      if (r is String) raw = r;
    } catch (_) {
    } finally {
      _isProbing = false;
    }
    if (_done || !mounted) return;
    if (raw == null || raw.isEmpty || raw == 'null') return;
    dynamic state;
    try {
      state = jsonDecode(raw);
    } catch (e) {
      return;
    }
    if (state is! Map) return;

    final String host = '${state['host']}';
    // final String href = '${state['href']}';
    if (host != _lastHost) {
      _lastHost = host;
    }

    final dynamic gt = state['gt'];
    if (gt is Map) {
      final String step = '${gt['step']}';
      if (step != _lastStep) {
        _lastStep = step;
        if (step == 'appended' ||
            step == 'ready' ||
            step == 'showCaptcha-called' ||
            step == 'success') {
          _setLoading(false);
        } else if (step.startsWith('fail')) {
          _failLoad('${gt['error'] ?? '验证码加载失败'}');
        }
      }
      final dynamic result = gt['result'];
      if (result is Map) {
        final data = Map<String, dynamic>.from(result);
        _finish(data);
      } else if (gt['closed'] == true) {
        _finish(null);
      }
      return;
    }

    // origin 闸门：必须是真实导航后的 passport.bilibili.com，才允许注入。
    if (host == 'passport.bilibili.com' && _injectAttempts < 6 && !_done) {
      if (DateTime.now().difference(_lastInjectAt) >
          const Duration(milliseconds: 500)) {
        _inject(ctr, 'originGate');
      }
    }
  }

  void _cleanupWebView() {
    final ctr = _webViewController;
    _webViewController = null;
    if (ctr != null) {
      try {
        ctr
          ..removeJavaScriptHandler(handlerName: 'success')
          ..removeJavaScriptHandler(handlerName: 'close');
        unawaited(ctr.stopLoading().catchError((_) {}));
      } catch (_) {}
    }
  }

  void _finish(Map<String, dynamic>? result) {
    if (_done) return;
    _done = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _cleanupWebView();
    if (!mounted) return;
    Get.back(result: result);
  }

  @override
  void dispose() {
    _done = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _cleanupWebView();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isLinux) {
      if (!_hasValidParams) {
        return AlertDialog(
          title: const Text('验证码'),
          content: const Text('验证码参数无效'),
          actions: [
            TextButton(
              onPressed: () => _finish(null),
              child: const Text('关闭'),
            ),
          ],
        );
      }
      final html = widget.isV4
          ? _htmlV4(widget.gt)
          : _htmlV3(widget.gt, widget.challenge);
      return AlertDialog(
        title: const Text('验证码'),
        content: SizedBox(
          width: 320,
          height: 420,
          child: LinuxWebview(
            initialHtml: html,
            userAgent: BrowserUa.mob,
            incognito: true,
            onWebMessageReceived: (msg) {
              final msgStr = msg.toString();
              if (msgStr.startsWith("success:")) {
                final dataStr = msgStr.substring("success:".length);
                try {
                  final data = jsonDecode(dataStr);
                  if (data is Map) {
                    _finish(Map<String, dynamic>.from(data));
                  }
                } catch (_) {}
              } else if (msgStr.startsWith("error:")) {
              } else if (msgStr.startsWith("jserror:")) {
              } else if (msgStr.startsWith("log:")) {
              } else if (msgStr.startsWith('close:')) {
                _finish(null);
              }
            },
          ),
        ),
      );
    }

    final colorScheme = ColorScheme.of(context);
    return Material(
      color: colorScheme.surface,
      child: SafeArea(
        child: Stack(
          children: [
        if (_webViewReady && _hasValidParams)
          InAppWebView(
          webViewEnvironment: webViewEnvironment,
          initialUrlRequest: URLRequest(url: WebUri(_carrierUri)),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            useHybridComposition: true,
            // iOS 坑：useShouldOverrideUrlLoading=true 且没注册 shouldOverrideUrlLoading
            // 回调时，插件把 Dart 返回的 null 解析成 WKNavigationActionPolicy.cancel，
            // 导致导航永远停在 about:blank（origin=null → 极验 token 无效）。
            useShouldOverrideUrlLoading: false,
            userAgent: BrowserUa.mob,
            mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
            incognito: false,
            allowFileAccess: false,
            allowsLinkPreview: false,
            allowContentAccess: false,
            useOnDownloadStart: false,
            geolocationEnabled: false,
            thirdPartyCookiesEnabled: true,
            sharedCookiesEnabled: true,
            saveFormData: false,
            safeBrowsingEnabled: false,
            isFraudulentWebsiteWarningEnabled: false,
            domStorageEnabled: true,
            databaseEnabled: true,
            cacheEnabled: true,
            horizontalScrollBarEnabled: false,
            verticalScrollBarEnabled: false,
            overScrollMode: .NEVER,
            pageZoom: 1,
          ),
          onReceivedError: (controller, request, error) {
            if (_done || !mounted || request.isForMainFrame != true) return;
            if (error.type == WebResourceErrorType.CANCELLED ||
                (_fallbackTriggered && request.url.toString() == _carrierUri)) {
              return;
            }
            if (!_fallbackTriggered) {
              _fallbackTriggered = true;
              _fallbackTimer?.cancel();
              _fallbackTimer = null;
              unawaited(
                controller
                    .loadUrl(
                      urlRequest: URLRequest(
                        url: WebUri('https://passport.bilibili.com/'),
                      ),
                    )
                    .catchError((_) {}),
              );
              return;
            }
            _failLoad('验证码加载失败: ${error.description}');
          },
          onWebViewCreated: (ctr) {
            _webViewController = ctr;
            _startPolling(ctr);
            ctr
              ..addJavaScriptHandler(
                handlerName: 'success',
                callback: (args) {
                  if (args.isNotEmpty) {
                    if (args[0] case Map<String, dynamic> data) {
                      _finish(data);
                      return;
                    }
                  }
                },
              )
              ..addJavaScriptHandler(
                handlerName: 'close',
                callback: (args) => _finish(null),
              );
          },
        ),
        if (_loading || _loadError != null)
          Positioned.fill(
            child: Container(
              color: colorScheme.surface,
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_loadError == null)
                    const SizedBox(
                      width: 26,
                      height: 26,
                      child: RepaintBoundary(
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    )
                  else
                    Icon(
                      Icons.error_outline,
                      color: colorScheme.error,
                      size: 28,
                    ),
                  const SizedBox(height: 14),
                  Text(
                    _loadError ?? '正在加载验证码…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: _loadError == null
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.error,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          left: 8,
          top: 8,
          child: IconButton(
            color: colorScheme.onSurface,
            icon: const Icon(Icons.close),
            onPressed: () => _finish(null),
            tooltip: '关闭',
          ),
        ),
      ],
    ),
      ),
    );
  }
}
