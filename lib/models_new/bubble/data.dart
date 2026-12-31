import 'package:PiliPlus/models_new/bubble/base_info.dart';
import 'package:PiliPlus/models_new/bubble/category.dart';
import 'package:PiliPlus/models_new/bubble/content.dart';
import 'package:PiliPlus/models_new/bubble/sort_info.dart';

class BubbleData {
  BaseInfo? baseInfo;
  Content? content;
  Category? category;
  SortInfo? sortInfo;

  BubbleData({
    this.baseInfo,
    this.content,
    this.category,
    this.sortInfo,
  });

  factory BubbleData.fromJson(Map<String, dynamic> json) => BubbleData(
    baseInfo: json['base_info'] is Map<String, dynamic>
        ? BaseInfo.fromJson(json['base_info'] as Map<String, dynamic>)
        : null,
    content: json['content'] is Map<String, dynamic>
        ? Content.fromJson(json['content'] as Map<String, dynamic>)
        : null,
    category: json['category'] is Map<String, dynamic>
        ? Category.fromJson(json['category'] as Map<String, dynamic>)
        : null,
    sortInfo: json['sort_info'] is Map<String, dynamic>
        ? SortInfo.fromJson(json['sort_info'] as Map<String, dynamic>)
        : null,
  );
}
