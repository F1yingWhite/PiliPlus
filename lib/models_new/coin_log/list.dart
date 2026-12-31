class CoinLogItem {
  const CoinLogItem({
    required this.time,
    required this.delta,
    required this.reason,
  });

  final String time;
  final String delta;
  final String reason;

  factory CoinLogItem.fromJson(Map<String, dynamic> json) {
    final rawDelta = json['delta'];
    final String delta = switch (rawDelta) {
      num v when v.isFinite => v.toString(),
      String s => s,
      _ => '0',
    };
    return CoinLogItem(
      time: json['time'] is String ? json['time'] as String : '',
      delta: delta,
      reason: json['reason'] is String ? json['reason'] as String : '',
    );
  }
}
