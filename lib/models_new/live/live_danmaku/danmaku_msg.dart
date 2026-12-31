import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class DanmakuMsg {
  final String name;
  final String text;
  final Map<String, BaseEmote>? emots;
  final BaseEmote? uemote;
  final Owner? reply;
  final LiveDanmaku extra;
  final UinfoMedal? medalInfo;

  const DanmakuMsg({
    required this.name,
    required this.text,
    this.emots,
    this.uemote,
    this.reply,
    required this.extra,
    this.medalInfo,
  });

  static int? _safeFiniteInt(dynamic value) =>
      value is num && !value.isFinite ? null : safeToInt(value);

  factory DanmakuMsg.fromPrefetch(Map<String, dynamic> obj) {
    final user = obj['user'] is Map<String, dynamic>
        ? obj['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final userBase = user['base'] is Map<String, dynamic>
        ? user['base'] as Map<String, dynamic>
        : const <String, dynamic>{};
    BaseEmote? uemote;
    final emoticon = obj['emoticon'];
    if (emoticon is Map<String, dynamic> &&
        emoticon['emoticon_unique'] is String &&
        (emoticon['emoticon_unique'] as String).isNotEmpty) {
      uemote = BaseEmote.fromJson(emoticon);
    }
    final checkInfo = obj['check_info'] is Map<String, dynamic>
        ? obj['check_info'] as Map<String, dynamic>
        : const <String, dynamic>{};
    Owner? reply;
    if (obj['reply'] case final Map map) {
      final replyMid = _safeFiniteInt(map['reply_mid']);
      if (replyMid != null && replyMid != 0) {
        reply = Owner(
          mid: replyMid,
          name: map['reply_uname'] is String
              ? map['reply_uname'] as String
              : null,
        );
      }
    }
    Map<String, BaseEmote>? emots;
    final rawEmots = obj['emots'];
    if (rawEmots is Map<String, dynamic>) {
      emots = <String, BaseEmote>{
        for (final entry in rawEmots.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: BaseEmote.fromJson(entry.value as Map<String, dynamic>),
      };
    }
    final medal = user['medal'];
    return DanmakuMsg(
      name: userBase['name'] is String ? userBase['name'] as String : '',
      text: obj['text'] is String ? obj['text'] as String : '',
      emots: emots,
      uemote: uemote,
      reply: reply,
      extra: LiveDanmaku(
        id: obj['id_str'] ?? '',
        mid: _safeFiniteInt(user['uid']) ?? 0,
        dmType: _safeFiniteInt(obj['dm_type']) ?? 0,
        ts: checkInfo['ts'] ?? 0,
        ct: checkInfo['ct'] ?? '',
      ),
      medalInfo: GlobalData().showMedal && medal is Map<String, dynamic>
          ? UinfoMedal.lightMedal(medal)
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'text': text,
    'emots': ?emots,
    'uemote': ?uemote?.toJson(),
    'reply': ?reply?.toJson(),
    'extra': extra.toJson(),
    'medal': ?medalInfo?.toJson(),
  };
}
