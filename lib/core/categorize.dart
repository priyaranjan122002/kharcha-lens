/// Merchant normalization + rule-based categorization. Rule-based only — no AI.
///
/// Match is a word-boundary substring on normalized strings, which doubles as
/// the fuzzy match: "Zomato", "ZOMATO-UB", "zomato order" all hit "zomato",
/// but never inside "buzzomatic".
library;

/// Minimal rule row (callers map their storage rows onto this).
class Rule {
  final String pattern;

  /// "learned" beats "builtin".
  final String ruleType;
  final int? categoryId;

  const Rule({
    required this.pattern,
    required this.ruleType,
    this.categoryId,
  });
}

final _nonAlnumRe = RegExp(r'[^a-z0-9]+');

String normalizeMerchant(String raw) {
  return raw.toLowerCase().replaceAll(_nonAlnumRe, ' ').trim();
}

/// Returns the matching rule for a merchant, or null.
/// Priority: learned beats builtin; within one type, longest pattern first.
Rule? categorize(String merchant, List<Rule> rules) {
  final normalized = normalizeMerchant(merchant);
  if (normalized.isEmpty) {
    return null;
  }

  final ordered = List<Rule>.from(rules)
    ..sort((a, b) {
      final ta = a.ruleType != 'learned' ? 1 : 0;
      final tb = b.ruleType != 'learned' ? 1 : 0;
      final typeCmp = ta.compareTo(tb);
      if (typeCmp != 0) return typeCmp;
      return b.pattern.length.compareTo(a.pattern.length);
    });

  for (final r in ordered) {
    final pattern = normalizeMerchant(r.pattern);
    if (pattern.isNotEmpty && _wordMatch(normalized, pattern)) {
      return r;
    }
  }
  return null;
}

/// ASCII `\bneedle\b` on normalized text. Both sides are `[a-z0-9 ]` after
/// normalization, so a boundary is exactly start/end-or-space.
bool _wordMatch(String haystack, String needle) {
  var start = 0;
  while (true) {
    final idx = haystack.indexOf(needle, start);
    if (idx == -1) return false;
    final leftOk = idx == 0 || haystack.codeUnitAt(idx - 1) == 0x20;
    final end = idx + needle.length;
    final rightOk = end == haystack.length || haystack.codeUnitAt(end) == 0x20;
    if (leftOk && rightOk) return true;
    start = idx + 1;
  }
}
