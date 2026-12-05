/// Client-side filter for the transactions list. Immutable, pure: no DB, no clock.
///
/// Minimal transaction row (callers map their storage rows onto this).
class TxRow {
  final int id;
  final int amountPaise;
  final String merchant;
  final int? categoryId;
  final String paymentMethod;
  final bool isIncome;

  /// Epoch millis, inclusive bounds.
  final int txnMs;
  final String? note;
  final String? upiRef;

  const TxRow({
    required this.id,
    required this.amountPaise,
    required this.merchant,
    this.categoryId,
    required this.paymentMethod,
    required this.isIncome,
    required this.txnMs,
    this.note,
    this.upiRef,
  });
}

class TransactionFilter {
  /// Free-text, case-insensitive over merchant + note (+ upi ref + amount).
  final String query;
  final int? categoryId;

  /// Exact merchant name (`null` = all).
  final String? merchant;

  /// `cash` | `upi` | `card` | `wallet` (`null` = all).
  final String? paymentMethod;
  final bool? isIncome;

  /// Earliest txn, inclusive (`null` = unbounded).
  final int? fromMs;

  /// Latest txn, inclusive (`null` = unbounded).
  final int? toMs;

  const TransactionFilter({
    this.query = '',
    this.categoryId,
    this.merchant,
    this.paymentMethod,
    this.isIncome,
    this.fromMs,
    this.toMs,
  });

  bool get isEmpty =>
      query.isEmpty &&
      categoryId == null &&
      merchant == null &&
      paymentMethod == null &&
      isIncome == null &&
      fromMs == null &&
      toMs == null;

  /// Rows matching every active criterion, keeping input order.
  List<TxRow> apply(List<TxRow> all) {
    final trimmed = query.trim().toLowerCase();
    final tokens =
        trimmed.isEmpty ? const <String>[] : trimmed.split(RegExp(r'\s+'));
    final doAmount = tokens.any((tok) {
      if (tok.isEmpty) return false;
      final c = tok.codeUnitAt(0);
      return (c >= 0x30 && c <= 0x39) || c == 0x2D /* '-' */;
    });

    final merchantLower = merchant?.toLowerCase();
    final paymentLower = paymentMethod?.toLowerCase();

    return all.where((t) {
      final mLower = t.merchant.toLowerCase();
      final nLower = (t.note ?? '').toLowerCase();
      final rLower = (t.upiRef ?? '').toLowerCase();
      final amountStr = doAmount ? _dartAmountString(t.amountPaise) : null;

      final matchesQuery = tokens.isEmpty ||
          tokens.every((tok) =>
              mLower.contains(tok) ||
              nLower.contains(tok) ||
              rLower.contains(tok) ||
              (amountStr != null && amountStr.contains(tok)));

      return matchesQuery &&
          (categoryId == null || t.categoryId == categoryId) &&
          (merchantLower == null || mLower == merchantLower) &&
          (paymentLower == null ||
              t.paymentMethod.toLowerCase() == paymentLower) &&
          (isIncome == null || t.isIncome == isIncome) &&
          (fromMs == null || t.txnMs >= fromMs!) &&
          (toMs == null || t.txnMs <= toMs!);
    }).toList();
  }
}

/// Mirrors Dart double `.toString()`: `54000` -> `"540.0"`, `32050` -> `"320.5"`.
String _dartAmountString(int paise) {
  final neg = paise < 0;
  final whole = (paise ~/ 100).abs();
  final rem = paise.remainder(100).abs();
  final String s;
  if (rem == 0) {
    s = '$whole.0';
  } else {
    s = '$whole.${rem.toString().padLeft(2, '0')}'
        .replaceFirst(RegExp(r'0+$'), '');
  }
  return neg ? '-$s' : s;
}
