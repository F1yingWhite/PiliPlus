import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class DynReserveData {
  int? finalBtnStatus;
  int? reserveUpdate;
  String? descUpdate;

  DynReserveData({
    this.finalBtnStatus,
    this.reserveUpdate,
    this.descUpdate,
  });

  factory DynReserveData.fromJson(Map<String, dynamic> json) => DynReserveData(
    finalBtnStatus: safeToInt(json['final_btn_status']),
    reserveUpdate: safeToInt(json['reserve_update']),
    descUpdate: safeToString(json['desc_update']),
  );
}
