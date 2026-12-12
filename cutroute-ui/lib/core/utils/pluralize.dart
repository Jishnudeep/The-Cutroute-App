/// "1 set", "2 sets": the count and the unit, with an `s` unless the count
/// is exactly one. Pass [plural] for words that do not just add an `s`.
String pluralize(int count, String unit, {String? plural}) {
  final word = count == 1 ? unit : (plural ?? '${unit}s');
  return '$count $word';
}
