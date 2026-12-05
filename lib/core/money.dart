/// Money parsing. Amounts are `int` paise everywhere — no float storage, ever.
///
/// Exact integer paise parse: `integer.fraction` with round-half-away-from-zero
/// at the third fractional digit (e.g. `"2.345"` -> `235`, `"1.999"` -> `200`).
/// Negative values, `NaN`/`Infinity`, currency symbols, and unparseable strings
/// return `null`.
int? parseAmountPaise(String? text) {
  if (text == null) return null;
  final s = text.trim();
  if (s.isEmpty || s.startsWith('-')) return null;

  final dotIndex = s.indexOf('.');
  final intPart = dotIndex == -1 ? s : s.substring(0, dotIndex);
  final fracPart = dotIndex == -1 ? null : s.substring(dotIndex + 1);

  if (!_isAsciiDigits(intPart)) return null;

  final int intVal;
  if (intPart.isEmpty) {
    if (fracPart == null) return null;
    intVal = 0;
  } else {
    final parsed = int.tryParse(intPart);
    if (parsed == null) return null;
    intVal = parsed;
  }

  final int paiseFrac;
  final bool roundUp;
  if (fracPart == null || fracPart.isEmpty) {
    paiseFrac = 0;
    roundUp = false;
  } else {
    if (!_isAsciiDigits(fracPart)) return null;
    final p1 = fracPart.codeUnitAt(0) - 0x30;
    final p2 = fracPart.length > 1 ? fracPart.codeUnitAt(1) - 0x30 : 0;
    roundUp = fracPart.length > 2 && (fracPart.codeUnitAt(2) - 0x30) >= 5;
    paiseFrac = p1 * 10 + p2;
  }

  final maxInt = identical(0, 0.0)
      ? 0x1FFFFFFFFFFFFF
      : (0x7FFFFFFF * 0x100000000 + 0xFFFFFFFF);
  if (intVal > (maxInt - paiseFrac) ~/ 100) return null;
  final base = intVal * 100 + paiseFrac;
  if (roundUp) {
    if (base == maxInt) return null;
    return base + 1;
  }
  return base;
}

bool _isAsciiDigits(String s) {
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) return false;
  }
  return true;
}
