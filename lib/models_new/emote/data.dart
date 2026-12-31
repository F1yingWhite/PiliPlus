import 'package:PiliPlus/models_new/emote/package.dart';

class EmoteModelData {
  List<Package>? packages;

  EmoteModelData({this.packages});

  factory EmoteModelData.fromJson(Map<String, dynamic> json) => EmoteModelData(
    packages: json['packages'] is List
        ? (json['packages'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Package.fromJson)
              .toList()
        : null,
  );
}
