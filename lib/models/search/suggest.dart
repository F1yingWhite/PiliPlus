class SearchSuggestModel {
  SearchSuggestModel({
    this.tag,
  });

  List<SearchSuggestItem>? tag;

  SearchSuggestModel.fromJson(Map<String, dynamic> json) {
    tag = json['tag'] is List
        ? (json['tag'] as List)
              .whereType<Map<String, dynamic>>()
              .map<SearchSuggestItem>(SearchSuggestItem.fromJson)
              .toList()
        : null;
  }
}

class SearchSuggestItem {
  String? term;
  late String textRich;

  SearchSuggestItem.fromJson(Map<String, dynamic> json) {
    term = json['term'] is String ? json['term'] as String : null;
    textRich = json['name'] is String ? json['name'] as String : (term ?? '');
  }
}
