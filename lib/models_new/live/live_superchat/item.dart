import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/models_new/live/live_superchat/user_info.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:PiliPlus/utils/utils.dart';

class SuperChatItem {
  int id;
  int uid;
  int price;
  String? backgroundImage;
  String backgroundColor;
  String backgroundBottomColor;
  String backgroundPriceColor;
  String messageFontColor;
  int startSime;
  int endTime;
  String message;
  String token;
  int ts;
  UserInfo userInfo;
  late bool expired = false;
  late bool deleted = false;
  UinfoMedal? medalInfo;
  int roomid;

  SuperChatItem({
    required this.id,
    required this.uid,
    required this.price,
    this.backgroundImage,
    required this.backgroundColor,
    required this.backgroundBottomColor,
    required this.backgroundPriceColor,
    required this.messageFontColor,
    required this.startSime,
    required this.endTime,
    required this.message,
    required this.token,
    required this.ts,
    required this.userInfo,
    this.medalInfo,
    required this.roomid,
  });

  static SuperChatItem get random {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return SuperChatItem.fromJson(
      {
        "id": Utils.random.nextInt(2147483647),
        "uid": 0,
        "price": 66,
        "start_time": now,
        "end_time": now + 5,
        "message": Utils.generateRandomString(55),
        "user_info": {
          "face": "",
          'face_frame': BiliUtils.liveGuardPendant(Utils.random.nextInt(4)),
          "uname": "UNAME",
        },
        'token': '',
        'ts': now,
        'uinfo': {
          'medal': {
            "name": "Medal",
            "level": Utils.random.nextInt(40),
            "id": 123,
            "ruid": 456,
            "v2_medal_color_start": "#4C7DFF99",
            "v2_medal_color_text": "#FFFFFF",
          },
        },
      },
      Utils.random.nextInt(2147483647),
    );
  }

  static int? _safeFiniteInt(dynamic value) =>
      value is num && !value.isFinite ? null : safeToInt(value);

  factory SuperChatItem.fromJson(Map<String, dynamic> json, int roomid) {
    final uinfo = json['uinfo'];
    final medal = uinfo is Map<String, dynamic> ? uinfo['medal'] : null;
    return SuperChatItem(
      id: _safeFiniteInt(json['id']) ?? Utils.random.nextInt(2147483647),
      uid: _safeFiniteInt(json['uid']) ?? 0,
      price: _safeFiniteInt(json['price']) ?? 0,
      backgroundImage: json['background_image'] is String
          ? nonNullOrEmptyString(json['background_image'] as String)
          : null,
      backgroundColor: json['background_color'] is String
          ? json['background_color'] as String
          : '#EDF5FF',
      backgroundBottomColor: json['background_bottom_color'] is String
          ? json['background_bottom_color'] as String
          : '#2A60B2',
      backgroundPriceColor: json['background_price_color'] is String
          ? json['background_price_color'] as String
          : '#7497CD',
      messageFontColor: json['message_font_color'] is String
          ? json['message_font_color'] as String
          : '#FFFFFF',
      startSime: _safeFiniteInt(json['start_time']) ?? 0,
      endTime: _safeFiniteInt(json['end_time']) ?? 0,
      message: json['message'] is String ? json['message'] as String : '',
      token: json['token'] is String ? json['token'] as String : '',
      ts: _safeFiniteInt(json['ts']) ?? 0,
      userInfo: UserInfo.fromJson(
        json['user_info'] is Map<String, dynamic>
            ? json['user_info'] as Map<String, dynamic>
            : const <String, dynamic>{},
      ),
      medalInfo: GlobalData().showMedal && medal is Map<String, dynamic>
          ? UinfoMedal.lightMedal(medal)
          : null,
      roomid: roomid,
    );
  }

  SuperChatItem copyWith({
    int? id,
    int? uid,
    int? price,
    String? backgroundColor,
    String? backgroundBottomColor,
    String? backgroundPriceColor,
    String? messageFontColor,
    int? startSime,
    int? endTime,
    String? message,
    String? token,
    int? ts,
    UserInfo? userInfo,
    bool? expired,
    UinfoMedal? medalInfo,
  }) {
    return SuperChatItem(
      id: id ?? this.id,
      uid: uid ?? this.uid,
      price: price ?? this.price,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundBottomColor:
          backgroundBottomColor ?? this.backgroundBottomColor,
      backgroundPriceColor: backgroundPriceColor ?? this.backgroundPriceColor,
      messageFontColor: messageFontColor ?? this.messageFontColor,
      startSime: startSime ?? this.startSime,
      endTime: endTime ?? this.endTime,
      message: message ?? this.message,
      token: token ?? this.token,
      ts: ts ?? this.ts,
      userInfo: userInfo ?? this.userInfo,
      medalInfo: medalInfo ?? this.medalInfo,
      roomid: roomid,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'uid': uid,
    'price': price,
    'background_image': backgroundImage,
    'background_color': backgroundColor,
    'background_bottom_color': backgroundBottomColor,
    'background_price_color': backgroundPriceColor,
    'message_font_color': messageFontColor,
    'start_time': startSime,
    'end_time': endTime,
    'message': message,
    'token': token,
    'ts': ts,
    'user_info': userInfo.toJson(),
    'medal': ?medalInfo?.toJson(),
    'roomid': roomid,
  };
}
