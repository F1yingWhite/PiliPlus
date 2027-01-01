import 'package:PiliPlus/models/common/member/archive_sort_type_app.dart';
import 'package:PiliPlus/models/common/member/web_ss_type.dart';
import 'package:PiliPlus/models_new/member/season_web/archive.dart';
import 'package:PiliPlus/models_new/member/season_web/data.dart';
import 'package:PiliPlus/pages/member_video_web/base/view.dart';
import 'package:PiliPlus/pages/member_video_web/season_series/controller.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberSSWeb extends StatefulWidget {
  const MemberSSWeb({super.key});

  @override
  State<MemberSSWeb> createState() => _MemberSSWebState();

  static Future<void>? toMemberSSWeb({
    required WebSsType type,
    required Object id,
    required Object mid,
    required String name,
  }) {
    return Get.toNamed(
      '/ssWeb',
      arguments: {
        'type': type,
        'id': id,
        'mid': mid,
        'name': name,
      },
    );
  }
}

class _MemberSSWebState
    extends
        BaseVideoWebState<
          MemberSSWeb,
          SeasonWebData,
          SeasonArchive,
          ArchiveSortTypeApp
        > {
  @override
  late final MemberSSWebCtr controller;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    final mid = safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid']) ?? 0;
    final id = safeToInt(args['id']) ?? 0;
    controller = Get.put(
      MemberSSWebCtr(),
      tag: Utils.makeHeroTag('$mid-$id-$name'),
    );
  }

  @override
  List<ArchiveSortTypeApp> get values => ArchiveSortTypeApp.values;
}
