/// Unified transaction models for [UnifiedTransactionEngine].
///
/// All monetary values are stored in exact integer paise (`int`).
library;

/// Canonical ledger classification for a parsed transaction.
enum LedgerType {
  expense,
  credit,
  income,
  transfer,
  investment,
  balanceUpdate,
}

/// Which parser stage produced the candidate.
enum ParseSource {
  bankParser,
  coreEngine,
  genericSuggestion,
  manual,
}

/// Normalized transaction candidate ready for deduplication and persistence.
class UnifiedCandidate {
  final int amountPaise;
  final LedgerType ledgerType;
  final bool isIncome;
  final String merchant;
  final String? rawMerchant;
  final String category;
  final int? categoryId;
  final String? upiRef;
  final String? bankName;
  final String? accountLast4;
  final int? balancePaise;
  final int? creditLimitPaise;
  final int timestampMs;
  final String sender;
  final String rawBody;
  final int contentHash;
  final ParseSource parseSource;
  final bool needsReview;
  final bool isFromCard;
  final bool isMobileWallet;
  final String? paymentMethod;
  final String currency;
  final bool isRefund;
  final String? matchedRuleId;
  final String? note;

  const UnifiedCandidate({
    required this.amountPaise,
    required this.ledgerType,
    required this.isIncome,
    required this.merchant,
    this.rawMerchant,
    this.category = 'Uncategorized',
    this.categoryId,
    this.upiRef,
    this.bankName,
    this.accountLast4,
    this.balancePaise,
    this.creditLimitPaise,
    required this.timestampMs,
    required this.sender,
    required this.rawBody,
    required this.contentHash,
    required this.parseSource,
    this.needsReview = false,
    this.isFromCard = false,
    this.isMobileWallet = false,
    this.paymentMethod,
    this.currency = 'INR',
    this.isRefund = false,
    this.matchedRuleId,
    this.note,
  });

  UnifiedCandidate copyWith({
    int? amountPaise,
    LedgerType? ledgerType,
    bool? isIncome,
    String? merchant,
    String? rawMerchant,
    String? category,
    int? categoryId,
    String? upiRef,
    String? bankName,
    String? accountLast4,
    int? balancePaise,
    int? creditLimitPaise,
    int? timestampMs,
    String? sender,
    String? rawBody,
    int? contentHash,
    ParseSource? parseSource,
    bool? needsReview,
    bool? isFromCard,
    bool? isMobileWallet,
    String? paymentMethod,
    String? currency,
    bool? isRefund,
    String? matchedRuleId,
    String? note,
  }) {
    return UnifiedCandidate(
      amountPaise: amountPaise ?? this.amountPaise,
      ledgerType: ledgerType ?? this.ledgerType,
      isIncome: isIncome ?? this.isIncome,
      merchant: merchant ?? this.merchant,
      rawMerchant: rawMerchant ?? this.rawMerchant,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      upiRef: upiRef ?? this.upiRef,
      bankName: bankName ?? this.bankName,
      accountLast4: accountLast4 ?? this.accountLast4,
      balancePaise: balancePaise ?? this.balancePaise,
      creditLimitPaise: creditLimitPaise ?? this.creditLimitPaise,
      timestampMs: timestampMs ?? this.timestampMs,
      sender: sender ?? this.sender,
      rawBody: rawBody ?? this.rawBody,
      contentHash: contentHash ?? this.contentHash,
      parseSource: parseSource ?? this.parseSource,
      needsReview: needsReview ?? this.needsReview,
      isFromCard: isFromCard ?? this.isFromCard,
      isMobileWallet: isMobileWallet ?? this.isMobileWallet,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      currency: currency ?? this.currency,
      isRefund: isRefund ?? this.isRefund,
      matchedRuleId: matchedRuleId ?? this.matchedRuleId,
      note: note ?? this.note,
    );
  }
}

/// Upcoming recurring mandate or future debit extracted from a PDN/mandate SMS.
class UpcomingMandate {
  final int amountPaise;
  final String merchant;
  final String? nextDeductionDate;
  final String? umn;
  final String dateFormat;
  final String? accountLast4;
  final String bankName;
  final String sender;
  final int timestampMs;
  final String rawBody;

  const UpcomingMandate({
    required this.amountPaise,
    required this.merchant,
    this.nextDeductionDate,
    this.umn,
    this.dateFormat = 'dd/MM/yy',
    this.accountLast4,
    required this.bankName,
    required this.sender,
    required this.timestampMs,
    required this.rawBody,
  });
}

/// Account balance update snapshot (not inserted as a spend/income row).
class BalanceSnapshot {
  final String bankName;
  final String? accountLast4;
  final int balancePaise;
  final int timestampMs;
  final String sender;
  final String rawBody;

  const BalanceSnapshot({
    required this.bankName,
    this.accountLast4,
    required this.balancePaise,
    required this.timestampMs,
    required this.sender,
    required this.rawBody,
  });
}

/// Output of [UnifiedTransactionEngine.parseMessage].
sealed class UnifiedParseResult {
  const UnifiedParseResult();
}

final class CandidateResult extends UnifiedParseResult {
  final UnifiedCandidate candidate;
  const CandidateResult(this.candidate);
}

final class MandateResult extends UnifiedParseResult {
  final UpcomingMandate mandate;
  const MandateResult(this.mandate);
}

final class BalanceSnapshotResult extends UnifiedParseResult {
  final BalanceSnapshot snapshot;
  const BalanceSnapshotResult(this.snapshot);
}
