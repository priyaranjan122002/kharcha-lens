/// UPI/bank payment parsing from notification/SMS text. Rule-based, no AI.
/// Covers UPI apps, bank apps, and messaging apps (amount + payment keyword).
library;

import 'dart:convert';

import 'money.dart';
import 'non_transaction.dart';

/// Hard input cap — the parser's own guard, so direct callers can't
/// regex-paste megabytes.
const int maxInputBytes = 16 * 1024;

/// A UPI/bank payment parsed from a notification's text.
class ParsedPayment {
  final int amountPaise;
  final String merchant;

  /// True when money came IN (received/credited). False for spending.
  final bool isIncome;
  final String? upiRef;

  /// True bank balance extracted from the message, paise.
  final int? balancePaise;
  final String? accountMask;
  final String? bankName;
  final bool needsReview;
  final String? paymentMethod;
  final String? note;

  const ParsedPayment({
    required this.amountPaise,
    required this.merchant,
    required this.isIncome,
    this.upiRef,
    this.balancePaise,
    this.accountMask,
    this.bankName,
    this.needsReview = false,
    this.paymentMethod,
    this.note,
  });

  ParsedPayment copyWith({
    int? amountPaise,
    String? merchant,
    bool? isIncome,
    String? upiRef,
    int? balancePaise,
    String? accountMask,
    String? bankName,
    bool? needsReview,
    String? paymentMethod,
    String? note,
  }) {
    return ParsedPayment(
      amountPaise: amountPaise ?? this.amountPaise,
      merchant: merchant ?? this.merchant,
      isIncome: isIncome ?? this.isIncome,
      upiRef: upiRef ?? this.upiRef,
      balancePaise: balancePaise ?? this.balancePaise,
      accountMask: accountMask ?? this.accountMask,
      bankName: bankName ?? this.bankName,
      needsReview: needsReview ?? this.needsReview,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      note: note ?? this.note,
    );
  }
}

final _amountRe = RegExp(
  r'(?:₹|Rs\.?|INR)[ \t\n\x0B\f\r]*([0-9,]+(?:\.[0-9]{1,2})?)',
  caseSensitive: false,
);
final _amountTrailingRe = RegExp(
  r'([0-9,]+(?:\.[0-9]{1,2})?)[ \t\n\x0B\f\r]*(?:₹|Rs\.?|INR)',
  caseSensitive: false,
);
final _contextualAmountRe = RegExp(
  r'(?:debited (?:by|for)|credited (?:with|by)|spent|paid|amount of|txn of|transfer of)[ \t\n\x0B\f\r]+(?:INR|Rs\.?|₹)?[ \t\n\x0B\f\r]*([0-9,]+(?:\.[0-9]{1,2})?)',
  caseSensitive: false,
);
final _spendRe = RegExp(
  r'\b(?:debited|paid|transferred|sent|spent|payment|txn|transaction|purchase|withdrawn|drawn|charged|deducted)\b',
  caseSensitive: false,
);
final _receiveRe = RegExp(
  r'\b(?:received|credited|added to your|added in your|added to|refund|refunded|reversed|reversal|cashback|paid you|sent you|(?:sent|paid|transferred|given|credited).{0,20}to you|deposited|credited with|money received|inward)\b',
  caseSensitive: false,
);
final _bankNarrationRe = RegExp(
  r'UPI\/(?:(?:DR|CR|P2A|P2M|P2P|REV)\/)?([0-9]+)\/([A-Za-z0-9][A-Za-z0-9 &\-_]{0,60}?)(?=[ \t\n\x0B\f\r]*\.[ \t\n\x0B\f\r]+|[ \t\n\x0B\f\r]*\.$|[ \t\n\x0B\f\r]+(?:Avl|Available|Bal|Balance|Limit|Ref|UPI)|\/|$)',
  caseSensitive: false,
);
final _incomeCreditedByRe = RegExp(
  r'credited[ \t\n\x0B\f\r]+(?:by|with)[ \t\n\x0B\f\r]+(?!(?:rs\.?|inr|₹|you|your|upi|ref|bank)\b)([A-Za-z0-9_][A-Za-z0-9 &.\-_@]{1,60}?)(?=[ \t\n\x0B\f\r]+(?:to|into|in|via|using|on|for)|[ \t\n\x0B\f\r]*\.?$|\(|Ref|UPI|Bal)',
  caseSensitive: false,
);
final _walletMerchantRe = RegExp(
  r'(?:to|in|into|in)[ \t\n\x0B\f\r]+(?:your[ \t\n\x0B\f\r]+)?([A-Za-z0-9][A-Za-z0-9 &.\-]{1,30}?)[ \t\n\x0B\f\r]+wallet(?=[ \t\n\x0B\f\r]*\.|$)',
  caseSensitive: false,
);
final _gpayMerchantRe = RegExp(
  r'·[ \t\n\x0B\f\r]*([A-Za-z0-9][A-Za-z0-9 &.\-]{1,60}?)(?=[ \t\n\x0B\f\r]*·|[ \t\n\x0B\f\r]+UPI|[ \t\n\x0B\f\r]+Ref|$)',
  caseSensitive: false,
);
final _recipientMerchantRe = RegExp(
  r'(?:spent on .*? at|(?:paid|payment|transferred|sent)[ \t\n\x0B\f\r]+(?:(?:₹|rs\.?|inr)[ \t\n\x0B\f\r]*[0-9,.]+[ \t\n\x0B\f\r]+)?(?:to|at|on)|paid to|transferred to|sent to|payment to|sent .{0,12}to|done at|\bto\b|\bat\b)[ \t\n\x0B\f\r]+'
  r'(?!(?:you|your|rs\.?|inr|₹)\b)(?![0-9]{1,7}\b|[0-9]{11,}\b(?!@))([+A-Za-z0-9_][A-Za-z0-9 &.\-_@]{1,60}?)(?=,|\.|$|:|[ \t\n\x0B\f\r]+(?:of[ \t\n\x0B\f\r]*(?:₹|Rs\.?|INR|[0-9])|upi|ref|utr|trans|txn|bal|balance|on[ \t\n\x0B\f\r]+[0-9]|on[ \t\n\x0B\f\r]+[A-Za-z]|at[ \t\n\x0B\f\r]+[0-9]|money|into|via|bank|a/c|by|from|using|credited|debited|successful|is[ \t\n\x0B\f\r]+successful|was[ \t\n\x0B\f\r]+successful))',
  caseSensitive: false,
);
final _fallbackMerchantRe = RegExp(
  r'(?:from|towards|for|debited (?:at|from))[ \t\n\x0B\f\r]+'
  r'(?!(?:you|your|a/c|acct|account|rs\.?|inr|₹)\b)(?![0-9]{1,7}\b|[0-9]{11,}\b)([A-Za-z0-9_][A-Za-z0-9 &.\-_@]{1,60}?)(?=,|\.|$|:|[ \t\n\x0B\f\r]+(?:of[ \t\n\x0B\f\r]*(?:₹|Rs\.?|INR|[0-9])|upi|ref|utr|trans|txn|bal|balance|on[ \t\n\x0B\f\r]+[0-9]|on[ \t\n\x0B\f\r]+[A-Za-z]|at[ \t\n\x0B\f\r]+[0-9]|money|into|via|bank|a/c|by|from|using|credited|debited|successful|is[ \t\n\x0B\f\r]+successful|was[ \t\n\x0B\f\r]+successful))',
  caseSensitive: false,
);
final _mandateMerchantRe = RegExp(
  r'(?:mandate|autopay|standing instruction|nach|si|auto-debit|subscription)[ \t\n\x0B\f\r]+(?:for|towards|to)[ \t\n\x0B\f\r]+([A-Za-z0-9][A-Za-z0-9 &.\-@]{1,60}?)(?=,|\.|$|:|[ \t\n\x0B\f\r]+(?:of[ \t\n\x0B\f\r]*(?:₹|Rs\.?|INR|[0-9])|upi|ref|utr|trans|txn|bal|balance|on|via|using|successful|is|was))',
  caseSensitive: false,
);
final _directPayeeRe = RegExp(
  r'(?:transferred|sent|paid)[ \t\n\x0B\f\r]+(?:(?:₹|rs\.?|inr)[ \t\n\x0B\f\r]*[0-9,.]+[ \t\n\x0B\f\r]+|[0-9,.]+[ \t\n\x0B\f\r]*(?:₹|rs\.?|inr)[ \t\n\x0B\f\r]+)'
  r'(?!(?:from|using|via|on|at|to|through|for|is|was|by|your|a/c|acct|account|rs\.?|inr|₹|instantly|successfully)\b)'
  r'([A-Za-z][A-Za-z0-9 &.\-@]{1,40}?)'
  r'(?=[ \t\n\x0B\f\r]+(?:via|using|on|Ref|UPI|UTR|is|was|successful|successfully)|[ \t\n\x0B\f\r]*[.,:]|$)',
  caseSensitive: false,
);
final _atmWithdrawalRe = RegExp(
  r'\b(?:atm[ \t\n\x0B\f\r]*(?:wdl|withdrawal|cash|txn)|cash[ \t\n\x0B\f\r]*withdrawal|withdrawn[ \t\n\x0B\f\r]*(?:from|at)[ \t\n\x0B\f\r]*atm|cash[ \t\n\x0B\f\r]*dispensed|nfs[ \t\n\x0B\f\r]*(?:\/|atm)|e-atm)\b',
  caseSensitive: false,
);
final _upiRefRe = RegExp(
  r'(?:upi[ \t\n\x0B\f\r]*ref(?:erence)?(?:[ \t\n\x0B\f\r]*no)?|\bupi\b|utr(?:[ \t\n\x0B\f\r]*no)?|rrn|ref(?:erence)?[ \t\n\x0B\f\r]*(?:id|no)?|trans(?:action)?[ \t\n\x0B\f\r]*id|txn[ \t\n\x0B\f\r]*id)[ \t\n\x0B\f\r]*[:#-]?[ \t\n\x0B\f\r]*([A-Za-z0-9]{8,22})',
  caseSensitive: false,
);
final _upiRefBareRe = RegExp(r'\b([0-9]{12})\b', caseSensitive: false);
final _infoMerchantRe = RegExp(
  r'Info[:\-][ \t\n\x0B\f\r]*(?:UPI\/(?:DR|CR|P2A|P2M|P2P|REV)\/[0-9]+\/|UPI\/[0-9]+\/)?([A-Za-z0-9][A-Za-z0-9 &.\-@]{1,60}?)(?=[ \t\n\x0B\f\r]*\.|[ \t\n\x0B\f\r]+(?:Avl|Available|Bal|Balance|Limit|Ref|UPI|Call)|$)',
  caseSensitive: false,
);
final _incomeMidSenderRe = RegExp(
  r'credited[ \t\n\x0B\f\r]+(?:by|with)[ \t\n\x0B\f\r]+(?:(?:₹|rs\.?|inr)[ \t\n\x0B\f\r]*[0-9,.]+[ \t\n\x0B\f\r]+)?(?:on[ \t\n\x0B\f\r]+[^ \t\n\x0B\f\r]+[ \t\n\x0B\f\r]+)?by[ \t\n\x0B\f\r]+([A-Za-z0-9][A-Za-z0-9 &.\-]{1,60}?)(?=[ \t\n\x0B\f\r]*\(|[ \t\n\x0B\f\r]+(?:Ref|UPI|Bal|Available)|$)',
  caseSensitive: false,
);
final _accountMaskRe = RegExp(
  r'(?:a/c|acct|account|card|credit card|debit card|bank)'
  r'(?:[ \t\n\x0B\f\r]*no\.?|[ \t\n\x0B\f\r]*number)?'
  r'(?:[ \t\n\x0B\f\r]*ending[ \t\n\x0B\f\r]*(?:in|with))?'
  r'[ \t\n\x0B\f\r]*(?:x|X|\*|•|●|-)*[ \t\n\x0B\f\r]*([0-9]{3,18})\b',
  caseSensitive: false,
);
final _cardMaskRe = RegExp(
  r'(?:credit card|rupay card|rupay cc|rupay|credit line|credit line on upi)[ \t\n\x0B\f\r]+(?:a/c[ \t\n\x0B\f\r]+)?(?:ending[ \t\n\x0B\f\r]+)?(?:[xX*•●\-]*)([0-9]{3,6})\b',
  caseSensitive: false,
);
final _bulletMaskRe = RegExp(
  r'[•●]{2,}[ \t\n\x0B\f\r]*([0-9]{3,6})\b',
  caseSensitive: false,
);
final _bankNameRe = RegExp(
  r'\b(SBI|HDFC|ICICI|Axis|Kotak|PNB|BOB|IDFC|IndusInd|Yes Bank|Canara|Union Bank|Indian Bank|State Bank of India|Bank of Baroda|Paytm Payments Bank|Airtel Payments Bank|Jio Payments Bank|Federal Bank|South Indian Bank|Bank of India|IDBI|RBL|UCO|Indian Overseas|Karnataka Bank|Karur Vysya|AU Small Finance|Citi|HSBC|Standard Chartered|DBS)\b',
  caseSensitive: false,
);
final _balancePrefixRe = RegExp(
  r'\b(?:bal|balance|avl[ \t\n\x0B\f\r]*(?:bal|balance|lmt|limit)|available[ \t\n\x0B\f\r]*(?:bal|balance|limit)|avail[ \t\n\x0B\f\r]*lmt|clr[ \t\n\x0B\f\r]*bal|net[ \t\n\x0B\f\r]*bal|limit|credit[ \t\n\x0B\f\r]*limit)[ \t\n\x0B\f\r:=-]*$',
  caseSensitive: false,
);
final _accountPrefixRe = RegExp(
  r'(?:a/c|acct|account|card)(?:[ \t\n\x0B\f\r]*no\.?|[ \t\n\x0B\f\r]*number)?(?:[ \t\n\x0B\f\r]*ending[ \t\n\x0B\f\r]*(?:in|with)?)?[ \t\n\x0B\f\r]*(?:x|X|\*)*[ \t\n\x0B\f\r]*$',
  caseSensitive: false,
);
final _balRe = RegExp(
  r'(?:bal|balance|avl[ \t\n\x0B\f\r]*(?:bal|balance|lmt|limit)|available[ \t\n\x0B\f\r]*(?:bal|balance|limit)|curr[ \t\n\x0B\f\r]*bal|ledger[ \t\n\x0B\f\r]*bal|closing[ \t\n\x0B\f\r]*bal|eff[ \t\n\x0B\f\r]*avl[ \t\n\x0B\f\r]*bal|clr[ \t\n\x0B\f\r]*bal|avail[ \t\n\x0B\f\r]*lmt|avl[ \t\n\x0B\f\r]*limit|outstanding|total[ \t\n\x0B\f\r]*bal|lite[ \t\n\x0B\f\r]*bal|remaining[ \t\n\x0B\f\r]+(?:upi[ \t\n\x0B\f\r]+lite[ \t\n\x0B\f\r]+)?bal(?:ance)?|avl[ \t\n\x0B\f\r]*credit[ \t\n\x0B\f\r]*line)[^0-9]*?(?:₹|Rs\.?|INR)?[ \t\n\x0B\f\r]*([0-9,]+(?:\.[0-9]{1,2})?)',
  caseSensitive: false,
);
final _upiCircleRe = RegExp(
  r'(?:by delegated user|payment made by)[ \t\n\x0B\f\r]+([A-Za-z0-9_][A-Za-z0-9 ]{1,40}?)[ \t\n\x0B\f\r]+(?:at|to)[ \t\n\x0B\f\r]+([A-Za-z0-9_][A-Za-z0-9 &.\-_@]{1,60}?)(?=[ \t\n\x0B\f\r]*(?:\.|,)|[ \t\n\x0B\f\r]+(?:on|via|Ref|UTR|Circle|at|Avail|Avl)|$)',
  caseSensitive: false,
);
final _cardUpiMerchantRe = RegExp(
  r'(?:on|with)[ \t\n\x0B\f\r]+(?:credit card|rupay cc|rupay card|rupay|card|credit line)[^.\n]*?(?:via upi|using upi)[ \t\n\x0B\f\r]+(?:to|at)[ \t\n\x0B\f\r]+([+A-Za-z0-9_][A-Za-z0-9 &.\-_@]{1,60}?)(?=,|\.|$|:|[ \t\n\x0B\f\r]+(?:of|upi|ref|utr|trans|txn|bal|avail|total|on|at))',
  caseSensitive: false,
);
final _foreignCurrencyRe = RegExp(
  r'\(([A-Z]{3}[ \t\n\x0B\f\r]*[0-9,]+(?:\.[0-9]{1,2})?)\)|\b(SGD|USD|EUR|GBP|AED|NPR|THB|AUD|CAD|JPY)[ \t\n\x0B\f\r]*([0-9,]+(?:\.[0-9]{1,2})?)\b',
  caseSensitive: false,
);
final _trailingKeywordRe = RegExp(
  r'[ \t\n\x0B\f\r]+(?:subscription|via|using|on|through|in|UPI|Ref|UTR|Bank|A/c|Account|Pv|Pvt|Ltd|Limited|is|was|successful|successfully)$',
  caseSensitive: false,
);
final _trailingPunctRe = RegExp(
  r'[ \t\n\x0B\f\r.,:;/\-]+$',
  caseSensitive: false,
);
final _genericNameRe = RegExp(
  r'^(?:your|your a/c|your account|account|bank|upi|self|vpa|cashback|(?:[0-9]{1,7}|[0-9]{11,})|rs\.?.*|inr.*)$',
  caseSensitive: false,
);
final _creditToYouRe = RegExp(
  r'(?:sent|paid|transferred|given|credited).{0,20}to you',
  caseSensitive: false,
);
final _creditedToAcctRe = RegExp(
  r'(?:credited|deposited|added)[ \t\n\x0B\f\r]+(?:to|in|into)[ \t\n\x0B\f\r]+(?:your[ \t\n\x0B\f\r]+)?(?:a\/c|acct|account|wallet|balance)',
  caseSensitive: false,
);
final _paymentReceivedFromRe = RegExp(
  r'(?:payment|amount|money|\b)[ \t\n\x0B\f\r]*received[ \t\n\x0B\f\r]+(?:(?:(?:rs\.?|inr|₹)[ \t\n\x0B\f\r]*[0-9,.]+|[0-9,.]+)[ \t\n\x0B\f\r]+)?from\b',
  caseSensitive: false,
);
final _receivedByRe = RegExp(
  r'received[ \t\n\x0B\f\r]+(?:by|for|towards|at)\b',
  caseSensitive: false,
);
final _refundMerchantRe = RegExp(
  r'refund[ \t\n\x0B\f\r]+(?:of[ \t\n\x0B\f\r]+(?:(?:₹|rs\.?|inr)[ \t\n\x0B\f\r]*[0-9,.]+[ \t\n\x0B\f\r]+)?)?from[ \t\n\x0B\f\r]+([A-Za-z0-9_][A-Za-z0-9 &.\-_@]{1,60}?)(?=,|\.|$|:|[ \t\n\x0B\f\r]+(?:upi|ref|utr|trans|txn|bal|avail|avl|processed|completed|successful|credited|paid|is|was))',
  caseSensitive: false,
);
final _incomeSenderRe = RegExp(
  r'^([A-Za-z0-9][A-Za-z0-9 &.\-@]{1,60}?)[ \t\n\x0B\f\r]+(?:sent|paid|transferred|given|credited)',
  caseSensitive: false,
);

String? _group1(RegExp re, String text) {
  return re.firstMatch(text)?.group(1);
}

String _capitalizeFirst(String lower) {
  if (lower.isEmpty) return '';
  return lower[0].toUpperCase() + lower.substring(1);
}

String? _normalizeMobile(String s) {
  String stripped;
  if (s.length == 13 && s.startsWith('+91')) {
    stripped = s.substring(3);
  } else if (s.length == 12 && s.startsWith('91')) {
    stripped = s.substring(2);
  } else if (s.startsWith('+91') || s.startsWith('91')) {
    return null;
  } else {
    stripped = s;
  }

  if (stripped.length == 10 &&
      RegExp(r'^[6-9][0-9]{9}$').hasMatch(stripped)) {
    return stripped;
  }
  return null;
}

String _cleanMerchant(String raw) {
  var name = raw.trim();

  if (name.contains('@')) {
    final vpaUser = name.split('@').first.trim();
    final lowerUser = vpaUser.toLowerCase();
    if (lowerUser.startsWith('paytmqr')) {
      name = 'Paytm Merchant';
    } else if (lowerUser.startsWith('bharatpe')) {
      name = 'BharatPe Merchant';
    } else if (lowerUser.startsWith('gpay') || lowerUser.startsWith('googlepay')) {
      name = 'Google Pay Merchant';
    } else if (lowerUser.startsWith('phonepe')) {
      name = 'PhonePe Merchant';
    } else {
      final mobile = _normalizeMobile(vpaUser);
      if (mobile != null) {
        name = mobile;
      } else {
        final rawHandle = vpaUser.split(RegExp(r'[._\-]')).first;
        final cleaned = rawHandle.replaceAll(RegExp(r'[0-9]+$'), '');
        if (cleaned.length >= 3) {
          name = _capitalizeFirst(cleaned.toLowerCase());
        } else {
          name = vpaUser;
        }
      }
    }
  } else {
    final mobile = _normalizeMobile(name);
    if (mobile != null) {
      name = mobile;
    }
  }

  if (_trailingKeywordRe.hasMatch(name)) {
    name = name.replaceAll(_trailingKeywordRe, '');
  }
  if (_trailingPunctRe.hasMatch(name)) {
    name = name.replaceAll(_trailingPunctRe, '').trim();
  } else {
    name = name.trim();
  }

  if (_genericNameRe.hasMatch(name)) {
    return 'Unknown';
  }
  if (name.isNotEmpty && name == name.toLowerCase()) {
    name = _capitalizeFirst(name);
  }
  return name.isEmpty ? 'Unknown' : name;
}

/// Parses [text] into a payment, or null if it isn't a payment notification.
ParsedPayment? parseUpiNotification(String text) {
  if (utf8.encode(text).length > maxInputBytes) {
    return null;
  }
  final clean = text.trim();
  if (clean.isEmpty) {
    return null;
  }

  // 0. Explicit rejection of non-transaction messages.
  if (isNonTransaction(clean)) {
    return null;
  }

  // 1. Amount extraction.
  var usedContextualAmount = false;
  String? raw;
  for (final m in _amountRe.allMatches(clean)) {
    if (!_balancePrefixRe.hasMatch(clean.substring(0, m.start))) {
      raw = m.group(1);
      break;
    }
  }
  raw ??= _group1(_amountRe, clean);

  if (raw == null || raw.isEmpty) {
    for (final m in _amountTrailingRe.allMatches(clean)) {
      if (!_balancePrefixRe.hasMatch(clean.substring(0, m.start))) {
        raw = m.group(1);
        break;
      }
    }
    raw ??= _group1(_amountTrailingRe, clean);
  }

  if (raw == null || raw.isEmpty) {
    raw = _group1(_contextualAmountRe, clean);
    if (raw != null && raw.isNotEmpty) {
      usedContextualAmount = true;
    }
  }

  if (raw == null || raw.isEmpty) {
    return null;
  }
  final amountPaise = parseAmountPaise(raw.replaceAll(',', ''));
  if (amountPaise == null || amountPaise == 0) {
    return null;
  }

  // 2. Transaction direction (income vs spend).
  final lower = clean.toLowerCase();
  final hasReceive = _receiveRe.hasMatch(clean);
  final hasSpend = _spendRe.hasMatch(clean);

  if (!hasReceive && !hasSpend) {
    return null;
  }

  final isIncome = hasReceive &&
      (!hasSpend ||
          lower.contains('paid you') ||
          lower.contains('sent you') ||
          lower.contains('cashback credited') ||
          lower.contains('cashback received') ||
          lower.contains('cashback added') ||
          _creditToYouRe.hasMatch(clean) ||
          _creditedToAcctRe.hasMatch(clean) ||
          lower.contains('credited with') ||
          lower.contains('refund') ||
          _paymentReceivedFromRe.hasMatch(clean) ||
          (lower.contains('received') &&
              !_receivedByRe.hasMatch(clean) &&
              !lower.contains('debited') &&
              !lower.contains('spent') &&
              !lower.contains('paid to')));

  // 3. Merchant extraction.
  String? merchant;
  String? upiRef;

  String? spenderNote;
  if (lower.contains('upi circle')) {
    final caps = _upiCircleRe.firstMatch(clean);
    if (caps != null) {
      final spender = caps.group(1);
      if (spender != null) {
        spenderNote = 'UPI Circle: ${spender.trim()}';
      }
      final m = caps.group(2);
      if (m != null) {
        final cand = _cleanMerchant(m);
        if (cand != 'Unknown') {
          merchant = cand;
        }
      }
    }
  }

  // Bank narration first: "UPI/DR/123456789012/SWIGGY".
  final bankCaps = _bankNarrationRe.firstMatch(clean);
  if (bankCaps != null) {
    upiRef = bankCaps.group(1);
    final bm = bankCaps.group(2);
    if (bm != null && bm.isNotEmpty) {
      merchant = _cleanMerchant(bm);
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_gpayMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_infoMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_mandateMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if ((merchant == null || merchant == 'Unknown') && isIncome) {
    final g = _group1(_refundMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if (isIncome) {
    if (merchant == null || merchant == 'Unknown') {
      final g = _group1(_fallbackMerchantRe, clean);
      if (g != null) {
        final cand = _cleanMerchant(g);
        if (cand != 'Unknown') merchant = cand;
      }
    }
    if (merchant == null || merchant == 'Unknown') {
      final sender = _group1(_incomeSenderRe, clean);
      if (sender != null) {
        final cand = _cleanMerchant(sender);
        if (cand.toLowerCase() != 'you' && cand.toLowerCase() != 'i') {
          merchant = cand;
        }
      }
    }
    if (merchant == null || merchant == 'Unknown') {
      final sender = _group1(_incomeCreditedByRe, clean);
      if (sender != null) {
        final cand = _cleanMerchant(sender);
        if (cand.toLowerCase() != 'you' && cand.toLowerCase() != 'i') {
          merchant = cand;
        }
      }
    }
    if (merchant == null || merchant == 'Unknown') {
      final sender = _group1(_incomeMidSenderRe, clean);
      if (sender != null) {
        final cand = _cleanMerchant(sender);
        if (cand.toLowerCase() != 'you' && cand.toLowerCase() != 'i') {
          merchant = cand;
        }
      }
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_cardUpiMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_recipientMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_directPayeeRe, clean);
    if (g != null && RegExp(r'^[A-Z]').hasMatch(g)) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_walletMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') merchant = cand;
    }
  }

  var usedFallbackMerchant = false;
  if (merchant == null || merchant == 'Unknown') {
    final g = _group1(_fallbackMerchantRe, clean);
    if (g != null) {
      final cand = _cleanMerchant(g);
      if (cand != 'Unknown') {
        merchant = cand;
        usedFallbackMerchant = true;
      }
    }
  }

  if ((merchant == null || merchant == 'Unknown') && isIncome) {
    if (merchant == null || merchant == 'Unknown') {
      final sender = _group1(_incomeSenderRe, clean);
      if (sender != null) {
        final cand = _cleanMerchant(sender);
        if (cand.toLowerCase() != 'you' && cand.toLowerCase() != 'i') {
          merchant = cand;
        }
      }
    }
    if (merchant == null || merchant == 'Unknown') {
      final sender = _group1(_incomeCreditedByRe, clean);
      if (sender != null) {
        final cand = _cleanMerchant(sender);
        if (cand.toLowerCase() != 'you' && cand.toLowerCase() != 'i') {
          merchant = cand;
        }
      }
    }
    if (merchant == null || merchant == 'Unknown') {
      final sender = _group1(_incomeMidSenderRe, clean);
      if (sender != null) {
        final cand = _cleanMerchant(sender);
        if (cand.toLowerCase() != 'you' && cand.toLowerCase() != 'i') {
          merchant = cand;
        }
      }
    }
  }

  var finalMerchant = merchant ?? 'Unknown';
  if (!isIncome &&
      _atmWithdrawalRe.hasMatch(clean) &&
      (finalMerchant == 'Unknown' ||
          finalMerchant.toLowerCase().contains('atm'))) {
    finalMerchant = 'ATM Cash Withdrawal';
  }

  // 4. UPI Ref / UTR extraction.
  upiRef ??= _group1(_upiRefRe, clean);
  if (upiRef == null && (hasSpend || hasReceive)) {
    for (final m in _upiRefBareRe.allMatches(clean)) {
      final prefix = clean.substring(0, m.start);
      if (_accountPrefixRe.hasMatch(prefix)) {
        continue;
      }
      final windowStart = (m.start - 30).clamp(0, clean.length);
      final windowEnd = (m.end + 30).clamp(0, clean.length);
      final window = clean.substring(windowStart, windowEnd).toLowerCase();
      if (!window.contains('ref') &&
          !window.contains('utr') &&
          !window.contains('upi') &&
          !window.contains('txn')) {
        continue;
      }
      upiRef = m.group(0);
      break;
    }
  }

  // 5. Balance extraction.
  final rawBal = _group1(_balRe, clean);
  final balancePaise = (rawBal != null && rawBal.isNotEmpty)
      ? parseAmountPaise(rawBal.replaceAll(',', ''))
      : null;

  // 6. Account mask and bank name.
  final accountMask = _group1(_accountMaskRe, clean) ??
      _group1(_cardMaskRe, clean) ??
      _group1(_bulletMaskRe, clean);
  final bankName = _group1(_bankNameRe, clean);

  // 7. Forex note & payment method classification.
  String? forexNote;
  final forexCaps = _foreignCurrencyRe.firstMatch(clean);
  if (forexCaps != null) {
    final g1 = forexCaps.group(1);
    if (g1 != null) {
      forexNote = g1;
    } else {
      final code = forexCaps.group(2);
      final amt = forexCaps.group(3);
      if (code != null && amt != null) {
        forexNote = '$code $amt';
      }
    }
  }

  String? paymentMethod;
  String? note;

  if (spenderNote != null) {
    note = spenderNote;
    paymentMethod = 'UPI_CIRCLE';
  } else if (forexNote != null) {
    note = forexNote;
    paymentMethod = 'INTERNATIONAL_UPI';
  } else if (lower.contains('credit line')) {
    paymentMethod = 'CREDIT_LINE';
  } else if (lower.contains('upi circle')) {
    paymentMethod = 'UPI_CIRCLE';
  } else if (lower.contains('upi lite') || lower.contains('upi lite x')) {
    paymentMethod = 'UPI_LITE';
  } else if ((lower.contains('rupay') ||
          lower.contains('credit card') ||
          lower.contains(' cc ') ||
          lower.contains(' cc.') ||
          lower.endsWith(' cc')) &&
      lower.contains('upi')) {
    paymentMethod = 'RUPAY_CC';
  } else if (lower.contains('credit card') ||
      lower.contains('debit card') ||
      lower.contains('rupay')) {
    paymentMethod = 'CARD';
  } else if (lower.contains('upi')) {
    paymentMethod = 'UPI';
  }

  return ParsedPayment(
    amountPaise: amountPaise,
    merchant: finalMerchant,
    isIncome: isIncome,
    upiRef: upiRef,
    balancePaise: balancePaise,
    accountMask: accountMask,
    bankName: bankName,
    needsReview: usedContextualAmount || usedFallbackMerchant,
    paymentMethod: paymentMethod,
    note: note,
  );
}

/// Encodes a raw capture line for the inbox JSONL file.
String encodeInboxLine(String package, String text, String seenAt) {
  return jsonEncode({
    'package': package,
    'text': text,
    'seenAt': seenAt,
  });
}
