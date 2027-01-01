int? safeToInt(dynamic value) => switch (value) {
  int _ => value,
  String _ => int.tryParse(value),
  num _ => value.isFinite ? value.toInt() : null,
  _ => null,
};

num? safeToNum(dynamic value) => switch (value) {
  num _ => value.isFinite ? value : null,
  String _ => switch (num.tryParse(value)) {
    final num n when n.isFinite => n,
    _ => null,
  },
  _ => null,
};

double? parseDimension(dynamic value) {
  if (value is num && value.isFinite && value > 0) {
    return value.toDouble();
  }
  return null;
}
