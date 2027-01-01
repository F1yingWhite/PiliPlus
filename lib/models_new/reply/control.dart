import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ReplyControl {
  bool? inputDisable;
  String? rootInputText;
  String? childInputText;
  String? giveupInputText;
  int? screenshotIconState;
  int? uploadPictureIconState;
  String? answerGuideText;
  String? answerGuideIconUrl;
  String? answerGuideIosUrl;
  String? answerGuideAndroidUrl;
  String? bgText;
  dynamic emptyPage;
  int? showType;
  String? showText;
  bool? webSelection;
  bool? disableJumpEmote;
  bool? enableCharged;
  bool? enableCmBizHelper;
  dynamic preloadResources;

  ReplyControl({
    this.inputDisable,
    this.rootInputText,
    this.childInputText,
    this.giveupInputText,
    this.screenshotIconState,
    this.uploadPictureIconState,
    this.answerGuideText,
    this.answerGuideIconUrl,
    this.answerGuideIosUrl,
    this.answerGuideAndroidUrl,
    this.bgText,
    this.emptyPage,
    this.showType,
    this.showText,
    this.webSelection,
    this.disableJumpEmote,
    this.enableCharged,
    this.enableCmBizHelper,
    this.preloadResources,
  });

  factory ReplyControl.fromJson(Map<String, dynamic> json) => ReplyControl(
    inputDisable: safeToBool(json['input_disable']),
    rootInputText: safeToString(json['root_input_text']),
    childInputText: safeToString(json['child_input_text']),
    giveupInputText: safeToString(json['giveup_input_text']),
    screenshotIconState: safeToInt(json['screenshot_icon_state']),
    uploadPictureIconState: safeToInt(json['upload_picture_icon_state']),
    answerGuideText: safeToString(json['answer_guide_text']),
    answerGuideIconUrl: safeToString(json['answer_guide_icon_url']),
    answerGuideIosUrl: safeToString(json['answer_guide_ios_url']),
    answerGuideAndroidUrl: safeToString(json['answer_guide_android_url']),
    bgText: safeToString(json['bg_text']),
    emptyPage: json['empty_page'],
    showType: safeToInt(json['show_type']),
    showText: safeToString(json['show_text']),
    webSelection: safeToBool(json['web_selection']),
    disableJumpEmote: safeToBool(json['disable_jump_emote']),
    enableCharged: safeToBool(json['enable_charged']),
    enableCmBizHelper: safeToBool(json['enable_cm_biz_helper']),
    preloadResources: json['preload_resources'],
  );
}
