import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/route_aware_mixin.dart'
    show routeObserver;
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/main.dart' show webViewEnvironment;
import 'package:PiliPlus/models/common/webview_menu_type.dart';
import 'package:PiliPlus/plugin/linux_webview.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/linux_cookie_manager.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_all_linux/webview_all_linux.dart';
import 'package:webview_platform_interface/webview_platform_interface.dart'
    hide WebResourceResponse;

const _allowedWebSchemes = {'http', 'https', 'about', 'data', 'blob'};
const _allowedSubframeSchemes = {
  'http',
  'https',
  'about',
  'data',
  'blob',
  'javascript',
};
const _blockedSchemes = {'javascript', 'file', 'content', 'intent'};

class WebviewPage extends StatefulWidget {
  const WebviewPage({
    super.key,
    this.url,
    this.oid,
    this.title,
  });

  // note
  final int? oid;
  final String? title;
  final String? url;

  @override
  State<WebviewPage> createState() => _WebviewPageState();
}

class _WebviewPageState extends State<WebviewPage> with RouteAware {
  late String _currentUrl;
  late final String userAgent;
  late final RxString _title;
  final RxDouble _progress = 1.0.obs;
  bool _inApp = false;
  bool _off = false;

  InAppWebViewController? _webViewController;
  LinuxWebViewController? _linuxController;
  bool _canGoBack = false;
  bool _routeSubscribed = false;
  late bool _webViewReady = !LoginUtils.needsLazyWebViewInit;

  @override
  void initState() {
    super.initState();
    final isEmbedded = widget.url != null;
    final parameters = isEmbedded ? null : Get.parameters;
    final rawUrl = (widget.url ?? parameters?['url'] ?? '').trim().http2https;
    final initialUri = Uri.tryParse(rawUrl);
    _currentUrl = initialUri != null &&
            (initialUri.scheme == 'http' || initialUri.scheme == 'https')
        ? rawUrl
        : 'about:blank';
    _title = (_currentUrl == 'about:blank' ? '' : _currentUrl).obs;
    userAgent = switch (parameters?['uaType']) {
      'pc' => BrowserUa.pc,
      'mob' => BrowserUa.mob,
      _ => BrowserUa.platform,
    };
    if (!isEmbedded) {
      if (Get.arguments case final Map map) {
        _inApp = map['inApp'] ?? false;
        _off = map['off'] ?? false;
      }

      if (Platform.isAndroid || PlatformUtils.isOhos) {
        if (Get.routing.route case final GetPageRoute route) {
          routeObserver.subscribe(this, route);
          _routeSubscribed = true;
        }
      }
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

  void _cleanupWebViewController() {
    final ctr = _webViewController;
    _webViewController = null;
    if (ctr != null) {
      try {
        ctr
          ..removeJavaScriptHandler(handlerName: 'finishButtonClicked')
          ..removeJavaScriptHandler(handlerName: 'infoBarClicked');
        unawaited(ctr.stopLoading().catchError((_) {}));
      } catch (_) {}
    }
  }

  Future<void> _updateCanGoBack(InAppWebViewController controller) async {
    try {
      final canGoBack = await controller.canGoBack();
      if (mounted && _canGoBack != canGoBack) {
        setState(() => _canGoBack = canGoBack);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_routeSubscribed) {
      routeObserver.unsubscribe(this);
      _routeSubscribed = false;
    }
    _cleanupWebViewController();
    _linuxController = null;
    _title.close();
    _progress.close();
    super.dispose();
  }

  bool _isPop = false;
  @override
  void didPop() {
    _cleanupWebViewController();
    if (mounted) {
      setState(() {
        _isPop = true;
      });
    }
    super.didPop();
  }

  List<Widget> get _actions {
    return [
      PopupMenuButton<WebviewMenuItem>(
        onSelected: _handleMenuItem,
        itemBuilder: (context) => <PopupMenuEntry<WebviewMenuItem>>[
          ...WebviewMenuItem.values
              .take(WebviewMenuItem.values.length - 1)
              .map(
                (item) => PopupMenuItem(
                  value: item,
                  child: Text(item.title),
                ),
              ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: WebviewMenuItem.goBack,
            child: Text(
              WebviewMenuItem.goBack.title,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> get _linuxActions => [
    _LinuxContextMenuButton(onSelected: _handleMenuItem),
  ];

  Future<void> _handleMenuItem(WebviewMenuItem item) async {
    switch (item) {
      case WebviewMenuItem.refresh:
        if (Platform.isLinux) {
          _linuxController?.reload();
        } else {
          _webViewController?.reload();
        }
        break;
      case WebviewMenuItem.copy:
        if (Platform.isLinux) {
          Utils.copyText(_currentUrl);
        } else {
          WebUri? uri = await _webViewController?.getUrl();
          if (!mounted) return;
          if (uri != null) {
            Utils.copyText(uri.toString());
          }
        }
        break;
      case WebviewMenuItem.openInBrowser:
        if (Platform.isLinux) {
          PageUtils.launchURL(_currentUrl);
        } else {
          WebUri? uri = await _webViewController?.getUrl();
          if (!mounted) return;
          if (uri != null) {
            PageUtils.launchURL(uri.toString());
          }
        }
        break;
      case WebviewMenuItem.clearCache:
        try {
          if (Platform.isLinux) {
            await LinuxCookieManager.clearAllWebsiteData();
            if (!mounted) return;
            _linuxController?.reload();
            SmartDialog.showToast('已清理缓存并刷新', alignment: Alignment.topCenter);
          } else {
            await InAppWebViewController.clearAllCache();
            if (!mounted) return;
            await _webViewController?.clearHistory();
            if (!mounted) return;
            if (_canGoBack) {
              setState(() => _canGoBack = false);
            }
            if (_webViewController case final ctr?) {
              await _updateCanGoBack(ctr);
            }
            if (!mounted) return;
            SmartDialog.showToast('已清理');
          }
        } catch (e) {
          if (mounted) SmartDialog.showToast(e.toString());
        }
        break;
      case WebviewMenuItem.goBack:
        if (Platform.isLinux) {
          _linuxController?.goBack();
        } else {
          if (await _webViewController?.canGoBack() == true) {
            if (!mounted) return;
            await _webViewController?.goBack();
          } else if (mounted) {
            Get.back();
          }
        }
        break;
      case WebviewMenuItem.resetCookie:
        try {
          if (Platform.isLinux) {
            final currentUrl = _currentUrl;
            if (LinuxCookieManager.isBiliDomain(currentUrl)) {
              final js = LinuxCookieManager.generateCookieInjectionJs();
              if (js.isNotEmpty) {
                await _linuxController?.runJavaScript(js);
              }
            }
            if (!mounted) return;
            _linuxController?.reload();
            SmartDialog.showToast('设置成功，正在刷新网页', alignment: Alignment.topCenter);
          } else {
            await LoginUtils.setWebCookie(force: true);
            if (!mounted) return;
            SmartDialog.showToast('设置成功，刷新或重新打开网页');
          }
        } catch (e) {
          if (mounted) SmartDialog.showToast(e.toString());
        }
        break;
    }
  }

  List<WebViewUserScript> _getLinuxUserScripts() {
    final shouldInjectCookie = LinuxCookieManager.isBiliDomain(_currentUrl);
    final cookieJs = shouldInjectCookie
        ? LinuxCookieManager.generateCookieInjectionJs()
        : '';

    return [
      if (cookieJs.isNotEmpty)
        WebViewUserScript(source: cookieJs, forMainFrameOnly: false),
      if (_currentUrl.startsWith('https://www.bilibili.com/h5/note-app'))
        const WebViewUserScript(
          source: """
document.addEventListener('click', function(e) {
  var finishBtn = e.target && e.target.closest ? e.target.closest('.finish-btn') : null;
  if (finishBtn) {
    window.PiliPlus.postMessage('finishButtonClicked');
    return;
  }
  var infoBar = e.target && e.target.closest ? e.target.closest('.info-bar') : null;
  if (infoBar) {
    window.PiliPlus.postMessage('infoBarClicked');
    return;
  }
}, true);
""",
          forMainFrameOnly: false,
        ),
      if (_currentUrl.startsWith('https://live.bilibili.com'))
        const WebViewUserScript(
          source: """
(function() {
  function injectStyle() {
    if (document.getElementById('pili-live-style')) return;
    var s = document.createElement('style');
    s.id = 'pili-live-style';
    s.textContent = 'div.open-app-btn.bili-btn-warp {display:none !important;} #app__display-area > div.control-panel {display:none !important;}';
    (document.head || document.documentElement).appendChild(s);
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', injectStyle);
  } else {
    injectStyle();
  }
})();
""",
          forMainFrameOnly: false,
        ),
    ];
  }

  Widget _buildLinuxView(BuildContext context) {
    return Scaffold(
      appBar: widget.url != null
          ? null
          : AppBar(
              title: Obx(
                () => Text(
                  _title.value.isNotEmpty ? _title.value : _currentUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              bottom: PreferredSize(
                preferredSize: Size.zero,
                child: Obx(
                  () => _progress.value < 1
                      ? RepaintBoundary(
                          child: LinearProgressIndicator(
                            value: _progress.value,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              actions: _linuxActions,
            ),
      body: LinuxWebview(
        initialUrl: _currentUrl,
        userAgent: userAgent,
        userScripts: _getLinuxUserScripts(),
        onWebViewCreated: (ctr) {
          _linuxController = ctr;
        },
        onUrlChanged: (u) {
          if (!mounted) return;
          final previousUrl = _currentUrl;
          _currentUrl = u;
          if (_title.value.isEmpty || _title.value == previousUrl) {
            _title.value = u;
          }
        },
        onTitleChanged: (t) {
          if (mounted) _title.value = t;
        },
        onProgress: (p) {
          if (mounted) _progress.value = p;
        },
        onWebMessageReceived: (msg) {
          final msgStr = msg.toString();
          if (msgStr == 'finishButtonClicked') {
            if (mounted) Get.back();
          } else if (msgStr == 'infoBarClicked') {
            final uri = Uri.tryParse(_currentUrl);
            final targetOid =
                uri?.queryParameters['oid'] ?? widget.oid?.toString();
            final parsedOid = targetOid != null ? int.tryParse(targetOid) : null;
            if (parsedOid != null) {
              PiliScheme.videoPush(parsedOid, null);
            }
          }
        },
        onNavigationRequest: (request) async {
          final url = request.url;
          final uri = Uri.tryParse(url);
          final scheme = uri?.scheme.toLowerCase() ?? '';
          if (!request.isMainFrame) {
            if (scheme.isEmpty || _allowedSubframeSchemes.contains(scheme)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          }
          if (uri == null || _allowedWebSchemes.contains(scheme)) {
            return NavigationDecision.navigate;
          }
          if (_blockedSchemes.contains(scheme)) {
            return NavigationDecision.prevent;
          }
          if (!_inApp) {
            final handled = await PiliScheme.routePush(
              uri,
              selfHandle: true,
              off: _off,
            );
            if (handled) return NavigationDecision.prevent;
          }
          if (mounted) PageUtils.launchURL(url);
          return NavigationDecision.prevent;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isLinux) {
      return _buildLinuxView(context);
    }
    return PopScope(
      canPop: widget.url != null || !_canGoBack,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        try {
          if (await _webViewController?.canGoBack() == true) {
            if (!mounted) return;
            await _webViewController?.goBack();
            if (!mounted) return;
            if (_webViewController case final ctr?) {
              await _updateCanGoBack(ctr);
            }
          } else if (mounted) {
            Get.back();
          }
        } catch (_) {
          if (mounted) {
            Get.back();
          }
        }
      },
      child: Scaffold(
        appBar: widget.url != null
            ? null
            : AppBar(
                title: Obx(
                  () => Text(
                    _title.value.isNotEmpty ? _title.value : _currentUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                bottom: PreferredSize(
                  preferredSize: Size.zero,
                  child: Obx(
                    () => _progress.value < 1
                        ? RepaintBoundary(
                            child: LinearProgressIndicator(
                              value: _progress.value,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                actions: _isPop ? null : _actions,
              ),
        body: _isPop
            ? null
            : !_webViewReady
            ? const Center(
                child: RepaintBoundary(child: CircularProgressIndicator()),
              )
            : SafeArea(
                child: InAppWebView(
                  webViewEnvironment: webViewEnvironment,
                  initialSettings: InAppWebViewSettings(
                    javaScriptEnabled: true,
                    forceDark: ForceDark.AUTO,
                    useHybridComposition: true,
                    algorithmicDarkeningAllowed: true,
                    useShouldOverrideUrlLoading: true,
                    useShouldInterceptAjaxRequest: widget.title != null,
                    userAgent: userAgent,
                    allowFileAccess: false,
                    allowContentAccess: false,
                    allowFileAccessFromFileURLs: false,
                    allowUniversalAccessFromFileURLs: false,
                    geolocationEnabled: false,
                    mixedContentMode:
                        MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
                  ),
                  initialUrlRequest: URLRequest(
                    url: WebUri.uri(
                      Uri.tryParse(_currentUrl) ?? Uri.parse('about:blank'),
                    ),
                  ),
                  onWebViewCreated: (InAppWebViewController controller) {
                    _webViewController = controller
                      ..addJavaScriptHandler(
                        handlerName: 'finishButtonClicked',
                        callback: (args) {
                          if (mounted) Get.back();
                        },
                      )
                      ..addJavaScriptHandler(
                        handlerName: 'infoBarClicked',
                        callback: (args) async {
                          WebUri? uri = await controller.getUrl();
                          if (!mounted) return;
                          if (uri != null) {
                            final oid = uri.queryParameters['oid'];
                            final parsedOid =
                                oid != null ? int.tryParse(oid) : null;
                            if (parsedOid != null) {
                              PiliScheme.videoPush(parsedOid, null);
                            }
                          }
                        },
                      );
                  },
                  onProgressChanged: (controller, progress) {
                    if (mounted) {
                      _progress.value = progress / 100;
                    }
                  },
                  onTitleChanged: (controller, title) {
                    if (mounted) {
                      _title.value = title ?? '';
                    }
                  },
                  onCloseWindow: (controller) {
                    if (mounted) Get.back();
                  },
                  onReceivedError: (controller, request, error) {
                    if (mounted && request.isForMainFrame == true) {
                      _progress.value = 1;
                    }
                  },
                  onReceivedHttpError: (controller, request, errorResponse) {
                    if (mounted && request.isForMainFrame == true) {
                      _progress.value = 1;
                    }
                  },
                  onUpdateVisitedHistory: (controller, url, isReload) {
                    if (mounted) {
                      _updateCanGoBack(controller);
                    }
                  },
                  onLoadStop: (controller, uri) {
                    if (!mounted) return;
                    _progress.value = 1;
                    _updateCanGoBack(controller);
                    final url = uri.toString();
                    if (url.startsWith('https://www.bilibili.com/h5/note-app')) {
                      controller
                        ..evaluateJavascript(
                          source: """
var finishBtn = document.querySelector('.finish-btn');
if (finishBtn && !finishBtn.__piliBound) {
  finishBtn.__piliBound = true;
  finishBtn.addEventListener('click', function() {
    window.flutter_inappwebview.callHandler('finishButtonClicked');
  });
}
""",
                        )
                        ..evaluateJavascript(
                          source: """
var infoBar = document.querySelector('.info-bar');
if (infoBar && !infoBar.__piliBound) {
  infoBar.__piliBound = true;
  infoBar.addEventListener('click', function() {
    window.flutter_inappwebview.callHandler('infoBarClicked');
  });
}
""",
                        );
                    } else if (url.startsWith('https://live.bilibili.com')) {
                      controller.evaluateJavascript(
                        source: '''
try {
  var s = document.getElementById('pili-live-style');
  if (!s) {
    s = document.createElement('style');
    s.id = 'pili-live-style';
    s.textContent = 'div.open-app-btn.bili-btn-warp {display:none !important;} #app__display-area > div.control-panel {display:none !important;}';
    (document.head || document.documentElement).appendChild(s);
  }
} catch (e) {}
''',
                      );
                    }
                  },
                  onDownloadStartRequest: Platform.isAndroid || PlatformUtils.isOhos
                      ? (controller, request) {
                          if (!mounted) return;
                          _progress.value = 1;
                          final url = request.url.toString();
                          final downloadScheme =
                              request.url.scheme.toLowerCase();
                          if (downloadScheme != 'http' &&
                              downloadScheme != 'https') {
                            SmartDialog.showToast('暂不支持下载此类链接');
                            return;
                          }
                          final contentLength = request.contentLength;
                          final sizeText = contentLength > 0
                              ? ' (${contentLength.formatSize})'
                              : '';
                          showDialog(
                            context: context,
                            builder: (context) {
                              String suggestedFilename =
                                  request.suggestedFilename ?? '未知文件';
                              try {
                                suggestedFilename = Uri.decodeComponent(
                                  suggestedFilename,
                                );
                              } catch (e) {
                                if (kDebugMode) debugPrint(e.toString());
                              }
                              return AlertDialog(
                                title: Text(
                                  '下载文件: $suggestedFilename ?',
                                  style: const TextStyle(fontSize: 18),
                                ),
                                content: SelectionText(url),
                                actions: [
                                  TextButton(
                                    onPressed: Get.back,
                                    child: Text(
                                      '取消',
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outline,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Get.back();
                                      PageUtils.launchURL(url);
                                    },
                                    child: Text('确定$sizeText'),
                                  ),
                                ],
                              );
                            },
                          );
                        }
                      : null,
                  shouldInterceptAjaxRequest: widget.title != null
                      ? (controller, ajaxRequest) async {
                          String url = ajaxRequest.url.toString();
                          if (url.startsWith('//api.bilibili.com/x/note/add')) {
                            return ajaxRequest
                              ..data = ajaxRequest.data
                                  .toString()
                                  .replaceFirst(
                                    '&title=--&',
                                    '&title=${Uri.encodeQueryComponent(widget.title!)}&',
                                  );
                          }
                          return null;
                        }
                      : null,
                  shouldInterceptRequest: PlatformUtils.isOhos
                      ? null
                      : (controller, request) async {
                          String url = request.url.toString();
                          if (url.startsWith(
                            'https://passport.bilibili.com/x/passport-login/web',
                          )) {
                            if (mounted) _progress.value = 1;
                            return WebResourceResponse();
                          }
                          return null;
                        },
                  shouldOverrideUrlLoading: (controller, navigationAction) async {
                    if (!mounted) return NavigationActionPolicy.CANCEL;
                    final webUri = navigationAction.request.url;
                    final navUrl = webUri?.toString() ?? '';
                    if (PlatformUtils.isOhos &&
                        navUrl.startsWith(
                          'https://passport.bilibili.com/x/passport-login/web',
                        )) {
                      _progress.value = 1;
                      return NavigationActionPolicy.CANCEL;
                    }
                    final uri = webUri?.uriValue ?? Uri.tryParse(navUrl.trim());
                    final scheme = uri?.scheme.toLowerCase() ?? '';
                    if (!navigationAction.isForMainFrame) {
                      if (scheme.isEmpty ||
                          (_allowedSubframeSchemes.contains(scheme) &&
                              (scheme == 'javascript' ||
                                  !_blockedSchemes.contains(scheme)))) {
                        return NavigationActionPolicy.ALLOW;
                      }
                      return NavigationActionPolicy.CANCEL;
                    }
                    if (_blockedSchemes.contains(scheme)) {
                      if (mounted) _progress.value = 1;
                      return NavigationActionPolicy.CANCEL;
                    }
                    if (!_inApp && uri != null) {
                      final hasMatch = await PiliScheme.routePush(
                        uri,
                        selfHandle: true,
                        off: _off,
                      );
                      if (!mounted) return NavigationActionPolicy.CANCEL;
                      // if (kDebugMode) debugPrint('webview: [$navUrl], [$hasMatch]');
                      if (hasMatch) {
                        _progress.value = 1;
                        return NavigationActionPolicy.CANCEL;
                      }
                    }
                    if (scheme.isEmpty || _allowedWebSchemes.contains(scheme)) {
                      return NavigationActionPolicy.ALLOW;
                    }
                    if (context.mounted) {
                      final snackBar = SnackBar(
                        persist: false,
                        showCloseIcon: true,
                        content: const Text('当前网页将要打开外部链接，是否打开'),
                        action: SnackBarAction(
                          label: '打开',
                          onPressed: () => PageUtils.launchURL(navUrl),
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(snackBar);
                    }
                    if (mounted) _progress.value = 1;
                    return NavigationActionPolicy.CANCEL;
                  },
                ),
              ),
      ),
    );
  }
}

/// Opens a GTK menu above the native WebView.
class _LinuxContextMenuButton extends StatefulWidget {
  const _LinuxContextMenuButton({required this.onSelected});

  final ValueChanged<WebviewMenuItem> onSelected;

  @override
  State<_LinuxContextMenuButton> createState() =>
      _LinuxContextMenuButtonState();
}

class _LinuxContextMenuButtonState extends State<_LinuxContextMenuButton> {
  static const _channel = MethodChannel(
    'com.example.piliplus/linux_context_menu',
  );
  static int _nextRequestId = 0;
  int? _requestId;

  Future<void> _show() async {
    if (_requestId != null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    RenderObject? ancestor = box;
    while (ancestor != null && ancestor is! RenderView) {
      ancestor = ancestor.parent;
    }
    if (ancestor is! RenderView || ancestor.child == null) return;

    // Include the app's UI scaling, excluding the display's device pixel ratio.
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(ancestor.child),
      Offset.zero & box.size,
    );
    final scale =
        ancestor.configuration.devicePixelRatio /
        ancestor.flutterView.devicePixelRatio;
    final entries = <WebviewMenuItem?>[
      ...WebviewMenuItem.values.take(WebviewMenuItem.values.length - 1),
      null,
      WebviewMenuItem.goBack,
    ];
    final requestId = ++_nextRequestId;
    _requestId = requestId;
    final int? index;
    try {
      index = await _channel.invokeMethod<int>('show', {
        'requestId': requestId,
        'items': entries.map((entry) => entry?.title).toList(),
        'x': rect.left * scale,
        'y': rect.top * scale,
        'width': rect.width * scale,
        'height': rect.height * scale,
      });
    } catch (error) {
      debugPrint('LinuxContextMenu.show failed: $error');
      return;
    } finally {
      _requestId = null;
    }
    if (!mounted) return;
    final value = index != null && index >= 0 && index < entries.length
        ? entries[index]
        : null;
    if (value != null) widget.onSelected(value);
  }

  @override
  void dispose() {
    if (_requestId case final requestId?) {
      unawaited(
        _channel
            .invokeMethod<void>('dismiss', {
              'requestId': requestId,
            })
            .catchError((Object error) {
              debugPrint('LinuxContextMenu dismiss failed: $error');
            }),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.more_vert),
    tooltip: MaterialLocalizations.of(context).showMenuTooltip,
    onPressed: _show,
  );
}
