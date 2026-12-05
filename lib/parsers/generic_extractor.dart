import 'dart:math' as math;

import 'bank_parser.dart';
import 'models.dart';

class _Printed {
  final double amount;
  final String currency;
  final String? figure;

  const _Printed({
    required this.amount,
    required this.currency,
    required this.figure,
  });
}

class _BaseBankParser extends BankParser {
  @override
  String getBankName() => '';

  @override
  bool canHandle(String sender) => false;
}

class TransactionSuggestion {
  final ParsedTransaction transaction;
  final int confidence;

  const TransactionSuggestion({
    required this.transaction,
    required this.confidence,
  });
}

/// Reads a likely transaction out of an SMS that no bank parser claims, so
/// the app can SUGGEST it. Not a bank parser: never registered in
/// [BankParserFactory], and nothing it returns is saved until the user confirms it.
///
/// Confidence (0–100): a currency-tagged amount plus a debit/credit verb is the
/// base, [_base]; an account/card last-4 adds 20, a merchant 20, a balance or
/// available limit 10. Without both an amount and a direction there is no result.
class GenericTransactionExtractor {
  GenericTransactionExtractor._();

  /// The confidence worth showing as a suggestion: the base plus one corroborating field.
  static const int suggestAt = 60;
  static const int _base = 50;

  static const String _bal = 'balance';
  static const String _limit = 'limit';

  static final _BaseBankParser _baseParser = _BaseBankParser();

  static const Map<String, String> _symbols = {
    '₹': 'INR',
    r'$': 'USD',
    '€': 'EUR',
    '£': 'GBP',
  };

  static const String _number = r'(\d[\d,]{0,15}(?:\.\d{1,2})?)(?!\.?\d)';

  static final RegExp _money = RegExp(
    r'(?:\b([Rr][Ss]|[A-Z]{3})\.?|([₹$€£]))\s*' +
        _number +
        r'|(?<![\w.,])' +
        _number +
        r'\s*([A-Z]{3})\b',
  );

  static final RegExp _balanceBefore = RegExp(
    r'\b(?:bal|balance)\b[^\d]*$',
    caseSensitive: false,
  );
  static final RegExp _limitBefore = RegExp(
    r'\b(?:limit|lmt)\b[^\d]*$',
    caseSensitive: false,
  );

  static final RegExp _direction = RegExp(
    r'\b(?:(debited|spent|purchased?|paid|withdrawn|charged|deducted|sent|used|transferred to)|'
    r'(credited|received|deposited|refunded|refund|reversed))\b',
    caseSensitive: false,
  );

  static final RegExp _maskedLast4 = RegExp(r'(?:[Xx*•]{2,}|\.{2,})(\d{4})\b');

  static final RegExp _merchant = RegExp(
    r"\b(?:at|to|from|towards)\s+([A-Za-z0-9&'][^,;:\n]*?)"
    r'(?=\s+(?:on|at|via|using|with|ref|for|dated|avl|avail|available|bal|balance|txn|from|to)\b|\.(?:\s|$)|[,;:\n]|$)',
    caseSensitive: false,
  );

  static final RegExp _notMerchant = RegExp(
    r'^(?:your|you|a/c|ac|acct|account|card|the)\b|\d{3,}',
    caseSensitive: false,
  );

  static final RegExp _refund = RegExp(
    r'\b(?:has been|have been|was|were|is|got)\s+(?:reversed|refunded)\b|\bcredited back\b|\brefunded to\b',
    caseSensitive: false,
  );

  static final RegExp _failed = RegExp(
    r'\b(declined|failed|unsuccessful|rejected|could not be processed|was not processed)\b',
    caseSensitive: false,
  );

  static final RegExp _undone = RegExp(
    r'\b(reversed|reversal|refund|refunded|cancelled|canceled|voided)\b',
    caseSensitive: false,
  );

  static final RegExp _personalNumber = RegExp(r'^\+?\d{10,}$');

  static TransactionSuggestion? extract(
    String sender,
    String body, {
    int timestamp = 0,
  }) {
    if (isNeverTransaction(sender, body)) return null;

    final money = _money
        .allMatches(body)
        .map((m) => _printed(m, body))
        .whereType<_Printed>()
        .toList();

    _Printed? main;
    for (final item in money) {
      if (item.figure == null) {
        main = item;
        break;
      }
    }
    if (main == null) return null;

    final type = _refund.hasMatch(body)
        ? TransactionType.income
        : directionOf(body);
    if (type == null) return null;

    double? figure(String kind) {
      for (final item in money) {
        if (item.figure == kind && item.currency == main!.currency) {
          return item.amount;
        }
      }
      return null;
    }

    final balance = figure(_bal);
    final limit = figure(_limit);
    final last4 = _baseParser.extractAccountLast4(body) ??
        _maskedLast4.firstMatch(body)?.group(1);
    final merchantName = _extractMerchant(body);

    final confidence = _base +
        (last4 != null ? 20 : 0) +
        (merchantName != null ? 20 : 0) +
        ((balance != null || limit != null) ? 10 : 0);

    return TransactionSuggestion(
      transaction: ParsedTransaction(
        amount: main.amount,
        type: type,
        merchant: merchantName,
        reference: null,
        accountLast4: last4,
        balance: balance,
        creditLimit: limit,
        smsBody: body,
        sender: sender,
        timestamp: timestamp,
        bankName: sender,
        currency: main.currency,
      ),
      confidence: confidence,
    );
  }

  static _Printed? _printed(RegExpMatch m, String body) {
    final tag = m.group(1) ?? m.group(2) ?? m.group(5);
    if (tag == null) return null;

    final number = (m.group(3) ?? m.group(4))?.replaceAll(',', '');
    if (number == null) return null;

    final amount = double.tryParse(number);
    if (amount == null || amount <= 0) return null;

    final currency = _currencyOf(tag);
    if (currency == null) return null;

    final start = math.max(0, m.start - 30);
    final before = body.substring(start, m.start);
    String? figure;
    if (_balanceBefore.hasMatch(before)) {
      figure = _bal;
    } else if (_limitBefore.hasMatch(before)) {
      figure = _limit;
    }

    return _Printed(amount: amount, currency: currency, figure: figure);
  }

  static String? _currencyOf(String tag) {
    final symbolCurrency = _symbols[tag];
    if (symbolCurrency != null) return symbolCurrency;
    if (tag.toLowerCase() == 'rs') return 'INR';
    if (tag == 'XXX') return null;
    if (tag.length == 3 && RegExp(r'^[A-Z]{3}$').hasMatch(tag)) return tag;
    return null;
  }

  /// Money out or in, by the first direction word; null if the message has none.
  static TransactionType? directionOf(String body) {
    final match = _direction.firstMatch(body);
    if (match == null) return null;
    return match.group(1) != null
        ? TransactionType.expense
        : TransactionType.income;
  }

  /// A person's number, an OTP, a promo or a failed attempt: never a transaction.
  static bool isNeverTransaction(String sender, String body) {
    return _personalNumber.hasMatch(sender.replaceAll(' ', '')) ||
        _baseParser.isNonTransactionMessage(body) ||
        _failed.hasMatch(body);
  }

  /// Says the payment didn't go through or was undone.
  static bool saysItFailed(String text) {
    return _failed.hasMatch(text) || _undone.hasMatch(text);
  }

  /// "your a/c", "the card": words that name an account, not who the money went to.
  static bool namesAnAccount(String text) => _notMerchant.hasMatch(text);

  static String? _extractMerchant(String body) {
    for (final match in _merchant.allMatches(body)) {
      final raw = match.group(1)?.trim();
      if (raw == null) continue;
      final cleaned = _baseParser.cleanMerchantName(raw);
      if (!_notMerchant.hasMatch(cleaned) &&
          _baseParser.isValidMerchantName(cleaned)) {
        return cleaned;
      }
    }
    return null;
  }
}
