import 'constants.dart';
import 'models.dart';
import 'patterns.dart';

/// Base class for bank-specific message parsers.
/// Each bank should extend this class and implement its specific parsing logic.
abstract class BankParser {
  static final RegExp _creditLimitClause = RegExp(
    r'\b(?:Avl|Avail|Available)\.?\s+(?:Credit\s+)?(?:Limit|Lmt)\b\s*(?:is)?\s*:?\s*(?:INR|Rs\.?|₹)?\s*[0-9,]*\.?\d+',
    caseSensitive: false,
  );

  static final RegExp _completedMoneyVerb = RegExp(
    r'\b(debited|deducted|credited|deposited|withdrawn|spent|received|transferred|'
    r'sent|charged|used|refunded|reversed|paid|purchased)\b',
  );

  static final RegExp _nseWord = RegExp(r'\bnse\b');
  static final RegExp _autoPayRail = RegExp(r'(?:\b|info)(?:n?ach|ecs)\b');
  static final RegExp _loanPayee = RegExp(
    r'housin|home\s*loan|\bloans?\b|\bemi\b|financ',
  );
  static final RegExp _loanRepayment = RegExp(r'\bloans?\b|\bemi\b');
  static final RegExp _oneTimePassword = RegExp(r'one[-\s]?time password');
  static final RegExp _otpWord = RegExp(r'(?<![a-z])otps?(?![a-z])');
  static final RegExp _asbaWord = RegExp(r'\basba\b');
  static final RegExp _emiDebitVerb = RegExp(
    r'\b(debited|deducted|spent|charged|withdrawn)\b',
  );
  static final RegExp _convertSpentOffer = RegExp(
    r'\bconvert\s+(?:rs\.?|inr|₹)\s*[\d,]+(?:\.\d+)?\s+spent\b',
  );
  static final RegExp _creditedToBeneficiary = RegExp(
    r'\bcredited\s+to\s+(?:the\s+)?beneficiary\b',
  );
  static final RegExp _currencyBeforeAmount = RegExp(
    r'([A-Z]{3})\s*[0-9,]+(?:\.\d{2})?',
    caseSensitive: false,
  );
  static final RegExp _maskedCard = RegExp(r'(?:xx|XX|\*{2,})?\d{4}');

  static const String _limitCurrency = r'(?:Rs\.?|INR|₹)';
  static final List<RegExp> _availableLimitPatterns = [
    RegExp(
      r'Available\s+limit\s+' + _limitCurrency + r'\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    RegExp(
      r'Available\s+limit:?\s*' + _limitCurrency + r'\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    RegExp(
      r'Avl\s+Lmt:?\s*' + _limitCurrency + r'\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    RegExp(
      r'Avail\s+Limit:?\s*' + _limitCurrency + r'\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    RegExp(
      r'Available\s+Credit\s+Limit:?\s*' +
          _limitCurrency +
          r'\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:^|\s)Limit:?\s*' + _limitCurrency + r'\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
  ];

  static const Set<String> _merchantStopWords = {
    'USING',
    'VIA',
    'THROUGH',
    'BY',
    'WITH',
    'FOR',
    'TO',
    'FROM',
    'AT',
    'THE',
    'BLOCK',
  };

  /// Returns the name of the bank this parser handles.
  String getBankName();

  /// Checks if this parser can handle messages from the given sender.
  bool canHandle(String sender);

  /// Returns the currency used by this bank.
  /// Defaults to INR for Indian banks. International banks should override this.
  String getCurrency() => 'INR';

  /// The currencies this bank's accounts are held in: one per market it serves.
  Set<String> getAccountCurrencies() => {getCurrency()};

  /// Parses an SMS message and extracts transaction information.
  /// Returns null if the message cannot be parsed.
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    if (!isTransactionMessage(smsBody)) {
      return null;
    }

    final amount = extractAmount(smsBody);
    if (amount == null) {
      return null;
    }

    final type = extractTransactionType(smsBody);
    if (type == null) {
      return null;
    }

    final availableLimit =
        type == TransactionType.credit ? extractAvailableLimit(smsBody) : null;

    final rawAccountLast4 = extractAccountLast4(smsBody);
    final safeAccountLast4 =
        rawAccountLast4 != null ? extractLast4Digits(rawAccountLast4) ?? rawAccountLast4 : null;

    return ParsedTransaction(
      amount: amount,
      type: type,
      merchant: extractMerchant(smsBody, sender),
      reference: extractReference(smsBody),
      accountLast4: safeAccountLast4,
      balance: extractBalance(smsBody),
      creditLimit: availableLimit,
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: detectIsCard(smsBody),
      currency: transactionCurrency(smsBody),
      isMobileWallet: isMobileWallet(),
      accountCurrency: accountCurrency(smsBody),
    );
  }

  /// Currency of this message's amount. Defaults to the bank's home currency.
  String transactionCurrency(String message) => getCurrency();

  /// Currency the account's balance/limit is kept in, when it differs from
  /// [transactionCurrency]. Null by default ("same as the transaction").
  String? accountCurrency(String message) => null;

  /// Whether this parser represents a mobile-money wallet whose SMS carries a
  /// running balance but no per-account number.
  bool isMobileWallet() => false;

  /// Checks if the message is a transaction message (not OTP, promotional, etc.)
  bool isTransactionMessage(String message) {
    if (isNonTransactionMessage(message)) return false;

    const transactionKeywords = [
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'spent',
      'received',
      'transferred',
      'paid',
    ];

    final lower = message.toLowerCase();
    return transactionKeywords.any((kw) => lower.contains(kw));
  }

  /// Messages that carry an amount but are never a transaction: OTPs, promos,
  /// payment requests and due/reminder notices.
  bool isNonTransactionMessage(String message) {
    final lowerMessage = message.toLowerCase();

    // Skip OTP messages
    if (_otpWord.hasMatch(lowerMessage) ||
        lowerMessage.contains(_oneTimePassword) ||
        lowerMessage.contains('verification code')) {
      return true;
    }

    // Skip promotional messages
    if (lowerMessage.contains('offer') ||
        lowerMessage.contains('discount') ||
        lowerMessage.contains('cashback offer') ||
        lowerMessage.contains('win ')) {
      return true;
    }

    // Skip payment request messages
    if (lowerMessage.contains('has requested') ||
        lowerMessage.contains('payment request') ||
        lowerMessage.contains('collect request') ||
        lowerMessage.contains('requesting payment') ||
        lowerMessage.contains('requests rs') ||
        lowerMessage.contains('ignore if already paid')) {
      return true;
    }

    // Skip merchant payment acknowledgments
    if (lowerMessage.contains('have received payment')) {
      return true;
    }

    // Skip IPO/ASBA fund blocking
    if (_asbaWord.hasMatch(lowerMessage) ||
        lowerMessage.contains('is blocked in your')) {
      return true;
    }

    // Skip reward/gift voucher DELIVERY notices
    if ((lowerMessage.contains('e-voucher') ||
            lowerMessage.contains('evoucher')) &&
        (lowerMessage.contains('received') ||
            lowerMessage.contains('reward') ||
            lowerMessage.contains('redemption')) &&
        !lowerMessage.contains('spent') &&
        !lowerMessage.contains('debited') &&
        !lowerMessage.contains('charged')) {
      return true;
    }

    // Skip convert-your-bill-to-EMI offers
    if (lowerMessage.contains('convert') &&
        (lowerMessage.contains('smartemi') ||
            lowerMessage.contains('into emi')) &&
        (!_emiDebitVerb.hasMatch(lowerMessage) ||
            _convertSpentOffer.hasMatch(lowerMessage))) {
      return true;
    }

    if (_creditedToBeneficiary.hasMatch(lowerMessage)) {
      return true;
    }

    // Skip future-debit intimations
    if (lowerMessage.contains('will be auto-debited') ||
        lowerMessage.contains('will be auto debited') ||
        lowerMessage.contains('will be debited')) {
      return true;
    }

    // Bill-due reminders
    if (lowerMessage.contains('due on') &&
        !_completedMoneyVerb.hasMatch(lowerMessage)) {
      return true;
    }

    // Skip payment reminder/due messages
    if (lowerMessage.contains('is due') ||
        lowerMessage.contains('min amount due') ||
        lowerMessage.contains('minimum amount due') ||
        lowerMessage.contains('in arrears') ||
        lowerMessage.contains('is overdue') ||
        lowerMessage.contains('ignore if paid') ||
        (lowerMessage.contains('pls pay') && lowerMessage.contains('min of'))) {
      return true;
    }

    return false;
  }

  /// Extracts the transaction currency from the message.
  String? extractCurrency(String message) {
    final match = _currencyBeforeAmount.firstMatch(message);
    if (match != null) {
      return match.group(1)?.toUpperCase();
    }
    return null;
  }

  /// Extracts the transaction amount from the message.
  double? extractAmount(String message) {
    final withoutLimit = message.replaceAll(_creditLimitClause, ' ');
    for (final pattern in CompiledPatterns.amount.allPatterns) {
      final match = pattern.firstMatch(withoutLimit);
      if (match != null) {
        final amountStr = match.group(1)?.replaceAll(',', '');
        if (amountStr != null) {
          final parsed = double.tryParse(amountStr);
          if (parsed != null) return parsed;
        }
      }
    }
    return null;
  }

  /// Extracts the transaction type (INCOME/EXPENSE/INVESTMENT).
  TransactionType? extractTransactionType(String message) {
    final lowerMessage = message.toLowerCase();

    if (isInvestmentTransaction(lowerMessage)) {
      return TransactionType.investment;
    }

    if (lowerMessage.contains('debited') ||
        lowerMessage.contains('withdrawn') ||
        lowerMessage.contains('spent') ||
        lowerMessage.contains('charged') ||
        lowerMessage.contains('paid') ||
        lowerMessage.contains('purchase') ||
        lowerMessage.contains('deducted')) {
      return TransactionType.expense;
    }

    if (lowerMessage.contains('credited') ||
        lowerMessage.contains('deposited') ||
        lowerMessage.contains('received') ||
        lowerMessage.contains('refund') ||
        (lowerMessage.contains('cashback') &&
            !lowerMessage.contains('earn cashback'))) {
      return TransactionType.income;
    }

    return null;
  }

  /// Checks if the message is for an investment transaction.
  bool isInvestmentTransaction(String lowerMessage) {
    if (_loanRepayment.hasMatch(lowerMessage)) return false;

    const investmentKeywords = [
      // Clearing corporations
      'iccl',
      'indian clearing corporation',
      'nsccl',
      'nse clearing',
      'clearing corporation',
      // Investment platforms
      'groww',
      'zerodha',
      'upstox',
      'kite',
      'kuvera',
      'paytm money',
      'etmoney',
      'coin by zerodha',
      'smallcase',
      'angel one',
      'angel broking',
      '5paisa',
      'icici securities',
      'icici direct',
      'hdfc securities',
      'kotak securities',
      'motilal oswal',
      'sharekhan',
      'edelweiss',
      'axis direct',
      'sbi securities',
      // Investment types
      'mutual fund',
      'sip',
      'elss',
      'ipo',
      'folio',
      'demat',
      'stockbroker',
      'digital gold',
      'sovereign gold',
      // Stock exchanges
      'bse',
      'cdsl',
      'nsdl',
    ];

    if (_nseWord.hasMatch(lowerMessage)) return true;
    if (investmentKeywords.any((kw) => lowerMessage.contains(kw))) return true;

    return _autoPayRail.hasMatch(lowerMessage) &&
        !_loanPayee.hasMatch(lowerMessage);
  }

  /// Extracts merchant/payee information.
  String? extractMerchant(String message, String sender) {
    for (final pattern in CompiledPatterns.merchant.allPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final raw = match.group(1)?.trim();
        if (raw != null) {
          final merchant = cleanMerchantName(raw);
          if (isValidMerchantName(merchant)) {
            return merchant;
          }
        }
      }
    }
    return null;
  }

  /// Extracts transaction reference number.
  String? extractReference(String message) {
    for (final pattern in CompiledPatterns.reference.allPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return match.group(1)?.trim();
      }
    }
    return null;
  }

  /// Extracts last 4 digits from a raw captured string.
  /// Filters to digits only, takes last 4. Returns null if fewer than 3 digits.
  String? extractLast4Digits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final last4 =
        digits.length > 4 ? digits.substring(digits.length - 4) : digits;
    return last4.length >= 3 ? last4 : null;
  }

  /// Extracts last 4 digits of account number.
  String? extractAccountLast4(String message) {
    for (final pattern in CompiledPatterns.account.allPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final rawCapture = match.group(1);
        if (rawCapture != null) {
          final last4 = extractLast4Digits(rawCapture);
          final matchedText = match.group(0) ?? '';
          if (last4 != null &&
              _isValidAccountLast4(last4, matchedText, message)) {
            return last4;
          }
        }
      }
    }
    return null;
  }

  bool _isValidAccountLast4(
    String last4,
    String matchedText,
    String fullMessage,
  ) {
    final escapedLast4 = RegExp.escape(last4);

    final datePatterns = [
      RegExp(r'\d{1,2}[/-]\d{1,2}[/-]' + escapedLast4),
      RegExp(escapedLast4 + r'[/-]\d{1,2}[/-]\d{1,2}'),
    ];

    for (final datePattern in datePatterns) {
      if (datePattern.hasMatch(fullMessage)) {
        return false;
      }
    }

    final yearNum = int.tryParse(last4);
    if (yearNum != null && yearNum >= 2000 && yearNum <= 2099) {
      final yearContextPatterns = [
        RegExp(r'\bdated\s+.*?' + escapedLast4, caseSensitive: false),
        RegExp(escapedLast4 + r'(?:\s|$)'),
      ];

      for (final yearPattern in yearContextPatterns) {
        if (yearPattern.hasMatch(fullMessage)) {
          final accountBeforeYear = RegExp(
            r'(?:A/c|Account|Acct).{0,25}' + escapedLast4,
            caseSensitive: false,
          );
          if (!accountBeforeYear.hasMatch(fullMessage)) {
            return false;
          }
        }
      }
    }

    return true;
  }

  /// Extracts balance after transaction.
  double? extractBalance(String message) {
    for (final pattern in CompiledPatterns.balance.allPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final balanceStr = match.group(1)?.replaceAll(',', '');
        if (balanceStr != null) {
          final parsed = double.tryParse(balanceStr);
          if (parsed != null) return parsed;
        }
      }
    }
    return null;
  }

  /// Extracts credit card available limit from the message.
  double? extractAvailableLimit(String message) {
    for (final pattern in _availableLimitPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final limitStr = match.group(1)?.replaceAll(',', '');
        if (limitStr != null) {
          final parsed = double.tryParse(limitStr);
          if (parsed != null) return parsed;
        }
      }
    }
    return null;
  }

  /// Detects if the transaction is from a card (credit/debit) based on message patterns.
  bool detectIsCard(String message) {
    final lowerMessage = message.toLowerCase();

    const accountPatterns = [
      'a/c',
      'account',
      'ac ',
      'acc ',
      'saving account',
      'current account',
      'savings a/c',
      'current a/c',
    ];

    for (final pattern in accountPatterns) {
      if (lowerMessage.contains(pattern)) {
        return false;
      }
    }

    const cardPatterns = [
      'card ending',
      'card xx',
      'debit card',
      'credit card',
      'card no.',
      'card number',
      'card *',
      'card x',
    ];

    for (final pattern in cardPatterns) {
      if (lowerMessage.contains(pattern)) {
        return true;
      }
    }

    if (lowerMessage.contains('ending') && _maskedCard.hasMatch(message)) {
      return true;
    }

    return false;
  }

  /// Cleans merchant name by removing common suffixes and noise.
  String cleanMerchantName(String merchant) {
    return merchant
        .replaceAll(CompiledPatterns.cleaning.trailingParentheses, '')
        .replaceAll(CompiledPatterns.cleaning.refNumberSuffix, '')
        .replaceAll(CompiledPatterns.cleaning.dateSuffix, '')
        .replaceAll(CompiledPatterns.cleaning.upiSuffix, '')
        .replaceAll(CompiledPatterns.cleaning.timeSuffix, '')
        .replaceAll(CompiledPatterns.cleaning.trailingDash, '')
        .replaceAll(CompiledPatterns.cleaning.pvtLtd, '')
        .replaceAll(CompiledPatterns.cleaning.ltd, '')
        .trim();
  }

  /// Validates if the extracted merchant name is valid.
  bool isValidMerchantName(String name) {
    final upper = name.toUpperCase().trim();
    final isBlockInstruction = _merchantStopWords.contains(upper) ||
        upper.startsWith('BLOCK UPI') ||
        upper.startsWith('BLOCK CARD') ||
        upper.startsWith('BLOCK ACT') ||
        upper.startsWith('BLOCK A/C') ||
        upper.startsWith('BLOCK ACCOUNT') ||
        upper.startsWith('TO BLOCK') ||
        upper.startsWith('UPIBLOCK');

    return name.length >= Constants.minMerchantNameLength &&
        RegExp(r'[a-zA-Z]').hasMatch(name) &&
        !isBlockInstruction &&
        !name.contains('@');
  }

  /// Returns true if the message is a balance update notification.
  bool isBalanceUpdateNotification(String message) => false;

  /// Parses a balance update notification, or returns null.
  BaseBalanceUpdateInfo? parseBalanceUpdate(String message) => null;

  /// Parses a mandate subscription notification, or returns null.
  MandateInfo? parseMandateSubscription(String message) => null;

  /// Returns true if the message is an e-mandate notification.
  bool isEMandateNotification(String message) => false;

  /// Returns true if the message is a future debit notification.
  bool isFutureDebitNotification(String message) => false;

  /// Extracts available credit from a message using a labeled pattern.
  ParsedAvailableCredit? labeledCardAvailability(
    String message,
    RegExp labelPattern,
    String currency,
  ) {
    final match = labelPattern.firstMatch(message);
    if (match == null) return null;
    final raw = match.groupCount >= 1 ? match.group(1) : null;
    if (raw == null) return null;
    return groupedCardAvailability(raw, currency);
  }

  /// Parses a grouped/comma-separated amount string into [ParsedAvailableCredit].
  ParsedAvailableCredit? groupedCardAvailability(
    String rawAmount,
    String currency,
  ) {
    final amount = double.tryParse(rawAmount.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) return null;
    return ParsedAvailableCredit(amount: amount, currency: currency);
  }
}

/// Balance update information extracted from a balance notification SMS.
class BaseBalanceUpdateInfo {
  final String bankName;
  final String accountLast4;
  final double balance;
  final DateTime? asOfDate;

  const BaseBalanceUpdateInfo({
    required this.bankName,
    required this.accountLast4,
    required this.balance,
    this.asOfDate,
  });
}

/// Factory for creating and dispatching bank-specific parsers based on SMS sender.
class BankParserFactory {
  BankParserFactory._();

  static final List<BankParser> _parsers = [];

  /// Registers a [BankParser] instance.
  static void register(BankParser parser) {
    _parsers.add(parser);
  }

  /// Registers multiple [BankParser] instances.
  static void registerAll(Iterable<BankParser> parsers) {
    _parsers.addAll(parsers);
  }

  /// Returns the appropriate bank parser for the given sender, or null.
  static BankParser? getParser(String sender) {
    for (final parser in _parsers) {
      if (parser.canHandle(sender)) return parser;
    }
    return null;
  }

  /// Returns every parser whose [BankParser.canHandle] matches the sender.
  static List<BankParser> getParsers(String sender) {
    return _parsers.where((p) => p.canHandle(sender)).toList();
  }

  /// Content-aware dispatch: tries every canHandle-matching parser and returns
  /// the first non-null [BankParser.parse] result.
  static ParsedTransaction? parse(
    String smsBody,
    String sender,
    int timestamp,
  ) {
    for (final parser in getParsers(sender)) {
      final result = parser.parse(smsBody, sender, timestamp);
      if (result != null) return result;
    }
    return null;
  }

  /// Returns the bank parser for the given bank name, or null.
  static BankParser? getParserByName(String bankName) {
    for (final parser in _parsers) {
      if (parser.getBankName() == bankName) return parser;
    }
    return null;
  }

  /// Returns all registered bank parsers.
  static List<BankParser> getAllParsers() => List.unmodifiable(_parsers);
}
