import 'dart:async' show unawaited;
import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/harmony/adapters/harmony_home_adapter.dart'
    show HarmonySinkProgress;
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_exporter.dart';
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_model.dart';
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_sheet.dart';
import 'package:PiliPlus/harmony/features/reply_tree/harmony_reply_thread_sheet.dart';
import 'package:PiliPlus/harmony/harmony_native_bridge.dart';
import 'package:PiliPlus/harmony/harmony_native_chrome.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/pages/dynamics/harmony_dynamic_detail_page.dart';
import 'package:PiliPlus/harmony/pages/dynamics/harmony_dynamics_page.dart';
import 'package:PiliPlus/harmony/pages/home/harmony_home_page.dart';
import 'package:PiliPlus/harmony/pages/main/harmony_main_shell.dart';
import 'package:PiliPlus/harmony/pages/video/harmony_video_detail_page.dart';
import 'package:PiliPlus/harmony/theme/harmony_theme.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/reply_reply/controller.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Thin facade consumed by the `<10` Phase 2 injection hooks in upstream PiliPlus.
///
/// Every method is strictly gated by [HarmonyPlatform.isHarmony]: on Android,
/// iOS, Desktop, and Web (without `FORCE_HARMONY_UI=true`), every override
/// returns `null` / `false` / the untouched input so upstream PiliPlus stays
/// 100% unmodified at runtime.
abstract final class HarmonyOverrides {
  static final Map<String, WidgetBuilder> _pageOverrides =
      <String, WidgetBuilder>{};
  static bool _initialized = false;

  /// True when HarmonyOS overrides are active.
  static bool get isEnabled => HarmonyPlatform.isHarmony;

  /// Hook 0 (`lib/main.dart` -> `main()`):
  /// Idempotently registers the HarmonyOS page overrides (`'/'`, `'/home'`,
  /// `'/dynamics'`, `'/dynamicDetail'`, `'/videoV'`) and initializes the
  /// HarmonyOS native channel bridges (Photos gallery save, System Share,
  /// full-screen window material) when running on HarmonyOS. Strict no-op on
  /// Android, iOS, Desktop, and Web (unless `FORCE_HARMONY_UI=true`).
  static void init() {
    if (!isEnabled || _initialized) {
      return;
    }
    _initialized = true;

    _registerDefaultPageOverrides();

    if (HarmonyPlatform.isNativeOhos) {
      HarmonyReplyShareExporter.nativePhotoSaver ??=
          (Uint8List pngBytes, String fileName) =>
              HarmonyNativeBridge.saveImageToGallery(
                bytes: pngBytes,
                ext: 'png',
                title: fileName,
              );
      HarmonyReplyShareExporter.nativeImageSharer ??=
          (Uint8List pngBytes, String fileName, String? shareText) =>
              HarmonyNativeBridge.shareImageBytes(
                bytes: pngBytes,
                ext: 'png',
                title: (shareText != null && shareText.isNotEmpty)
                    ? shareText
                    : fileName,
              );
      unawaited(
        HarmonyNativeBridge.configureWindowMaterial(fullScreenLayout: true),
      );
      unawaited(HarmonyNativeChrome.instance.init());
    }
  }

  static void _registerDefaultPageOverrides() {
    registerPageOverride('/', (_) => const HarmonyMainShell());
    registerPageOverride('/home', (_) => const HarmonyHomePage());
    registerPageOverride('/dynamics', (_) => const HarmonyDynamicsPage());
    registerPageOverride(
      '/dynamicDetail',
      (_) => const HarmonyDynamicDetailPage(),
    );
    registerPageOverride('/videoV', (_) => const HarmonyVideoDetailPage());
  }

  /// Hook 1 (`lib/utils/theme_utils.dart` or `lib/main.dart`):
  /// Enhances [base] with our HarmonyOS 7 Luminous HDS theme when on HarmonyOS;
  /// returns [base] untouched on all other platforms.
  static ThemeData buildTheme(
    ThemeData base, {
    Color? accentColor,
    bool? glassEnabled,
  }) {
    if (!isEnabled) {
      return base;
    }
    return HarmonyTheme.apply(
      base,
      accentColor: accentColor,
      glassEnabled: glassEnabled ?? HarmonyPlatform.glassEnabled.value,
    );
  }

  /// Default GetX [Transition] hint for non-video routes on HarmonyOS.
  ///
  /// Note: `bggRGjQaUbCoE/getx@dev` removed `CustomTransition`; for the
  /// launcher-style video background sink transition, use [pushSinkRoute] or
  /// [buildSinkRoute] from `PageUtils.toVideoPage`.
  static Transition? get defaultTransition =>
      isEnabled ? Transition.cupertino : null;

  /// Reusable [RouteTransitionsBuilder] for HarmonyOS launcher sink transitions,
  /// returning `null` when `!isEnabled`.
  static RouteTransitionsBuilder? sinkTransitionsBuilder({Rect? sourceRect}) {
    if (!isEnabled) {
      return null;
    }
    return harmonySinkTransitionsBuilder(sourceRect: sourceRect);
  }

  /// Builds a standalone [HarmonySinkPageRoute] when on HarmonyOS, or returns
  /// `null` when `!isEnabled`.
  static PageRoute<T>? buildSinkRoute<T>({
    required WidgetBuilder builder,
    String? routeName,
    Object? arguments,
    Rect? sourceRect,
  }) {
    if (!isEnabled) {
      return null;
    }
    return HarmonySinkPageRoute<T>(
      builder: builder,
      sourceRect: sourceRect,
      onSinkProgress: HarmonySinkProgress.instance.setProgress,
      settings: RouteSettings(name: routeName, arguments: arguments),
    );
  }

  /// Hook 2 (`lib/utils/page_utils.dart` -> `PageUtils.toVideoPage`):
  /// Pushes a page with our launcher-style video background sink transition via
  /// `Get.key.currentState!.push(HarmonySinkPageRoute(...))` (or
  /// `pushReplacement` when [off] is `true`).
  ///
  /// Returns `null` when `!isEnabled` (or if the navigator is not mounted) so
  /// upstream PiliPlus executes its normal `Get.toNamed` path untouched.
  static Future<T?>? pushSinkRoute<T>({
    required WidgetBuilder builder,
    String? routeName,
    Object? arguments,
    Rect? sourceRect,
    bool off = false,
  }) {
    if (!isEnabled) {
      return null;
    }
    final navigator = Get.key.currentState;
    if (navigator == null) {
      return null;
    }
    final route = HarmonySinkPageRoute<T>(
      builder: builder,
      sourceRect: sourceRect,
      onSinkProgress: HarmonySinkProgress.instance.setProgress,
      settings: RouteSettings(name: routeName, arguments: arguments),
    );
    if (off) {
      return navigator.pushReplacement<T, Object?>(route);
    }
    return navigator.push<T>(route);
  }

  /// Hook 3 (`lib/pages/video/reply/widgets/reply_item_grpc.dart` `_morePanel`):
  /// Opens the HarmonyOS Reply Share card sheet when active.
  ///
  /// Automatically enriches source cover/title/UP name from the active video or
  /// dynamic route when not explicitly provided. Returns `true` if handled, or
  /// `false` when `!isEnabled` or [replyItem] is unsupported so the caller falls
  /// through cleanly.
  static bool showReplyShareSheet(
    BuildContext context, {
    required Object? replyItem,
    int? upMid,
    String sourceCover = '',
    String sourceTitle = '',
    String sourceUpName = '',
    String? shareLink,
    HarmonyReplyShareTheme? initialTheme,
  }) {
    if (!isEnabled) {
      return false;
    }

    var resolvedCover = sourceCover;
    var resolvedTitle = sourceTitle;
    var resolvedUpName = sourceUpName;
    var resolvedLink = shareLink;

    if (replyItem is ReplyInfo &&
        (resolvedTitle.isEmpty ||
            resolvedCover.isEmpty ||
            resolvedLink == null ||
            resolvedLink.isEmpty)) {
      final ctxMeta = _resolveReplySourceFromRoute(replyItem);
      if (resolvedCover.isEmpty) resolvedCover = ctxMeta.cover;
      if (resolvedTitle.isEmpty) resolvedTitle = ctxMeta.title;
      if (resolvedUpName.isEmpty) resolvedUpName = ctxMeta.upName;
      if (resolvedLink == null || resolvedLink.isEmpty) {
        resolvedLink = ctxMeta.shareLink;
      }
    }

    final data = HarmonyReplyShareData.tryFromDynamic(
      replyItem,
      upMid: upMid,
      sourceCover: resolvedCover,
      sourceTitle: resolvedTitle,
      sourceUpName: resolvedUpName,
      shareLink: resolvedLink,
    );
    if (data == null) {
      return false;
    }
    final hostContext = Get.context ?? (context.mounted ? context : null);
    if (hostContext == null) {
      return false;
    }
    HarmonyReplyShareSheet.show(
      hostContext,
      data: data,
      initialTheme: initialTheme,
    );
    return true;
  }

  /// Opens the HarmonyOS DFS sub-reply thread sheet ([HarmonyReplyThreadSheet])
  /// when HarmonyOS overrides are active.
  ///
  /// Automatically enriches source cover/title/UP name/share link from the
  /// active video or dynamic route when [firstFloor] is provided and explicit
  /// metadata is omitted. Returns `null` when `!isEnabled` or no mounted host
  /// [BuildContext] is available so callers can fall back cleanly.
  static Future<void>? showReplyThreadSheet(
    BuildContext context, {
    required int oid,
    required int rpid,
    required int replyType,
    int? id,
    int? dialog,
    ReplyInfo? firstFloor,
    Int64? upMid,
    bool initialShowTree = true,
    String sourceCover = '',
    String sourceTitle = '',
    String sourceUpName = '',
    String? shareLink,
    VideoReplyReplyController? controller,
  }) {
    if (!isEnabled) {
      return null;
    }
    final hostContext = Get.context ?? (context.mounted ? context : null);
    if (hostContext == null) {
      return null;
    }

    var resolvedCover = sourceCover;
    var resolvedTitle = sourceTitle;
    var resolvedUpName = sourceUpName;
    var resolvedLink = shareLink;

    if (firstFloor != null &&
        (resolvedTitle.isEmpty ||
            resolvedCover.isEmpty ||
            resolvedLink == null ||
            resolvedLink.isEmpty)) {
      final ctxMeta = _resolveReplySourceFromRoute(firstFloor);
      if (resolvedCover.isEmpty) resolvedCover = ctxMeta.cover;
      if (resolvedTitle.isEmpty) resolvedTitle = ctxMeta.title;
      if (resolvedUpName.isEmpty) resolvedUpName = ctxMeta.upName;
      if (resolvedLink == null || resolvedLink.isEmpty) {
        resolvedLink = ctxMeta.shareLink;
      }
    }

    return HarmonyReplyThreadSheet.show(
      hostContext,
      oid: oid,
      rpid: rpid,
      replyType: replyType,
      id: id,
      dialog: dialog,
      firstFloor: firstFloor,
      upMid: upMid,
      initialShowTree: initialShowTree,
      sourceCover: resolvedCover,
      sourceTitle: resolvedTitle,
      sourceUpName: resolvedUpName,
      shareLink: resolvedLink,
      controller: controller,
    );
  }

  /// Registers a HarmonyOS-specific page override for [routeName] (e.g. `'/home'`,
  /// `'/'`, `'/videoV'`) without modifying `lib/router/app_pages.dart` repeatedly.
  static void registerPageOverride(String routeName, WidgetBuilder builder) {
    _pageOverrides[routeName] = builder;
  }

  /// Removes a previously registered page override for [routeName].
  static void unregisterPageOverride(String routeName) {
    _pageOverrides.remove(routeName);
  }

  /// Hook 4 (`lib/router/app_pages.dart`):
  /// Resolves a registered HarmonyOS page override for [routeName], or calls
  /// [fallback] when `!isEnabled` or no override is registered.
  ///
  /// When [context] is omitted (e.g. inside GetX's `GetPage(page: () => ...)`
  /// factory), wraps the override builder in a [Builder] only if an override is
  /// actually registered for [routeName].
  static Widget resolveHarmonyPage(
    String routeName,
    Widget Function() fallback, {
    BuildContext? context,
  }) {
    if (!isEnabled) {
      return fallback();
    }
    final builder = _pageOverrides[routeName];
    if (builder == null) {
      return fallback();
    }
    if (context != null) {
      return builder(context);
    }
    return Builder(builder: builder);
  }

  /// Convenience wrapper for `GetPage(page: ...)` that returns the HarmonyOS
  /// override if registered and active, otherwise [fallback].
  static Widget wrapRoutePage(
    String routeName,
    BuildContext context,
    Widget fallback,
  ) {
    return resolveHarmonyPage(routeName, () => fallback, context: context);
  }

  /// Allows `ohos_plugins/bili_harmony_native` to register native HarmonyOS
  /// photo gallery saving (`PhotoLibrarySaver`) at app startup.
  static void registerNativePhotoSaver(HarmonyPhotoSaver? saver) {
    HarmonyReplyShareExporter.nativePhotoSaver = saver;
  }

  /// Allows `ohos_plugins/bili_harmony_native` to register native HarmonyOS
  /// system share (`systemShare`) at app startup.
  static void registerNativeImageSharer(HarmonyImageSharer? sharer) {
    HarmonyReplyShareExporter.nativeImageSharer = sharer;
  }

  static _ReplySourceMeta _resolveReplySourceFromRoute(ReplyInfo reply) {
    var cover = '';
    var title = '';
    var upName = '';
    String? shareLink;

    try {
      final currentRoute = Get.currentRoute;
      final args = Get.arguments;
      final hasRoot = reply.hasRoot();
      final rootId = hasRoot ? reply.root.toInt() : reply.id.toInt();

      if (currentRoute == '/videoV' && args is Map) {
        final heroTag = args['heroTag']?.toString();
        final videoType = args['videoType'];
        if (heroTag != null &&
            (videoType == VideoType.pgc || videoType == VideoType.pugv)) {
          final ctr = Get.find<PgcIntroController>(tag: heroTag);
          final pgcItem = ctr.pgcItem;
          final episode = ctr.findEpisode(ctr.cid.value);
          cover = episode.cover ?? '';
          title =
              episode.shareCopy ??
              '${pgcItem.title ?? ''} ${episode.showTitle ?? episode.longTitle ?? ''}'
                  .trim();
          upName = pgcItem.upInfo?.uname ?? '';
        } else if (heroTag != null) {
          final ctr = Get.find<UgcIntroController>(tag: heroTag);
          final detail = ctr.videoDetail.value;
          cover = detail.pic ?? '';
          title = detail.title ?? '';
          upName = detail.owner?.name ?? '';

          var link =
              'https://www.bilibili.com/video/av${reply.oid}?comment_on=1&comment_root_id=$rootId${hasRoot ? '&comment_secondary_id=${reply.id}' : ''}';
          final cid = ctr.cid.value;
          final part = detail.pages?.indexWhere((i) => i.cid == cid) ?? -1;
          if (part > 0) {
            link += '&p=${part + 1}';
          }
          shareLink = link;
        }
      } else if (currentRoute.startsWith('/dynamicDetail') && args is Map) {
        final item = args['item'];
        if (item is DynamicItemModel) {
          upName = item.modules.moduleAuthor?.name ?? '';
          final major = item.modules.moduleDynamic?.major;
          cover = major?.archive?.cover ?? major?.pgc?.cover ?? '';
          title =
              major?.archive?.title ??
              major?.pgc?.title ??
              item.modules.moduleDynamic?.desc?.text ??
              '';
        }
      }
    } catch (_) {
      // Source metadata is best-effort; card remains valid without it.
    }

    return _ReplySourceMeta(
      cover: cover,
      title: title,
      upName: upName,
      shareLink: shareLink,
    );
  }
}

class _ReplySourceMeta {
  const _ReplySourceMeta({
    required this.cover,
    required this.title,
    required this.upName,
    required this.shareLink,
  });

  final String cover;
  final String title;
  final String upName;
  final String? shareLink;
}
