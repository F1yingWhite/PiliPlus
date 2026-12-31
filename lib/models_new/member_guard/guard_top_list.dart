class GuardItem {
  int uid;
  String username;
  String face;
  int guardLevel;

  GuardItem({
    required this.uid,
    required this.username,
    required this.face,
    required this.guardLevel,
  });

  factory GuardItem.fromJson(Map<String, dynamic> json) => GuardItem(
    uid: (json['uid'] as int?) ?? 0,
    username: (json['username'] as String?) ?? '',
    face: (json['face'] as String?) ?? '',
    guardLevel: (json['guard_level'] as int?) ?? 0,
  );
}
