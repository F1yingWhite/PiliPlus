class CaptchaDataModel {
  CaptchaDataModel({
    this.type,
    this.token,
    this.geetest,
    this.tencent,
    this.validate,
    this.seccode,
    this.lotNumber,
    this.captchaOutput,
    this.passToken,
    this.genTime,
  });

  String? type;
  String? token;
  GeetestData? geetest;
  Tencent? tencent;

  /// 极验 v3
  String? validate;
  String? seccode;

  /// 极验 v4（B 站 2026-11 起 safecenter 返回 recaptcha_type=geetest4）
  String? lotNumber;
  String? captchaOutput;
  String? passToken;
  String? genTime;

  CaptchaDataModel.fromJson(Map<String, dynamic> json) {
    type = json["type"] is String ? json["type"] as String : null;
    token = json["token"] is String ? json["token"] as String : null;
    geetest = json["geetest"] is Map<String, dynamic>
        ? GeetestData.fromJson(json["geetest"] as Map<String, dynamic>)
        : null;
    tencent = json["tencent"] is Map<String, dynamic>
        ? Tencent.fromJson(json["tencent"] as Map<String, dynamic>)
        : null;
  }
}

class GeetestData {
  const GeetestData({
    required this.challenge,
    required this.gt,
  });

  final String challenge;
  final String gt;

  factory GeetestData.fromJson(Map<String, dynamic> json) => GeetestData(
    challenge: json["challenge"] is String ? json["challenge"] as String : '',
    gt: json["gt"] is String ? json["gt"] as String : '',
  );
}

class Tencent {
  Tencent({this.appid});
  String? appid;
  Tencent.fromJson(Map<String, dynamic> json) {
    appid = json["appid"] is String ? json["appid"] as String : null;
  }
}
