import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/dynamics/eva3_comment.dart';
import 'package:PiliPlus/models/dynamics/eva3_toy.dart';
import 'package:PiliPlus/models/dynamics/eva3_user.dart';
import 'package:PiliPlus/models/dynamics/eva3_vote.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/history/data.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/member/search_archive/list.dart';
import 'package:PiliPlus/models_new/msg/msg_sys/data.dart';
import 'package:PiliPlus/models_new/space/space/card.dart';
import 'package:PiliPlus/models_new/space/space/data.dart';
import 'package:PiliPlus/models_new/space/space/guard.dart';
import 'package:PiliPlus/models_new/space/space/top.dart';
import 'package:PiliPlus/models_new/space/space_opus/data.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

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

class _WaveApListController extends CommonListController<List<int>?, int> {
  final List<Future<LoadingState<List<int>?>> Function()> _handlers = [];
  final List<int> requestedPages = [];
  int customGetDataCalls = 0;

  Completer<LoadingState<List<int>?>> enqueueCompleter() {
    final completer = Completer<LoadingState<List<int>?>>();
    _handlers.add(() => completer.future);
    return completer;
  }

  void enqueueHandler(Future<LoadingState<List<int>?>> Function() handler) {
    _handlers.add(handler);
  }

  @override
  Future<LoadingState<List<int>?>> customGetData() {
    customGetDataCalls++;
    requestedPages.add(page);
    if (_handlers.isNotEmpty) {
      return _handlers.removeAt(0)();
    }
    return Future.value(const Success(<int>[]));
  }
}

void main() {
  group('Wave AP1 Controller Races', () {
    tearDown(Get.reset);

    test(
      'CommonListController rapid onReload supersedes request #1, preserves isLoading when #1 settles early, and renders #2 cleanly',
      () async {
        final controller = Get.put(_WaveApListController());

        final req1 = controller.enqueueCompleter();
        final req1Future = controller.onRefresh();
        expect(controller.isLoading, isTrue);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.customGetDataCalls, 1);

        // Rapid onReload while request #1 is still pending.
        final req2 = controller.enqueueCompleter();
        final req2Future = controller.onReload();
        expect(controller.isLoading, isTrue);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.page, 1);
        expect(controller.customGetDataCalls, 2);

        // Request #1 resolves before request #2: stale data must be discarded
        // AND isLoading must stay true until request #2 settles.
        req1.complete(Success(List<int>.of(const [1, 2])));
        await req1Future;
        expect(controller.isLoading, isTrue);
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.page, 1);

        // Request #2 resolves with fresh data.
        req2.complete(Success(List<int>.of(const [10, 20, 30])));
        await req2Future;
        expect(controller.isLoading, isFalse);
        expect(controller.page, 2);
        expect(controller.loadingState.value, isA<Success<List<int>?>>());
        expect(controller.loadingState.value.data, <int>[10, 20, 30]);
      },
    );

    test(
      'CommonListController discards stale onLoadMore if onReload fires mid-flight regardless of settlement order',
      () async {
        final controller = Get.put(_WaveApListController())
          ..enqueueHandler(
            () => Future.value(Success(List<int>.of(const [1, 2]))),
          );
        await controller.onRefresh();
        expect(controller.page, 2);
        expect(controller.loadingState.value.data, <int>[1, 2]);

        // Start page 2 loadMore, then interrupt with onReload.
        final staleLoadMore = controller.enqueueCompleter();
        final staleFuture = controller.onLoadMore();
        expect(controller.isLoading, isTrue);
        expect(controller.requestedPages.last, 2);

        final freshReload = controller.enqueueCompleter();
        final reloadFuture = controller.onReload();
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.page, 1);
        expect(controller.requestedPages.last, 1);

        // Fresh reload finishes first; stale loadMore finishes afterwards.
        freshReload.complete(Success(List<int>.of(const [100])));
        await reloadFuture;
        expect(controller.isLoading, isFalse);
        expect(controller.page, 2);
        expect(controller.loadingState.value.data, <int>[100]);

        staleLoadMore.complete(Success(List<int>.of(const [3, 4])));
        await staleFuture;
        expect(controller.isLoading, isFalse);
        expect(controller.page, 2);
        expect(controller.loadingState.value.data, <int>[100]);
      },
    );

    test(
      'video/controller.dart guards media list pagination with _isLoadingMediaList and _mediaListGen',
      () {
        final src = _resolveRepoFile(
          'lib/pages/video/controller.dart',
        ).readAsStringSync();
        expect(src, contains('bool _isLoadingMediaList = false;'));
        expect(src, contains('int _mediaListGen = 0;'));
        expect(src, contains('_mediaListGen++'));
        expect(src, contains('if (isClosed || gen != _mediaListGen) return;'));
        expect(src, contains('if (gen == _mediaListGen)'));
        expect(src, contains('_isLoadingMediaList = false;'));
      },
    );

    test(
      'live_room controller, dm_stream, and trace guard playOwner, _hasPrefetched, and _traceGen',
      () {
        final liveCtrl = _resolveRepoFile(
          'lib/pages/live_room/controller.dart',
        ).readAsStringSync();
        final dmStream = _resolveRepoFile(
          'lib/pages/live_room/controller_mixin/dm_stream.dart',
        ).readAsStringSync();
        final trace = _resolveRepoFile(
          'lib/pages/live_room/controller_mixin/trace.dart',
        ).readAsStringSync();

        expect(liveCtrl, contains('PlPlayerController.playOwner'));
        expect(dmStream, contains('bool _hasPrefetched = false;'));
        expect(dmStream, contains('if (!_hasPrefetched && messages.isEmpty)'));
        expect(dmStream, contains('_hasPrefetched = true;'));
        expect(trace, contains('int _traceGen = 0;'));
        expect(trace, contains('_traceGen++'));
        expect(trace, contains('if (isClosed || gen != _traceGen) return;'));
      },
    );

    test(
      'fav_detail/controller.dart and download/download/controller.dart guard cancel races and multi-select preservation',
      () {
        final favCtrl = _resolveRepoFile(
          'lib/pages/fav_detail/controller.dart',
        ).readAsStringSync();
        final dlCtrl = _resolveRepoFile(
          'lib/pages/download/download/controller.dart',
        ).readAsStringSync();

        expect(favCtrl, contains('_cancelingKeys'));
        expect(favCtrl, contains('if (!_cancelingKeys.add(key)) return;'));
        expect(favCtrl, contains('_cancelingKeys.remove(key);'));
        expect(favCtrl, contains('max(0, folderInfo.value.mediaCount - count)'));

        expect(dlCtrl, contains('final wasMultiSelect = enableMultiSelect.value;'));
        expect(dlCtrl, contains('checkedSeasonIds'));
        expect(dlCtrl, contains('checkedPageIds'));
        expect(dlCtrl, contains('season.checked = true;'));
      },
    );
  });

  group('Wave AP2 Native HarmonyOS Memory & Adversarial Contracts', () {
    test(
      'mpv_session.cpp bounds VOD/preload demuxer caches and promotes preload via ApplyCacheProfile(*session, "vod") in AdoptNative',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        // VOD demuxer cap: 48MiB forward + 16MiB back-buffer.
        expect(src, contains('"demuxer-max-bytes", "48MiB"'));
        expect(src, contains('"demuxer-max-back-bytes", "16MiB"'));
        expect(src, contains('preload ? "8MiB" : "48MiB"'));
        expect(src, contains('preload ? "0" : "16MiB"'));

        // Preload cache profile: 8MiB forward + 0 back-buffer.
        final preloadIdx = src.indexOf('else if (profile == "preload")');
        expect(preloadIdx, isNonNegative);
        final vodElseIdx = src.indexOf('} else {', preloadIdx);
        expect(vodElseIdx, greaterThan(preloadIdx));
        final preloadBlock = src.substring(preloadIdx, vodElseIdx);
        expect(preloadBlock, contains('"demuxer-max-bytes", "8MiB"'));
        expect(preloadBlock, contains('"demuxer-max-back-bytes", "0"'));

        // AdoptNative promotes preload cache profile to vod.
        final adoptIdx = src.indexOf('void AdoptNative(');
        expect(adoptIdx, isNonNegative);
        final adoptEnd = src.indexOf('\n}\n', adoptIdx);
        final adoptBlock = adoptEnd > adoptIdx
            ? src.substring(adoptIdx, adoptEnd)
            : src.substring(adoptIdx);
        expect(adoptBlock, contains('session->activeCacheProfile == "preload"'));
        expect(adoptBlock, contains('ApplyCacheProfile(*session, "vod");'));
      },
    );

    test(
      'mpv_session.cpp stays at the exact 20 mpv_* C API symbol ceiling',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/cpp/mpv_session.cpp',
        ).readAsStringSync();

        final symbols = RegExp(r'\b(mpv_[a-z0-9_]+)\s*\(')
            .allMatches(src)
            .map((m) => m.group(1)!)
            .toSet();

        const expectedSymbols = <String>{
          'mpv_command',
          'mpv_command_async',
          'mpv_command_node',
          'mpv_create',
          'mpv_free',
          'mpv_free_node_contents',
          'mpv_get_property',
          'mpv_hook_add',
          'mpv_hook_continue',
          'mpv_initialize',
          'mpv_observe_property',
          'mpv_request_log_messages',
          'mpv_set_option',
          'mpv_set_option_string',
          'mpv_set_property',
          'mpv_set_property_async',
          'mpv_set_property_string',
          'mpv_terminate_destroy',
          'mpv_wait_event',
          'mpv_wakeup',
        };

        expect(symbols.length, 20);
        expect(symbols, expectedSymbols);
      },
    );

    test(
      'BiliPlayerPlugin.ets lazily imports AudioKit, guards session.stopped in polling, resets cached window size, and lazily registers audio listeners on create',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets',
        ).readAsStringSync();

        expect(src, contains("import lazy { audio } from '@kit.AudioKit';"));

        final pollIdx = src.indexOf('private pollMpvSession(');
        expect(pollIdx, isNonNegative);
        final pollHead = src.substring(pollIdx, pollIdx + 400);
        expect(pollHead, contains('if (session.stopped)'));

        final needsIdx = src.indexOf('private needsPolling(');
        expect(needsIdx, isNonNegative);
        final needsHead = src.substring(needsIdx, needsIdx + 250);
        expect(needsHead, contains('session.stopped'));

        final cleanupIdx = src.indexOf('private cleanupWindowListener(): void');
        expect(cleanupIdx, isNonNegative);
        final cleanupBody = src.substring(cleanupIdx, cleanupIdx + 450);
        expect(cleanupBody, contains('this.cachedWindowWidth = 0;'));
        expect(cleanupBody, contains('this.cachedWindowHeight = 0;'));

        // Lazy audio listener registration on session create.
        expect(src, contains('if (!this.audioListenersRegistered)'));
        expect(src, contains('this.registerAudioListeners();'));
      },
    );

    test(
      'BiliAvSessionPlugin.ets, BiliDevicePlugin.ets, and BiliVaultPlugin.ets use import lazy on deferred HarmonyOS Kits',
      () {
        final avSession = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliAvSessionPlugin.ets',
        ).readAsStringSync();
        final device = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliDevicePlugin.ets',
        ).readAsStringSync();
        final vault = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliVaultPlugin.ets',
        ).readAsStringSync();

        expect(
          avSession,
          contains("import lazy { avSession } from '@kit.AVSessionKit';"),
        );
        expect(
          avSession,
          contains(
            "import lazy { backgroundTaskManager } from '@kit.BackgroundTasksKit';",
          ),
        );

        expect(
          device,
          contains("import lazy { audio } from '@kit.AudioKit';"),
        );
        expect(
          device,
          contains("import lazy { connection } from '@kit.NetworkKit';"),
        );
        expect(
          device,
          contains(
            "import lazy { sensor, vibrator } from '@kit.SensorServiceKit';",
          ),
        );

        expect(
          vault,
          contains("import lazy { asset } from '@kit.AssetStoreKit';"),
        );
        expect(
          vault,
          contains(
            "import lazy { cryptoFramework } from '@kit.CryptoArchitectureKit';",
          ),
        );
      },
    );

    test(
      'BiliMediaExportPlugin.ets uses import lazy on deferred Kits and gates orphan sweep behind lazy orphanSweepDone',
      () {
        final src = _resolveRepoFile(
          'ohos/entry/src/main/ets/bili_plugins/BiliMediaExportPlugin.ets',
        ).readAsStringSync();

        expect(
          src,
          contains(
            "import lazy { uniformTypeDescriptor as utd } from '@kit.ArkData';",
          ),
        );
        expect(
          src,
          contains(
            "import lazy { photoAccessHelper } from '@kit.MediaLibraryKit';",
          ),
        );
        expect(
          src,
          contains("import lazy { systemShare } from '@kit.ShareKit';"),
        );
        expect(src, contains('private orphanSweepDone: boolean = false;'));
        expect(src, contains('!this.orphanSweepDone'));
      },
    );
  });

  group('Wave AP3 Cold-Start Lazy Boot, Dynamic ImageCache & Binary Search', () {
    test(
      'main.dart avoids eager setupServiceLocator/OhosPipHelper.init, defers ensureDeferredBoxes post-frame, and caps OHOS browse imageCache at 48MiB',
      () {
        final src = _resolveRepoFile('lib/main.dart').readAsStringSync();

        expect(src, isNot(contains('setupServiceLocator(')));
        expect(src, isNot(contains('OhosPipHelper.init(')));
        final runAppIdx = src.indexOf('runApp(');
        final deferredIdx = src.indexOf('GStorage.ensureDeferredBoxes(');
        expect(runAppIdx, greaterThan(0));
        expect(deferredIdx, greaterThan(runAppIdx));
        expect(src, contains('PaintingBinding.instance.imageCache'));
        expect(src, contains('..maximumSizeBytes = 48 << 20;'));
      },
    );

    test(
      'PlPlayerController tightens OHOS imageCache to 28MiB during playback and restores 48MiB on final dispose',
      () {
        final src = _resolveRepoFile(
          'lib/plugin/pl_player/controller.dart',
        ).readAsStringSync();

        expect(src, contains('unawaited(OhosPipHelper.init());'));
        expect(src, contains('..maximumSizeBytes = 28 << 20;'));
        expect(src, contains('..maximumSizeBytes = 48 << 20;'));
      },
    );

    test(
      'service_locator.dart caches _initFuture and PlPlayerController uses binary search in updatePreviewIndex',
      () {
        final locator = _resolveRepoFile(
          'lib/services/service_locator.dart',
        ).readAsStringSync();
        expect(locator, contains('Future<void>? _initFuture;'));
        expect(locator, contains('final existing = _initFuture;'));
        expect(locator, contains('return _initFuture = future;'));

        final ctrl = _resolveRepoFile(
          'lib/plugin/pl_player/controller.dart',
        ).readAsStringSync();
        final fnIdx = ctrl.indexOf('void updatePreviewIndex(int seconds)');
        expect(fnIdx, isNonNegative);
        final fnBody = ctrl.substring(fnIdx, fnIdx + 1200);
        expect(fnBody, contains('while (lo < hi)'));
        expect(fnBody, contains('final mid = (lo + hi) >>> 1;'));
        expect(fnBody, contains('final index = lo > 2 ? lo - 2 : 0;'));
      },
    );

    test(
      'pl_player/view/view.dart _buildOsdPill retains ClipRRect with Radius.circular(2.5)',
      () {
        final src = _resolveRepoFile(
          'lib/plugin/pl_player/view/view.dart',
        ).readAsStringSync();
        final fnIdx = src.indexOf('Widget _buildOsdPill(');
        expect(fnIdx, isNonNegative);
        final fnBody = src.substring(fnIdx, fnIdx + 2600);
        expect(fnBody, contains('ClipRRect('));
        expect(fnBody, contains('Radius.circular(2.5)'));
      },
    );
  });

  group('Wave AP4 GalleryViewer Hero, 2.25x DPR & Cached RegExp', () {
    test(
      'gallery_viewer.dart guards duplicate URLs with indexWhere before wrapping in Hero',
      () {
        final src = _resolveRepoFile(
          'lib/common/widgets/image_viewer/gallery_viewer.dart',
        ).readAsStringSync();

        expect(
          src,
          contains(
            'widget.sources.indexWhere((e) => !e.isLongPic && e.url == item.url)',
          ),
        );
        expect(src, contains("return Hero(tag: '\${item.url}\${widget.tag}'"));
      },
    );

    test(
      'opus_content.dart enforces _kMaxLongPicPixels and 2.25x OHOS DPR ceiling',
      () {
        final src = _resolveRepoFile(
          'lib/pages/article/widgets/opus_content.dart',
        ).readAsStringSync();

        expect(src, contains('_kMaxLongPicPixels = 1048576'));
        expect(src, contains('_kOhosMaxImageDpr = 2.25'));
        expect(src, contains('.sqrt(_kMaxLongPicPixels * picW / picH)'));
      },
    );

    test(
      'live_room/view.dart caps Assets.livingBackground at 2.25x DPR on OHOS and live/view.dart lifts Obx out of item builders',
      () {
        final liveRoomView = _resolveRepoFile(
          'lib/pages/live_room/view.dart',
        ).readAsStringSync();
        final liveView = _resolveRepoFile(
          'lib/pages/live/view.dart',
        ).readAsStringSync();

        expect(
          liveRoomView,
          contains('final capOhosDpr = PlatformUtils.isOhos && rawDpr > 2.25;'),
        );
        expect(liveRoomView, contains('Assets.livingBackground'));
        expect(
          liveRoomView,
          contains('const MediaQueryData(devicePixelRatio: 2.25)'),
        );

        expect(
          liveView,
          contains('final showFirstFrame = controller.showFirstFrame.value;'),
        );
        expect(
          liveView,
          contains('final areaIndex = controller.areaIndex.value;'),
        );
        expect(
          liveView,
          contains('final tagIndex = controller.tagIndex.value;'),
        );
      },
    );

    test(
      'chat_item.dart, bili_stream_engine.dart, and grpc_req.dart cache compiled RegExps',
      () {
        final chatItem = _resolveRepoFile(
          'lib/pages/whisper_detail/widget/chat_item.dart',
        ).readAsStringSync();
        final streamEngine = _resolveRepoFile(
          'lib/bili_stream/bili_stream_engine.dart',
        ).readAsStringSync();
        final grpcReq = _resolveRepoFile(
          'lib/grpc/grpc_req.dart',
        ).readAsStringSync();

        expect(
          chatItem,
          contains(
            'static final Map<String, RegExp> _emoteRegexCache = <String, RegExp>{};',
          ),
        );
        expect(
          streamEngine,
          contains(r"static final RegExp _headerRe = RegExp(r'%(\d+)%');"),
        );
        expect(
          grpcReq,
          contains(r"static final RegExp _wsRegExp = RegExp(r'\s+');"),
        );
      },
    );
  });

  group('Wave AP5 & AP6 Hardened Nested/List Models Fuzzing', () {
    test(
      'MsgSysItem.fromJson tolerates empty, null, invalid JSON, non-Map JSON, mistyped scalars, and extracts valid web JSON',
      () {
        final empty = MsgSysItem.fromJson(<String, dynamic>{});
        expect(empty.id, isNull);
        expect(empty.content, isNull);

        final badTypes = MsgSysItem.fromJson(<String, dynamic>{
          'id': '42',
          'cursor': 'not-a-number',
          'title': 123,
          'content': null,
          'time_at': <Object?>[],
        });
        expect(badTypes.id, 42);
        expect(badTypes.cursor, isNull);
        expect(badTypes.title, isNull);
        expect(badTypes.content, isNull);
        expect(badTypes.timeAt, isNull);

        final invalidJson = MsgSysItem.fromJson(<String, dynamic>{
          'content': '{broken-json',
        });
        expect(invalidJson.content, '{broken-json');

        final arrayJson = MsgSysItem.fromJson(<String, dynamic>{
          'content': '["not","a","map"]',
        });
        expect(arrayJson.content, '["not","a","map"]');

        final nonStringWeb = MsgSysItem.fromJson(<String, dynamic>{
          'content': '{"web": 999}',
        });
        expect(nonStringWeb.content, '{"web": 999}');

        final nonStringContent = MsgSysItem.fromJson(<String, dynamic>{
          'content': 12345,
        });
        expect(nonStringContent.content, isNull);

        final validWeb = MsgSysItem.fromJson(<String, dynamic>{
          'id': 7,
          'title': 'System Notice',
          'content': '{"web": "hello web"}',
          'time_at': '2026-01-01',
        });
        expect(validWeb.id, 7);
        expect(validWeb.title, 'System Notice');
        expect(validWeb.content, 'hello web');
        expect(validWeb.timeAt, '2026-01-01');
      },
    );

    test(
      'SearchArchiveList.fromJson tolerates null tags, PHP [], non-Map vlist/slist entries, and tlist 196',
      () {
        final empty = SearchArchiveList.fromJson(<String, dynamic>{});
        expect(empty.vlist, isNull);
        expect(empty.tags, isNull);

        final phpEmpty = SearchArchiveList.fromJson(<String, dynamic>{
          'vlist': <Object?>[],
          'slist': <Object?>[],
          'tlist': <Object?>[],
        });
        expect(phpEmpty.vlist, isEmpty);
        expect(phpEmpty.tags, isEmpty);

        final mistyped = SearchArchiveList.fromJson(<String, dynamic>{
          'vlist': 'not-a-list',
          'slist': <String, dynamic>{},
          'tlist': 'not-a-map',
        });
        expect(mistyped.vlist, isNull);
        expect(mistyped.tags, isNull);

        final mixed = SearchArchiveList.fromJson(<String, dynamic>{
          'vlist': <Object?>[
            null,
            123,
            'str',
            <Object?>[],
            <String, dynamic>{
              'aid': '9876',
              'bvid': 123,
              'title': 456,
              'pic': <Object?>[],
              'description': <String, dynamic>{},
              'created': 'bad',
              'length': <String, dynamic>{},
              'playback_position': double.nan,
              'is_lesson_video': '1',
            },
          ],
          'slist': <Object?>[
            null,
            'bad',
            42,
            <String, dynamic>{
              'tid': 1,
              'count': 5,
              'name': 'Anim',
              'special_type': 'normal',
            },
          ],
          'tlist': <String, dynamic>{
            '196': <String, dynamic>{
              'tid': 196,
              'count': 3,
              'name': 'Special196',
            },
            '999': 'ignored',
          },
        });
        expect(mixed.vlist, hasLength(1));
        expect(mixed.vlist!.single.aid, 9876);
        expect(mixed.vlist!.single.isPugv, isTrue);
        expect(mixed.tags, hasLength(2));
        expect(mixed.tags!.last.tid, 196);

        // Null slist + valid tlist['196'] lazily initializes tags.
        final tlistOnly = SearchArchiveList.fromJson(<String, dynamic>{
          'slist': null,
          'tlist': <String, dynamic>{
            '196': <String, dynamic>{'tid': 196, 'count': 1, 'name': 'Only196'},
          },
        });
        expect(tlistOnly.tags, hasLength(1));
        expect(tlistOnly.tags!.single.name, 'Only196');
      },
    );

    test(
      'PlayUrlModel, Dash, Durl, BaseItem (VideoItem/AudioItem), FormatItem, Volume, and Language tolerate malformed types and NaN',
      () {
        final empty = PlayUrlModel.fromJson(<String, dynamic>{});
        expect(empty.dash, isNull);
        expect(empty.durl, isNull);
        expect(empty.supportFormats, isNull);

        final fuzzed = PlayUrlModel.fromJson(<String, dynamic>{
          'from': 123,
          'result': <Object?>[],
          'message': <String, dynamic>{},
          'quality': '80',
          'timelength': 'not-int',
          'accept_format': 99,
          'accept_description': 'not-a-list',
          'accept_quality': <Object?>[
            16,
            'bad',
            double.nan,
            double.infinity,
            80,
          ],
          'video_codecid': <Object?>[],
          'seek_param': 1,
          'seek_type': false,
          'support_formats': <Object?>[
            null,
            'bad',
            <String, dynamic>{
              'quality': 80,
              'format': 123,
              'new_description': <Object?>[],
              'display_desc': '1080P',
              'codecs': 'not-a-list',
            },
            <String, dynamic>{
              'quality': 64,
              'codecs': <Object?>[1, 'avc1.640028', null],
            },
          ],
          'dash': <String, dynamic>{
            'duration': '120',
            'minBufferTime': double.nan,
            'video': <Object?>[
              null,
              'bad',
              <String, dynamic>{
                'id': '80',
                'baseUrl': 123,
                'base_url': 'https://video.example/v.m4s',
                'backupUrl': 'not-a-list',
                'backup_url': 42,
                'bandWidth': '5000',
                'mime_type': <Object?>[],
                'codecs': 999,
                'width': '1920',
                'height': '1080',
                'frameRate': 60,
                'segmentBase': 'not-a-map',
              },
            ],
            'flac': <String, dynamic>{'audio': <Object?>[]},
            'dolby': <String, dynamic>{'audio': 'not-a-list'},
            'audio': <Object?>[
              null,
              'bad',
              <String, dynamic>{
                'id': 30280,
                'base_url': 'https://audio.example/a.m4s',
                'backup_url': <Object?>[1, 'https://backup.example/a.m4s', null],
              },
            ],
          },
          'durl': <Object?>[
            null,
            'bad',
            <String, dynamic>{
              'order': '1',
              'length': 'bad',
              'url': 'https://durl.example/1.flv',
              'backup_url': <String, dynamic>{},
            },
            <String, dynamic>{
              'order': 2,
              'url': 123,
              'backup_url': <Object?>[1, 'https://durl.example/2.flv', null],
            },
          ],
          'volume': <String, dynamic>{
            'measured_i': double.nan,
            'measured_lra': 'bad',
            'measured_tp': double.infinity,
            'measured_threshold': null,
            'target_offset': <Object?>[],
            'target_i': -14,
            'target_tp': -1,
          },
          'language': <String, dynamic>{
            'support': 'true',
            'items': <Object?>[
              null,
              'bad',
              <String, dynamic>{
                'lang': 'zh-Hans',
                'title': 'Chinese',
                'production_type': '2',
                'subtitle_lang': 123,
              },
            ],
          },
          'clip_info_list': 'not-a-list',
        });

        expect(fuzzed.quality, 80);
        expect(fuzzed.acceptQuality, <int>[16, 80]);
        expect(fuzzed.supportFormats, hasLength(2));
        expect(fuzzed.supportFormats!.first.codecs, isNull);
        expect(fuzzed.supportFormats!.last.codecs, <String>['avc1.640028']);
        expect(fuzzed.dash, isNotNull);
        expect(fuzzed.dash!.minBufferTime, isNull);
        expect(fuzzed.dash!.video, hasLength(1));
        expect(fuzzed.dash!.video!.single.backupUrl, isNull);
        expect(fuzzed.dash!.audio, hasLength(1));
        expect(
          fuzzed.dash!.audio!.single.backupUrl,
          <String>['https://backup.example/a.m4s'],
        );
        expect(fuzzed.durl, hasLength(2));
        expect(fuzzed.durl!.first.backupUrl, isNull);
        expect(
          fuzzed.durl!.last.backupUrl,
          <String>['https://durl.example/2.flv'],
        );
        expect(fuzzed.volume!.measuredI, 0);
        expect(fuzzed.language!.items, hasLength(1));

        // Direct Dash/Durl/FormatItem fuzzing with PHP [] and infinity.
        final dashInf = Dash.fromJson(<String, dynamic>{
          'minBufferTime': double.infinity,
          'video': 'bad',
          'audio': <String, dynamic>{},
        }, null);
        expect(dashInf.minBufferTime, isNull);
        expect(dashInf.video, isNull);
        expect(dashInf.audio, isNull);

        final durlBad = Durl.fromJson(<String, dynamic>{
          'backup_url': 'bad',
          'url': <Object?>[],
        });
        expect(durlBad.backupUrl, isNull);
        expect(durlBad.url, isNull);

        final fmtBad = FormatItem.fromJson(<String, dynamic>{
          'codecs': <String, dynamic>{},
          'format': 42,
        });
        expect(fmtBad.codecs, isNull);
        expect(fmtBad.format, isNull);
      },
    );

    test(
      'Eva3Comment, Eva3Toy, Eva3User, and Eva3Vote tolerate empty maps, PHP [], and mistyped nested/scalar payloads',
      () {
        final commentEmpty = Eva3Comment.fromJson(<String, dynamic>{});
        expect(commentEmpty.info, isNull);

        final commentBad = Eva3Comment.fromJson(<String, dynamic>{
          'resource_url': 123,
          'info': <Object?>[],
        });
        expect(commentBad.resourceUrl, isNull);
        expect(commentBad.info, isNull);

        final commentNestedBad = Eva3Comment.fromJson(<String, dynamic>{
          'resource_url': 'https://res',
          'info': <String, dynamic>{
            'id': 1,
            'link_show_text': <Object?>[],
            'source': <Object?>[],
          },
        });
        expect(commentNestedBad.resourceUrl, 'https://res');
        expect(commentNestedBad.info?.id, isNull);
        expect(commentNestedBad.info?.source, isNull);

        final toyEmpty = Eva3Toy.fromJson(<String, dynamic>{});
        expect(toyEmpty.info, isNull);

        final toyBad = Eva3Toy.fromJson(<String, dynamic>{
          'info': <String, dynamic>{
            'up': <Object?>[],
            'title': 99,
            'poster': <String, dynamic>{},
            'stat_text': false,
            'jump_uri': <Object?>[],
          },
        });
        expect(toyBad.info?.up, isNull);
        expect(toyBad.info?.title, isNull);

        final userBad = Eva3User.fromJson(<String, dynamic>{
          'info': <String, dynamic>{
            'user': 'not-a-map',
            'follower': 100,
            'like': <Object?>[],
            'desc': <String, dynamic>{},
          },
        });
        expect(userBad.info?.user, isNull);
        expect(userBad.info?.follower, isNull);

        final userNested = Eva3User.fromJson(<String, dynamic>{
          'info': <String, dynamic>{
            'user': <String, dynamic>{
              'mid': 123,
              'name': 'tester',
              'face': <Object?>[],
            },
          },
        });
        expect(userNested.info?.user?.mid, isNull);
        expect(userNested.info?.user?.name, 'tester');
        expect(userNested.info?.user?.face, isNull);

        final voteEmpty = Eva3Vote.fromJson(<String, dynamic>{'info': <Object?>[]});
        expect(voteEmpty.info, isNull);

        final voteBad = Eva3Vote.fromJson(<String, dynamic>{
          'info': <String, dynamic>{
            'vote_id': 77,
            'join_num': <Object?>[],
            'title': <String, dynamic>{},
          },
        });
        expect(voteBad.info?.voteId, isNull);
        expect(voteBad.info?.joinNum, isNull);
        expect(voteBad.info?.title, isNull);
      },
    );

    test(
      'HistoryItemModel and HistoryData tolerate empty maps, PHP [], non-Map history, and mistyped covers/scalars',
      () {
        final empty = HistoryItemModel.fromJson(<String, dynamic>{});
        expect(empty.title, isNull);
        expect(empty.covers, isNull);
        expect(empty.history.oid, isNull);

        final fuzzed = HistoryItemModel.fromJson(<String, dynamic>{
          'title': 123,
          'cover': <Object?>[],
          'covers': 'not-a-list',
          'uri': <String, dynamic>{},
          'history': <Object?>[],
          'videos': 'bad',
          'author_name': 99,
          'author_mid': 'bad',
          'view_at': <Object?>[],
          'progress': 'not-int',
          'badge': 42,
          'show_title': <Object?>[],
          'duration': <String, dynamic>{},
          'is_fav': '1',
          'kid': <Object?>[],
          'tag_name': 1,
          'live_status': 'bad',
        });
        expect(fuzzed.title, isNull);
        expect(fuzzed.covers, isNull);
        expect(fuzzed.isFav, 1);

        final validCovers = HistoryItemModel.fromJson(<String, dynamic>{
          'title': 'Watch item',
          'covers': <Object?>[1, 'https://img.example/1.jpg', null],
          'history': <String, dynamic>{
            'oid': 12345,
            'cid': 0,
            'business': 'archive',
          },
        });
        expect(validCovers.covers, <String>['https://img.example/1.jpg']);
        expect(validCovers.history.oid, 12345);
        expect(validCovers.history.cid, isNull);

        final historyDataBad = HistoryData.fromJson(<String, dynamic>{
          'tab': 'not-a-list',
          'list': <String, dynamic>{},
        });
        expect(historyDataBad.tab, isNull);
        expect(historyDataBad.list, isNull);

        final historyDataMixed = HistoryData.fromJson(<String, dynamic>{
          'tab': <Object?>[null, 'bad'],
          'list': <Object?>[
            null,
            1,
            <String, dynamic>{'title': 'ok', 'history': <Object?>[]},
          ],
        });
        expect(historyDataMixed.tab, isEmpty);
        expect(historyDataMixed.list, hasLength(1));
        expect(historyDataMixed.list!.single.title, 'ok');
      },
    );

    test(
      'SpaceData, SpaceCard, Top/TopImage, SpaceOpusData, and Guard (_countRegExp) tolerate malformed nested payloads',
      () {
        final spaceEmpty = SpaceData.fromJson(<String, dynamic>{});
        expect(spaceEmpty.card, isNull);
        expect(spaceEmpty.guard, isNull);

        final cardBad = SpaceCard.fromJson(<String, dynamic>{
          'mid': 123,
          'name': <Object?>[],
          'face': <String, dynamic>{},
          'regtime': 'bad',
          'birthday': 1999,
          'fans': '1000',
          'level_info': <Object?>[],
          'pendant': 'bad',
          'official_verify': <Object?>[],
          'vip': <Object?>[],
          'likes': 'bad',
          'achieve': <Object?>[],
          'relation': <Object?>[],
          'live_fans_wearing': <Object?>[],
          'space_tag': <Object?>[
            null,
            'bad',
            <String, dynamic>{'type': 'location', 'title': 'SH'},
            <String, dynamic>{'type': 'ignored', 'title': 'X'},
          ],
          'pr_info': <Object?>[],
          'followings_followed_upper': <Object?>[],
        });
        expect(cardBad.mid, isNull);
        expect(cardBad.fans, 1000);
        expect(cardBad.levelInfo, isNull);
        expect(cardBad.spaceTag, hasLength(1));
        expect(cardBad.spaceTag!.single.title, 'SH');

        final topBad = Top.fromJson(<String, dynamic>{'result': 'not-a-list'});
        expect(topBad.imgUrls, isNull);

        final topMixed = Top.fromJson(<String, dynamic>{
          'result': <Object?>[
            null,
            123,
            <String, dynamic>{
              'item': <Object?>[],
              'title': <Object?>[],
              'cover': 999,
            },
            <String, dynamic>{
              'cover': 'https://cover.example/bg.png',
              'item': <String, dynamic>{
                'image': <String, dynamic>{
                  'default_image': 123,
                  'location': '0-10-20',
                  'height': 0,
                },
              },
              'title': <String, dynamic>{
                'title': 1,
                'sub_title': <Object?>[],
                'sub_title_color_format': <String, dynamic>{
                  'colors': 'not-a-list',
                },
              },
            },
            <String, dynamic>{
              'item': <String, dynamic>{
                'image': <String, dynamic>{
                  'default_image': 'https://cover.example/hdr.png',
                  'location': 'bad-loc-nan',
                  'height': double.nan,
                },
              },
            },
          ],
        });
        expect(topMixed.imgUrls, hasLength(3));
        expect(topMixed.imgUrls![1].dy, 0);
        expect(
          topMixed.imgUrls![1].title?.subTitleColorFormat?.colors,
          isNull,
        );
        expect(topMixed.imgUrls![2].header, 'https://cover.example/hdr.png');

        final opusBad = SpaceOpusData.fromJson(<String, dynamic>{
          'has_more': 'true',
          'items': 'not-a-list',
          'offset': 42,
        });
        expect(opusBad.items, isNull);
        expect(opusBad.offset, isNull);

        final opusMixed = SpaceOpusData.fromJson(<String, dynamic>{
          'has_more': true,
          'items': <Object?>[
            null,
            'bad',
            <String, dynamic>{
              'content': 1,
              'opus_id': <Object?>[],
              'stat': <Object?>[],
              'cover': <Object?>[],
            },
          ],
        });
        expect(opusMixed.hasMore, isTrue);
        expect(opusMixed.items, hasLength(1));
        expect(opusMixed.items!.single.stat, isNull);
        expect(opusMixed.items!.single.cover, isNull);

        final guardBad = Guard.fromJson(<String, dynamic>{
          'uri': 123,
          'item': 'not-a-list',
          'desc': '无数字描述',
        });
        expect(guardBad.uri, '123');
        expect(guardBad.item, isNull);
        expect(guardBad.count, isNull);

        final guardValid = Guard.fromJson(<String, dynamic>{
          'uri': 'https://live.bilibili.com',
          'item': <Object?>[
            null,
            'bad',
            <String, dynamic>{'mid': '555', 'name': 'guardUser', 'face': 123},
          ],
          'desc': '42人正在守护',
        });
        expect(guardValid.item, hasLength(1));
        expect(guardValid.item!.single.mid, 555);
        expect(guardValid.item!.single.name, 'guardUser');
        expect(guardValid.item!.single.face, isNull);
        expect(guardValid.count, '42');
      },
    );
  });

  group('Post-R37 Real-Device Hotfixes (Background Video Resume & Gallery Padding Lock)', () {
    test(
      'Background/lockscreen does not tear down video track (no file-local-options/vid=no on background) and refreshes VO on foreground',
      () {
        final viewSrc = _resolveRepoFile('lib/plugin/pl_player/view/view.dart').readAsStringSync();
        expect(viewSrc, isNot(contains("'file-local-options/vid'")));

        final ctrlSrc = _resolveRepoFile('lib/plugin/pl_player/controller.dart').readAsStringSync();
        expect(ctrlSrc, isNot(contains('onlyPlayAudio.value || isBackgroundAudioOnly')));

        final mpvSrc = _resolveRepoFile('ohos/entry/src/main/cpp/mpv_session.cpp').readAsStringSync();
        expect(mpvSrc, contains('surfaceWidth = s.lastSurfaceWidth;'));
        expect(mpvSrc, contains('surfaceHeight = s.lastSurfaceHeight;'));
        expect(mpvSrc, contains('surfaceWidth > 0 && surfaceHeight > 0'));
        expect(mpvSrc, contains('mpv_get_property(s.handle, "audio-pts"'));

        final abilitySrc = _resolveRepoFile('ohos/entry/src/main/ets/entryability/EntryAbility.ets').readAsStringSync();
        expect(abilitySrc, contains('this.playerPlugin?.onAppForeground()'));

        final pluginSrc = _resolveRepoFile('ohos/entry/src/main/ets/bili_plugins/BiliPlayerPlugin.ets').readAsStringSync();
        expect(pluginSrc, contains('public onAppForeground(): void'));
        expect(pluginSrc, contains('wasMpvAudioOnly &&'));
      },
    );

    test(
      'GalleryViewer holds tmpPadding via lockTmpPadding/unlockTmpPadding so underlying page does not shift on open/close',
      () {
        final mainSrc = _resolveRepoFile('lib/main.dart').readAsStringSync();
        expect(mainSrc, contains('void lockTmpPadding('));
        expect(mainSrc, contains('void unlockTmpPadding()'));
        expect(mainSrc, contains('_tmpPaddingLockCount'));
        expect(mainSrc, isNot(contains('final savedTmpPadding = tmpPadding;\n    tmpPadding = null;')));

        final gallerySrc = _resolveRepoFile('lib/common/widgets/image_viewer/gallery_viewer.dart').readAsStringSync();
        expect(gallerySrc, contains('lockTmpPadding(padding, orientation);'));
        expect(gallerySrc, contains('unlockTmpPadding();'));
      },
    );
  });
}
