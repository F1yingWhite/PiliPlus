import 'package:PiliPlus/models_new/login_devices/device.dart';

class LoginDevicesData {
  List<LoginDevice>? devices;

  LoginDevicesData({this.devices});

  factory LoginDevicesData.fromJson(Map<String, dynamic> json) =>
      LoginDevicesData(
        devices: json['devices'] is List
            ? (json['devices'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(LoginDevice.fromJson)
                  .toList()
            : null,
      );
}
