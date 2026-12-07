/// Capture dedupe rules. Pure decision logic; the caller owns storage.
///
/// Rules, in order:
/// 1. Same non-empty `upiRef` on a live row (compared case-insensitively) ->
///    duplicate (soft-deleted rows are excluded).
/// 2. Same `contentHash` on a live row *within the window* -> exact redelivery
///    -> duplicate.
/// 3. Cross-channel window: same amount + direction within +/-5 min on a live
///    row. Two rows with valid but DISTINCT refs are genuine back-to-back
///    payments -> insert. Otherwise, if the clocks drift <= 300 s -> skip; if
///    we carry a ref the stored row lacks, backfill it onto that row.
library;

/// +/-5 min cross-channel window, millis.
const int windowMs = 5 * 60 * 1000;

/// Max clock drift inside the window to still count as duplicate, seconds.
const int driftSecs = 300;

/// A stored transaction row, as far as dedupe cares.
class ExistingRow {
  final String? upiRef;
  final int amountPaise;
  final bool isIncome;

  /// Epoch millis.
  final int txnMs;
  final bool isDeleted;

  /// `engine.contentHash` at insert time. Legacy rows carry null.
  final int? contentHash;

  const ExistingRow({
    this.upiRef,
    required this.amountPaise,
    required this.isIncome,
    required this.txnMs,
    this.isDeleted = false,
    this.contentHash,
  });
}

/// Caller applies the storage side-effect (insert row / write ref onto row id).
sealed class CaptureDecision {
  const CaptureDecision();
}

final class Insert extends CaptureDecision {
  const Insert();

  @override
  bool operator ==(Object other) => other is Insert;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'CaptureDecision.Insert()';
}

final class Skip extends CaptureDecision {
  /// Write the candidate ref onto the matched row (it had none).
  final bool backfillRef;

  const Skip({required this.backfillRef});

  @override
  bool operator ==(Object other) =>
      other is Skip && other.backfillRef == backfillRef;

  @override
  int get hashCode => Object.hash(runtimeType, backfillRef);

  @override
  String toString() => 'CaptureDecision.Skip(backfillRef: $backfillRef)';
}

String? _validRef(String? r) {
  if (r == null) return null;
  final trimmed = r.trim();
  return trimmed.isEmpty ? null : trimmed;
}

bool _refMatches(String? a, String? b) {
  final va = _validRef(a);
  final vb = _validRef(b);
  if (va == null || vb == null) return false;
  return va.toLowerCase() == vb.toLowerCase();
}

BigInt _absDiff(int a, int b) {
  return (BigInt.from(a) - BigInt.from(b)).abs();
}

/// Decide a capture against live rows. `existing` should be recency-ordered;
/// the first window match decides.
CaptureDecision decideCapture(
  String? candidateRef,
  int amountPaise,
  bool isIncome,
  int txnMs,
  int? candidateHash,
  List<ExistingRow> existing,
) {
  final cand = _validRef(candidateRef);
  final windowBig = BigInt.from(windowMs);
  final driftBig = BigInt.from(driftSecs);
  final thousand = BigInt.from(1000);

  // 1. Exact-ref gate (case-insensitive).
  if (cand != null &&
      existing.any((r) => !r.isDeleted && _refMatches(r.upiRef, cand))) {
    return const Skip(backfillRef: false);
  }

  // 2. Content-hash gate: exact redelivery WITHIN the window, no ref needed.
  if (candidateHash != null) {
    for (final r in existing) {
      if (!r.isDeleted &&
          r.contentHash == candidateHash &&
          _absDiff(r.txnMs, txnMs) <= windowBig) {
        final backfillRef = _validRef(r.upiRef) == null && cand != null;
        return Skip(backfillRef: backfillRef);
      }
    }
  }

  // 3. Cross-channel window: same amount + direction, +/-5 min.
  ExistingRow? dup;
  for (final r in existing) {
    if (!r.isDeleted &&
        r.amountPaise == amountPaise &&
        r.isIncome == isIncome &&
        _absDiff(r.txnMs, txnMs) <= windowBig) {
      dup = r;
      break;
    }
  }

  if (dup != null) {
    final distinctRefs = !_refMatches(cand, dup.upiRef) &&
        cand != null &&
        _validRef(dup.upiRef) != null;
    if (!distinctRefs && (_absDiff(dup.txnMs, txnMs) ~/ thousand) <= driftBig) {
      final sameContent = candidateHash != null &&
          dup.contentHash != null &&
          candidateHash == dup.contentHash;
      final bothRefLessUnhashed =
          cand == null && _validRef(dup.upiRef) == null;
      if (sameContent || bothRefLessUnhashed) {
        final backfillRef = cand != null && _validRef(dup.upiRef) == null;
        return Skip(backfillRef: backfillRef);
      }
    }
  }

  return const Insert();
}
