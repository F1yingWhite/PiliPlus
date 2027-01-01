import 'package:PiliPlus/utils/parse_string.dart';

class Order {
  String? title;
  String? value;

  Order({this.title, this.value});

  factory Order.fromJson(Map<String, dynamic> json) => Order(
    title: safeToString(json['title']),
    value: safeToString(json['value']),
  );
}
