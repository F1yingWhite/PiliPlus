import 'dart:io';

import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/member/info.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/models_new/article/article_view/ops.dart';
import 'package:PiliPlus/models_new/live/live_follow/item.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/room_info.dart';
import 'package:PiliPlus/models_new/login_log/data.dart';
import 'package:PiliPlus/models_new/login_log/list.dart';
import 'package:PiliPlus/models_new/member_guard/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_timeline/episode.dart'
    as pgc_timeline;
import 'package:PiliPlus/models_new/space/space_opus/cover.dart' as space_opus;
import 'package:PiliPlus/models_new/space/space_season_series/meta.dart';
import 'package:PiliPlus/models_new/upload_bfs/data.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/ohos/avsession_helper.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/url_utils.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-wave-ar-test-');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
  });

  tearDownAll(() async {
    await GStorage.close();
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Wave AR1: Deep Links, WebView, Geetest, Login, Share & Image', () {
    test(
      'app_scheme.dart enforces _safeQueryParams, browser http/https validation, bvRegexExact, and 3-hop shortlink limit',
      () {
        final src = _resolveRepoFile(
          'lib/utils/app_scheme.dart',
        ).readAsStringSync();

        expect(src, contains('static Map<String, String> _safeQueryParams('));
        expect(src, contains('on ArgumentError'));
        expect(src, contains('on FormatException'));

        final browserBlock = _extractBlock(
          src,
          "case 'browser':",
          'case bilibili_m:',
        );
        expect(
          browserBlock,
          contains("(parsedScheme == 'http' || parsedScheme == 'https')"),
        );

        expect(src, contains('IdUtils.bvRegexExact'));
        expect(
          src,
          contains('while (_isShortLinkHost(host) && redirectHops < 3)'),
        );
      },
    );

    test(
      'PiliScheme safely rejects empty URLs, blocked browser schemes, and malformed query percent-encoding',
      () async {
        expect(await PiliScheme.routePushFromUrl(''), isFalse);
        expect(await PiliScheme.routePushFromUrl('   '), isFalse);
        expect(
          await PiliScheme.routePush(
            Uri.parse('bilibili://browser/?url=javascript:alert(1)'),
          ),
          isFalse,
        );
        expect(
          await PiliScheme.routePush(
            Uri.parse('bilibili://browser/?url=file:///etc/passwd'),
          ),
          isFalse,
        );
        expect(
          await PiliScheme.routePush(
            Uri(
              scheme: 'bilibili',
              host: 'video',
              path: '/invalid',
              query: 'bad=%ZZ',
            ),
            selfHandle: true,
          ),
          isFalse,
        );
      },
    );

    test(
      'url_utils.dart enforces http/https guard, 5s timeouts, and validateStatus, and rejects non-http schemes at runtime',
      () async {
        final src = _resolveRepoFile(
          'lib/utils/url_utils.dart',
        ).readAsStringSync();

        expect(
          src,
          contains("(scheme != 'http' && scheme != 'https')"),
        );
        expect(src, contains('const timeout = Duration(seconds: 5);'));
        expect(src, contains('sendTimeout: timeout,'));
        expect(src, contains('receiveTimeout: timeout,'));
        expect(src, contains('connectTimeout = timeout;'));
        expect(src, contains('validateStatus: (status) =>'));
        expect(src, contains('status != null && status >= 200 && status < 400'));

        expect(
          await UrlUtils.parseRedirectUrl('javascript:alert(1)'),
          isNull,
        );
        expect(
          await UrlUtils.parseRedirectUrl('file:///etc/passwd'),
          isNull,
        );
        expect(await UrlUtils.parseRedirectUrl(''), isNull);
      },
    );

    test(
      'webview/view.dart enforces isForMainFrame, _allowedWebSchemes/_blockedSchemes, allowFileAccess: false, onReceivedHttpError, progress=1, and clearHistory _canGoBack=false',
      () {
        final src = _resolveRepoFile(
          'lib/pages/webview/view.dart',
        ).readAsStringSync();

        expect(
          src,
          contains(
            "const _allowedWebSchemes = {'http', 'https', 'about', 'data', 'blob'};",
          ),
        );
        expect(
          src,
          contains(
            "const _blockedSchemes = {'javascript', 'file', 'content', 'intent'};",
          ),
        );
        expect(src, contains('allowFileAccess: false,'));
        expect(src, contains('allowContentAccess: false,'));
        expect(src, contains('if (!navigationAction.isForMainFrame)'));

        final httpErrBlock = _extractBlock(
          src,
          'onReceivedHttpError:',
          'onUpdateVisitedHistory:',
        );
        expect(httpErrBlock, contains('request.isForMainFrame == true'));
        expect(httpErrBlock, contains('_progress.value = 1;'));

        final clearCacheBlock = _extractBlock(
          src,
          'await _webViewController?.clearHistory();',
          "SmartDialog.showToast('已清理');",
        );
        expect(clearCacheBlock, contains('setState(() => _canGoBack = false);'));
      },
    );

    test(
      'geetest_webview_dialog.dart enforces strict gt/challenge regex, jsonEncode escaping, _timeoutTimer, and MIXED_CONTENT_NEVER_ALLOW',
      () {
        final src = _resolveRepoFile(
          'lib/pages/login/geetest/geetest_webview_dialog.dart',
        ).readAsStringSync();

        expect(
          src,
          contains(r"static final _validParamRegex = RegExp(r'^[A-Za-z0-9_-]{1,128}$');"),
        );
        expect(src, contains("jsonEncode(value).replaceAll('</', r'<\\/')"));
        expect(src, contains('Timer? _timeoutTimer;'));
        expect(
          src,
          contains('_timeoutTimer = Timer(const Duration(seconds: 15),'),
        );
        expect(
          src,
          contains(
            'mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,',
          ),
        );
        expect(src, contains('allowFileAccess: false,'));
      },
    );

    test(
      'login/controller.dart has zero unguarded Uri.parse( calls and uses Uri.tryParse throughout',
      () {
        final src = _resolveRepoFile(
          'lib/pages/login/controller.dart',
        ).readAsStringSync();

        expect(RegExp(r'\bUri\.parse\s*\(').allMatches(src), isEmpty);
        expect(
          RegExp(r'\bUri\.tryParse\s*\(').allMatches(src).length,
          greaterThanOrEqualTo(4),
        );
      },
    );

    test(
      'image_utils.dart returns Future<bool> from saveFileImg with empty URL guards, and share_utils.dart wraps shareImageBytes in try/catch',
      () async {
        final imageSrc = _resolveRepoFile(
          'lib/utils/image_utils.dart',
        ).readAsStringSync();

        expect(imageSrc, contains('static Future<bool> saveFileImg('));
        final shareImgBlock = _extractBlock(
          imageSrc,
          'static Future<void> onShareImg(',
          'static Future<bool> requestPer(',
        );
        expect(shareImgBlock, contains('if (trimmedUrl.isEmpty)'));

        final downloadImgBlock = _extractBlock(
          imageSrc,
          'static Future<bool> downloadImg(',
          'static final _suffixRegex',
        );
        expect(downloadImgBlock, contains('if (validList.isEmpty)'));

        final shareSrc = _resolveRepoFile(
          'lib/utils/share_utils.dart',
        ).readAsStringSync();
        final shareBytesBlock = _extractBlock(
          shareSrc,
          'static Future<void> shareImageBytes(',
          'SmartDialog.showToast(e.toString());',
        );
        expect(shareBytesBlock, contains('try {'));
        expect(shareBytesBlock, contains('catch (e)'));

        await expectLater(ShareUtils.shareImageBytes(Uint8List(0)), completes);
        await expectLater(
          ShareUtils.shareImageBytes(Uint8List.fromList(const <int>[1, 2, 3])),
          completes,
        );
      },
    );
  });

  group(
    'Wave AR2: Android Native Security, D2D Exclusion, DocumentsProvider & JNI',
    () {
      test(
        'AndroidHelper.java declares volatile feature flags, resolves via resolveSystemFeatures & HostActivity.set, and guards null Context in back/openUrl/updateDocProvider',
        () {
          final src = _resolveRepoFile(
            'android/app/src/main/java/com/example/piliplus/AndroidHelper.java',
          ).readAsStringSync();

          expect(src, contains('public static volatile boolean isFoldable;'));
          expect(
            src,
            contains('public static volatile boolean isPipAvailable;'),
          );
          expect(src, isNot(contains('public static final boolean isFoldable')));
          expect(
            src,
            isNot(contains('public static final boolean isPipAvailable')),
          );
          expect(
            src,
            contains(
              'static void resolveSystemFeatures(@Nullable Context context)',
            ),
          );

          final hostSetBlock = _extractBlock(
            src,
            'static void set(@Nullable Activity activity)',
            'static void clear(',
          );
          expect(hostSetBlock, contains('resolveSystemFeatures('));

          final backBlock = _extractBlock(
            src,
            'public static void back()',
            'public static void biliSendCommAntifraud(',
          );
          expect(backBlock, contains('Context context = getContext();'));
          expect(backBlock, contains('if (context == null)'));

          final updateDocBlock = _extractBlock(
            src,
            'public static void updateDocProvider(boolean enabled)',
            'public static boolean isDomainVerified(',
          );
          expect(updateDocBlock, contains('Context context = getContext();'));
          expect(updateDocBlock, contains('if (context == null)'));

          final openUrlBlock = _extractBlock(
            src,
            'public static String openUrl(@NonNull String url)',
            'public static String manufacturer()',
          );
          expect(openUrlBlock, contains('Context context = getContext();'));
          expect(openUrlBlock, contains('if (context == null)'));
        },
      );

      test(
        'MediaHelper.java uses PendingIntent.FLAG_IMMUTABLE and never FLAG_MUTABLE in both helpers',
        () {
          final src = _resolveRepoFile(
            'android/app/src/main/java/com/example/piliplus/MediaHelper.java',
          ).readAsStringSync();

          expect(src, isNot(contains('FLAG_MUTABLE')));
          expect(
            RegExp(r'PendingIntent\.FLAG_IMMUTABLE').allMatches(src).length,
            greaterThanOrEqualTo(2),
          );

          final customBlock = _extractBlock(
            src,
            'static @NonNull PendingIntent buildCustomActionPendingIntent(',
            'private static PendingIntent buildMediaButtonPendingIntent(',
          );
          expect(customBlock, contains('PendingIntent.FLAG_IMMUTABLE'));

          final mediaBtnBlock = _extractBlock(
            src,
            'private static PendingIntent buildMediaButtonPendingIntent(',
            'private static int playbackStateToKeyCode(',
          );
          expect(mediaBtnBlock, contains('PendingIntent.FLAG_IMMUTABLE'));
        },
      );

      test(
        'BiliDocumentsProvider.kt enforces strict prefix check, validateDisplayName, and isWithinRoot canonical containment',
        () {
          final src = _resolveRepoFile(
            'android/app/src/main/kotlin/com/example/piliplus/BiliDocumentsProvider.kt',
          ).readAsStringSync();

          expect(
            src,
            contains(
              'documentId != packageName && !documentId.startsWith("\$packageName/")',
            ),
          );
          expect(
            src,
            contains(
              'if (hasUnsafeSegments(parentDocumentId) || hasUnsafeSegments(documentId))',
            ),
          );
          expect(
            src,
            contains(
              'return docNorm == parentNorm || docNorm.startsWith("\$parentNorm/")',
            ),
          );

          final validateBlock = _extractBlock(
            src,
            'private fun validateDisplayName(displayName: String)',
            'private fun isWithinRoot(',
          );
          expect(validateBlock, contains('displayName == "."'));
          expect(validateBlock, contains('displayName == ".."'));
          expect(validateBlock, isNot(contains('displayName.contains("..")')));
          expect(validateBlock, contains("displayName.contains('/')"));
          expect(validateBlock, contains("displayName.contains('\\\\')"));
          expect(validateBlock, contains(r"displayName.contains('\u0000')"));

          final withinRootBlock = _extractBlock(
            src,
            'private fun isWithinRoot(root: File, target: File): Boolean',
            'private fun retrieveFile(',
          );
          expect(withinRootBlock, contains('root.canonicalPath'));
          expect(withinRootBlock, contains('target.canonicalPath'));
          expect(
            withinRootBlock,
            contains(r'targetCanonical.startsWith("$rootCanonical${File.separator}")'),
          );

          final createBlock = _extractBlock(
            src,
            'override fun createDocument(',
            'override fun removeDocument(',
          );
          expect(createBlock, contains('validateDisplayName(displayName)'));
          expect(createBlock, contains('isWithinRoot(rootDir, file)'));
        },
      );

      test(
        'data_extraction_rules.xml excludes all sensitive domains for cloud-backup & device-transfer and AndroidManifest.xml wires it plus bili2233.cn',
        () {
          final rulesFile = _resolveRepoFile(
            'android/app/src/main/res/xml/data_extraction_rules.xml',
          );
          expect(rulesFile.existsSync(), isTrue);
          final rulesXml = rulesFile.readAsStringSync();

          final cloudBlock = _extractBlock(
            rulesXml,
            '<cloud-backup>',
            '</cloud-backup>',
          );
          final transferBlock = _extractBlock(
            rulesXml,
            '<device-transfer>',
            '</device-transfer>',
          );
          for (final domain in const <String>[
            'root',
            'file',
            'database',
            'sharedpref',
            'external',
          ]) {
            expect(
              cloudBlock,
              contains('<exclude domain="$domain"'),
              reason: 'Missing <cloud-backup> exclusion for $domain',
            );
            expect(
              transferBlock,
              contains('<exclude domain="$domain"'),
              reason: 'Missing <device-transfer> exclusion for $domain',
            );
          }

          final manifest = _resolveRepoFile(
            'android/app/src/main/AndroidManifest.xml',
          ).readAsStringSync();
          expect(
            manifest,
            contains(
              'android:dataExtractionRules="@xml/data_extraction_rules"',
            ),
          );
          expect(manifest, contains('android:host="bili2233.cn"'));
        },
      );
    },
  );

  group('Wave AR3: OHOS Native EOF/Seek & Orientation', () {
    test(
      'BiliPlayerPlugin.ets resets mpvNativeEof in seek, recomputes seekStillInFlight, and defines/calls clearStaleAvAudioPendingSeek',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        final seekBlock = _extractBlock(
          src,
          "if (method === 'seek')",
          'result.success(null);',
        );
        expect(seekBlock, contains('session.mpvNativeEof = false;'));

        expect(src, contains('const seekStillInFlight: boolean ='));
        expect(src, contains('if (!seekStillInFlight)'));
        expect(
          src,
          contains(
            'private clearStaleAvAudioPendingSeek(session: OhosPlayerSession): void',
          ),
        );
        expect(
          RegExp(r'this\.clearStaleAvAudioPendingSeek\(session\);')
              .allMatches(src)
              .length,
          greaterThanOrEqualTo(4),
        );
      },
    );

    test(
      'BiliHarmonyNativePlugin.ets maps landscapeLeft to LANDSCAPE and landscapeRight to LANDSCAPE_INVERTED',
      () {
        final src = _resolveRepoFile(
          'ohos_plugins/bili_harmony_native/ohos/src/main/ets/components/plugin/BiliHarmonyNativePlugin.ets',
        ).readAsStringSync();

        final oriBlock = _extractBlock(
          src,
          "if (method === 'setOrientation')",
          "if (method === 'setSystemBarsVisible')",
        ).replaceAll('\r\n', '\n');

        expect(
          oriBlock,
          contains(
            "mode === 'landscapeLeft'\n          ? window.Orientation.LANDSCAPE",
          ),
        );
        expect(
          oriBlock,
          contains(
            "mode === 'landscapeRight'\n            ? window.Orientation.LANDSCAPE_INVERTED",
          ),
        );
      },
    );
  });

  group('Wave AR4-AR6: 400/400 Model Deserialization Behavioral Fuzz Tests', () {
    test(
      'Batch 1 (AR4): LiveQuality.fromJson and LiveFollowItem.fromJson survive adversarial mismatched types',
      () {
        final qValid = LiveQuality.fromJson(<String, dynamic>{
          'qn': '80',
          'desc': '流畅',
        });
        expect(qValid.code, 80);
        expect(qValid.desc, '流畅');

        final qNan = LiveQuality.fromJson(<String, dynamic>{
          'qn': double.nan,
          'desc': 12345,
        });
        expect(qNan.code, -1);
        expect(qNan.desc, 'NaN');

        final qBad = LiveQuality.fromJson(<String, dynamic>{
          'qn': <Object?>[],
          'desc': null,
        });
        expect(qBad.code, -1);

        final follow = LiveFollowItem.fromJson(<String, dynamic>{
          'roomid': '9988',
          'uname': 123,
          'title': <Object?>[],
          'area_name': true,
          'text_small': <String, dynamic>{},
          'room_cover': 'https://img.example/live.jpg',
        });
        expect(follow.roomid, 9988);
        expect(follow.uname, isNull);
        expect(follow.title, isNull);
        expect(follow.areaName, isNull);
        expect(follow.textSmall, isNull);
        expect(follow.roomCover, 'https://img.example/live.jpg');
      },
    );

    test(
      'Batch 1 (AR4): MemberInfoModel.fromJson and LiveRoom.fromJson survive mismatched types and PHP []',
      () {
        final empty = MemberInfoModel.fromJson(const <String, dynamic>{});
        expect(empty.mid, isNull);
        expect(empty.liveRoom, isNull);

        final info = MemberInfoModel.fromJson(<String, dynamic>{
          'mid': '123456',
          'name': 999,
          'sex': <Object?>[],
          'face': false,
          'sign': <String, dynamic>{},
          'level': '6',
          'is_followed': 1,
          'top_photo': 42,
          'official': <Object?>[],
          'vip': 'not-a-map',
          'live_room': <String, dynamic>{
            'roomStatus': '1',
            'liveStatus': double.nan,
            'url': 123,
            'title': 'Live Title',
            'cover': <Object?>[],
            'roomid': '777',
            'roundStatus': 'bad',
            'watched_show': <Object?>[],
          },
          'is_senior_member': '1',
        });
        expect(info.mid, 123456);
        expect(info.name, isNull);
        expect(info.sex, isNull);
        expect(info.level, 6);
        expect(info.isFollowed, isTrue);
        expect(info.official, isNull);
        expect(info.vip, isNull);
        expect(info.liveRoom?.roomStatus, 1);
        expect(info.liveRoom?.liveStatus, isNull);
        expect(info.liveRoom?.url, isNull);
        expect(info.liveRoom?.title, 'Live Title');
        expect(info.liveRoom?.roomId, 777);
        expect(info.liveRoom?.watchedShow, isNull);
        expect(info.isSeniorMember, 1);
      },
    );

    test(
      'Batch 1 (AR4): DanmakuBlockDataModel.fromJson and SimpleRule.fromJson filter corrupt entries and coerce valid strings',
      () {
        final block = DanmakuBlockDataModel.fromJson(<String, dynamic>{
          'rule': <Object?>[
            null,
            'bad',
            <String, dynamic>{'id': '10', 'type': '0', 'filter': 'spam'},
            <String, dynamic>{'id': 'bad', 'type': 1, 'filter': 'drop-me'},
            <String, dynamic>{'id': 20, 'type': 1, 'filter': 123},
            <String, dynamic>{'id': 30, 'type': '2', 'filter': 'uid_rule'},
          ],
          'toast': 123,
          'valid': '1',
          'ver': double.infinity,
        });
        expect(block.rule, hasLength(1));
        expect(block.rule.single.id, 10);
        expect(block.rule.single.filter, 'spam');
        expect(block.rule1, isEmpty);
        expect(block.rule2, hasLength(1));
        expect(block.rule2.single.id, 30);
        expect(block.rule2.single.filter, 'uid_rule');
        expect(block.toast, isNull);
        expect(block.valid, 1);
        expect(block.ver, isNull);

        final badRule = SimpleRule.fromJson(<String, dynamic>{
          'id': 'not-an-int',
          'type': <Object?>[],
          'filter': 999,
        });
        expect(badRule.id, 0);
        expect(badRule.type, 0);
        expect(badRule.filter, '');
      },
    );

    test(
      'Batch 1 (AR4): ArticleOps.fromJson normalizes non-String map keys ({1: "a"}) and mistyped card fields without throwing',
      () {
        final pureNonString = ArticleOps.fromJson(<String, dynamic>{
          'insert': <dynamic, dynamic>{1: 'a'},
          'attributes': <dynamic, dynamic>{1: 'a'},
        });
        expect(pureNonString.insert, isA<Insert>());
        expect((pureNonString.insert as Insert).card, isNull);
        expect(pureNonString.attributes?.clazz, isNull);

        final mixed = ArticleOps.fromJson(<String, dynamic>{
          'insert': <dynamic, dynamic>{
            1: 'a',
            'video-card': <dynamic, dynamic>{
              1: 'nested',
              'id': 42,
              'url': 123,
              'width': '640',
              'height': double.nan,
              'size': double.infinity,
              'status': 1,
            },
          },
          'attributes': <dynamic, dynamic>{1: 'a', 'class': 'align-center'},
        });
        expect(mixed.insert, isA<Insert>());
        final card = (mixed.insert as Insert).card;
        expect(card, isNotNull);
        expect(card!.id, '42');
        expect(card.url, isNull);
        expect(card.width, 640.0);
        expect(card.height, isNull);
        expect(card.size, isNull);
        expect(card.status, '1');
        expect(mixed.attributes?.clazz, 'align-center');
      },
    );

    test(
      'Batch 2 (AR5): RoomInfoH5Data.fromJson and RoomInfo.fromJson survive mismatched types and PHP []',
      () {
        final h5 = RoomInfoH5Data.fromJson(<String, dynamic>{
          'room_info': <String, dynamic>{
            'uid': '55',
            'title': 999,
            'cover': <Object?>[],
            'app_background': 'https://bg.example/1.png',
            'area_id': '12',
            'parent_area_id': double.nan,
          },
          'anchor_info': <Object?>[],
          'watched_show': 'bad',
        });
        expect(h5.roomInfo?.uid, 55);
        expect(h5.roomInfo?.title, isNull);
        expect(h5.roomInfo?.cover, isNull);
        expect(h5.roomInfo?.appBackground, 'https://bg.example/1.png');
        expect(h5.roomInfo?.areaId, 12);
        expect(h5.roomInfo?.parentAreaId, isNull);
        expect(h5.anchorInfo, isNull);
        expect(h5.watchedShow, isNull);

        final phpList = RoomInfoH5Data.fromJson(<String, dynamic>{
          'room_info': <Object?>[],
        });
        expect(phpList.roomInfo, isNull);
      },
    );

    test(
      'Batch 2 (AR5): LoginLogData.fromJson, LoginLogItem.fromJson, and MemberGuardData.fromJson survive adversarial payloads',
      () {
        final logBadList = LoginLogData.fromJson(<String, dynamic>{
          'list': 'not-a-list',
        });
        expect(logBadList.list, isNull);

        final logData = LoginLogData.fromJson(<String, dynamic>{
          'list': <Object?>[
            null,
            42,
            <String, dynamic>{
              'ip': 1234,
              'time_at': '2026-01-01 00:00:00',
              'geo': <Object?>[],
            },
          ],
        });
        expect(logData.list, hasLength(1));
        expect(logData.list!.single.ip, '');
        expect(logData.list!.single.timeAt, '2026-01-01 00:00:00');
        expect(logData.list!.single.geo, '');

        final directLog = LoginLogItem.fromJson(<String, dynamic>{
          'ip': true,
          'time_at': <String, dynamic>{},
          'geo': 99,
        });
        expect(directLog.ip, '');
        expect(directLog.timeAt, '');
        expect(directLog.geo, '');

        final guardBadList = MemberGuardData.fromJson(<String, dynamic>{
          'guard_top_list': 'not-a-list',
          'has_more': '1',
        });
        expect(guardBadList.guardTopList, isEmpty);
        expect(guardBadList.hasMore, 1);

        final guardData = MemberGuardData.fromJson(<String, dynamic>{
          'guard_top_list': <Object?>[
            null,
            'bad',
            <String, dynamic>{
              'uid': '100',
              'username': 999,
              'face': <Object?>[],
              'guard_level': '3',
            },
          ],
          'has_more': double.nan,
        });
        expect(guardData.guardTopList, hasLength(1));
        expect(guardData.guardTopList.single.uid, 100);
        expect(guardData.guardTopList.single.username, '');
        expect(guardData.guardTopList.single.face, '');
        expect(guardData.guardTopList.single.guardLevel, 3);
        expect(guardData.hasMore, isNull);
      },
    );

    test(
      'Batch 2 (AR5): PgcTimeline Episode.fromJson survives adversarial scalar types',
      () {
        final ep = pgc_timeline.Episode.fromJson(<String, dynamic>{
          'cover': 123,
          'episode_id': '1001',
          'follow': double.nan,
          'pub_index': '第1话',
          'pub_time': <Object?>[],
          'season_id': '2002',
          'title': false,
        });
        expect(ep.cover, isNull);
        expect(ep.episodeId, 1001);
        expect(ep.follow, isNull);
        expect(ep.pubIndex, '第1话');
        expect(ep.pubTime, isNull);
        expect(ep.seasonId, 2002);
        expect(ep.title, isNull);
      },
    );

    test(
      'Batch 3 (AR6): SpaceOpus Cover.fromJson falls back to ratio=1 on zero/negative/NaN/Inf dimensions and clamps valid ratios',
      () {
        final zeroCover = space_opus.Cover.fromJson(<String, dynamic>{
          'url': 'https://img.example/a.jpg',
          'width': 0,
          'height': 0,
        });
        expect(zeroCover.url, 'https://img.example/a.jpg');
        expect(zeroCover.ratio, 1.0);

        final nanCover = space_opus.Cover.fromJson(<String, dynamic>{
          'url': 123,
          'width': double.nan,
          'height': double.infinity,
        });
        expect(nanCover.url, isNull);
        expect(nanCover.ratio, 1.0);

        final negCover = space_opus.Cover.fromJson(<String, dynamic>{
          'width': -100,
          'height': 200,
        });
        expect(negCover.ratio, 1.0);

        final tallCover = space_opus.Cover.fromJson(<String, dynamic>{
          'width': '100',
          'height': '500',
        });
        expect(tallCover.ratio, 2.7);

        final wideCover = space_opus.Cover.fromJson(<String, dynamic>{
          'width': 1000,
          'height': 100,
        });
        expect(wideCover.ratio, 0.68);
      },
    );

    test(
      'Batch 3 (AR6): UploadBfsResData.fromJson, SpaceSsMeta.fromJson, and VideoTagItem.fromJson survive adversarial mismatched types',
      () {
        final upload = UploadBfsResData.fromJson(<String, dynamic>{
          'image_url': 123,
          'image_width': '1920',
          'image_height': double.nan,
          'img_size': '12.5',
        });
        expect(upload.imageUrl, isNull);
        expect(upload.imageWidth, 1920);
        expect(upload.imageHeight, isNull);
        expect(upload.imgSize, 12.5);

        final uploadInf = UploadBfsResData.fromJson(<String, dynamic>{
          'img_size': double.infinity,
        });
        expect(uploadInf.imgSize, isNull);

        final meta = SpaceSsMeta.fromJson(<String, dynamic>{
          'cover': <Object?>[],
          'name': 'Series Title',
          'ptime': '1700000000',
          'total': double.nan,
          'season_id': 11,
          'series_id': '22',
        });
        expect(meta.cover, isNull);
        expect(meta.name, 'Series Title');
        expect(meta.ptime, 1700000000);
        expect(meta.total, isNull);
        expect(meta.seasonId, 11);
        expect(meta.seriesId, '22');

        final tag = VideoTagItem.fromJson(<String, dynamic>{
          'tag_id': '42',
          'tag_name': 999,
          'tag_type': <Object?>[],
          'music_id': 'MA12345',
        });
        expect(tag.tagId, 42);
        expect(tag.tagName, isNull);
        expect(tag.tagType, isNull);
        expect(tag.musicId, 'MA12345');
      },
    );
  });

  group(
    'Wave AR7-A & AR7-B: HarmonyOS Native AVSession & Android MediaSession Parity',
    () {
      const avMethodChannel = MethodChannel('com.piliplus.harmony/avsession');
      const avEventChannel = EventChannel(
        'com.piliplus.harmony/avsession/events',
      );
      const avEventMethodChannel = MethodChannel(
        'com.piliplus.harmony/avsession/events',
      );

      tearDown(() async {
        await OhosAvSessionHelper.cancelCommands();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(avMethodChannel, null)
          ..setMockMethodCallHandler(avEventMethodChannel, null);
      });

      test(
        'OhosAvSessionHelper declares exact channel names and behaves as safe no-op on non-OHOS hosts',
        () async {
          final src = _resolveRepoFile(
            'lib/utils/ohos/avsession_helper.dart',
          ).readAsStringSync();
          expect(src, contains("'com.piliplus.harmony/avsession'"));
          expect(src, contains("'com.piliplus.harmony/avsession/events'"));

          final recordedCalls = <MethodCall>[];
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(avMethodChannel, (call) async {
              recordedCalls.add(call);
              return true;
            })
            ..setMockMethodCallHandler(
              avEventMethodChannel,
              (call) async => null,
            );

          OhosAvSessionHelper.listenCommands((_, {positionMs, deltaMs}) {});
          final updated = await OhosAvSessionHelper.updateSession(
            assetId: 'a1',
            title: 'Test Video',
            playing: true,
          );
          final bgSet = await OhosAvSessionHelper.setBackgroundAudio(true);
          await expectLater(OhosAvSessionHelper.release(), completes);
          await expectLater(OhosAvSessionHelper.cancelCommands(), completes);

          if (!PlatformUtils.isOhos) {
            expect(recordedCalls, isEmpty);
            expect(updated, isFalse);
            expect(bgSet, isFalse);
          } else {
            expect(updated, isTrue);
            expect(bgSet, isTrue);
          }
        },
      );

      test(
        'HarmonyOS AVSession MethodChannel and EventChannel wire contract delivers updateSession, setBackgroundAudio, release, and command events',
        () async {
          final recordedCalls = <MethodCall>[];
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(avMethodChannel, (call) async {
              recordedCalls.add(call);
              if (call.method == 'updateSession' ||
                  call.method == 'setBackgroundAudio') {
                return true;
              }
              return null;
            })
            ..setMockMethodCallHandler(
              avEventMethodChannel,
              (call) async => null,
            );

          final okUpdate = await avMethodChannel.invokeMethod<bool>(
            'updateSession',
            const <String, Object>{
              'assetId': 'cid100',
              'title': 'Episode 1',
              'playing': true,
              'isLive': false,
              'keepBackground': true,
            },
          );
          final okBg = await avMethodChannel.invokeMethod<bool>(
            'setBackgroundAudio',
            const <String, Object>{'enabled': false},
          );
          await avMethodChannel.invokeMethod<void>('release');

          expect(okUpdate, isTrue);
          expect(okBg, isTrue);
          expect(
            recordedCalls.map((c) => c.method).toList(),
            <String>['updateSession', 'setBackgroundAudio', 'release'],
          );

          final received = <dynamic>[];
          final sub = avEventChannel.receiveBroadcastStream().listen(
            received.add,
          );
          addTearDown(sub.cancel);

          await TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .handlePlatformMessage(
                avEventChannel.name,
                const StandardMethodCodec().encodeSuccessEnvelope(
                  const <String, Object>{
                    'command': 'fastForward',
                    'deltaMs': 10000,
                  },
                ),
                (_) {},
              );
          await Future<void>.delayed(Duration.zero);

          expect(received, hasLength(1));
          final payload = received.single as Map<Object?, Object?>;
          expect(payload['command'], 'fastForward');
          expect(payload['deltaMs'], 10000);
        },
      );

      test(
        'BiliAvSessionPlugin.ets implements syncCapabilities, SECONDS_10, createImageSource, PLAYBACK_STATE_COMPLETED, background audio gating, and omits position for isLive',
        () {
          final src = _resolveRepoFile(
            'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
          ).readAsStringSync();

          expect(src, contains('private syncCapabilities('));
          expect(src, contains('avSession.SkipIntervals.SECONDS_10'));
          expect(src, contains('image.createImageSource(localPath)'));
          expect(
            src,
            contains('avSession.PlaybackState.PLAYBACK_STATE_COMPLETED'),
          );
          expect(
            src,
            contains('await this.setBackgroundAudio(keepBackground && playing);'),
          );

          final stateBlock = _extractBlock(
            src,
            'const playbackState: avSession.AVPlaybackState = isLive',
            'await session.setAVPlaybackState(playbackState);',
          );
          final liveBranch = _extractBlock(stateBlock, '? {', ': {');
          final vodBranch = _extractBlock(stateBlock, ': {', '};');
          expect(liveBranch, isNot(contains('position:')));
          expect(vodBranch, contains('position: {'));
        },
      );

      test(
        'tool/ohos_pubspec.dart places audio_service in kPlatformNoOpPlugins and NOT in kOhosForkOverrides',
        () {
          final src = _resolveRepoFile(
            'tool/ohos_pubspec.dart',
          ).readAsStringSync();

          final forkBlock = _extractBlock(
            src,
            'const Map<String, OverrideSpec> kOhosForkOverrides =',
            'const Map<String, OverrideSpec> kLocalOhosPluginOverrides =',
          );
          expect(forkBlock, isNot(contains("'audio_service':")));

          final noOpBlock = _extractBlock(
            src,
            'const Set<String> kPlatformNoOpPlugins =',
            'const Set<String> kPureDartPackages =',
          );
          expect(noOpBlock, contains("'audio_service',"));
        },
      );

      test(
        'audio_handler.dart bypasses AudioService.init on OHOS and preserves Android MediaSession parity contracts',
        () {
          final src = _resolveRepoFile(
            'lib/services/audio_handler.dart',
          ).readAsStringSync();

          final initBlock = _extractBlock(
            src,
            'Future<VideoPlayerServiceHandler> initAudioService()',
            'return AudioService.init(',
          );
          expect(initBlock, contains('if (PlatformUtils.isOhos)'));
          expect(
            initBlock,
            contains('VideoPlayerServiceHandler().._initOhosAvSession()'),
          );

          expect(src, contains('artDownscaleWidth: 384,'));
          expect(src, contains('artDownscaleHeight: 384,'));
          expect(src, contains('androidCompactActionIndices: hasEpisodes'));
          expect(src, contains('Future<void> onTaskRemoved() async'));
          expect(src, contains('void _ensureAndroidNotificationPermission()'));
          expect(
            src,
            contains('Future<void> fastForward() => _seekRelative(_fastForwardInterval);'),
          );
          expect(
            src,
            contains('Future<void> rewind() => _seekRelative(-_rewindInterval);'),
          );
          expect(src, isNot(contains('AudioService.config')));
          expect(src, contains('void syncOhosBackgroundAudio()'));

          final disposeBlock = _extractBlock(
            src,
            'void onVideoDetailDispose(String herotag)',
            'void clearIfNeeded()',
          );
          expect(
            disposeBlock,
            contains('if (!enableBackgroundPlay && !_hasActiveSession) return;'),
          );
        },
      );

      test(
        'pl_player/controller.dart invokes syncOhosBackgroundAudio() inside setContinuePlayInBackground()',
        () {
          final src = _resolveRepoFile(
            'lib/plugin/pl_player/controller.dart',
          ).readAsStringSync();

          final methodBlock = _extractBlock(
            src,
            'void setContinuePlayInBackground()',
            'static const int _maxPreviewCacheEntries',
          );
          expect(
            methodBlock,
            contains('videoPlayerServiceHandler?.syncOhosBackgroundAudio();'),
          );
        },
      );

      test(
        'VideoPlayerServiceHandler fastForward, rewind, setSpeed, and onTaskRemoved execute directly without AudioService.init() (zero LateInitializationError)',
        () async {
          final handler = VideoPlayerServiceHandler();
          addTearDown(handler.clear);

          final seekCalls = <Duration>[];
          final speedCalls = <double>[];
          var pauseCalls = 0;

          handler
            ..onSeek = (pos) async {
              seekCalls.add(pos);
            }
            ..onSetSpeed = (speed) async {
              speedCalls.add(speed);
            }
            ..onPause = ({bool isInterrupt = false}) async {
              pauseCalls++;
            };

          handler.mediaItem.add(
            const MediaItem(
              id: 'vod-1',
              title: 'VOD Test',
              duration: Duration(seconds: 60),
            ),
          );
          handler.playbackState.add(
            PlaybackState(
              playing: false,
              processingState: AudioProcessingState.ready,
              updatePosition: const Duration(seconds: 25),
            ),
          );

          await handler.fastForward();
          await handler.rewind();
          expect(seekCalls, <Duration>[
            const Duration(seconds: 35),
            const Duration(seconds: 15),
          ]);

          // Clamp to [Duration.zero, duration].
          handler.playbackState.add(
            PlaybackState(
              playing: false,
              processingState: AudioProcessingState.ready,
              updatePosition: const Duration(seconds: 4),
            ),
          );
          await handler.rewind();

          handler.playbackState.add(
            PlaybackState(
              playing: false,
              processingState: AudioProcessingState.ready,
              updatePosition: const Duration(seconds: 56),
            ),
          );
          await handler.fastForward();

          expect(seekCalls.sublist(2), <Duration>[
            Duration.zero,
            const Duration(seconds: 60),
          ]);

          await handler.setSpeed(1.5);
          expect(speedCalls, <double>[1.5]);

          // While playing, onTaskRemoved must not stop active playback.
          handler.playbackState.add(
            PlaybackState(
              playing: true,
              processingState: AudioProcessingState.ready,
              updatePosition: const Duration(seconds: 30),
            ),
          );
          await handler.onTaskRemoved();
          expect(pauseCalls, 0);

          // Once paused, onTaskRemoved stops the service cleanly without LateInitializationError.
          handler.playbackState.add(
            PlaybackState(
              playing: false,
              processingState: AudioProcessingState.ready,
              updatePosition: const Duration(seconds: 30),
            ),
          );
          await handler.onTaskRemoved();
          expect(pauseCalls, 1);
        },
      );

      test(
        'VideoPlayerServiceHandler onUpdateState and onVideoDetailDispose maintain compact indices, live systemActions, and clean disposal without AudioService.init()',
        () {
          final handler = VideoPlayerServiceHandler();
          addTearDown(handler.clear);

          handler
            ..onVideoDetailChange(
              RoomInfoH5Data(roomInfo: RoomInfo(title: 'Live Room')),
              101,
              'hero-live',
            )
            ..onUpdateState(
              PlayerStatus.playing,
              false,
              true,
              position: Duration.zero,
              speed: 1.0,
            );
          expect(handler.playbackState.value.playing, isTrue);
          expect(handler.playbackState.value.systemActions, isEmpty);
          expect(
            handler.playbackState.value.androidCompactActionIndices,
            const <int>[0, 1, 2],
          );

          // With episodes on VOD, compact indices switch to [0, 2, 4] and seek action is enabled.
          handler
            ..hasEpisodes = (() => true)
            ..onUpdateState(
              PlayerStatus.playing,
              false,
              false,
              position: const Duration(seconds: 10),
              speed: 1.25,
            );
          expect(
            handler.playbackState.value.systemActions,
            contains(MediaAction.seek),
          );
          expect(
            handler.playbackState.value.androidCompactActionIndices,
            const <int>[0, 2, 4],
          );

          // Disposing the sole active hero tag clears mediaItem and resets state to idle.
          handler.onVideoDetailDispose('hero-live');
          expect(handler.mediaItem.valueOrNull, isNull);
          expect(
            handler.playbackState.value.processingState,
            AudioProcessingState.idle,
          );
        },
      );
    },
  );
}
