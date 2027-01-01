import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/grpc/url.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/pages/setting/pages/display_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/accounts/api_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:PiliPlus/utils/url_utils.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/media_kit/lib/src/player/edl_parser.dart';
import '../../ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart';
import '../../ohos_plugins/media_kit/lib/src/player/subtitle_parser.dart';

Directory _resolveRepoRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    final gitPath = '${dir.path}${Platform.pathSeparator}.git';
    if (Directory(gitPath).existsSync() || File(gitPath).existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      return Directory.current.absolute;
    }
    dir = parent;
  }
}

File _resolveRepoFile(String relativePath) {
  final root = _resolveRepoRoot();
  final normalized = relativePath.replaceAll('/', Platform.pathSeparator);
  final file = File('${root.path}${Platform.pathSeparator}$normalized');
  if (file.existsSync()) {
    return file;
  }
  fail(
    'Could not locate repo file "$relativePath" under repo root ${root.path}',
  );
}

String _readRepoFile(String relativePath) =>
    _resolveRepoFile(relativePath).readAsStringSync().replaceAll('\r\n', '\n');

String _extractBlock(String source, String startMarker, String endMarker) {
  final startIdx = source.indexOf(startMarker);
  expect(
    startIdx,
    isNonNegative,
    reason: 'Missing start marker "$startMarker"',
  );
  final endIdx = source.indexOf(endMarker, startIdx + startMarker.length);
  expect(
    endIdx,
    greaterThan(startIdx),
    reason: 'Missing end marker "$endMarker" after "$startMarker"',
  );
  return source.substring(startIdx, endIdx + endMarker.length);
}

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options, int attempt)
  _handler;
  final List<RequestOptions> captured = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final attempt = captured.length;
    captured.add(
      options.copyWith(
        headers: Map<String, dynamic>.from(options.headers),
        extra: Map<String, dynamic>.from(options.extra),
      ),
    );
    return _handler(options, attempt);
  }

  @override
  void close({bool force = false}) {}
}

LoginAccount _createTestAccount({
  String sessdata = 'jar_sess',
  String csrf = 'jar_csrf',
  String uid = '998877',
}) {
  final jar = DefaultCookieJar();
  final uri = Uri.parse('https://api.bilibili.com/');
  jar.saveFromResponse(uri, <Cookie>[
    Cookie('SESSDATA', sessdata)..domain = '.bilibili.com',
    Cookie('bili_jct', csrf)..domain = '.bilibili.com',
    Cookie('DedeUserID', uid)..domain = '.bilibili.com',
  ]);
  return LoginAccount(cookieJar: jar, buvid: 'az-test-buvid');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveTempDir;

  setUpAll(() async {
    hiveTempDir = await Directory.systemTemp.createTemp('piliplus_wave_az_');
    Hive.init(hiveTempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
  });

  tearDownAll(() async {
    await Hive.close();
    if (hiveTempDir.existsSync()) {
      hiveTempDir.deleteSync(recursive: true);
    }
  });

  // =========================================================================
  // Wave AZ1: Wave AY Adversarial & Native Polish (8 tests)
  // =========================================================================
  group('Wave AZ1: Wave AY Adversarial & Native Polish (8 tests)', () {
    test(
      '1. BiliDocumentsProvider.kt uses deleteSafely (Os.lstat/S_ISLNK), existsOrSymlink, isChildDocument hasUnsafeSegments, and allowSymlinkLeaf',
      () {
        final src = _readRepoFile(
          'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
        );

        final isChildBlock = _extractBlock(
          src,
          'override fun isChildDocument(',
          'override fun createDocument(',
        );
        expect(
          isChildBlock,
          contains(
            'if (hasUnsafeSegments(parentDocumentId) || hasUnsafeSegments(documentId))',
          ),
        );
        expect(
          isChildBlock,
          contains('return docNorm == parentNorm || docNorm.startsWith("\$parentNorm/")'),
        );

        final deleteDocBlock = _extractBlock(
          src,
          'override fun deleteDocument(',
          'override fun moveDocument(',
        );
        expect(deleteDocBlock, contains('allowSymlinkLeaf = true'));
        expect(deleteDocBlock, contains('if (!deleteSafely(file))'));

        final existsBlock = _extractBlock(
          src,
          'private fun existsOrSymlink(file: File): Boolean {',
          'private fun deleteSafely(',
        );
        expect(existsBlock, contains('Os.lstat(file.path)'));
        expect(existsBlock, contains('OsConstants.ENOENT'));

        final deleteSafelyBlock = _extractBlock(
          src,
          'private fun deleteSafely(file: File): Boolean {',
          'private fun isWithinRoot(',
        );
        expect(deleteSafelyBlock, contains('Os.lstat(file.path).st_mode'));
        expect(deleteSafelyBlock, contains('OsConstants.S_ISLNK(mode)'));
        expect(deleteSafelyBlock, contains('Os.remove(file.path)'));

        final retrieveBlock = _extractBlock(
          src,
          'private fun retrieveFileWithRoot(',
          'private fun MatrixCursor.appendFileInfo(',
        );
        expect(retrieveBlock, contains('allowSymlinkLeaf: Boolean = false'));
        expect(retrieveBlock, contains('val isSymlinkLeaf = allowSymlinkLeaf &&'));
        expect(retrieveBlock, contains('OsConstants.S_ISLNK(lstat.st_mode)'));
      },
    );

    test(
      '2. android_helper.dart _domainCandidates skips IPv4/IPv6/single-label localhost and emits exact + wildcard multi-label suffixes',
      () {
        final src = _readRepoFile('lib/utils/android/android_helper.dart');

        final ipBlock = _extractBlock(
          src,
          'static bool _isIpLiteral(String host) {',
          'static Set<String> _domainCandidates(',
        );
        expect(ipBlock, contains('InternetAddress.tryParse(unwrapped) != null'));

        final candidatesBlock = _extractBlock(
          src,
          'static Set<String> _domainCandidates(String url, String? domain) {',
          'static bool _isAnyDomainVerified(',
        );
        expect(candidatesBlock, contains('_isIpLiteral(normalized)'));
        expect(candidatesBlock, contains("!normalized.contains('.')"));
        expect(candidatesBlock, contains("return {normalized, '*.\$normalized'};"));
        expect(candidatesBlock, contains("_isIpLiteral(host) || !host.contains('.')"));
        expect(candidatesBlock, contains("final suffix3 ="));
        expect(candidatesBlock, contains("final suffix2 ="));
        expect(candidatesBlock, contains("..add('*.\$suffix3')"));
        expect(candidatesBlock, contains("..add('*.\$suffix2')"));
      },
    );

    test(
      '3. DisplayModeHelper.resolveSavedMode falls back across supported when active == null (behavioral) and applySavedMode enforces _isApplying + early return',
      () {
        final supported = <DisplayMode>[
          DisplayMode.auto,
          const DisplayMode(id: 1, width: 1080, height: 2400, refreshRate: 60),
          const DisplayMode(id: 2, width: 1080, height: 2400, refreshRate: 120),
          const DisplayMode(id: 3, width: 1440, height: 3200, refreshRate: 120),
          const DisplayMode(id: 4, width: 1440, height: 3200, refreshRate: 90),
        ];

        // When active == null and exact string misses (e.g. mode id/resolution changed),
        // resolves best Hz match preferring highest pixel count.
        final matched120 = DisplayModeHelper.resolveSavedMode(
          storageDisplay: '#99 1080x2400 @ 120.0Hz',
          supported: supported,
          active: null,
        );
        expect(matched120.id, 3);
        expect(matched120.refreshRate, 120);

        final matched90 = DisplayModeHelper.resolveSavedMode(
          storageDisplay: '#77 720x1600 @ 90Hz',
          supported: supported,
          active: null,
        );
        expect(matched90.id, 4);

        // When active is present, keeps active resolution's matching refresh rate.
        final matchedWithActive = DisplayModeHelper.resolveSavedMode(
          storageDisplay: '#99 1440x3200 @ 120Hz',
          supported: supported,
          active: supported[1],
        );
        expect(matchedWithActive.id, 2);

        // Null/empty storageDisplay resolves to DisplayMode.auto.
        expect(
          DisplayModeHelper.resolveSavedMode(
            storageDisplay: null,
            supported: supported,
            active: null,
          ),
          DisplayMode.auto,
        );

        final src = _readRepoFile('lib/pages/setting/pages/display_mode.dart');
        final applyBlock = _extractBlock(
          src,
          'static Future<void> applySavedMode() async {',
          'class SetDisplayMode extends StatefulWidget {',
        );
        expect(src, contains('static bool _isApplying = false;'));
        expect(applyBlock, contains('if (!Platform.isAndroid) return;'));
        expect(applyBlock, contains('if (_isApplying) {'));
        expect(applyBlock, contains('_pendingReapply = true;'));
        expect(applyBlock, contains('_isApplying = true;'));
        expect(
          applyBlock,
          contains('if (storageDisplay == null || storageDisplay.isEmpty) continue;'),
        );
        expect(applyBlock, contains('_isApplying = false;'));
      },
    );

    test(
      '4. mpv_session.cpp ResolveCacheProfile recognizes fd:// and ApplyCacheProfile("local") sets demuxer-readahead-secs to "1"',
      () {
        final src = _readRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp');
        final resolveBlock = _extractBlock(
          src,
          'std::string ResolveCacheProfile(',
          'void ApplyCacheProfile(',
        );
        expect(resolveBlock, contains('videoUrl.rfind("fd://", 0) == 0'));

        final applyBlock = _extractBlock(
          src,
          'void ApplyCacheProfile(Session &s, const std::string &profile)',
          'if (profile == "live")',
        );
        expect(applyBlock, contains('if (profile == "local")'));
        expect(
          applyBlock,
          contains('SetPropertyBestEffort(s.handle, "demuxer-readahead-secs", "1");'),
        );
      },
    );

    test(
      '5. BiliPlayerPlugin.ets guards stale player before player.url = fd:// and avoids redundant clearPreloader() after tryAdoptPreloader',
      () {
        final src = _readRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        );

        final adoptBlock = _extractBlock(
          src,
          'const adopted: boolean = await this.tryAdoptPreloader(',
          'if (session.mpvHandle === 0 || session.mpvFailedOutput)',
        );
        expect(adoptBlock, contains('if (adopted) {\n      return true;\n    }'));
        expect(adoptBlock, isNot(contains('this.clearPreloader()')));

        final fdBlock = _extractBlock(
          src,
          'const file: fs.File = await fs.open(cleanPath, fs.OpenMode.READ_ONLY);',
          'private normalizeHeaders(',
        );
        expect(
          fdBlock,
          contains('(player !== session.videoPlayer && player !== session.audioPlayer)'),
        );
        final staleCheckIdx = fdBlock.indexOf(
          'if (player !== session.videoPlayer && player !== session.audioPlayer)',
        );
        final urlAssignIdx = fdBlock.indexOf("player.url = 'fd://' + String(file.fd);");
        expect(staleCheckIdx, isNonNegative);
        expect(urlAssignIdx, greaterThan(staleCheckIdx));
      },
    );

    test(
      '6. ohos_player_channel.dart & avsession_helper.dart reset retry counters and re-subscribe on create() / updateSession() success',
      () async {
        final playerChannelSrc = _readRepoFile(
          'ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart',
        );
        final createBlock = _extractBlock(
          playerChannelSrc,
          'static Future<OhosPlayerSessionHandle?> create({',
          'static Future<void> open({',
        );
        expect(
          createBlock,
          contains(
            'if (_eventsController?.hasListener == true &&\n          _nativeEventsSub == null &&\n          _eventsRetryTimer == null)',
          ),
        );
        expect(createBlock, contains('_eventsRetryAttempts = 0;'));
        expect(createBlock, contains('_ensureNativeEventsSubscription();'));

        final avSessionSrc = _readRepoFile('lib/utils/ohos/avsession_helper.dart');
        final updateBlock = _extractBlock(
          avSessionSrc,
          'static Future<bool> updateSession({',
          'static Future<bool> setBackgroundAudio(',
        );
        expect(
          updateBlock,
          contains(
            'if (_onCommand != null &&\n          _commandSub == null &&\n          _commandRetryTimer == null)',
          ),
        );
        expect(updateBlock, contains('_commandRetryAttempts = 0;'));
        expect(updateBlock, contains('_subscribeCommands();'));

        // Behavioral: OhosPlayerChannel.create() returns handle cleanly via mock channel.
        const playerChannel = MethodChannel('com.piliplus.harmony/player');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(playerChannel, (call) async {
              if (call.method == 'create') {
                return <String, Object>{'sessionId': 42, 'textureId': 7};
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(playerChannel, null);
        });
        final handle = await OhosPlayerChannel.create();
        expect(handle, isNotNull);
        expect(handle!.sessionId, 42);
        expect(handle.textureId, 7);
      },
    );

    test(
      '7. avmux_helper.dart attaches completionCompleter.future.ignore() to prevent unhandled async errors',
      () {
        final src = _readRepoFile('lib/utils/ohos/avmux_helper.dart');
        final idx = src.indexOf(
          'completionCompleter = Completer<Map<Object?, Object?>>();',
        );
        expect(idx, isNonNegative);
        final snippet = src.substring(idx, idx + 160);
        expect(snippet, contains('completionCompleter.future.ignore();'));
      },
    );

    test(
      '8. gallery_viewer.dart tracks _lastOrientation to update _padding on rotation while preserving lockTmpPadding/unlockTmpPadding',
      () {
        final src = _readRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        );
        expect(src, contains('Orientation? _lastOrientation;'));
        final depsBlock = _extractBlock(
          src,
          'void didChangeDependencies() {',
          'hideSystemBar();',
        );
        expect(
          depsBlock,
          contains(
            '(_lastOrientation != null && orientation != _lastOrientation)',
          ),
        );
        expect(depsBlock, contains('_padding = padding;'));
        expect(depsBlock, contains('_lastOrientation = orientation;'));
        expect(depsBlock, contains('lockTmpPadding(padding, orientation);'));
        expect(src, contains('unlockTmpPadding();'));
      },
    );
  });

  // =========================================================================
  // Wave AZ2: Auth, Token Refresh, WebView Security/Cookies & Deep-Link (8 tests)
  // =========================================================================
  group('Wave AZ2: Auth, Token Refresh, WebView Security/Cookies & Deep-Link (8 tests)', () {
    test(
      '9. account.dart refreshTokenIfNeeded({bool force = false}) returns Future<bool> and bypasses < 5 days check when force: true',
      () {
        final src = _readRepoFile('lib/utils/accounts/account.dart');
        final refreshApiBlock = _extractBlock(
          src,
          'Future<bool> refreshTokenIfNeeded({bool force = false}) {',
          'Future<bool> _doRefreshTokenIfNeeded({required bool force}) async {',
        );
        expect(refreshApiBlock, contains('_refreshInFlightForced'));
        expect(refreshApiBlock, contains('return refreshTokenIfNeeded(force: true);'));

        final doRefreshBlock = _extractBlock(
          src,
          'Future<bool> _doRefreshTokenIfNeeded({required bool force}) async {',
          'final refreshToken = await RefreshHttp.refreshToken(this);',
        );
        expect(
          doRefreshBlock,
          contains('if (force) {\n        if (_refresh == null || _refresh!.isEmpty) return false;\n      } else {'),
        );
        expect(doRefreshBlock, contains('if (expiresInDays >= 5) return false;'));
      },
    );

    test(
      '10. mine/controller.dart & login_utils.dart capture account = Accounts.main, guard identical(Accounts.main, account), and force-refresh + retry before logout',
      () {
        final mineSrc = _readRepoFile('lib/pages/mine/controller.dart');
        final queryBlock = _extractBlock(
          mineSrc,
          'Future<void> queryUserInfo() async {',
          'void _onLogoutMain(Account account) {',
        );
        expect(queryBlock, contains('final account = Accounts.main;'));
        expect(
          RegExp(r'!identical\(Accounts\.main,\s*account\)')
              .allMatches(queryBlock)
              .length,
          greaterThanOrEqualTo(3),
        );
        expect(queryBlock, contains('account.refreshTokenIfNeeded(force: true)'));
        expect(queryBlock, contains('_onLogoutMain(account);'));

        final loginUtilsSrc = _readRepoFile('lib/utils/login_utils.dart');
        final loginMainBlock = _extractBlock(
          loginUtilsSrc,
          'static Future<void> onLoginMain() async {',
          'if (res case Success(:final response)) {',
        );
        expect(loginMainBlock, contains('final account = Accounts.main;'));
        expect(
          RegExp(r'if \(!identical\(Accounts\.main,\s*account\)\) return;')
              .allMatches(loginMainBlock)
              .length,
          greaterThanOrEqualTo(3),
        );
        expect(loginMainBlock, contains('account.refreshTokenIfNeeded(force: true)'));
      },
    );

    test(
      '11. login_utils.dart uses unconditional https:// cookieUrl, clearBeforeSet/_needsClearBeforeSet, and Android _webCookieDirty in needsLazyWebViewInit',
      () {
        final src = _readRepoFile('lib/utils/login_utils.dart');
        expect(src, contains('static bool _webCookieDirty = Platform.isAndroid;'));
        expect(src, contains('static bool _needsClearBeforeSet = false;'));

        final lazyBlock = _extractBlock(
          src,
          'static bool get needsLazyWebViewInit {',
          'static void markOhosWebCookieDirty()',
        );
        expect(lazyBlock, contains('if (Platform.isAndroid)'));
        expect(
          lazyBlock,
          contains('(_webCookieDirty || _webViewReadyInFlight != null)'),
        );

        final setCookieBlock = _extractBlock(
          src,
          'static FutureOr setWebCookie({',
          'static Future<void> _applyWebCookie({',
        );
        expect(setCookieBlock, contains('bool clearBeforeSet = false,'));
        expect(
          setCookieBlock,
          contains('final shouldClear = clearBeforeSet || _needsClearBeforeSet;'),
        );

        final implBlock = _extractBlock(
          src,
          'static Future<void> _applyWebCookieImpl({',
          'static Future<void> onLoginMain() async {',
        );
        expect(
          implBlock,
          contains("final cookieUrl = 'https://\${host.isNotEmpty ? host : 'bilibili.com'}';"),
        );
        expect(implBlock, contains('if (clearBeforeSet) {\n      await webManager.deleteAllCookies()'));
      },
    );

    test(
      '12. login/controller.dart parses cookies with ; + first = preserving commas, backfills DedeUserID from mid, and rejects mid <= 0',
      () {
        // Behavioral: validateCookie splits on ';' + first '=' and preserves commas & '=' in values.
        final parsed = LoginPageController.validateCookie(
          'SESSDATA=abc,123=xyz; bili_jct=csrf_token; bad_entry; DedeUserID=42',
        );
        expect(parsed, contains('SESSDATA=abc,123=xyz'));
        expect(parsed, contains('bili_jct=csrf_token'));
        expect(parsed, contains('DedeUserID=42'));
        expect(parsed, isNot(contains('bad_entry')));

        final src = _readRepoFile('lib/pages/login/controller.dart');
        final parseBlock = _extractBlock(
          src,
          'static Map<String, String> _parseCookieMap(String rawCookie) {',
          'static String validateCookie(',
        );
        expect(parseBlock, contains("sanitized.split(';')"));
        expect(parseBlock, contains("final eqIndex = item.indexOf('=');"));

        final cookieLoginBlock = _extractBlock(
          src,
          'Future<void> loginByCookie() async {',
          'await _persistAndBindAccount(',
        );
        expect(cookieLoginBlock, contains("validCookies['DedeUserID'] = respMid;"));
        expect(cookieLoginBlock, contains('if (mid == null || mid <= 0)'));
        expect(cookieLoginBlock, contains("value.replaceAll(',', '%2C')"));
      },
    );

    test(
      '13. accounts.dart importJsonAccount validates Map entries and strips conflicting AccountType from existing accounts',
      () {
        final src = _readRepoFile('lib/utils/accounts.dart');
        final importBlock = _extractBlock(
          src,
          'static Future<void> importJsonAccount(Map<String, dynamic> json) async {',
          'await Accounts.account.putAll(res);',
        );
        expect(
          importBlock,
          contains("if (value is! Map || value['cookies'] is! Map) continue;"),
        );
        expect(importBlock, contains('imported.type.removeWhere(claimedTypes.contains);'));
        expect(importBlock, contains('existing.type.removeAll(claimedTypes);'));
        expect(importBlock, contains('await Accounts.account.putAll(modified);'));
      },
    );

    test(
      '14. wbi_sign.dart compares cache rotation date in UTC+8 Beijing time (.toUtc().add(const Duration(hours: 8)))',
      () async {
        final src = _readRepoFile('lib/utils/wbi_sign.dart');
        final block = _extractBlock(
          src,
          'static FutureOr<String> getWbiKeys() {',
          'static Future<Map<String, Object>> makSign(',
        );
        expect(
          block,
          contains('final nowBjt = nowDate.toUtc().add(const Duration(hours: 8));'),
        );
        expect(
          block,
          contains('.toUtc().add(const Duration(hours: 8));'),
        );
        expect(block, contains('cachedBjt.year == nowBjt.year'));
        expect(block, contains('cachedBjt.month == nowBjt.month'));
        expect(block, contains('cachedBjt.day == nowBjt.day'));

        // Behavioral: same UTC+8 calendar day hits local cache synchronously.
        await GStorage.localCache.put(LocalCacheKey.mixinKey, 'az_bjt_key');
        await GStorage.localCache.put(
          LocalCacheKey.timeStamp,
          DateTime.now().millisecondsSinceEpoch,
        );
        final key = WbiSign.getWbiKeys();
        expect(key, 'az_bjt_key');
      },
    );

    test(
      '15. webview/view.dart enforces subframe scheme check before !isForMainFrame, dark/transparent settings, conditional Ajax intercept, download guards, and embedded routeObserver skip',
      () {
        final src = _readRepoFile('lib/pages/webview/view.dart');

        // Embedded widget.url != null skips routeObserver subscription.
        final initBlock = _extractBlock(
          src,
          'void initState() {',
          'void _cleanupWebViewController()',
        );
        expect(initBlock, contains('final isEmbedded = widget.url != null;'));
        expect(initBlock, contains('if (!isEmbedded) {'));
        expect(initBlock, contains('routeObserver.subscribe(this, route);'));

        // Settings: no clearCache: true, no transparentBackground: true (BA1), ForceDark.AUTO + algorithmicDarkeningAllowed + conditional Ajax intercept.
        final settingsBlock = _extractBlock(
          src,
          'initialSettings: InAppWebViewSettings(',
          'initialUrlRequest:',
        );
        expect(settingsBlock, isNot(contains('clearCache: true')));
        expect(settingsBlock, isNot(contains('transparentBackground: true')));
        expect(settingsBlock, contains('forceDark: ForceDark.AUTO,'));
        expect(settingsBlock, contains('algorithmicDarkeningAllowed: true,'));
        expect(
          settingsBlock,
          contains('useShouldInterceptAjaxRequest: widget.title != null,'),
        );

        // Download request guards: http/https scheme & contentLength > 0.
        final downloadBlock = _extractBlock(
          src,
          'onDownloadStartRequest:',
          'shouldInterceptAjaxRequest:',
        );
        expect(
          downloadBlock,
          contains("downloadScheme != 'http' &&\n                              downloadScheme != 'https'"),
        );
        expect(downloadBlock, contains('contentLength > 0'));

        // Subframe scheme check inside !navigationAction.isForMainFrame.
        final navBlock = _extractBlock(
          src,
          'shouldOverrideUrlLoading:',
          '/// Opens a GTK menu',
        );
        expect(navBlock, contains('if (!navigationAction.isForMainFrame)'));
        expect(navBlock, contains('_allowedSubframeSchemes.contains(scheme)'));
      },
    );

    test(
      '16. app_scheme.dart & url_utils.dart route browser Bilibili URLs, honor Pref.openInBrowser, parse video av/bv + part, and enforce redirect host allowlist + Uri.encodeFull fallback',
      () async {
        final schemeSrc = _readRepoFile('lib/utils/app_scheme.dart');
        final videoBlock = _extractBlock(
          schemeSrc,
          "case 'video':",
          "case 'live':",
        );
        expect(videoBlock, contains('IdUtils.matchAvorBv(input: path)'));
        expect(
          videoBlock,
          contains("queryParameters['p'] ??"),
        );
        expect(
          videoBlock,
          contains("'\${parsedPage + 1}'"),
        );

        final browserBlock = _extractBlock(
          schemeSrc,
          "case 'browser':",
          'case bilibili_m:',
        );
        expect(browserBlock, contains('if (_isBiliOrShortLinkHost(parsed.host))'));
        expect(browserBlock, contains('if (Pref.openInBrowser)'));

        final urlUtilsSrc = _readRepoFile('lib/utils/url_utils.dart');
        expect(urlUtilsSrc, contains('_allowedRedirectDomains'));
        expect(urlUtilsSrc, contains('!_isAllowedRedirectHost(parsed.host)'));
        expect(
          urlUtilsSrc,
          contains('Uri.tryParse(location) ?? Uri.tryParse(Uri.encodeFull(location))'),
        );

        // Behavioral: non-allowlisted redirect host is rejected without network I/O.
        expect(
          await UrlUtils.parseRedirectUrl('https://evil.example.com/short'),
          isNull,
        );
        expect(
          await UrlUtils.parseRedirectUrl('https://bilibili.com.evil.org/x'),
          isNull,
        );
      },
    );
  });

  // =========================================================================
  // Wave AZ3: gRPC HTTP/2 Trailer Fix, Multi-Account CSRF/Cookies & RetryInterceptor (7 tests)
  // =========================================================================
  group('Wave AZ3: gRPC HTTP/2 Trailer Fix, Multi-Account CSRF/Cookies & RetryInterceptor (7 tests)', () {
    test(
      '17. grpc_req.dart, player_unite_grpc.dart, and grpc_headers.dart use Request.http11Dio, identity accept-encoding, responseBytesDecoder, and grpc-accept-encoding',
      () {
        final grpcReqSrc = _readRepoFile('lib/grpc/grpc_req.dart');
        expect(grpcReqSrc, contains('await Request.http11Dio.post<Uint8List>('));
        expect(grpcReqSrc, contains("headers: const {'accept-encoding': 'identity'}"));
        expect(grpcReqSrc, contains('Request.responseBytesDecoder('));

        final uniteSrc = _readRepoFile('lib/bili_stream/player_unite_grpc.dart');
        expect(uniteSrc, contains('await Request.http11Dio'));
        expect(uniteSrc, contains("headers: const {'accept-encoding': 'identity'}"));
        expect(uniteSrc, contains('Request.responseBytesDecoder('));

        final headersSrc = _readRepoFile('lib/utils/accounts/grpc_headers.dart');
        expect(headersSrc, contains("'grpc-accept-encoding': 'gzip,identity',"));
        expect(headersSrc, isNot(contains('gzip-accept-encoding')));
      },
    );

    test(
      '18. api_type.dart maps gRPC endpoints to AccountType.heartbeat and searchArchive to AccountType.recommend',
      () {
        final heartbeat = ApiType.apiTypeSet[AccountType.heartbeat]!;
        final recommend = ApiType.apiTypeSet[AccountType.recommend]!;

        for (final ep in <String>[
          GrpcUrl.mainList,
          GrpcUrl.detailList,
          GrpcUrl.foldList,
          GrpcUrl.dialogList,
          GrpcUrl.dmSegMobile,
          GrpcUrl.dmView,
          GrpcUrl.view,
        ]) {
          expect(
            heartbeat,
            contains('${HttpString.appBaseUrl}$ep'),
            reason: 'Expected $ep in AccountType.heartbeat',
          );
        }

        expect(
          recommend,
          contains('${HttpString.appBaseUrl}${GrpcUrl.searchArchive}'),
        );
      },
    );

    test(
      '19. account_mgr.dart overlays explicit per-request cookies on attempt 0 while retries (_rt) and redirects (_rd) prefer fresh cookieJar',
      () async {
        final account = _createTestAccount(sessdata: 'jar_fresh');

        final adapter = _ScriptedAdapter((options, attempt) async {
          return ResponseBody.fromString('ok', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(AccountManager());

        // Attempt 0: explicit header cookie overrides jar value.
        await dio.get<String>(
          'https://api.bilibili.com/x/web-interface/nav',
          options: Options(
            headers: const <String, dynamic>{
              HttpHeaders.cookieHeader: 'SESSDATA=explicit_override; extra_k=1',
            },
            extra: <String, dynamic>{'account': account, 'silent': true},
          ),
        );

        // Retry (_rt: 1): fresh jar cookie overrides stale header cookie.
        await dio.get<String>(
          'https://api.bilibili.com/x/web-interface/nav',
          options: Options(
            headers: const <String, dynamic>{
              HttpHeaders.cookieHeader: 'SESSDATA=stale_retry; extra_k=2',
            },
            extra: <String, dynamic>{
              'account': account,
              '_rt': 1,
              'silent': true,
            },
          ),
        );

        // Redirect (_rd: true): fresh jar cookie overrides stale header cookie.
        await dio.get<String>(
          'https://api.bilibili.com/x/web-interface/nav',
          options: Options(
            headers: const <String, dynamic>{
              HttpHeaders.cookieHeader: 'SESSDATA=stale_redirect; extra_k=3',
            },
            extra: <String, dynamic>{
              'account': account,
              '_rd': true,
              'silent': true,
            },
          ),
        );

        expect(adapter.captured, hasLength(3));
        expect(
          adapter.captured[0].headers[HttpHeaders.cookieHeader],
          contains('SESSDATA=explicit_override'),
        );
        expect(
          adapter.captured[0].headers[HttpHeaders.cookieHeader],
          contains('bili_jct=jar_csrf'),
        );
        expect(
          adapter.captured[1].headers[HttpHeaders.cookieHeader],
          contains('SESSDATA=jar_fresh'),
        );
        expect(
          adapter.captured[2].headers[HttpHeaders.cookieHeader],
          contains('SESSDATA=jar_fresh'),
        );
      },
    );

    test(
      '20. account_mgr.dart exposes static saveResponseCookies and http/init.dart wires it into RetryInterceptor.onRedirectResponse',
      () {
        final mgrSrc = _readRepoFile(
          'lib/utils/accounts/account_manager/account_mgr.dart',
        );
        expect(
          mgrSrc,
          contains('static Future<void> saveResponseCookies(Response response) async {'),
        );

        final initSrc = _readRepoFile('lib/http/init.dart');
        expect(
          initSrc,
          contains('onRedirectResponse: AccountManager.saveResponseCookies,'),
        );
      },
    );

    test(
      '21. http/dynamics.dart, http/reply.dart, and http/live.dart bind Accounts.heartbeat + extra account in dynamicDetail, replyReplyList, liveTraceE, and liveTraceX',
      () {
        final dynSrc = _readRepoFile('lib/http/dynamics.dart');
        final dynDetailBlock = _extractBlock(
          dynSrc,
          'static Future<LoadingState<DynamicItemModel>> dynamicDetail({',
          'if (res.data case {',
        );
        expect(dynDetailBlock, contains('final account = Accounts.heartbeat;'));
        expect(dynDetailBlock, contains("Options(extra: {'account': account})"));

        final replySrc = _readRepoFile('lib/http/reply.dart');
        final replyReplyBlock = _extractBlock(
          replySrc,
          'static Future<LoadingState<ReplyReplyData>> replyReplyList({',
          'if (res.data',
        );
        expect(replyReplyBlock, contains('final account = Accounts.heartbeat;'));
        expect(replyReplyBlock, contains("Options(extra: {'account': account})"));

        final liveSrc = _readRepoFile('lib/http/live.dart');
        final traceEBlock = _extractBlock(
          liveSrc,
          'static Future<LoadingState<LiveTraceResp>> liveTraceE({',
          'static Future<LoadingState<LiveTraceResp>> liveTraceX({',
        );
        expect(traceEBlock, contains("'csrf': heartbeat.csrf,"));
        expect(
          traceEBlock,
          contains("options: Options(extra: {'account': heartbeat, 'silent': true})"),
        );

        final traceXBlock = _extractBlock(
          liveSrc,
          'static Future<LoadingState<LiveTraceResp>> liveTraceX({',
          'return Error(',
        );
        expect(traceXBlock, contains("'csrf': heartbeat.csrf,"));
        expect(
          traceXBlock,
          contains("options: Options(extra: {'account': heartbeat, 'silent': true})"),
        );
      },
    );

    test(
      '22. retry_interceptor.dart persists 3xx Set-Cookie via onRedirectResponse before following redirect',
      () async {
        final account = _createTestAccount(sessdata: 'initial_sess');
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            return ResponseBody.fromString(
              '',
              302,
              headers: <String, List<String>>{
                HttpHeaders.locationHeader: <String>[
                  'https://api.bilibili.com/x/redirected',
                ],
                HttpHeaders.setCookieHeader: <String>[
                  'SESSDATA=rotated_on_302; Path=/; Domain=.bilibili.com',
                ],
              },
            );
          }
          return ResponseBody.fromString('final_ok', 200);
        });

        final dio = Dio(
          BaseOptions(
            validateStatus: (status) =>
                status != null && status >= 200 && status < 300,
          ),
        )..httpClientAdapter = adapter;
        dio.interceptors
          ..add(
            RetryInterceptor(
              dio,
              1,
              10,
              onRedirectResponse: AccountManager.saveResponseCookies,
            ),
          )
          ..add(AccountManager());

        final res = await dio.get<String>(
          'https://api.bilibili.com/x/start',
          options: Options(
            extra: <String, dynamic>{'account': account, 'silent': true},
          ),
        );

        expect(res.statusCode, 200);
        expect(res.data, 'final_ok');
        expect(adapter.captured, hasLength(2));
        expect(
          adapter.captured[1].headers[HttpHeaders.cookieHeader],
          contains('SESSDATA=rotated_on_302'),
        );
      },
    );

    test(
      '23. retry_interceptor.dart gates connectionError retries on isIdempotent and http/init.dart cancels _webCookieSyncTimer cleanly',
      () async {
        final adapter = _ScriptedAdapter((options, attempt) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 10));

        // Non-idempotent POST must NOT retry on connectionError.
        await expectLater(
          dio.post<String>('https://api.bilibili.com/x/non-idempotent'),
          throwsA(isA<DioException>()),
        );
        expect(adapter.captured, hasLength(1));

        // Idempotent GET retries on connectionError.
        adapter.captured.clear();
        await expectLater(
          dio.get<String>('https://api.bilibili.com/x/idempotent'),
          throwsA(isA<DioException>()),
        );
        expect(adapter.captured.length, greaterThan(1));

        final initSrc = _readRepoFile('lib/http/init.dart');
        expect(initSrc, contains('static Timer? _webCookieSyncTimer;'));
        expect(initSrc, contains('_webCookieSyncTimer?.cancel();'));
        expect(initSrc, contains('_webCookieSyncTimer = null;'));
      },
    );
  });

  // =========================================================================
  // Wave AZ4: Player Core (7 tests)
  // =========================================================================
  group('Wave AZ4: Player Core — Seek Preview UAF, Stacked PiP, Brightness Restore, Loudness & Local Danmaku (7 tests)', () {
    test(
      '24. pl_player/controller.dart & widgets.dart use image.clone(), debugDisposed, retainHandle, and _replaceImage disposal to prevent UAF',
      () {
        final ctrlSrc = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final getPreviewBlock = _extractBlock(
          ctrlSrc,
          'ui.Image? getPreviewImage(String url) {',
          'bool storePreviewImage(',
        );
        expect(getPreviewBlock, contains('if (image.debugDisposed)'));
        expect(getPreviewBlock, contains('return image.clone();'));

        final storePreviewBlock = _extractBlock(
          ctrlSrc,
          'bool storePreviewImage(',
          'void updatePreviewIndex(',
        );
        expect(storePreviewBlock, contains('bool retainHandle = false,'));
        expect(storePreviewBlock, contains('image.debugDisposed'));
        expect(
          storePreviewBlock,
          contains('final stored = retainHandle ? image.clone() : image;'),
        );

        final widgetsSrc = _readRepoFile('lib/plugin/pl_player/view/widgets.dart');
        expect(widgetsSrc, contains('void _replaceImage(ui.Image? next) {'));
        expect(widgetsSrc, contains('_image?.dispose();'));
        expect(widgetsSrc, contains('retainHandle: keepForWidget,'));
        expect(widgetsSrc, contains('!_image!.debugDisposed'));
      },
    );

    test(
      '25. pl_player/widgets.dart & controller.dart use dynamic imgXLen/imgYLen, re-trigger updatePreviewIndex on getVideoShot success, and enforce 5s _videoShotRetryAfter cooldown',
      () {
        final widgetsSrc = _readRepoFile('lib/plugin/pl_player/view/widgets.dart');
        expect(widgetsSrc, contains('final int imgXLen = data.imgXLen;'));
        expect(widgetsSrc, contains('final int imgYLen = data.imgYLen;'));
        expect(widgetsSrc, contains('final imgXSize = _image!.width / widget.imgXLen;'));
        expect(widgetsSrc, contains('final imgYSize = _image!.height / widget.imgYLen;'));

        final ctrlSrc = _readRepoFile('lib/plugin/pl_player/controller.dart');
        expect(ctrlSrc, contains('_videoShotRetryAfter'));
        final getShotBlock = _extractBlock(
          ctrlSrc,
          'Future<void> getVideoShot() async {',
          'int _screenshotState = 0;',
        );
        expect(getShotBlock, contains('updatePreviewIndex(seekPosition.value);'));
        expect(
          getShotBlock,
          contains('_videoShotRetryAfter = DateTime.now().add(_videoShotRetryCooldown);'),
        );
      },
    );

    test(
      '26. pl_player/controller.dart seekTo clamps negative duration to Duration.zero and synchronizes via player?.seek(position)',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final seekBlock = _extractBlock(
          src,
          'Future<void> seekTo(Duration position, {bool precise = true}) async {',
          'void _syncDanmakuSpeed(',
        );
        expect(seekBlock, contains('if (position < Duration.zero) position = Duration.zero;'));
        expect(seekBlock, contains('await player?.seek(position);'));
      },
    );

    test(
      '27. pl_player/controller.dart calls _disableAutoEnterPip() on stacked dispose() and applies audioFilterExtras unconditionally for non-live media with volume or external audio',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/controller.dart');
        expect(
          src,
          contains(
            'if (!isLive && (volume != null || hasExternalAudio)) {\n      audioFilterExtras(volume, map: extras);\n    }',
          ),
        );

        final disposeBlock = _extractBlock(
          src,
          'if ((Platform.isAndroid || PlatformUtils.isOhos) && _playerCount <= 1) {',
          'return;',
        );
        expect(disposeBlock, contains('if (Platform.isAndroid) {\n          _disableAutoEnterPip();\n        }'));
      },
    );

    test(
      '28. pl_player/controller.dart, pl_player/view/view.dart, and video/view.dart track and restore usedAppBrightnessFallback on didPopNext/resumed/dispose',
      () {
        final ctrlSrc = _readRepoFile('lib/plugin/pl_player/controller.dart');
        expect(ctrlSrc, contains('bool usedAppBrightnessFallback = false;'));
        expect(ctrlSrc, contains('usedAppBrightnessFallback) {\n          usedAppBrightnessFallback = false;'));

        final playerViewSrc = _readRepoFile('lib/plugin/pl_player/view/view.dart');
        expect(playerViewSrc, contains('plPlayerController.usedAppBrightnessFallback = true;'));
        expect(playerViewSrc, contains('plPlayerController.usedAppBrightnessFallback) &&'));

        final videoViewSrc = _readRepoFile('lib/pages/video/view.dart');
        expect(
          RegExp(r'usedAppBrightnessFallback').allMatches(videoViewSrc).length,
          greaterThanOrEqualTo(4),
        );
        expect(
          videoViewSrc,
          contains('ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();'),
        );
      },
    );

    test(
      '29. pl_player/view/view.dart sets isBackgroundAudioOnly = true on paused/detached without background vid=no while preserving vertical frosted glass OSD capsules',
      () {
        final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
        final lifecycleBlock = _extractBlock(
          src,
          'if (state == .resumed) {',
          'void _cancelActiveGesture() {',
        );
        expect(lifecycleBlock, contains('else if (state == .paused || state == .detached)'));
        expect(lifecycleBlock, contains('plPlayerController.isBackgroundAudioOnly = true;'));
        expect(src, isNot(contains("'file-local-options/vid'")));

        // Vertical frosted glass OSD capsules preserved.
        final osdBlock = _extractBlock(
          src,
          'Widget _buildOsdPill(',
          'Radius.circular(2.5)',
        );
        expect(osdBlock, contains('ClipRRect('));
      },
    );

    test(
      '30. header_control.dart checks videoDetailCtr.entry instead of FileSource cast, and local/danmaku pass entryDirPath directly with LocalIntroController.playIndex autoPlay = true',
      () {
        final headerSrc = _readRepoFile('lib/pages/video/widgets/header_control.dart');
        expect(headerSrc, contains('!videoDetailCtr.entry.audioOnly'));
        expect(headerSrc, contains('videoDetailCtr.entry.mediaType != 1'));
        expect(headerSrc, contains('videoDetailCtr.entry.hasDashAudio'));
        expect(headerSrc, isNot(contains('dataSource as FileSource')));

        final localSrc = _readRepoFile(
          'lib/pages/video/introduction/local/controller.dart',
        );
        expect(localSrc, contains('bool autoPlay = true,'));
        expect(localSrc, contains('videoDetailCtr.autoPlay = true;'));

        final dmCtrlSrc = _readRepoFile('lib/pages/danmaku/controller.dart');
        expect(dmCtrlSrc, contains('String? entryDirPath;'));
        expect(dmCtrlSrc, contains('void reset(int cid, {String? entryDirPath})'));
        expect(dmCtrlSrc, contains('String? dir = entryDirPath;'));

        final dmViewSrc = _readRepoFile('lib/pages/danmaku/view.dart');
        expect(dmViewSrc, contains('final String? entryDirPath;'));
        expect(dmViewSrc, contains('widget.entryDirPath != oldWidget.entryDirPath'));
      },
    );
  });

  // =========================================================================
  // Wave AZ5: Subtitles, OHOS EDL, SponsorBlock & DLNA (8 tests)
  // =========================================================================
  group('Wave AZ5: Subtitles, OHOS EDL, SponsorBlock & DLNA (8 tests)', () {
    test(
      '31. SubtitleUtils.json2Vtt escapes <BGM>/<笑声>/&, collapses blank lines, sanitizes -->, and skips non-finite and to < from cues',
      () {
        final vtt = SubtitleUtils.json2Vtt(<Map<String, Object?>>[
          {
            'from': 1.0,
            'to': 3.5,
            'content': '<BGM> A & B\r\n\r\n\t\n<笑声> a --> b',
          },
          {'from': 5.0, 'to': 2.0, 'content': 'reversed-skip'},
          {'from': double.nan, 'to': 6.0, 'content': 'nan-skip'},
          {'from': 6.0, 'to': double.infinity, 'content': 'inf-skip'},
          {'from': 7.0, 'to': 8.0, 'content': '   \n\t  '},
        ]);

        expect(
          vtt,
          'WEBVTT\n\n'
          '00:00:01.000 --> 00:00:03.500\n'
          '&lt;BGM&gt; A &amp; B\n'
          '&lt;笑声&gt; a --&gt; b',
        );
        expect(vtt, isNot(contains('a --> b')));
        expect(vtt, isNot(contains('reversed-skip')));
        expect(vtt, isNot(contains('nan-skip')));
        expect(vtt, isNot(contains('inf-skip')));
      },
    );

    test(
      '32. SubtitleUtils.json2Srt sanitizes -->, collapses blank lines, skips non-finite/reversed/empty cues, and renumbers sequentially',
      () {
        final srt = SubtitleUtils.json2Srt(<Map<String, Object?>>[
          {'from': 10.0, 'to': 5.0, 'content': 'reversed'},
          {'from': 1.0, 'to': 2.0, 'content': 'Line 1\n\n\nLine 2 --> end'},
          {'from': double.infinity, 'to': 3.0, 'content': 'inf'},
          {'from': 3.0, 'to': 4.5, 'content': '<BGM> raw ok'},
        ]);

        expect(
          srt,
          '1\n'
          '00:00:01,000 --> 00:00:02,000\n'
          'Line 1\n'
          'Line 2 -- > end\n\n'
          '2\n'
          '00:00:03,000 --> 00:00:04,500\n'
          '<BGM> raw ok',
        );
      },
    );

    test(
      '33. OHOS SubtitleParser decodes &amp; last preventing double-unescape, decodes &#39;/&apos;, and drops end < start cues',
      () {
        const vtt = 'WEBVTT\n\n'
            '00:00:01.000 --> 00:00:03.000\n'
            '&amp;lt;literal&amp;gt; it&#39;s &apos;fine&apos; <i>italic</i>\n\n'
            '00:00:05.000 --> 00:00:04.000\n'
            'reversed cue must drop\n';

        final cues = SubtitleParser.parse(vtt);
        expect(cues, hasLength(1));
        expect(cues.first.text, "&lt;literal&gt; it's 'fine' italic");
        expect(
          SubtitleParser.lookup(cues, const Duration(seconds: 2)).first,
          "&lt;literal&gt; it's 'fine' italic",
        );
      },
    );

    test(
      '34. OHOS SubtitleParser strips ASS drawing mode \\p1..\\p0 coordinates while preserving \\pos text',
      () {
        const ass = '[Script Info]\n'
            '[Events]\n'
            'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n'
            'Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\pos(100,200)}Visible{\\p1}m 0 0 l 100 0 100 100{\\p0} Text\n'
            'Dialogue: 0,0:00:05.00,0:00:03.00,Default,,0,0,0,,Reversed ASS must drop\n';

        final cues = SubtitleParser.parse(ass);
        expect(cues, hasLength(1));
        expect(cues.first.text, 'Visible Text');
      },
    );

    test(
      '35. OHOS parseMediaUri splits DASH edl:// with !new_stream into (video, audio) while passing multi-segment durl edl:// intact',
      () {
        const vUrl = 'https://cdn.example/v.m4s?a=1;b=2';
        const aUrl = 'https://cdn.example/a.m4s?c=3';
        const dashEdl =
            'edl://!no_chapters;%${vUrl.length}%$vUrl;!new_stream;!no_chapters;%${aUrl.length}%$aUrl';

        final parsedDash = parseMediaUri(dashEdl);
        expect(parsedDash.isEdl, isTrue);
        expect(parsedDash.videoUrl, vUrl);
        expect(parsedDash.audioUrl, aUrl);

        // Multi-segment sequential durl (no !new_stream) must remain intact.
        const seg1 = 'https://cdn.example/seg1.flv';
        const seg2 = 'https://cdn.example/seg2.flv';
        const durlEdl =
            'edl://!no_chapters;%${seg1.length}%$seg1;%${seg2.length}%$seg2';

        final parsedDurl = parseMediaUri(durlEdl);
        expect(parsedDurl.isEdl, isTrue);
        expect(parsedDurl.videoUrl, durlEdl);
        expect(parsedDurl.audioUrl, isEmpty);
      },
    );

    test(
      '36. video/controller.dart strips UTF-8 BOM (\\uFEFF) in _decodeJsonSubtitleToVtt and clears postList in onReset()',
      () {
        final src = _readRepoFile('lib/pages/video/controller.dart');
        expect(
          src,
          contains(r"decoded = jsonDecode(raw.startsWith('\uFEFF') ? raw.substring(1) : raw);"),
        );

        final resetIdx = src.indexOf('postList.clear();');
        expect(resetIdx, isNonNegative);
        final resetSnippet = src.substring(resetIdx, resetIdx + 160);
        expect(resetSnippet, contains('resetBlock();'));
      },
    );

    test(
      '37. block_mixin.dart handles overlapping segments with skipped guard, guards getFirstSegment initialPos/end > pos, and audio controllers wire resetBlock/initSkip/OfflineAudioController.timeLength',
      () {
        final blockSrc = _readRepoFile('lib/pages/sponsor_block/block_mixin.dart');
        final posBlock = _extractBlock(
          blockSrc,
          'void _onPosChanged(Duration position) {',
          'void _applyParsedSegments(',
        );
        expect(posBlock, contains('var skipped = false;'));
        expect(posBlock, contains('if (skipped) continue;'));
        expect(posBlock, contains('skipped = true;'));

        final firstSegBlock = _extractBlock(
          blockSrc,
          'Duration? getFirstSegment([int pos = 0]) {',
          'void onClose()',
        );
        expect(firstSegBlock, contains('final initialPos = pos;'));
        expect(firstSegBlock, contains('if (end > pos &&'));
        expect(firstSegBlock, contains('return pos > initialPos ? Duration(milliseconds: pos) : null;'));

        final baseAudioSrc = _readRepoFile('lib/pages/audio/base_controller.dart');
        final openBlock = _extractBlock(
          baseAudioSrc,
          'Future<void> onOpenMedia(',
          'void updatePlaybackState(',
        );
        expect(openBlock, contains('unawaited(initSkip());'));
        final durationBlock = _extractBlock(
          baseAudioSrc,
          'stream.duration.listen((duration) {',
          'stream.playing.listen(',
        );
        expect(durationBlock, contains('unawaited(initSkip());'));

        final onlineAudioSrc = _readRepoFile('lib/pages/audio/online_controller.dart');
        expect(onlineAudioSrc, contains('else if (enableBlock) {\n      resetBlock();\n    }'));

        final offlineAudioSrc = _readRepoFile('lib/pages/audio/offline_controller.dart');
        final timeLenBlock = _extractBlock(
          offlineAudioSrc,
          'int? get timeLength {',
          'return audioItem.value?.totalTimeMilli;',
        );
        expect(timeLenBlock, contains('player?.state.duration'));
        expect(timeLenBlock, contains('return audioItem.value?.totalTimeMilli;'));
      },
    );

    test(
      '38. dlna/view.dart strips XML 1.0 control chars, gates same-device casting with _castingKey == key, and guards previous device pause with identical(prevDevice, device)',
      () {
        final src = _readRepoFile('lib/pages/dlna/view.dart');
        expect(src, contains(r"r'[\x00-\x08\x0B\x0C\x0E-\x1F]'"));
        expect(src, contains('.replaceAll(\n    _xmlControlCharRe,'));

        final tapBlock = _extractBlock(
          src,
          'onTap: () async {',
          'if (_castingKey == key) {\n                  _castingKey = null;\n                }',
        );
        expect(tapBlock, contains('if (_castingKey == key) return;'));
        expect(tapBlock, contains('!identical(prevDevice, device)'));
        expect(tapBlock, contains('prevKey != key'));
      },
    );
  });

  // =========================================================================
  // Wave AZ6: Offline Downloads (5 tests)
  // =========================================================================
  group('Wave AZ6: Offline Downloads (5 tests)', () {
    test(
      '39. download/detail/view.dart calls deleteDownload (not deletePage) and refreshes flagNotifier',
      () {
        final src = _readRepoFile('lib/pages/download/detail/view.dart');
        expect(src, contains('await downloadService.deleteDownload('));
        expect(src, contains('downloadService.flagNotifier.refresh();'));
        expect(src, isNot(contains('downloadService.deletePage(')));
      },
    );

    test(
      '40. download/downloading/view.dart passes removeList: true, removeQueue: true and refreshes flagNotifier',
      () {
        final src = _readRepoFile('lib/pages/download/downloading/view.dart');
        expect(
          RegExp(r'removeList:\s*true,\s*removeQueue:\s*true,')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
        expect(src, contains('_downloadService.flagNotifier.refresh();'));
      },
    );

    test(
      '41. download_service.dart preserves wasDownloading in deletePage, passes entry.cid/seasonId/epId in updatePlayInfo, and syncs totalBytes == 0',
      () {
        final src = _readRepoFile('lib/services/download/download_service.dart');

        final deletePageBlock = _extractBlock(
          src,
          'Future<void> deletePage({',
          'Future<void> cancelDownload({',
        );
        expect(
          deletePageBlock,
          contains('final wasDownloading = curDownload.value?.status.isDownloading ?? false;'),
        );
        expect(deletePageBlock, contains('downloadNext: wasDownloading,'));

        final playInfoBlock = _extractBlock(
          src,
          'Future<bool> updatePlayInfo(BiliDownloadEntryInfo entry) async {',
          'Future<bool> _downloadSubtitle(',
        );
        expect(playInfoBlock, contains('final cid = entry.cid;'));
        expect(playInfoBlock, contains('seasonId: entry.seasonId,'));
        expect(playInfoBlock, contains('epId: entry.ep?.episodeId,'));

        expect(
          RegExp(r'if \(entry\.totalBytes == 0 && entry\.downloadedBytes > 0\)')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );

    test(
      '42. download_service.dart _downloadSubtitle returns Future<bool> and only persists verified downloaded subtitles',
      () {
        final src = _readRepoFile('lib/services/download/download_service.dart');
        expect(src, contains('Future<bool> _downloadSubtitle('));

        final playInfoBlock = _extractBlock(
          src,
          'Future<bool> updatePlayInfo(BiliDownloadEntryInfo entry) async {',
          'Future<bool> _downloadSubtitle(',
        );
        expect(playInfoBlock, contains('final verified = <LocalSubtitle>['));
        expect(
          playInfoBlock,
          contains('if (results[i]) subtitles[i].toLocal(entry.entryDirPath),'),
        );
        expect(playInfoBlock, contains('if (verified.isNotEmpty) {\n            entry.subtitles = verified;'));
      },
    );

    test(
      '43. download_manager.dart attaches sink!.done error listener immediately after openWrite and FileSource.fromEntry handles null/empty typeTag fallback',
      () {
        final mgrSrc = _readRepoFile('lib/services/download/download_manager.dart');
        final openWriteIdx = mgrSrc.indexOf('openWrite(');
        expect(openWriteIdx, isNonNegative);
        final afterOpenWrite = mgrSrc.substring(openWriteIdx, openWriteIdx + 360);
        expect(afterOpenWrite, contains('sink!.done.then('));
        expect(afterOpenWrite, contains('onError:'));

        // Behavioral: FileSource.fromEntry falls back to preferedVideoQuality when typeTag is null or empty.
        final entryNullTag = BiliDownloadEntryInfo(
          mediaType: 2,
          hasDashAudio: true,
          audioOnly: false,
          isCompleted: true,
          totalBytes: 1000,
          downloadedBytes: 1000,
          title: 'Test',
          typeTag: null,
          cover: '',
          preferedVideoQuality: 80,
          qualityPithyDescription: '1080P',
          guessedTotalBytes: 1000,
          totalTimeMilli: 60000,
          danmakuCount: 0,
          timeUpdateStamp: 0,
          timeCreateStamp: 0,
          canPlayInAdvance: true,
          interruptTransformTempFile: false,
          avid: 123,
          bvid: 'BV1xx411c7mD',
        )..entryDirPath = '/tmp/entry1';

        final fsNull = FileSource.fromEntry(entryNullTag);
        expect(fsNull.videoSource, contains('80'));
        expect(fsNull.audioSource, isNotNull);
        expect(fsNull.audioSource, contains('80'));

        entryNullTag.typeTag = '';
        final fsEmpty = FileSource.fromEntry(entryNullTag);
        expect(fsEmpty.videoSource, contains('80'));
      },
    );
  });

  // =========================================================================
  // Wave AZ7: OHOS Avatar Upload, Route Guards, OLED Whisper Input & Settings/Fav (7 tests)
  // =========================================================================
  group('Wave AZ7: OHOS Avatar Upload, Route Guards, OLED Whisper Input & Settings/Fav (7 tests)', () {
    test(
      '44. member_profile/view.dart guards ImageCropper with !PlatformUtils.isOhos, cleans up temp files when !mounted, and applies OLED divider',
      () {
        final src = _readRepoFile('lib/pages/member_profile/view.dart');
        expect(src, contains('if (PlatformUtils.isMobile && !PlatformUtils.isOhos)'));
        expect(src, contains('ImageCropper.platform.cropImage('));
        expect(
          RegExp(r'if \(!mounted\) \{\s*if \(PlatformUtils\.isMobile\)|if \(!mounted\) \{\s*if \(imagePath != null\)')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(2),
        );
        expect(src, contains('final isPureBlack = theme.colorScheme.surface == Colors.black;'));
        expect(
          src,
          contains('theme.colorScheme.outlineVariant.withValues(alpha: 0.14)'),
        );
      },
    );

    test(
      '45. fav_search/controller.dart, article/view.dart, and article/controller.dart validate Get.arguments is Map, safeToInt, ArticleType, and _submittedKeyword',
      () {
        final favSearchSrc = _readRepoFile('lib/pages/fav_search/controller.dart');
        expect(
          favSearchSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(favSearchSrc, contains("safeToInt(args['type'])"));
        expect(favSearchSrc, contains("safeToInt(args['mediaId'])"));
        expect(favSearchSrc, contains('keyword: submittedKeyword,'));
        expect(favSearchSrc, isNot(contains('String _submittedKeyword')));

        final articleViewSrc = _readRepoFile('lib/pages/article/view.dart');
        expect(
          articleViewSrc,
          contains('final args = Get.arguments is Map ? Get.arguments as Map : const {};'),
        );
        expect(articleViewSrc, contains("args['type'] is ArticleType"));

        final articleCtrlSrc = _readRepoFile('lib/pages/article/controller.dart');
        expect(articleCtrlSrc, contains("args['type'] is ArticleType"));
        expect(articleCtrlSrc, contains('bool _isFaving = false;'));
        expect(articleCtrlSrc, contains('bool _isLiking = false;'));
      },
    );

    test(
      '46. fav_folder_sort/view.dart, fav_sort/view.dart, fav/view.dart, and article_list/widgets/item.dart use dataOrNull ?? const [], _isSubmitting double-pop guard, and null-safe item.id',
      () {
        final folderSortSrc = _readRepoFile('lib/pages/fav_folder_sort/view.dart');
        expect(folderSortSrc, contains('.loadingState.value.dataOrNull ?? const []'));
        expect(folderSortSrc, contains('bool _isSubmitting = false;'));
        expect(folderSortSrc, contains('if (_isSubmitting || !_allLoaded) return;'));

        final favSortSrc = _readRepoFile('lib/pages/fav_sort/view.dart');
        expect(favSortSrc, contains('.loadingState.value.dataOrNull ?? const []'));
        expect(favSortSrc, contains('bool _isSubmitting = false;'));
        expect(favSortSrc, contains('if (_isSubmitting || !_isCanonicalOrder) return;'));

        final favViewSrc = _readRepoFile('lib/pages/fav/view.dart');
        expect(favViewSrc, contains('.loadingState.value.dataOrNull'));
        expect(favViewSrc, contains('if (!mounted || _favController.isClosed) return;'));

        final articleItemSrc = _readRepoFile(
          'lib/pages/article_list/widgets/item.dart',
        );
        expect(articleItemSrc, contains('final targetId = dynIdStr ?? item.id?.toString();'));
        expect(articleItemSrc, contains('if (targetId == null) return;'));
        expect(articleItemSrc, contains("item.title ?? ''"));
      },
    );

    test(
      '47. whisper_detail/view.dart styles pure-black OLED input bar with surfaceContainerHigh and 0.5px top border',
      () {
        final src = _readRepoFile('lib/pages/whisper_detail/view.dart');
        expect(src, contains('final isPureBlack = theme.colorScheme.surface == Colors.black;'));
        expect(src, contains('? theme.colorScheme.surfaceContainerHigh'));
        expect(src, contains('width: 0.5,'));
        expect(src, contains('theme.colorScheme.outlineVariant.withValues(alpha: 0.2)'));
      },
    );

    test(
      '48. font_setting.dart & common_setting.dart guard save with _isSaving + try/catch and disable keepAlives (addAutomaticKeepAlives: false)',
      () {
        final fontSrc = _readRepoFile('lib/pages/setting/pages/font_setting.dart');
        final saveBlock = _extractBlock(
          fontSrc,
          'Future<void> _saveFontSetting() async {',
          'if (!popped) {',
        );
        expect(fontSrc, contains('bool _isSaving = false;'));
        expect(saveBlock, contains('if (_isSaving) return;'));
        expect(saveBlock, contains('_isSaving = true;'));
        expect(saveBlock, contains('try {'));
        expect(fontSrc, contains('addAutomaticKeepAlives: false,'));

        final commonSrc = _readRepoFile('lib/pages/setting/common_setting.dart');
        expect(commonSrc, contains('addAutomaticKeepAlives: false,'));
      },
    );

    test(
      '49. fav/pgc/controller.dart initializes empty target tab on move and guards mutations with _isUpdating',
      () {
        final src = _readRepoFile('lib/pages/fav/pgc/controller.dart');
        expect(src, contains('bool _isUpdating = false;'));
        expect(src, contains('if (seasonId == null || _isUpdating) return;'));
        expect(src, contains('if (_isUpdating) return;'));
        expect(src, contains('ctr.loadingState.value = Success(movedItems);'));
      },
    );

    test(
      '50. search_trending/view.dart, pgc_review/post/view.dart, settings_search/view.dart, and sponsor_block/view.dart close all local Rx fields in dispose()',
      () {
        final trendingSrc = _readRepoFile('lib/pages/search_trending/view.dart');
        expect(trendingSrc, contains('_scrollRatio.close();'));

        final reviewPostSrc = _readRepoFile('lib/pages/pgc_review/post/view.dart');
        expect(reviewPostSrc, contains('_score.close();'));
        expect(reviewPostSrc, contains('_shareFeed.close();'));
        expect(reviewPostSrc, contains('_enablePost.close();'));

        final settingsSearchSrc = _readRepoFile('lib/pages/settings_search/view.dart');
        expect(settingsSearchSrc, contains('_list.close();'));

        final sbViewSrc = _readRepoFile('lib/pages/sponsor_block/view.dart');
        expect(sbViewSrc, contains('_serverStatus.close();'));
        expect(sbViewSrc, contains('_userInfo.close();'));
      },
    );
  });

  // =========================================================================
  // Wave AZ8: Infinite Pagination Loops, Search Snapshot & Double-Submit (8 tests)
  // =========================================================================
  group('Wave AZ8: Infinite Pagination Loops, Search Snapshot & Double-Submit (8 tests)', () {
    test(
      '51. whisper_detail/controller.dart guards msgSeqno stagnation (nextSeqno >= prevSeqno -> isEnd = true) and empty pages',
      () {
        final src = _readRepoFile('lib/pages/whisper_detail/controller.dart');
        expect(src, contains('final prevSeqno = isRefresh ? null : msgSeqno;'));
        expect(src, contains('final nextSeqno = msgs.last.msgSeqno;'));
        expect(
          src,
          contains('if (prevSeqno != null && nextSeqno >= prevSeqno) {\n        isEnd = true;\n      }'),
        );
        expect(src, contains('} else {\n      isEnd = true;\n    }'));
      },
    );

    test(
      '52. msg_feed_top/{at_me,reply_me,sys_msg}/controller.dart guard cursor stagnation and null cursors with isEnd = true',
      () {
        for (final path in const <String>[
          'lib/pages/msg_feed_top/at_me/controller.dart',
          'lib/pages/msg_feed_top/reply_me/controller.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(src, contains('(nextId == null && nextTime == null)'), reason: path);
          expect(
            src,
            contains('(nextId == cursor && nextTime == cursorTime)'),
            reason: path,
          );
          expect(src, contains('isEnd = true;'), reason: path);
        }

        final sysSrc = _readRepoFile('lib/pages/msg_feed_top/sys_msg/controller.dart');
        expect(
          sysSrc,
          contains('if (nextCursor == null || nextCursor == cursor) {\n      isEnd = true;\n    }'),
        );
      },
    );

    test(
      '53. msg_feed_top/like_me/controller.dart guards cursor stagnation and preserves response.first without duplicating latest on loadMore',
      () {
        final src = _readRepoFile('lib/pages/msg_feed_top/like_me/controller.dart');
        final block = _extractBlock(
          src,
          'bool customHandleResponse(bool isRefresh, Success<MsgLikeData> response) {',
          'return true;',
        );
        expect(block, contains('(nextId == null && nextTime == null)'));
        expect(
          block,
          contains('(!isRefresh && nextId == cursor && nextTime == cursorTime)'),
        );
        expect(block, contains('isEnd = true;'));
        expect(block, contains('latest = response.first;'));
        expect(block, contains('total.insertAll(0, response.second);'));
      },
    );

    test(
      '54. member_opus/controller.dart, member_video/controller.dart, and pgc_review/child/controller.dart guard cursor/lastAid stagnation with isEnd = true',
      () {
        final opusSrc = _readRepoFile('lib/pages/member_opus/controller.dart');
        expect(opusSrc, contains('if (next.isNotEmpty && next != this.next)'));
        expect(opusSrc, contains('} else {\n      isEnd = true;\n    }'));

        final videoSrc = _readRepoFile('lib/pages/member_video/controller.dart');
        expect(
          videoSrc,
          contains('(nextLastAid == null || nextLastAid == prevLastAid)'),
        );
        expect(videoSrc, contains('isEnd = true;'));

        final pgcSrc = _readRepoFile('lib/pages/pgc_review/child/controller.dart');
        expect(
          pgcSrc,
          contains('if (nextCursor == null || nextCursor.isEmpty || nextCursor == next)'),
        );
        expect(pgcSrc, contains('isEnd = true;'));
      },
    );

    test(
      '55. member_favorite/controller.dart guards concurrent userFavFolder/userSubFolder loads, _refreshGen staleness, and empty pages setting favEnd/subEnd = true',
      () {
        final src = _readRepoFile('lib/pages/member_favorite/controller.dart');
        expect(src, contains('bool _isLoadingFav = false;'));
        expect(src, contains('bool _isLoadingSub = false;'));
        expect(src, contains('if (_isLoadingFav) return;'));
        expect(src, contains('if (_isLoadingSub) return;'));
        expect(src, contains('if (isClosed || gen != _refreshGen) return;'));
        expect(src, contains('favEnd.value = true;'));
        expect(src, contains('subEnd.value = true;'));
      },
    );

    test(
      '56. member_video_web/base/controller.dart locks jumpToPage on isLoading, and member_search/live_search snapshot _submittedKeyword + check data.total != null',
      () {
        final webVideoSrc = _readRepoFile(
          'lib/pages/member_video_web/base/controller.dart',
        );
        final jumpBlock = _extractBlock(
          webVideoSrc,
          'void jumpToPage(int page) {',
          'queryData();',
        );
        expect(jumpBlock, contains('if (isLoading) return;'));

        final memberSearchSrc = _readRepoFile(
          'lib/pages/member_search/child/controller.dart',
        );
        expect(memberSearchSrc, contains("String _submittedKeyword = '';"));
        expect(memberSearchSrc, contains('if (data.total != null)'));
        expect(memberSearchSrc, contains('_submittedKeyword = text;'));

        final liveSearchSrc = _readRepoFile(
          'lib/pages/live_search/child/controller.dart',
        );
        expect(liveSearchSrc, contains("String _submittedKeyword = '';"));
        expect(liveSearchSrc, contains('_submittedKeyword = text;'));
      },
    );

    test(
      '57. whisper_link_setting/controller.dart & common_whisper_controller.dart guard push/pin/mute/block/remove/clearUnread/deleteList against double-submit',
      () {
        final linkSrc = _readRepoFile(
          'lib/pages/whisper_link_setting/controller.dart',
        );
        expect(linkSrc, contains('bool _isUpdatingPush = false;'));
        expect(linkSrc, contains('bool _isUpdatingPin = false;'));
        expect(linkSrc, contains('bool _isUpdatingMute = false;'));
        expect(linkSrc, contains('bool _isUpdatingBlock = false;'));

        final commonSrc = _readRepoFile(
          'lib/pages/common/common_whisper_controller.dart',
        );
        expect(commonSrc, contains('final Set<int> _pendingRemoveIds = {};'));
        expect(commonSrc, contains('final Set<SessionId> _pendingTopIds = {};'));
        expect(commonSrc, contains('final Set<Int64> _pendingMuteIds = {};'));
        expect(commonSrc, contains('bool _isClearingUnread = false;'));
        expect(commonSrc, contains('bool _isDeletingList = false;'));
      },
    );

    test(
      '58. member/view.dart (_pendingReserveSids & _isLoadingFollowTime), member/controller.dart, and search/controller.dart guard mutations and submit against double-submit',
      () {
        final memberViewSrc = _readRepoFile('lib/pages/member/view.dart');
        expect(
          memberViewSrc,
          matches(
            RegExp(r'if \(sid == null \|\|\s*!_pendingReserveSids\.add\(sid\)\)'),
          ),
        );
        expect(memberViewSrc, contains('_pendingReserveSids.remove(sid);'));
        expect(memberViewSrc, contains('bool _isLoadingFollowTime = false;'));
        expect(memberViewSrc, contains('if (_isLoadingFollowTime) return;'));

        final memberCtrlSrc = _readRepoFile('lib/pages/member/controller.dart');
        expect(memberCtrlSrc, contains('bool _isBlocking = false;'));
        expect(memberCtrlSrc, contains('bool _isRemovingFan = false;'));
        expect(memberCtrlSrc, contains('bool _isAddingVipExp = false;'));

        final searchCtrlSrc = _readRepoFile('lib/pages/search/controller.dart');
        expect(searchCtrlSrc, contains('bool _isSubmitting = false;'));
        expect(searchCtrlSrc, contains('if (_isSubmitting) return;'));
      },
    );
  });
}
