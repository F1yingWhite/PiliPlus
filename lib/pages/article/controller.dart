import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/dynamic/article_type.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart'
    show ArticleContentModel;
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models_new/article/article_view/data.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_mention/item.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_controller.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/url_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as parser;

class ArticleController extends CommonDynController
    with
        GetSingleTickerProviderStateMixin,
        ReplyLocateMixin,
        MainReplyLocateMixin,
        DynReplyLocateMixin {
  late String id;
  late ArticleType type;

  late String url;
  int commentId = 0;
  @override
  int get oid => commentId;
  late int commentType;
  @override
  int get replyType => commentType;
  final summary = Summary();
  @override
  MentionItem? get mentionItem => summary.author?.mentionItem;

  late final RxInt topIndex = 0.obs;

  @override
  dynamic get sourceId => commentType == 12 ? 'cv$commentId' : id;

  final RxBool isLoaded = false.obs;
  DynamicItemModel? opusData; // 标题信息从summary获取, 动态没有favorite
  ArticleViewData? articleData;
  dom.Document? parsedHtml;
  final stats = Rxn<ModuleStatModel>();

  List<ArticleContentModel>? get opus =>
      opusData?.modules.moduleContent ?? articleData?.opus?.content;

  List<SourceModel>? _images;
  List<SourceModel> images() => _images ??= [
    if (opus case final list?)
      for (final e in list)
        if (e.paraType == 2)
          if (e.pic?.pics?.firstOrNull?.url case final url?)
            SourceModel(url: url),
  ];

  @override
  void onInit() {
    super.onInit();
    id = args['id']?.toString() ?? '';
    type = args['type'] is ArticleType
        ? args['type'] as ArticleType
        : ArticleType.opus;
    url = type == .read
        ? 'https://www.bilibili.com/read/cv$id'
        : 'https://www.bilibili.com/opus/$id';
    commentType = type.replyType;

    // to opus
    if (type == .read) {
      UrlUtils.parseRedirectUrl('https://www.bilibili.com/read/cv$id/').then((
        url,
      ) {
        if (isClosed) return;
        if (url != null) {
          final opusId = PiliScheme.uriDigitRegExp.firstMatch(url)?.group(1);
          if (opusId != null) {
            id = opusId;
            type = .opus;
          }
        }
        init();
      });
    } else {
      init();
    }
  }

  void init() {
    url = type == .read
        ? 'https://www.bilibili.com/read/cv$id'
        : 'https://www.bilibili.com/opus/$id';
    commentType = type.replyType;

    _queryContent();
  }

  Future<bool> queryOpus(String opusId) async {
    final res = await DynamicsHttp.opusDetail(opusId: opusId);
    if (isClosed) return false;
    if (res case Success(:final response)) {
      //fallback
      if (response.fallback?.id case final fallbackId?) {
        id = fallbackId;
        type = .read;
        init();
        return false;
      }
      opusData = response;
      if (response.basic?.commentType case final cType?) {
        commentType = cType;
      }
      commentId = int.tryParse(response.basic?.commentIdStr ?? '') ?? 0;
      if (showDynActionBar) {
        if (response.modules.moduleStat != null) {
          stats.value = response.modules.moduleStat;
        } else if (commentId != 0) {
          getArticleInfo();
        }
      }
      summary
        ..author ??= response.modules.moduleAuthor
        ..title ??= response.modules.moduleTag?.text;
      return true;
    } else {
      loadingState.value = res as Error;
      return false;
    }
  }

  Future<bool> queryRead(int cvid) async {
    parsedHtml = null;
    final res = await DynamicsHttp.articleView(cvId: cvid);
    if (isClosed) return false;
    if (res case Success(:final response)) {
      articleData = response;
      if (response.opus?.content == null &&
          response.type != 3 &&
          response.content != null) {
        parsedHtml = parser.parse(response.content!);
      }
      summary
        ..author ??= response.author
        ..title ??= response.title
        ..cover ??= response.originImageUrls?.firstOrNull;

      if (showDynActionBar) {
        getArticleInfo();
      }
      return true;
    } else {
      loadingState.value = res as Error;
      return false;
    }
  }

  // stats
  Future<bool> getArticleInfo([bool isGetCover = false]) async {
    final res = await DynamicsHttp.articleInfo(cvId: commentId);
    if (isClosed) return false;
    if (res case Success(:final response)) {
      summary
        ..cover ??= response.originImageUrls?.firstOrNull
        ..title ??= response.title;

      stats.value ??= ModuleStatModel(
        comment: DynamicStat(count: response.stats?.reply),
        forward: DynamicStat(count: response.stats?.share),
        like: DynamicStat(
          count: response.stats?.like,
          status: response.like == 1,
        ),
        favorite: DynamicStat(
          count: response.stats?.favorite,
          status: response.favorite,
        ),
      );
      return true;
    }
    if (isGetCover) {
      res.toast();
    }
    return false;
  }

  // 请求动态内容
  Future<void> _queryContent() async {
    if (type != .read) {
      final loaded = await queryOpus(id);
      if (isClosed) return;
      isLoaded.value = loaded;
    } else {
      final parsedId = int.tryParse(id);
      if (parsedId == null) {
        loadingState.value = const Error('无效的文章ID');
        return;
      }
      commentId = parsedId;
      final loaded = await queryRead(commentId);
      if (isClosed) return;
      isLoaded.value = loaded;
    }
    if (isLoaded.value) {
      if (commentId != 0) {
        queryData();
        if (Accounts.heartbeat.isLogin && !Pref.historyPause) {
          VideoHttp.historyReport(aid: commentId, type: 5);
        }
      } else {
        loadingState.value = const Success(null);
      }
    }
  }

  bool _isFaving = false;
  Future<void> onFav() async {
    if (_isFaving) return;
    final favorite = stats.value?.favorite;
    if (favorite == null) return;
    _isFaving = true;
    try {
      final isFav = favorite.status ?? false;
      final res = type == .read
          ? isFav
                ? await FavHttp.delFavArticle(id: commentId)
                : await FavHttp.addFavArticle(id: commentId)
          : await FavHttp.communityAction(opusId: id, action: isFav ? 4 : 3);
      if (isClosed) return;
      if (res.isSuccess) {
        favorite
          ..status = !isFav
          ..count = (favorite.count ?? 0) + (isFav ? -1 : 1);
        stats.refresh();
        SmartDialog.showToast('${isFav ? '取消' : ''}收藏成功');
      } else {
        res.toast();
      }
    } finally {
      _isFaving = false;
    }
  }

  bool _isLiking = false;
  Future<void> onLike() async {
    if (_isLiking) return;
    final like = stats.value?.like;
    if (like == null) return;
    _isLiking = true;
    try {
      final isLike = like.status ?? false;
      final res = await DynamicsHttp.thumbDynamic(
        dynamicId: opusData?.idStr ?? articleData?.dynIdStr,
        up: isLike ? 2 : 1,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        like
          ..status = !isLike
          ..count = (like.count ?? 0) + (isLike ? -1 : 1);
        stats.refresh();
        SmartDialog.showToast(!isLike ? '点赞成功' : '取消赞');
      } else {
        res.toast();
      }
    } finally {
      _isLiking = false;
    }
  }

  @override
  Future<void> onReload() {
    if (!isLoaded.value) {
      loadingState.value = LoadingState.loading();
      return _queryContent();
    }
    return super.onReload();
  }

  @override
  void onClose() {
    parsedHtml = null;
    super.onClose();
  }
}

class Summary {
  Avatar? author;
  String? title;
  String? cover;

  Summary({this.author, this.title, this.cover});
}
