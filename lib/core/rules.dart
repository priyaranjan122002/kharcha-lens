/// Smart Rules Engine: condition -> action rules for auto-categorization
/// and merchant normalization.
library;

/// Condition to match against a merchant name (case-insensitive).
sealed class RuleCondition {
  const RuleCondition();

  bool matches(String merchantLower);
}

final class ContainsCondition extends RuleCondition {
  final String text;
  const ContainsCondition(this.text);

  @override
  bool matches(String merchantLower) {
    final needle = text.trim().toLowerCase();
    return needle.isNotEmpty && merchantLower.contains(needle);
  }
}

final class StartsWithCondition extends RuleCondition {
  final String prefix;
  const StartsWithCondition(this.prefix);

  @override
  bool matches(String merchantLower) {
    final needle = prefix.trim().toLowerCase();
    return needle.isNotEmpty && merchantLower.startsWith(needle);
  }
}

final class ExactCondition extends RuleCondition {
  final String text;
  const ExactCondition(this.text);

  @override
  bool matches(String merchantLower) {
    final needle = text.trim().toLowerCase();
    return needle.isNotEmpty && merchantLower == needle;
  }
}

/// A user-defined or preset smart rule.
class SmartRule {
  final String id;
  final RuleCondition condition;
  final String? category;
  final String? normalizedMerchant;
  final int priority;

  const SmartRule({
    required this.id,
    required this.condition,
    this.category,
    this.normalizedMerchant,
    required this.priority,
  });
}

/// Result of applying the highest-priority matching smart rule.
class RuleMatch {
  final String ruleId;
  final String? category;
  final String? normalizedMerchant;

  const RuleMatch({
    required this.ruleId,
    this.category,
    this.normalizedMerchant,
  });
}

/// Evaluates [rules] against [merchant] and returns the highest-priority match.
/// Ties are broken by first occurrence in [rules].
RuleMatch? applySmartRules(String merchant, List<SmartRule> rules) {
  final m = merchant.trim().toLowerCase();
  if (m.isEmpty) {
    return null;
  }

  SmartRule? best;
  for (final rule in rules) {
    if (rule.condition.matches(m)) {
      if (best == null || rule.priority > best.priority) {
        best = rule;
      }
    }
  }

  if (best == null) {
    return null;
  }

  return RuleMatch(
    ruleId: best.id,
    category: best.category,
    normalizedMerchant: best.normalizedMerchant,
  );
}
