// ignore_for_file: constant_identifier_names

import 'dart:async' show StreamSubscription;
import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/fav_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote.dart';
import 'package:PiliPlus/pages/fan/view.dart';
import 'package:PiliPlus/pages/follow/view.dart';
import 'package:PiliPlus/pages/follow_type/followed/view.dart';
import 'package:PiliPlus/pages/live/view.dart';
import 'package:PiliPlus/pages/rank/view.dart';
import 'package:PiliPlus/pages/subscription_detail/view.dart';
import 'package:PiliPlus/pages/video/reply_reply/view.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/url_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:jni/jni.dart';
import 'package:material_ui/material_ui.dart';

abstract final class PiliScheme {
  static late AppLinks appLinks;
  static StreamSubscription? listener;
  static final uriDigitRegExp = RegExp(r'/(\d+)');
  static final _prefixRegex = RegExp(r'^\S+://');

  static void init() {
    // Register our protocol only on Windows platform
    // registerProtocolHandler('bilibili');
    appLinks = AppLinks();

    listener?.cancel();
    listener = appLinks.uriLinkStream.listen(
      PlatformUtils.isDesktop ? _desktopRoutePush : routePush,
      onError: (_) {},
    );
  }

  static Future<bool> _desktopRoutePush(Uri uri) {
    WindowController.instance.window
      ?..show()
      ..focus();
    return routePush(uri);
  }

  static int? _videoProgress(Map<String, String> queryParameters) {
    if (queryParameters['start_progress'] case final p?) {
      if (int.tryParse(p) case final progress? when progress >= 0) {
        return progress;
      }
    }
    if (queryParameters['dm_progress'] case final p?) {
      if (int.tryParse(p) case final progress? when progress >= 0) {
        // 弹幕定位：与官方客户端一致，提前 3 秒
        return progress > 3000 ? progress - 3000 : 0;
      }
    }
    if (queryParameters['t'] case final t0?) {
      if (double.tryParse(t0) case final t1? when t1.isFinite && t1 >= 0) {
        final ms = t1 * 1000;
        if (ms.isFinite) {
          return ms.toInt();
        }
      }
    }
    return null;
  }

  static Map<String, String> _safeQueryParams(Uri uri) {
    try {
      return uri.queryParameters;
    } on ArgumentError {
      return const <String, String>{};
    } on FormatException {
      return const <String, String>{};
    }
  }

  static Future<bool> routePushFromUrl(
    String url, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
  }) async {
    try {
      url = url.trim();
      if (url.isEmpty) {
        return false;
      }
      if (url.startsWith('//')) {
        url = 'https:$url';
      } else if (!_prefixRegex.hasMatch(url)) {
        url = 'https://$url';
      }
      final uri = Uri.tryParse(url);
      if (uri == null) {
        return false;
      }
      return await routePush(
        uri,
        selfHandle: selfHandle,
        off: off,
        parameters: parameters,
        businessId: businessId,
        oid: oid,
      );
    } catch (_) {
      return false;
    }
  }

  /// 路由跳转
  static Future<bool> routePush(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
  }) async {
    try {
      return await _routePushImpl(
        uri,
        selfHandle: selfHandle,
        off: off,
        parameters: parameters,
        businessId: businessId,
        oid: oid,
      );
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _routePushImpl(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
    int depth = 0,
  }) async {
    // if (kDebugMode) debugPrint('onAppLink: $uri');

    final String scheme = uri.scheme;
    final String host = uri.host;
    final String path = uri.path;

    switch (scheme) {
      case 'bilibili':
        switch (host) {
          case 'root':
            Get.key.currentState?.popUntil(
              (Route<dynamic> route) => route.isFirst,
            );
            return true;
          case 'pgc':
            // bilibili://pgc/season/ep/123456?h5_awaken_params=random
            String? id = uriDigitRegExp.firstMatch(path)?.group(1);
            if (id != null) {
              bool isEp = path.contains('/ep/');
              final epId = isEp ? int.tryParse(id) : null;
              if (isEp && epId == null) return false;
              PageUtils.viewPgc(
                seasonId: isEp ? null : id,
                epId: epId,
                progress: _videoProgress(_safeQueryParams(uri)),
                off: off,
              );
              return true;
            }
            return false;
          case 'space':
            // bilibili://space/12345678?frommodule=XX&h5awaken=random
            String? mid = uriDigitRegExp.firstMatch(path)?.group(1);
            if (mid != null) {
              if (path.startsWith('/realname')) {
                RequestUtils.showUserRealName(mid);
                return true;
              }
              PageUtils.toDupNamed('/member?mid=$mid', off: off);
              return true;
            }
            return false;
          case 'story':
          case 'video':
            // bilibili://video/12345678?page=0&h5awaken=random
            // bilibili://video/av12345678?p=2
            // bilibili://video/12345678?dm_progress=123000&cid=12345678&dmid=12345678
            // bilibili://video/{aid}/?comment_root_id=***&comment_secondary_id=***
            final queryParameters = _safeQueryParams(uri);
            final (rootRpId, secondRpId) = parseCommentId(queryParameters);
            final aidStr = uriDigitRegExp.firstMatch(path)?.group(1);
            int? aid = aidStr != null ? int.tryParse(aidStr) : null;
            String? bvid;
            if (aid == null) {
              final matched = IdUtils.matchAvorBv(input: path);
              aid = matched.av;
              bvid = matched.bv;
            }
            if (aid != null || bvid != null) {
              final cidStr = queryParameters['cid'];
              final cid = cidStr != null ? int.tryParse(cidStr) : null;
              if (cid != null) {
                PageUtils.toVideoPage(
                  aid: aid,
                  bvid: bvid,
                  cid: cid,
                  progress: _videoProgress(queryParameters),
                  off: off,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                  dimension: null,
                );
              } else {
                final pageParam = queryParameters['page'];
                final parsedPage =
                    pageParam != null ? int.tryParse(pageParam) : null;
                final part =
                    queryParameters['p'] ??
                    (parsedPage != null && parsedPage >= 0
                        ? '${parsedPage + 1}'
                        : null);
                videoPush(
                  aid,
                  bvid,
                  off: off,
                  progress: _videoProgress(queryParameters),
                  part: part,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
              }
              return true;
            }
            return false;
          case 'live':
            // bilibili://live/12345678?extra_jump_from=1&from=1&is_room_feed=1&h5awaken=random
            String? roomIdStr = uriDigitRegExp.firstMatch(path)?.group(1);
            final roomId = roomIdStr != null ? int.tryParse(roomIdStr) : null;
            if (roomId != null) {
              PageUtils.toLiveRoom(roomId, off: off);
              return true;
            }
            return false;
          case 'bangumi':
            // bilibili://bangumi/season/12345678?h5_awaken_params=random
            if (path.startsWith('/season')) {
              String? seasonId = uriDigitRegExp.firstMatch(path)?.group(1);
              if (seasonId != null) {
                PageUtils.viewPgc(seasonId: seasonId, epId: null, off: off);
                return true;
              }
            }
            return false;
          case 'opus':
            bool hasMatch = _onPushDynDetail(uri, off);
            return hasMatch;
          case 'search':
            final keyword = _safeQueryParams(uri)['keyword'];
            if (keyword != null) {
              PageUtils.toDupNamed(
                '/searchResult',
                parameters: {'keyword': keyword},
                off: off,
              );
              return true;
            }
            Get.toNamed('/search');
            return true;
          case 'article':
            // bilibili://article/40679479?jump_opus=1&jump_opus_type=1&opus_type=article&h5awaken=random
            String? id = uriDigitRegExp.firstMatch(path)?.group(1);
            if (id != null) {
              ArticlePage.toArticlePage(
                id: id,
                type: .read,
                off: off,
              );
              return true;
            }
            return false;
          case 'comment':
            if (path.startsWith("/detail/") || path.startsWith("/msg_fold/")) {
              // bilibili://comment/detail/17/832703053858603029/238686570016/?subType=0&anchor=238686628816&showEnter=1&extraIntentId=0&scene=1&enterName=%E6%9F%A5%E7%9C%8B%E5%8A%A8%E6%80%81%E8%AF%A6%E6%83%85&enterUri=bilibili://following/detail/832703053858603029
              // bilibili://comment/msg_fold/1/22222/33333/11111/?enterUri=bilibili://video/22222 //(aid)
              // bilibili://comment/msg_fold/11/22222/33333/11111/?enterUri=bilibili://following/detail/44444 (dynId)
              final pathSegs = uri.pathSegments;
              if (pathSegs.length < 4) return false;
              final queryParams = _safeQueryParams(uri);
              final type = int.tryParse(pathSegs[1]); // business_id
              final oid = pathSegs[2]; // subject_id
              final rootRpId = int.tryParse(
                pathSegs[3],
              ); // root_id // target_id
              if (type == null || rootRpId == null) return false;
              final anchor = queryParams['anchor']; // comment_secondary_id
              final secondRpId = anchor != null ? int.tryParse(anchor) : null;
              if (BiliUtils.isDynOrArticle(type)) {
                String? dynId;
                if (type == 17) {
                  dynId = oid;
                } else {
                  final enterUri = queryParams['enterUri'];
                  if (enterUri != null) {
                    dynId = uriDigitRegExp.firstMatch(enterUri)?.group(1);
                  }
                  if (dynId == null) return false;
                }
                PageUtils.pushDynFromId(
                  id: dynId,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
              } else {
                final oidInt = int.tryParse(oid);
                if (oidInt == null) return false;
                if (type == 1) {
                  videoPush(
                    oidInt,
                    null,
                    rootRpId: rootRpId,
                    secondRpId: secondRpId,
                  );
                } else {
                  // TODO:
                  final enterUri = queryParams['enterUri'];
                  VideoReplyReplyPanel.toReply(
                    oid: oidInt,
                    rootId: rootRpId,
                    rpId: secondRpId,
                    type: type,
                    uri: enterUri != null
                        ? Uri.tryParse(enterUri)
                        : const [11, 16, 17].contains(type)
                        ? Uri(
                            scheme: 'bilibili',
                            host: 'following',
                            path: 'detail/$oid',
                          )
                        : null,
                  );
                }
              }
              return true;
            }
            return false;
          case 'following':
            // businessId == 17 => dynId == oid
            // bilibili://following/detail/832703053858603029 (dynId)
            // bilibili://following/detail/12345678?comment_root_id=654321\u0026comment_on=1
            String? cvid = RegExp(
              r'^/detail/cv(\d+)',
              caseSensitive: false,
            ).matchAsPrefix(path)?.group(1);
            if (cvid != null) {
              ArticlePage.toArticlePage(
                id: cvid,
                type: .read,
                off: off,
              );
              return true;
            }
            if ((oid != null || BiliUtils.isDynOrArticle(businessId)) &&
                path.startsWith("/detail/")) {
              final queryParameters = _safeQueryParams(uri);
              final dynId = uriDigitRegExp.firstMatch(path)?.group(1);
              final (rootRpId, secondRpId) = parseCommentId(queryParameters);
              if (dynId != null && rootRpId != null) {
                PageUtils.pushDynFromId(
                  id: dynId,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
                return true;
              }
            }
            return _onPushDynDetail(uri, off);
          case 'album':
            String? rid = uriDigitRegExp.firstMatch(path)?.group(1);
            if (rid != null) {
              PageUtils.pushDynFromId(rid: rid, off: off);
              return true;
            }
            return false;
          case 'medialist':
            String? mediaId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (mediaId != null) {
              PageUtils.toDupNamed(
                '/favDetail',
                parameters: {
                  'mediaId': mediaId,
                  'heroTag': Utils.makeHeroTag(mediaId),
                },
                off: off,
              );
              return true;
            }
            return false;
          // bilibili://browser/?url=https%3A%2F%2Fwww.bilibili.com%2F
          case 'browser':
            if (selfHandle || depth >= 3) return false;
            final url = _safeQueryParams(uri)['url'];
            if (url != null) {
              final parsed = Uri.tryParse(url.trim());
              final parsedScheme = parsed?.scheme.toLowerCase();
              if (parsed != null &&
                  (parsedScheme == 'http' || parsedScheme == 'https')) {
                if (_isBiliOrShortLinkHost(parsed.host)) {
                  await _fullPathPush(
                    parsed,
                    selfHandle: selfHandle,
                    off: off,
                    parameters: parameters,
                    depth: depth + 1,
                  );
                  return true;
                }
                if (Pref.openInBrowser) {
                  _launchExternalOrWebview(parsed, off, parameters);
                } else {
                  _toWebview(parsed.toString(), off, parameters);
                }
                return true;
              }
            }
            return false;
          case bilibili_m:
            // bilibili://m.bilibili.com/topic-detail?topic_id=1028161&frommodule=H5&h5awaken=xxx
            final id = _safeQueryParams(uri)['topic_id'];
            if (id != null) {
              PageUtils.toDupNamed(
                '/dynTopic',
                parameters: {'id': id},
                off: off,
              );
              return true;
            }
            return false;
          case 'cheese':
            // bilibili://cheese/season/123456
            String? seasonId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (seasonId != null) {
              PageUtils.viewPugv(seasonId: seasonId, off: off);
              return true;
            }
            return false;
          case 'history':
            Get.toNamed('/history');
            return true;
          case 'main':
            if (path.startsWith('/favorite')) {
              final tab = _safeQueryParams(uri)['tab'];
              int index = 0;
              if (tab != null) {
                try {
                  index = FavTabType.values.byName(tab).index;
                } catch (e) {
                  if (kDebugMode) debugPrint('favorite jump: $e');
                }
              }
              Get.toNamed('/fav', arguments: index);
              return true;
            }
            return false;
          case 'livearea':
            Get.to(
              SimpleScaffold(
                appBar: AppBar(title: const Text('直播')),
                body: const ViewSafeArea.horizontal(child: LivePage()),
              ),
            );
            return true;
          case 'rank':
            Get.to(
              SimpleScaffold(
                appBar: AppBar(title: const Text('排行榜')),
                body: const ViewSafeArea.horizontal(child: RankPage()),
              ),
            );
            return true;
          case 'login':
            Get.toNamed('/loginPage');
            return true;
          case 'music':
            if (path.startsWith('/playlist/')) {
              final mediaId = uriDigitRegExp.firstMatch(path)?.group(1);
              if (mediaId != null) {
                Get.toNamed(
                  '/favDetail',
                  parameters: {
                    'mediaId': mediaId,
                    'heroTag': Utils.makeHeroTag(mediaId),
                  },
                );
                return true;
              }
            }
            return false;
          case 'download':
            Get.toNamed('/download');
            return true;
          default:
            if (!selfHandle) {
              // if (kDebugMode) debugPrint('$uri');
              SmartDialog.showToast('未知路径:$uri，请截图反馈给开发者');
            }
            return false;
        }
      case 'http' || 'https':
        return _fullPathPush(
          uri,
          selfHandle: selfHandle,
          off: off,
          parameters: parameters,
          depth: depth,
        );
      default:
        final aidStr = IdUtils.avRegexExact.matchAsPrefix(path)?.group(1);
        final aid = aidStr != null ? int.tryParse(aidStr) : null;
        final bvid = IdUtils.bvRegexExact.matchAsPrefix(path)?.group(0);
        if (aid != null || bvid != null) {
          videoPush(
            aid,
            bvid,
            off: off,
          );
          return true;
        }
        if (!selfHandle) {
          // if (kDebugMode) debugPrint('$uri');
          SmartDialog.showToast('未知路径:$uri，请截图反馈给开发者');
        }
        return false;
    }
  }

  static const b23_tv = 'b23.tv';
  static const bili2233_cn = 'bili2233.cn';
  static const bilibili = 'bilibili.com';
  static const bilibili_cn = 'bilibili.cn';
  static const bilibili_tv = 'bilibili.tv';
  static const bilibili_m = 'm.$bilibili';
  static const bilibili_t = 't.$bilibili';
  static const bilibili_live = 'live.$bilibili';
  static const bilibili_space = 'space.$bilibili';
  static const bilibili_search = 'search.$bilibili';
  static const bilibili_music = 'music.$bilibili';
  static const bilibili_bangumi = 'bangumi.$bilibili';

  static bool _matchesHost(String host, String domain) {
    final normalizedHost = host.toLowerCase();
    if (normalizedHost == domain || normalizedHost.endsWith('.$domain')) {
      return true;
    }
    if (domain == bilibili || domain.endsWith('.$bilibili')) {
      final cnDomain = domain.replaceRange(
        domain.length - bilibili.length,
        domain.length,
        bilibili_cn,
      );
      return normalizedHost == cnDomain ||
          normalizedHost.endsWith('.$cnDomain');
    }
    return false;
  }

  static bool _isShortLinkHost(String host) =>
      _matchesHost(host, b23_tv) || _matchesHost(host, bili2233_cn);

  static bool _isBiliOrShortLinkHost(String host) =>
      _matchesHost(host, bilibili) || _isShortLinkHost(host);

  static bool _isSelfClaimedHost(String host) =>
      _matchesHost(host, bilibili) ||
      _matchesHost(host, bilibili_tv) ||
      _isShortLinkHost(host);

  static void _launchExternalOrWebview(
    Uri uri,
    bool off,
    Map? parameters,
  ) {
    final url = uri.toString();
    if (Platform.isAndroid) {
      if (_isSelfClaimedHost(uri.host)) {
        var openedExternally = false;
        JString? jUrl;
        JString? jErr;
        try {
          jUrl = url.toJString();
          jErr = AndroidHelper.openUrl(jUrl);
          openedExternally = jErr == null;
        } catch (_) {
          openedExternally = false;
        } finally {
          jErr?.release();
          jUrl?.release();
        }
        if (!openedExternally) {
          _toWebview(url, off, parameters);
        }
        return;
      }
      PiliAndroidHelper.openUrl(url);
      return;
    }
    PageUtils.launchURL(url);
  }

  static Future<bool> _fullPathPush(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int depth = 0,
  }) async {
    // https://m.bilibili.com/bangumi/play/ss39708
    // https | m.bilibili.com | /bangumi/play/ss39708

    String host = uri.host;

    void launchURL() {
      if (!selfHandle) {
        if (!_matchesHost(host, bilibili) && Pref.openInBrowser) {
          _launchExternalOrWebview(uri, off, parameters);
        } else {
          _toWebview(uri.toString(), off, parameters);
        }
      }
    }

    if (!_isBiliOrShortLinkHost(host)) {
      launchURL();
      return false;
    }

    // redirect: resolve up to 3 hops strictly while on short-link hosts
    int redirectHops = 0;
    while (_isShortLinkHost(host) && redirectHops < 3) {
      redirectHops++;
      if (uri.scheme.toLowerCase() == 'http') {
        uri = uri.replace(scheme: 'https');
      }
      final String? redirectUrl = await UrlUtils.parseRedirectUrl(
        uri.toString(),
      );
      if (redirectUrl == null) break;
      final parsed = Uri.tryParse(redirectUrl);
      if (parsed == null) break;
      final parsedScheme = parsed.scheme.toLowerCase();
      if (parsedScheme == 'bilibili') {
        if (depth >= 3) return false;
        return await _routePushImpl(
          parsed,
          selfHandle: selfHandle,
          off: off,
          parameters: parameters,
          depth: depth + 1,
        );
      }
      if (parsedScheme != 'http' && parsedScheme != 'https') {
        return false;
      }
      if (parsed.toString() == uri.toString()) break;
      uri = parsed;
      host = uri.host;
    }

    if (!_matchesHost(host, bilibili)) {
      launchURL();
      return false;
    }

    final path = uri.path;
    late final queryParameters = _safeQueryParams(uri);

    if (_matchesHost(host, bilibili_t)) {
      if (_onPushDynDetail(uri, off)) {
        return true;
      } else if (path.startsWith('/vote')) {
        // t.bilibili.com/vote/h5/index?vote_id={{vote_id}}#/result
        if (queryParameters['vote_id'] case final voteIdStr?) {
          final voteId = int.tryParse(voteIdStr);
          if (voteId != null) {
            if (Get.context case final ctx? when ctx.mounted) {
              showVoteDialog(ctx, voteId);
              return true;
            }
            return false;
          }
        }
      }
      launchURL();
      return false;
    } else if (_matchesHost(host, bilibili_live)) {
      String? roomIdStr = uriDigitRegExp.firstMatch(path)?.group(1);
      final roomId = roomIdStr != null ? int.tryParse(roomIdStr) : null;
      if (roomId != null) {
        PageUtils.toLiveRoom(roomId, off: off);
        return true;
      }
      launchURL();
      return false;
    } else if (_matchesHost(host, bilibili_space)) {
      void toType({
        required String mid,
        required String? type,
      }) {
        switch (type) {
          case 'follow':
            FollowPage.toFollowPage(mid: mid);
            break;
          case 'fans':
            FansPage.toFansPage(mid: mid);
            break;
          case 'followed':
            FollowedPage.toFollowedPage(mid: mid);
            break;
          default:
            PageUtils.toDupNamed('/member?mid=$mid', off: off);
        }
      }

      // space.bilibili.com/h5/follow?mid={{mid}}&type={{type}}
      if (path.startsWith('/h5/follow')) {
        final mid = queryParameters['mid'];
        final type = queryParameters['type'];
        if (mid != null) {
          toType(mid: mid, type: type);
          return true;
        }
      }

      // space.bilibili.com/{{uid}}/lists/{{season_id}}
      // space.bilibili.com/{{uid}}/lists?sid={{season_id}}
      // space.bilibili.com/{{uid}}/channel/collectiondetail?sid={{season_id}}
      final sidStr =
          queryParameters['sid'] ??
          RegExp(r'lists/(\d+)').firstMatch(path)?.group(1);
      final sid = sidStr != null ? int.tryParse(sidStr) : null;
      if (sid != null) {
        SubDetailPage.toSubDetailPage(sid);
        return true;
      }

      // space.bilibili.com/{{mid}}/relation/{{type}}
      final mid = uriDigitRegExp.firstMatch(path)?.group(1);
      final type = RegExp(r'relation/([a-z]+)').firstMatch(path)?.group(1);
      if (mid != null) {
        toType(mid: mid, type: type);
        return true;
      }
      launchURL();
      return false;
    } else if (_matchesHost(host, bilibili_search)) {
      String? keyword = queryParameters['keyword'];
      if (keyword != null) {
        PageUtils.toDupNamed(
          '/searchResult',
          parameters: {'keyword': keyword},
          off: off,
        );
        return true;
      }
      launchURL();
      return false;
    } else if (_matchesHost(host, bilibili_music)) {
      // music.bilibili.com/pc/music-detail?music_id=MA***
      // music.bilibili.com/h5-music-detail?music_id=MA***
      if (path.contains('music-detail')) {
        final musicId = queryParameters['music_id'];
        if (musicId != null && musicId.startsWith('MA')) {
          PageUtils.toDupNamed(
            '/musicDetail',
            parameters: {'musicId': musicId},
          );
          return true;
        }
      }
      launchURL();
      return false;
    } else if (_matchesHost(host, bilibili_bangumi)) {
      // https://bangumi.bilibili.com/anime/12345
      final seasonId = RegExp(r'^/anime/(\d+)').firstMatch(path)?.group(1);
      if (seasonId != null) {
        PageUtils.viewPgc(
          seasonId: seasonId,
          epId: null,
          progress: _videoProgress(queryParameters),
          off: off,
        );
        return true;
      }
      if (PageUtils.viewPgcFromUri(
        path,
        progress: _videoProgress(queryParameters),
        off: off,
      )) {
        return true;
      }
      launchURL();
      return false;
    }

    final pathSegments = uri.pathSegments;
    if (pathSegments.isEmpty) {
      launchURL();
      return false;
    }
    final first = pathSegments.first;
    final String? area = const ['mobile', 'h5', 'v'].contains(first)
        ? pathSegments.elementAtOrNull(1)
        : first;
    // if (kDebugMode) debugPrint('area: $area');
    switch (area) {
      case 'note' || 'note-app':
        String? id = queryParameters['cvid'];
        if (id != null) {
          ArticlePage.toArticlePage(
            id: id,
            type: .read,
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'dynamic' || 'opus':
        bool hasMatch = _onPushDynDetail(uri, off);
        if (!hasMatch) {
          launchURL();
        }
        return hasMatch;
      case 'playlist':
        // http://m.bilibili.com/playlist/pl12345678?bvid=BVxxxxxxxx&page_type=4
        String? mediaId = RegExp(
          r'/pl(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        String? bvid =
            queryParameters['bvid'] ??
            IdUtils.bvRegex.firstMatch(path)?.group(0);
        if (bvid != null && IdUtils.bvRegexExact.hasMatch(bvid)) {
          if (mediaId != null) {
            try {
              final res = await SearchHttp.ab2cWithDimension(bvid: bvid);
              final cid = res?.cid;
              if (cid != null) {
                PageUtils.toVideoPage(
                  bvid: bvid,
                  cid: cid,
                  dimension: res!.dimension,
                  off: off,
                  // title: res.title,
                  extraArguments: {
                    'sourceType': SourceType.playlist,
                    'favTitle': '播放列表',
                    'mediaId': mediaId,
                    'desc': true,
                    'isContinuePlaying': true,
                  },
                );
              }
            } catch (e) {
              SmartDialog.showToast('获取播放列表视频失败: $e');
            }
          } else {
            videoPush(null, bvid, off: off);
          }
          return true;
        }
        launchURL();
        return false;
      case 'bangumi':
        // www.bilibili.com/bangumi/play/ep{eid}?start_progress={offset}&thumb_up_dm_id={dmid}
        // if (kDebugMode) debugPrint('番剧');
        bool hasMatch = PageUtils.viewPgcFromUri(
          path,
          progress: _videoProgress(queryParameters),
          off: off,
        );
        if (hasMatch) {
          return true;
        }
        launchURL();
        return false;
      case 'video':
        // if (kDebugMode) debugPrint('投稿');
        final res = IdUtils.matchAvorBv(input: path);
        if (res.isNotEmpty) {
          final part = queryParameters['p'];
          final (rootRpId, secondRpId) = parseCommentId(queryParameters);
          videoPush(
            res.av,
            res.bv,
            off: off,
            progress: _videoProgress(queryParameters),
            part: part,
            rootRpId: rootRpId,
            secondRpId: secondRpId,
          );
          return true;
        }
        launchURL();
        return false;
      case 'read':
        if (path.contains('readlist')) {
          String? id = RegExp(
            r'/rl(\d+)',
            caseSensitive: false,
          ).firstMatch(path)?.group(1);
          if (id != null) {
            PageUtils.toDupNamed(
              '/articleList',
              parameters: {'id': id},
              off: off,
            );
            return true;
          }
          launchURL();
          return false;
        }
        // if (kDebugMode) debugPrint('专栏');
        String? id = RegExp(
          r'cv(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        if (id != null) {
          ArticlePage.toArticlePage(
            id: id,
            type: .read,
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'space':
        // if (kDebugMode) debugPrint('个人空间');
        String? mid = uriDigitRegExp.firstMatch(path)?.group(1);
        if (mid != null) {
          PageUtils.toDupNamed(
            '/member?mid=$mid',
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'medialist':
        String? mediaId = RegExp(r'/ml(\d+)').firstMatch(path)?.group(1);
        if (mediaId != null) {
          PageUtils.toDupNamed(
            '/favDetail',
            parameters: {
              'mediaId': mediaId,
              'heroTag': Utils.makeHeroTag(mediaId),
            },
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'topic' || 'topic-detail':
        String? id = queryParameters['topic_id'];
        if (id != null) {
          PageUtils.toDupNamed(
            '/dynTopic',
            parameters: {'id': id},
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'comment':
        // https://www.bilibili.com/h5/comment/sub?oid=123456&pageType=1&root=87654321
        // https://www.bilibili.com/h5/comment/sub?oid=***&pageType=***&root=***&comment_secondary_id=***
        final oid = queryParameters['oid'];
        final root = queryParameters['root'];
        final pageType = queryParameters['pageType'];
        final commentSecondaryId = queryParameters[secondRpIdKey];
        if (oid != null && root != null) {
          final rootRpId = int.tryParse(root);
          final secondRpId = commentSecondaryId != null
              ? int.tryParse(commentSecondaryId)
              : null;
          if (BiliUtils.isDynOrArticle(pageType)) {
            PageUtils.pushDynFromId(
              id: oid,
              rootRpId: rootRpId,
              secondRpId: secondRpId,
            );
            return true;
          } else if (int.tryParse(oid) case final oidInt?) {
            videoPush(
              oidInt,
              null,
              rootRpId: rootRpId,
              secondRpId: secondRpId,
            );
            return true;
          }
        }
        launchURL();
        return false;
      case 'match' || 'game':
        if (path.contains('match/data/detail') ||
            path.contains('match/singledata')) {
          String? cid = uriDigitRegExp.firstMatch(path)?.group(1);
          if (cid != null) {
            PageUtils.toDupNamed(
              '/matchInfo',
              parameters: {'cid': cid},
              off: off,
            );
            return true;
          }
        }
        launchURL();
        return false;
      case 'cheese':
        // https://www.bilibili.com/cheese/play/ss123456
        bool hasMatch = PageUtils.viewPgcFromUri(path, isPgc: false, off: off);
        if (hasMatch) {
          return true;
        }
        launchURL();
        return false;
      case 'audio':
        // https://www.bilibili.com/audio/au123456
        String? oidStr = RegExp(
          r'/au(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        final oid = oidStr != null ? int.tryParse(oidStr) : null;
        if (oid != null) {
          AudioPage.toAudioPage(
            itemType: 3,
            oid: oid,
            from: PlaylistSource.AUDIO_CARD,
          );
          return true;
        }
        launchURL();
        return false;
      case 'bubble' || 'tribee':
        // https://www.bilibili.com/bubble/home/1
        // https://www.bilibili.com/tribee/home/1
        final id = uriDigitRegExp.firstMatch(path)?.group(1);
        if (id != null) {
          Get.toNamed('/bubble', arguments: {'id': id});
          return true;
        }
        launchURL();
        return false;
      case 'vote':
        // www.bilibili.com/h5/vote?vote_id=***&dynamic_id=***
        final voteId = parseIntOrNull(queryParameters['vote_id']);
        final dynamicId = queryParameters['dynamic_id'];
        if (voteId != null) {
          if (Get.context case final ctx? when ctx.mounted) {
            showVoteDialog(
              ctx,
              voteId,
              dynamicId: parseIntOrNull(dynamicId),
            );
            return true;
          }
        }
        launchURL();
        return false;
      default:
        final res = IdUtils.matchAvorBv(input: area?.split('?').first);
        if (res.isNotEmpty) {
          videoPush(
            res.av,
            res.bv,
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
    }
  }

  static bool _onPushDynDetail(Uri uri, bool off) {
    String? id = uriDigitRegExp.firstMatch(uri.path)?.group(1);
    final queryParameters = _safeQueryParams(uri);
    final isRid = queryParameters['type'] == '2';
    final (rootRpId, secondRpId) = parseCommentId(queryParameters);
    if (id != null) {
      PageUtils.pushDynFromId(
        id: isRid ? null : id,
        rid: isRid ? id : null,
        off: off,
        rootRpId: rootRpId,
        secondRpId: secondRpId,
      );
      return true;
    }
    return false;
  }

  static void _toWebview(
    String url,
    bool off,
    Map? parameters,
  ) {
    PageUtils.toDupNamed(
      '/webview',
      parameters: {
        'url': url,
        ...?parameters,
      },
      off: off,
    );
  }

  // 投稿跳转
  static Future<void> videoPush(
    int? aid,
    String? bvid, {
    bool showDialog = true,
    bool off = false,
    int? progress, // milliseconds
    String? part,
    int? rootRpId,
    int? secondRpId,
  }) async {
    final validAid = aid != null && aid >= 0 && aid < IdUtils.MAX_AID
        ? aid
        : null;
    final validBvid = bvid != null && IdUtils.bvRegexExact.hasMatch(bvid)
        ? bvid
        : null;
    final resolvedAid =
        validAid ?? (validBvid != null ? IdUtils.tryBv2av(validBvid) : null);
    final resolvedBvid =
        validBvid ?? (validAid != null ? IdUtils.tryAv2bv(validAid) : null);
    if (resolvedAid == null || resolvedBvid == null) {
      SmartDialog.showToast('无效的视频ID');
      return;
    }

    if (showDialog) {
      SmartDialog.showLoading<dynamic>(msg: '获取中...');
    }
    try {
      final res = await SearchHttp.ab2cWithDimension(
        bvid: resolvedBvid,
        aid: resolvedAid,
        part: parseIntOrNull(part),
      );
      final cid = res?.cid;
      if (res != null && cid != null) {
        PageUtils.toVideoPage(
          aid: resolvedAid,
          bvid: resolvedBvid,
          cid: cid,
          progress: progress,
          off: off,
          dimension: res.dimension,
          // title: res.title,
          rootRpId: rootRpId,
          secondRpId: secondRpId,
        );
      } else {
        SmartDialog.showToast('获取视频信息失败');
      }
    } catch (e) {
      SmartDialog.showToast('video获取失败: $e');
    } finally {
      if (showDialog) {
        SmartDialog.dismiss(status: SmartStatus.loading);
      }
    }
  }
}
