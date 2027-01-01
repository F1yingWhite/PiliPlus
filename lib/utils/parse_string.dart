@pragma('vm:prefer-inline')
String? safeToString(dynamic value) => value is String ? value : null;

@pragma('vm:prefer-inline')
String? nonNullOrEmptyString(dynamic value) {
  if (value is! String || value.isEmpty) return null;
  return value;
}

@pragma('vm:prefer-inline')
int? parseIntOrNull(String? value) {
  if (value == null) return null;
  return int.tryParse(value);
}
