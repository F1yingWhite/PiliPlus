import 'package:PiliPlus/models_new/space/space/archive.dart';
import 'package:PiliPlus/models_new/space/space/article.dart';
import 'package:PiliPlus/models_new/space/space/audios.dart';
import 'package:PiliPlus/models_new/space/space/card.dart';
import 'package:PiliPlus/models_new/space/space/cheese.dart';
import 'package:PiliPlus/models_new/space/space/coin_archive.dart';
import 'package:PiliPlus/models_new/space/space/comic.dart';
import 'package:PiliPlus/models_new/space/space/elec.dart';
import 'package:PiliPlus/models_new/space/space/favourite2.dart';
import 'package:PiliPlus/models_new/space/space/guard.dart';
import 'package:PiliPlus/models_new/space/space/images.dart';
import 'package:PiliPlus/models_new/space/space/like_archive.dart';
import 'package:PiliPlus/models_new/space/space/live.dart';
import 'package:PiliPlus/models_new/space/space/reservation_card_list.dart';
import 'package:PiliPlus/models_new/space/space/season.dart';
import 'package:PiliPlus/models_new/space/space/series.dart';
import 'package:PiliPlus/models_new/space/space/setting.dart';
import 'package:PiliPlus/models_new/space/space/tab.dart';
import 'package:PiliPlus/models_new/space/space/tab2.dart';
import 'package:PiliPlus/models_new/space/space/ugc_season.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceData {
  int? relation;
  int? guestRelation;
  int? medal;
  String? defaultTab;
  SpaceSetting? setting;
  SpaceTab? tab;
  SpaceCard? card;
  SpaceImages? images;
  Live? live;
  Elec? elec;
  Archive? archive;
  SpaceSeries? series;
  Article? article;
  SpaceSeason? season;
  CoinArchive? coinArchive;
  LikeArchive? likeArchive;
  Audios? audios;
  Favourite2? favourite2;
  Comic? comic;
  UgcSeason? ugcSeason;
  Cheese? cheese;
  Guard? guard;
  List<SpaceTab2>? tab2;
  int? relSpecial;
  bool? hasItem;
  List<ReservationCardItem>? reservationCardList;

  SpaceData({
    this.relation,
    this.guestRelation,
    this.medal,
    this.defaultTab,
    this.setting,
    this.tab,
    this.card,
    this.images,
    this.live,
    this.elec,
    this.archive,
    this.series,
    this.article,
    this.season,
    this.coinArchive,
    this.likeArchive,
    this.audios,
    this.favourite2,
    this.comic,
    this.ugcSeason,
    this.cheese,
    this.guard,
    this.tab2,
    this.relSpecial,
    this.reservationCardList,
  });

  SpaceData.fromJson(Map<String, dynamic> json) {
    relation = safeToInt(json['relation']);
    guestRelation = safeToInt(json['guest_relation']);
    medal = safeToInt(json['medal']);
    defaultTab = json['default_tab'] is String
        ? json['default_tab'] as String
        : null;
    setting = json['setting'] is Map<String, dynamic>
        ? SpaceSetting.fromJson(json['setting'] as Map<String, dynamic>)
        : null;
    tab = json['tab'] is Map<String, dynamic>
        ? SpaceTab.fromJson(json['tab'] as Map<String, dynamic>)
        : null;
    card = json['card'] is Map<String, dynamic>
        ? SpaceCard.fromJson(json['card'] as Map<String, dynamic>)
        : null;
    images = json['images'] is Map<String, dynamic>
        ? SpaceImages.fromJson(json['images'] as Map<String, dynamic>)
        : null;
    live = json['live'] is Map<String, dynamic>
        ? Live.fromJson(json['live'] as Map<String, dynamic>)
        : null;
    elec = json['elec'] is Map<String, dynamic>
        ? Elec.fromJson(json['elec'] as Map<String, dynamic>)
        : null;
    archive = json['archive'] is Map<String, dynamic>
        ? Archive.fromJson(json['archive'] as Map<String, dynamic>)
        : null;
    series = json['series'] is Map<String, dynamic>
        ? SpaceSeries.fromJson(json['series'] as Map<String, dynamic>)
        : null;
    article = json['article'] is Map<String, dynamic>
        ? Article.fromJson(json['article'] as Map<String, dynamic>)
        : null;
    season = json['season'] is Map<String, dynamic>
        ? SpaceSeason.fromJson(json['season'] as Map<String, dynamic>)
        : null;
    coinArchive = json['coin_archive'] is Map<String, dynamic>
        ? CoinArchive.fromJson(json['coin_archive'] as Map<String, dynamic>)
        : null;
    likeArchive = json['like_archive'] is Map<String, dynamic>
        ? LikeArchive.fromJson(json['like_archive'] as Map<String, dynamic>)
        : null;
    audios = json['audios'] is Map<String, dynamic>
        ? Audios.fromJson(json['audios'] as Map<String, dynamic>)
        : null;
    favourite2 = json['favourite2'] is Map<String, dynamic>
        ? Favourite2.fromJson(json['favourite2'] as Map<String, dynamic>)
        : null;
    comic = json['comic'] is Map<String, dynamic>
        ? Comic.fromJson(json['comic'] as Map<String, dynamic>)
        : null;
    ugcSeason = json['ugc_season'] is Map<String, dynamic>
        ? UgcSeason.fromJson(json['ugc_season'] as Map<String, dynamic>)
        : null;
    cheese = json['cheese'] is Map<String, dynamic>
        ? Cheese.fromJson(json['cheese'] as Map<String, dynamic>)
        : null;
    guard = json['guard'] is Map<String, dynamic>
        ? Guard.fromJson(json['guard'] as Map<String, dynamic>)
        : null;
    tab2 = json['tab2'] is List
        ? (json['tab2'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceTab2.fromJson)
              .toList()
        : null;
    relSpecial = safeToInt(json['rel_special']);
    reservationCardList = json['reservation_card_list'] is List
        ? (json['reservation_card_list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ReservationCardItem.fromJson)
              .toList()
        : null;
    hasItem =
        archive?.item?.isNotEmpty == true ||
        favourite2?.item?.isNotEmpty == true ||
        coinArchive?.item?.isNotEmpty == true ||
        likeArchive?.item?.isNotEmpty == true ||
        article?.item?.isNotEmpty == true ||
        audios?.item?.isNotEmpty == true ||
        comic?.item?.isNotEmpty == true ||
        season?.item?.isNotEmpty == true;
  }
}
