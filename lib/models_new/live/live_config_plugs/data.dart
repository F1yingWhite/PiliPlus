class ConfigPlusData {
  late bool closeSpaceMedal;
  late bool onlyShowWearing;

  static const kCloseSpaceMedalKey = 'close_space_medal';
  static const kOnlyShowWearingKey = 'only_show_wearing';

  ConfigPlusData.fromJson(Map<String, dynamic> json) {
    final config = json['configs'];
    if (config is Map) {
      final closeSpace = config[kCloseSpaceMedalKey];
      final onlyWearing = config[kOnlyShowWearingKey];
      closeSpaceMedal = closeSpace is Map && closeSpace['status'] == 1;
      onlyShowWearing = onlyWearing is Map && onlyWearing['status'] == 1;
    } else {
      closeSpaceMedal = false;
      onlyShowWearing = false;
    }
  }
}
