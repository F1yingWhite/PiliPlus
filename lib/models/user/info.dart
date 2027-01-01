import 'package:PiliPlus/utils/extension/map_ext.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:hive_ce/hive.dart';

part 'info.g.dart';

@HiveType(typeId: 4)
class UserInfoData {
  UserInfoData({
    this.isLogin,
    this.emailVerified,
    this.face,
    this.levelInfo,
    this.mid,
    this.mobileVerified,
    this.money,
    this.moral,
    this.official,
    this.officialVerify,
    this.pendant,
    this.scores,
    this.uname,
    this.vipDueDate,
    this.vipStatus,
    this.vipType,
    this.vipPayType,
    this.vipThemeType,
    this.vipLabel,
    this.vipAvatarSub,
    this.vipNicknameColor,
    this.wallet,
    this.hasShop,
    this.shopUrl,
    this.isSeniorMember,
  });
  @HiveField(0)
  bool? isLogin;
  @HiveField(1)
  int? emailVerified;
  @HiveField(2)
  String? face;
  @HiveField(3)
  LevelInfo? levelInfo;
  @HiveField(4)
  int? mid;
  @HiveField(5)
  int? mobileVerified;
  @HiveField(6)
  double? money;
  @HiveField(7)
  int? moral;
  @HiveField(8)
  Map? official;
  @HiveField(9)
  Map? officialVerify;
  @HiveField(10)
  Map? pendant;
  @HiveField(11)
  int? scores;
  @HiveField(12)
  String? uname;
  @HiveField(13)
  int? vipDueDate;
  @HiveField(14)
  int? vipStatus;
  @HiveField(15)
  int? vipType;
  @HiveField(16)
  int? vipPayType;
  @HiveField(17)
  int? vipThemeType;
  @HiveField(18)
  Map? vipLabel;
  @HiveField(19)
  int? vipAvatarSub;
  @HiveField(20)
  String? vipNicknameColor;
  @HiveField(21)
  Map? wallet;
  @HiveField(22)
  bool? hasShop;
  @HiveField(23)
  String? shopUrl;
  @HiveField(24)
  int? isSeniorMember;

  UserInfoData.fromJson(Map<String, dynamic> json) {
    isLogin = safeToBool(json['isLogin']) ?? false;
    emailVerified = safeToInt(json['email_verified']);
    face = safeToString(json['face']);
    levelInfo = json['level_info'] is Map<String, dynamic>
        ? LevelInfo.fromJson(json['level_info'])
        : null;
    mid = safeToInt(json['mid']);
    mobileVerified = safeToInt(json['mobile_verified']);
    money = safeToNum(json['money'])?.toDouble();
    moral = safeToInt(json['moral']);
    official = json['official'] is Map ? json['official'] : null;
    officialVerify = json['officialVerify'] is Map
        ? json['officialVerify']
        : null;
    pendant = json['pendant'] is Map ? json['pendant'] : null;
    scores = safeToInt(json['scores']);
    uname = safeToString(json['uname']);
    vipDueDate = safeToInt(json['vipDueDate']);
    vipStatus = safeToInt(json['vipStatus']);
    vipType = safeToInt(json['vipType']);
    vipPayType = safeToInt(json['vip_pay_type']);
    vipThemeType = safeToInt(json['vip_theme_type']);
    vipLabel = json['vip_label'] is Map ? json['vip_label'] : null;
    vipAvatarSub = safeToInt(json['vip_avatar_subscript']);
    vipNicknameColor = safeToString(json['vip_nickname_color']);
    wallet = json['wallet'] is Map ? json['wallet'] : null;
    hasShop = safeToBool(json['has_shop']);
    shopUrl = safeToString(json['shop_url']);
    isSeniorMember = safeToInt(json['is_senior_member']);
  }

  @override
  int get hashCode => Object.hash(mid, uname, face, money, vipStatus);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UserInfoData &&
            isLogin == other.isLogin &&
            face == other.face &&
            levelInfo == other.levelInfo &&
            mid == other.mid &&
            money == other.money &&
            uname == other.uname &&
            vipDueDate == other.vipDueDate &&
            vipStatus == other.vipStatus &&
            isSeniorMember == other.isSeniorMember;
  }
}

@HiveType(typeId: 5)
class LevelInfo {
  LevelInfo({
    this.currentLevel,
    this.currentMin,
    this.currentExp,
    this.nextExp,
  });
  @HiveField(0)
  int? currentLevel;
  @HiveField(1)
  int? currentMin;
  @HiveField(2)
  int? currentExp;
  @HiveField(3)
  int? nextExp;

  LevelInfo.fromJson(Map<String, dynamic> json) {
    currentLevel = safeToInt(json['current_level']);
    currentMin = safeToInt(json['current_min']);
    currentExp = safeToInt(json['current_exp']);
    nextExp = currentLevel == 6 ? currentExp : safeToInt(json['next_exp']);
  }

  @override
  int get hashCode => currentExp.hashCode;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LevelInfo && currentExp == other.currentExp;
  }
}
