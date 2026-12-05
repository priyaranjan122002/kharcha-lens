import 'dart:convert';

import 'package:kharcha_lens/core/kharchalens_core.dart' as kc;
import 'package:kharcha_lens/parsers/kharchalens_parsers.dart' as pw;

import 'unified_models.dart';

/// Deterministic multi-stage transaction parsing & deduplication engine.
///
/// Combines KharchaLens parsers (17 Indian bank/wallet parsers, `MandateInfo`
/// extractors, `GenericTransactionExtractor`) with KharchaLens core (DLT & spam
/// gates, UPI push/notification parser, exact-paise math, FNV-1a `contentHash`,
/// triple-signal `decideCapture`, `applySmartRules`, and `categorize`).
class UnifiedTransactionEngine {
  static bool _initialized = false;

  static final pw.HDFCBankParser _hdfcParser = pw.HDFCBankParser();
  static final pw.SBIBankParser _sbiParser = pw.SBIBankParser();
  static final pw.PNBBankParser _pnbParser = pw.PNBBankParser();
  static final pw.FederalBankParser _federalParser = pw.FederalBankParser();

  static final RegExp _refundRe = RegExp(
    r'\b(?:refund|refunded|reversed|reversal|credited back)\b',
    caseSensitive: false,
  );
  static final RegExp _phoneOnlyRe = RegExp(r'^\+?\d{10,}$');

  static const Set<String> _genericMerchants = {
    'unknown',
    'upi',
    'upi user',
    'merchant',
  };

  UnifiedTransactionEngine() {
    init();
  }

  /// Registers all 17 Indian bank/wallet parsers in [pw.BankParserFactory] once.
  static void init() {
    if (_initialized && pw.BankParserFactory.getAllParsers().isNotEmpty) {
      return;
    }
    pw.BankParserFactory.registerAll([
      pw.PhonePeWalletParser(),
      pw.AMEXBankParser(),
      pw.AirtelPaymentsBankParser(),
      pw.YesBankParser(),
      pw.CanaraBankParser(),
      pw.UnionBankParser(),
      pw.SliceParser(),
      pw.AUBankParser(),
      pw.AxisBankParser(),
      pw.IndusIndBankParser(),
      pw.KotakBankParser(),
      pw.IDFCFirstBankParser(),
      _pnbParser,
      _hdfcParser,
      pw.ICICIBankParser(),
      _sbiParser,
      _federalParser,
    ]);
    _initialized = true;
  }

  /// Runs the 6-stage parsing pipeline on a single SMS or push notification.
  ///
  /// Returns `null` if the message is dropped by safety caps, DLT/spam gates,
  /// or fails to match any parser with sufficient confidence.
  UnifiedParseResult? parseMessage({
    required String body,
    required String sender,
    required int timestampMs,
    List<kc.SmartRule> smartRules = const [],
    List<kc.Rule> categoryRules = const [],
    Map<int, String> categoryNames = const {},
  }) {
    // Stage 0: Safety caps, TRAI DLT gate & WhatsApp/Telegram promo guard.
    if (_failsStage0(body, sender)) {
      return null;
    }

    // Stage 1: Mandate side-channel & Non-transaction / NPCI AutoPay PDN gate.
    final mandate = _extractMandate(body, sender, timestampMs);
    if (mandate != null) {
      return MandateResult(mandate);
    }
    if (kc.isNonTransaction(body)) {
      return null;
    }

    final senderNorm = sender.trim().toUpperCase();

    // Stage 2: 17 Indian bank/wallet parsers.
    final bankParsed = pw.BankParserFactory.parse(body, sender, timestampMs);
    if (bankParsed != null) {
      if (bankParsed.type == pw.TransactionType.balanceUpdate) {
        final snapshot = _toBalanceSnapshot(bankParsed, senderNorm, timestampMs);
        return snapshot != null ? BalanceSnapshotResult(snapshot) : null;
      }
      final candidate = _fromBankParser(
        parsed: bankParsed,
        senderNorm: senderNorm,
        timestampMs: timestampMs,
        parseSource: ParseSource.bankParser,
        forceNeedsReview: false,
      );
      if (candidate == null) return null;
      return CandidateResult(
        _applyRulesAndCategorize(
          candidate,
          smartRules: smartRules,
          categoryRules: categoryRules,
          categoryNames: categoryNames,
        ),
      );
    }

    // Stage 3: KharchaLens core fallback (UPI push notifications & generic banks).
    final kcParsed = kc.parse(body, sender, timestampMs);
    if (kcParsed != null) {
      final candidate = _fromCoreEngine(
        parsed: kcParsed,
        rawBody: body,
        timestampMs: timestampMs,
      );
      return CandidateResult(
        _applyRulesAndCategorize(
          candidate,
          smartRules: smartRules,
          categoryRules: categoryRules,
          categoryNames: categoryNames,
        ),
      );
    }

    // Stage 4: GenericTransactionExtractor fallback (confidence >= 60).
    final suggestion = pw.GenericTransactionExtractor.extract(
      sender,
      body,
      timestamp: timestampMs,
    );
    if (suggestion != null &&
        suggestion.confidence >= pw.GenericTransactionExtractor.suggestAt) {
      final candidate = _fromBankParser(
        parsed: suggestion.transaction,
        senderNorm: senderNorm,
        timestampMs: timestampMs,
        parseSource: ParseSource.genericSuggestion,
        forceNeedsReview: true,
      );
      if (candidate == null) return null;
      return CandidateResult(
        _applyRulesAndCategorize(
          candidate,
          smartRules: smartRules,
          categoryRules: categoryRules,
          categoryNames: categoryNames,
        ),
      );
    }

    return null;
  }

  /// Evaluates cross-channel deduplication against [recentRows] using
  /// [kc.decideCapture].
  kc.CaptureDecision evaluateCapture({
    required UnifiedCandidate candidate,
    required List<kc.ExistingRow> recentRows,
  }) {
    return kc.decideCapture(
      candidate.upiRef,
      candidate.amountPaise,
      candidate.isIncome,
      candidate.timestampMs,
      candidate.contentHash,
      recentRows,
    );
  }

  /// Batch-parses SMS/notification items, capping execution at [kc.maxBatchItems].
  /// Items at or beyond [kc.maxBatchItems] yield `null` in the returned list.
  List<UnifiedParseResult?> parseBatch(
    List<({String body, String sender, int timestampMs})> items, {
    List<kc.SmartRule> smartRules = const [],
    List<kc.Rule> categoryRules = const [],
    Map<int, String> categoryNames = const {},
  }) {
    final out = <UnifiedParseResult?>[];
    for (var i = 0; i < items.length; i++) {
      if (i < kc.maxBatchItems) {
        final item = items[i];
        out.add(
          parseMessage(
            body: item.body,
            sender: item.sender,
            timestampMs: item.timestampMs,
            smartRules: smartRules,
            categoryRules: categoryRules,
            categoryNames: categoryNames,
          ),
        );
      } else {
        out.add(null);
      }
    }
    return out;
  }

  bool _failsStage0(String body, String sender) {
    if (utf8.encode(body).length > kc.maxBodyBytes ||
        kc.isPromotionalSender(sender)) {
      return true;
    }

    final lc = body.toLowerCase();
    final senderLc = sender.toLowerCase();
    final isMessagingSender =
        senderLc.contains('whatsapp') || senderLc.contains('telegram');
    if (!isMessagingSender) return false;

    final looksCredited = lc.contains('credited');
    final hasPromo = lc.contains('wallet') ||
        lc.contains('cashback') ||
        lc.contains('reward') ||
        lc.contains('supercoin') ||
        lc.contains('voucher');
    if (looksCredited && hasPromo) {
      final hasAnchor = body.contains('UPI') ||
          body.contains('UTR') ||
          body.contains('Ref') ||
          lc.contains('a/c') ||
          lc.contains('bal');
      if (!hasAnchor) {
        return true;
      }
    }
    return false;
  }

  UpcomingMandate? _extractMandate(
    String body,
    String sender,
    int timestampMs,
  ) {
    pw.MandateInfo? info;
    String bankName = '';

    if (_hdfcParser.canHandle(sender)) {
      info = _hdfcParser.parseEMandateSubscription(body) ??
          _hdfcParser.parseFutureDebit(body);
      bankName = _hdfcParser.getBankName();
    } else if (_sbiParser.canHandle(sender)) {
      info = _sbiParser.parseUPIMandateSubscription(body);
      bankName = _sbiParser.getBankName();
    } else if (_pnbParser.canHandle(sender)) {
      info = _pnbParser.parseUPIMandateSubscription(body);
      bankName = _pnbParser.getBankName();
    } else if (_federalParser.canHandle(sender)) {
      info = _federalParser.parseEMandateSubscription(body) ??
          _federalParser.parseFutureDebit(body);
      bankName = _federalParser.getBankName();
    }

    if (info == null) return null;

    final amountPaise = _doubleToPaise(info.amount);
    if (amountPaise == null || amountPaise <= 0) return null;

    return UpcomingMandate(
      amountPaise: amountPaise,
      merchant: info.merchant.trim().isEmpty ? 'Unknown Subscription' : info.merchant.trim(),
      nextDeductionDate: info.nextDeductionDate,
      umn: info.umn,
      dateFormat: info.dateFormat,
      accountLast4: info.accountLast4,
      bankName: bankName,
      sender: sender.trim().toUpperCase(),
      timestampMs: timestampMs,
      rawBody: body,
    );
  }

  BalanceSnapshot? _toBalanceSnapshot(
    pw.ParsedTransaction parsed,
    String senderNorm,
    int timestampMs,
  ) {
    final bal = parsed.balance ?? parsed.amount;
    final balancePaise = _doubleToPaise(bal);
    if (balancePaise == null) return null;

    return BalanceSnapshot(
      bankName: parsed.bankName,
      accountLast4: parsed.accountLast4,
      balancePaise: balancePaise,
      timestampMs: timestampMs,
      sender: senderNorm,
      rawBody: parsed.smsBody,
    );
  }

  UnifiedCandidate? _fromBankParser({
    required pw.ParsedTransaction parsed,
    required String senderNorm,
    required int timestampMs,
    required ParseSource parseSource,
    required bool forceNeedsReview,
  }) {
    final amountPaise = _doubleToPaise(parsed.amount);
    if (amountPaise == null || amountPaise <= 0) return null;

    final (ledgerType, isIncome) = _mapTransactionType(parsed.type);
    final merchant = (parsed.merchant ?? '').trim().isEmpty
        ? 'Unknown'
        : parsed.merchant!.trim();

    final balancePaise =
        parsed.balance != null ? _doubleToPaise(parsed.balance!) : null;
    final creditLimitPaise = parsed.creditLimit != null
        ? _doubleToPaise(parsed.creditLimit!)
        : null;

    final hash = kc.contentHash(
      kc.ParsedPayment(
        amountPaise: amountPaise,
        merchant: merchant,
        isIncome: isIncome,
        upiRef: parsed.reference,
      ),
    );

    final paymentMethod = _inferPaymentMethod(
      isFromCard: parsed.isFromCard,
      isMobileWallet: parsed.isMobileWallet,
      upiRef: parsed.reference,
      body: parsed.smsBody,
    );

    return UnifiedCandidate(
      amountPaise: amountPaise,
      ledgerType: ledgerType,
      isIncome: isIncome,
      merchant: merchant,
      upiRef: parsed.reference,
      bankName: parsed.bankName.isEmpty ? null : parsed.bankName,
      accountLast4: parsed.accountLast4,
      balancePaise: balancePaise,
      creditLimitPaise: creditLimitPaise,
      timestampMs: timestampMs,
      sender: senderNorm,
      rawBody: parsed.smsBody,
      contentHash: hash,
      parseSource: parseSource,
      needsReview: forceNeedsReview || _isGenericMerchant(merchant),
      isFromCard: parsed.isFromCard,
      isMobileWallet: parsed.isMobileWallet,
      paymentMethod: paymentMethod,
      currency: parsed.currency,
      isRefund: isIncome && _refundRe.hasMatch(parsed.smsBody),
    );
  }

  UnifiedCandidate _fromCoreEngine({
    required kc.ParsedTransaction parsed,
    required String rawBody,
    required int timestampMs,
  }) {
    final payment = parsed.payment;
    final merchant =
        payment.merchant.trim().isEmpty ? 'Unknown' : payment.merchant.trim();

    return UnifiedCandidate(
      amountPaise: payment.amountPaise,
      ledgerType: payment.isIncome ? LedgerType.income : LedgerType.expense,
      isIncome: payment.isIncome,
      merchant: merchant,
      upiRef: payment.upiRef,
      bankName: payment.bankName,
      accountLast4: payment.accountMask,
      balancePaise: payment.balancePaise,
      timestampMs: timestampMs,
      sender: parsed.sender,
      rawBody: rawBody,
      contentHash: parsed.contentHash,
      parseSource: ParseSource.coreEngine,
      needsReview: payment.needsReview || _isGenericMerchant(merchant),
      isFromCard: payment.paymentMethod == 'card',
      isMobileWallet: payment.paymentMethod == 'wallet',
      paymentMethod: payment.paymentMethod,
      isRefund: payment.isIncome && _refundRe.hasMatch(rawBody),
      note: payment.note,
    );
  }

  UnifiedCandidate _applyRulesAndCategorize(
    UnifiedCandidate candidate, {
    required List<kc.SmartRule> smartRules,
    required List<kc.Rule> categoryRules,
    required Map<int, String> categoryNames,
  }) {
    var merchant = candidate.merchant;
    String? category;
    int? categoryId;
    String? matchedRuleId;

    final ruleMatch = kc.applySmartRules(merchant, smartRules);
    if (ruleMatch != null) {
      matchedRuleId = ruleMatch.ruleId;
      if (ruleMatch.normalizedMerchant != null &&
          ruleMatch.normalizedMerchant!.trim().isNotEmpty) {
        merchant = ruleMatch.normalizedMerchant!.trim();
      }
      if (ruleMatch.category != null && ruleMatch.category!.trim().isNotEmpty) {
        category = ruleMatch.category!.trim();
      }
    }

    if (category == null) {
      final catRule = kc.categorize(merchant, categoryRules);
      if (catRule != null && catRule.categoryId != null) {
        categoryId = catRule.categoryId;
        category = categoryNames[catRule.categoryId!] ?? 'Uncategorized';
      }
    }

    return candidate.copyWith(
      merchant: merchant,
      category: category ?? 'Uncategorized',
      categoryId: categoryId,
      matchedRuleId: matchedRuleId,
      needsReview: candidate.needsReview || _isGenericMerchant(merchant),
    );
  }

  static int? _doubleToPaise(double val) {
    if (val.isNaN || val.isInfinite || val < 0) return null;
    return kc.parseAmountPaise(val.toStringAsFixed(2));
  }

  static (LedgerType, bool) _mapTransactionType(pw.TransactionType type) {
    return switch (type) {
      pw.TransactionType.expense => (LedgerType.expense, false),
      pw.TransactionType.credit => (LedgerType.credit, false),
      pw.TransactionType.income => (LedgerType.income, true),
      pw.TransactionType.transfer => (LedgerType.transfer, false),
      pw.TransactionType.investment => (LedgerType.investment, false),
      pw.TransactionType.balanceUpdate => (LedgerType.balanceUpdate, false),
    };
  }

  static String? _inferPaymentMethod({
    required bool isFromCard,
    required bool isMobileWallet,
    required String? upiRef,
    required String body,
  }) {
    if (isFromCard) return 'card';
    if (isMobileWallet) return 'wallet';
    if (upiRef != null || body.toLowerCase().contains('upi')) return 'upi';
    return null;
  }

  static bool _isGenericMerchant(String merchant) {
    final trimmed = merchant.trim();
    if (trimmed.isEmpty) return true;
    if (_genericMerchants.contains(trimmed.toLowerCase())) return true;
    return _phoneOnlyRe.hasMatch(trimmed);
  }
}
