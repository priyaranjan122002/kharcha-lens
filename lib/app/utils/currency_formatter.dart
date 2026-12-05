/// Indian Rupee (`en-IN`) currency & paise formatting utilities for KharchaLens.
///
/// All monetary inputs are strictly `int` paise (never `double`) to avoid
/// floating-point rounding errors.
const String _rupeeSymbol = '₹';
const String _maskedDigits = '•••••';

const int _thousandPaise = 1000 * 100;
const int _lakhPaise = 100000 * 100;
const int _crorePaise = 10000000 * 100;

/// Formats [paise] using the Indian 3-2-2 numbering system (`en-IN`).
///
/// - Strips `.00` when `paise % 100 == 0` unless [showZeroPaise] is `true`.
/// - Preserves 2-digit paise when non-zero (e.g. `4825050` -> `'₹48,250.50'`).
/// - Prefixes `'+'` when [showSign] and [isIncome] are both `true`.
/// - When [masked] is `true`, returns `'₹•••••'` (or `'+₹•••••'` if
///   `showSign && isIncome`).
String formatRupees(
  int paise, {
  bool showSign = false,
  bool isIncome = false,
  bool showZeroPaise = false,
  bool masked = false,
}) {
  if (masked) {
    return (showSign && isIncome)
        ? '+$_rupeeSymbol$_maskedDigits'
        : '$_rupeeSymbol$_maskedDigits';
  }

  final parts = formatRupeesParts(
    paise,
    isIncome: isIncome,
    showSign: showSign,
  );
  final fractional = parts.fractional ?? (showZeroPaise ? '.00' : '');
  return '${parts.prefix}${parts.whole}$fractional';
}

/// Splits formatted [paise] into `prefix`, `whole`, and optional `fractional`
/// parts so UI widgets can render `.50` smaller or muted on the same baseline.
({String prefix, String whole, String? fractional}) formatRupeesParts(
  int paise, {
  bool isIncome = false,
  bool showSign = false,
}) {
  final prefix = _resolvePrefix(paise, showSign: showSign, isIncome: isIncome);
  final absPaise = paise.abs();
  final wholeRupees = absPaise ~/ 100;
  final remPaise = absPaise % 100;

  final whole = _formatIndianGrouping(wholeRupees);
  final fractional =
      remPaise == 0 ? null : '.${remPaise.toString().padLeft(2, '0')}';

  return (prefix: prefix, whole: whole, fractional: fractional);
}

/// Formats [paise] in compact Indian shorthand (`K`, `L`, `Cr`) for hero cards
/// and chart axes, or exact rupees when under `₹1,000`.
String formatCompactRupees(int paise) {
  final absPaise = paise.abs();
  if (absPaise < _thousandPaise) {
    return formatRupees(paise);
  }

  final sign = paise < 0 ? '-' : '';
  final (int unitPaise, String suffix) = switch (absPaise) {
    >= _crorePaise => (_crorePaise, 'Cr'),
    >= _lakhPaise => (_lakhPaise, 'L'),
    _ => (_thousandPaise, 'K'),
  };

  final hundredths = (absPaise * 100 + unitPaise ~/ 2) ~/ unitPaise;
  final intPart = hundredths ~/ 100;
  final decPart = hundredths % 100;

  if (decPart == 0) {
    return '$sign$_rupeeSymbol$intPart$suffix';
  }
  final decStr =
      decPart % 10 == 0 ? '${decPart ~/ 10}' : decPart.toString().padLeft(2, '0');
  return '$sign$_rupeeSymbol$intPart.$decStr$suffix';
}

String _resolvePrefix(
  int paise, {
  required bool showSign,
  required bool isIncome,
}) {
  if (paise < 0) return '-$_rupeeSymbol';
  if (showSign && isIncome) return '+$_rupeeSymbol';
  return _rupeeSymbol;
}

String _formatIndianGrouping(int wholeRupees) {
  final digits = wholeRupees.toString();
  if (digits.length <= 3) return digits;

  final lastThree = digits.substring(digits.length - 3);
  final remaining = digits.substring(0, digits.length - 3);

  final groups = <String>[];
  for (var i = remaining.length; i > 0; i -= 2) {
    final start = i - 2 < 0 ? 0 : i - 2;
    groups.add(remaining.substring(start, i));
  }

  final buffer = StringBuffer();
  for (var i = groups.length - 1; i >= 0; i--) {
    buffer
      ..write(groups[i])
      ..write(',');
  }
  buffer.write(lastThree);
  return buffer.toString();
}
