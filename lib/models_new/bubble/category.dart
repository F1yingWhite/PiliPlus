import 'package:PiliPlus/models_new/bubble/category_list.dart';

class Category {
  List<CategoryList>? categoryList;

  Category({this.categoryList});

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    categoryList: json['category_list'] is List
        ? (json['category_list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(CategoryList.fromJson)
              .toList()
        : null,
  );
}
