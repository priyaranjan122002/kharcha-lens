import 'dart:collection';

/// Recurring Subscription Detection: detects repeating merchant/amount cadences.
const int _dayMs = 86400000;

/// Minimal transaction input for recurring cadence detection.
class RecurringInput {
  final String merchant;
  final int amountPaise;
  final int timestampMs;

  const RecurringInput({
    required this.merchant,
    required this.amountPaise,
    required this.timestampMs,
  });

  @override
  bool operator ==(Object other) =>
      other is RecurringInput &&
      other.merchant == merchant &&
      other.amountPaise == amountPaise &&
      other.timestampMs == timestampMs;

  @override
  int get hashCode => Object.hash(merchant, amountPaise, timestampMs);
}

/// Detected billing cadence.
enum Cadence {
  weekly,
  monthly,
  yearly,
}

/// A detected recurring subscription.
class RecurringSubscription {
  final String merchant;
  final int amountPaise;
  final Cadence cadence;
  final int occurrences;
  final int lastTimestampMs;
  final int nextExpectedMs;

  const RecurringSubscription({
    required this.merchant,
    required this.amountPaise,
    required this.cadence,
    required this.occurrences,
    required this.lastTimestampMs,
    required this.nextExpectedMs,
  });

  @override
  bool operator ==(Object other) =>
      other is RecurringSubscription &&
      other.merchant == merchant &&
      other.amountPaise == amountPaise &&
      other.cadence == cadence &&
      other.occurrences == occurrences &&
      other.lastTimestampMs == lastTimestampMs &&
      other.nextExpectedMs == nextExpectedMs;

  @override
  int get hashCode => Object.hash(
        merchant,
        amountPaise,
        cadence,
        occurrences,
        lastTimestampMs,
        nextExpectedMs,
      );
}

(Cadence, int)? _classifyCadence(int avgIntervalDays) {
  if (avgIntervalDays >= 5 && avgIntervalDays <= 9) {
    return (Cadence.weekly, 7 * _dayMs);
  }
  if (avgIntervalDays >= 26 && avgIntervalDays <= 35) {
    return (Cadence.monthly, 30 * _dayMs);
  }
  if (avgIntervalDays >= 350 && avgIntervalDays <= 380) {
    return (Cadence.yearly, 365 * _dayMs);
  }
  return null;
}

/// Detects recurring subscriptions from a list of transactions.
/// Groups by `(lowercase trimmed merchant, amountPaise)` for positive amounts
/// with at least 2 occurrences matching weekly, monthly, or yearly cadences.
List<RecurringSubscription> detectRecurring(List<RecurringInput> txns) {
  final groups = SplayTreeMap<(String, int), (String, List<int>)>(
    (a, b) {
      final cmp = a.$1.compareTo(b.$1);
      return cmp != 0 ? cmp : a.$2.compareTo(b.$2);
    },
  );

  for (final t in txns) {
    final trimmed = t.merchant.trim();
    if (trimmed.isEmpty || t.amountPaise <= 0) {
      continue;
    }
    final key = (trimmed.toLowerCase(), t.amountPaise);
    final existing = groups[key];
    if (existing != null) {
      existing.$2.add(t.timestampMs);
    } else {
      groups[key] = (trimmed, [t.timestampMs]);
    }
  }

  final out = <RecurringSubscription>[];
  for (final entry in groups.entries) {
    final amountPaise = entry.key.$2;
    final displayMerchant = entry.value.$1;
    final timestamps = entry.value.$2;
    if (timestamps.length < 2) {
      continue;
    }

    timestamps.sort();
    var sumDays = 0;
    final intervalCount = timestamps.length - 1;
    for (var i = 0; i < intervalCount; i++) {
      sumDays += (timestamps[i + 1] - timestamps[i]) ~/ _dayMs;
    }
    final avgDays = sumDays ~/ intervalCount;

    final classified = _classifyCadence(avgDays);
    if (classified != null) {
      final (cadence, stepMs) = classified;
      final lastTs = timestamps.last;
      out.add(
        RecurringSubscription(
          merchant: displayMerchant,
          amountPaise: amountPaise,
          cadence: cadence,
          occurrences: timestamps.length,
          lastTimestampMs: lastTs,
          nextExpectedMs: lastTs + stepMs,
        ),
      );
    }
  }

  return out;
}
