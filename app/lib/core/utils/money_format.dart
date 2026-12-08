/// Formats integer centimes as Moroccan dirhams.
String formatMad(int cents) {
  final negative = cents < 0;
  final absolute = cents.abs();
  final whole = absolute ~/ 100;
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}$whole,$fraction MAD';
}

/// Parses a user-entered amount ("12", "12,50", "12.50") into centimes.
///
/// Parsing stays in integers so no money value ever passes through a double.
int? parseMadToCents(String input) {
  final normalized = input.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (normalized.isEmpty) {
    return null;
  }
  final parts = normalized.split('.');
  if (parts.length > 2 || parts.first.isEmpty) {
    return null;
  }
  final whole = int.tryParse(parts.first);
  if (whole == null || whole < 0) {
    return null;
  }
  if (parts.length == 1) {
    return whole * 100;
  }
  final rawFraction = parts[1];
  if (rawFraction.length > 2 || rawFraction.isEmpty) {
    return null;
  }
  final fraction = int.tryParse(rawFraction.padRight(2, '0'));
  if (fraction == null) {
    return null;
  }
  return whole * 100 + fraction;
}
