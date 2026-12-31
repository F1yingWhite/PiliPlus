import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models_new/reply/level_info.dart';
import 'package:PiliPlus/models_new/reply/nameplate.dart';
import 'package:PiliPlus/models_new/reply/senior.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ReplyMember {
  String? mid;
  String? uname;
  String? sex;
  String? sign;
  String? avatar;
  String? rank;
  int? faceNftNew;
  int? isSeniorMember;
  Senior? senior;
  LevelInfo? levelInfo;
  Pendant? pendant;
  Nameplate? nameplate;
  BaseOfficialVerify? officialVerify;
  Vip? vip;
  dynamic fansDetail;
  bool? isContractor;
  String? contractDesc;
  dynamic nftInteraction;

  ReplyMember({
    this.mid,
    this.uname,
    this.sex,
    this.sign,
    this.avatar,
    this.rank,
    this.faceNftNew,
    this.isSeniorMember,
    this.senior,
    this.levelInfo,
    this.pendant,
    this.nameplate,
    this.officialVerify,
    this.vip,
    this.fansDetail,
    this.isContractor,
    this.contractDesc,
    this.nftInteraction,
  });

  factory ReplyMember.fromJson(Map<String, dynamic> json) => ReplyMember(
    mid: json['mid'] is String ? json['mid'] as String : null,
    uname: json['uname'] is String ? json['uname'] as String : null,
    sex: json['sex'] is String ? json['sex'] as String : null,
    sign: json['sign'] is String ? json['sign'] as String : null,
    avatar: json['avatar'] is String ? json['avatar'] as String : null,
    rank: json['rank'] is String ? json['rank'] as String : null,
    faceNftNew: safeToInt(json['face_nft_new']),
    isSeniorMember: safeToInt(json['is_senior_member']),
    senior: json['senior'] is Map<String, dynamic>
        ? Senior.fromJson(json['senior'] as Map<String, dynamic>)
        : null,
    levelInfo: json['level_info'] is Map<String, dynamic>
        ? LevelInfo.fromJson(json['level_info'] as Map<String, dynamic>)
        : null,
    pendant: json['pendant'] is Map<String, dynamic>
        ? Pendant.fromJson(json['pendant'] as Map<String, dynamic>)
        : null,
    nameplate: json['nameplate'] is Map<String, dynamic>
        ? Nameplate.fromJson(json['nameplate'] as Map<String, dynamic>)
        : null,
    officialVerify: json['official_verify'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(
            json['official_verify'] as Map<String, dynamic>,
          )
        : null,
    vip: json['vip'] is Map<String, dynamic>
        ? Vip.fromJson(json['vip'] as Map<String, dynamic>)
        : null,
    fansDetail: json['fans_detail'] as dynamic,
    isContractor: json['is_contractor'] is String
        ? null
        : safeToBool(json['is_contractor']),
    contractDesc: json['contract_desc'] is String
        ? json['contract_desc'] as String
        : null,
    nftInteraction: json['nft_interaction'] as dynamic,
  );
}
