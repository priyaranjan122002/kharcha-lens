import 'models.dart';
import 'patterns.dart';
import 'bank_parser.dart';

/// Parser for the PhonePe wallet (India).
class PhonePeWalletParser extends BankParser {
  @override
  String getBankName() => 'PhonePe Wallet';

  @override
  bool isMobileWallet() => true;

  @override
  bool canHandle(String sender) {
    final upper = sender.toUpperCase();
    return upper.contains('PHONPE') || upper.contains('PHONEPE');
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (!lower.contains('phonepe wallet')) return false;
    return super.isTransactionMessage(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    final idx = lower.indexOf('phonepe wallet');
    final action = idx != -1 ? lower.substring(0, idx) : lower;
    if (action.contains('paid') || action.contains('debited')) {
      return TransactionType.expense;
    }
    if (action.contains('refund') ||
        action.contains('credited') ||
        action.contains('added') ||
        action.contains('loaded')) {
      return TransactionType.income;
    }
    return null;
  }

  @override
  String? extractMerchant(String message, String sender) {
    final match = RegExp(
      r'via\s+PhonePe\s+wallet\s+(?:for|to|at)\s+(.+?)\.(?:\s|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      final merchant = cleanMerchantName(match.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }
    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) => null;

  @override
  double? extractBalance(String message) {
    final match = RegExp(
      r'Remaining\s+balance:?\s*(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractBalance(message);
  }
}

/// Parser for American Express (AMEX) card SMS messages.
class AMEXBankParser extends BankParser {
  @override
  String getBankName() => 'American Express';

  @override
  bool canHandle(String sender) {
    return sender.toUpperCase().contains('AMEX');
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final parsed = super.parse(smsBody, sender, timestamp);
    if (parsed == null) return null;
    return parsed.copyWith(type: TransactionType.credit);
  }

  @override
  double? extractAmount(String message) {
    final spentMatch = RegExp(
      r'spent\s+INR\s+([0-9,]+(?:\.\d{2})?)\s+on',
      caseSensitive: false,
    ).firstMatch(message);
    if (spentMatch != null) {
      return double.tryParse(spentMatch.group(1)!.replaceAll(',', ''));
    }

    final altSpentMatch = RegExp(
      r'INR\s+([0-9,]+(?:\.\d{2})?)\s+spent',
      caseSensitive: false,
    ).firstMatch(message);
    if (altSpentMatch != null) {
      return double.tryParse(altSpentMatch.group(1)!.replaceAll(',', ''));
    }

    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final match = RegExp(
      r'at\s+([^•\n]+?)\s+on\s+\d{1,2}\s+\w+',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      final merchant = cleanMerchantName(match.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }
    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final cardMatch = RegExp(
      r'AMEX\s+card\s+\*+\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (cardMatch != null) {
      return extractLast4Digits(cardMatch.group(1)!);
    }

    final endingMatch = RegExp(
      r'card\s+ending\s+(\d{4})',
      caseSensitive: false,
    ).firstMatch(message);
    if (endingMatch != null) {
      return endingMatch.group(1);
    }

    return null;
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('offer') ||
        lower.contains('reward') ||
        lower.contains('membership') ||
        lower.contains('statement') ||
        lower.contains('due date')) {
      return false;
    }
    return super.isTransactionMessage(message);
  }
}

/// Parser for Airtel Payments Bank SMS messages.
class AirtelPaymentsBankParser extends BankParser {
  @override
  String getBankName() => 'Airtel Payments Bank';

  @override
  bool canHandle(String sender) {
    return sender.toUpperCase().contains('AIRBNK');
  }

  @override
  double? extractAmount(String message) {
    final patterns = [
      RegExp(r'credited\s+with\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Rs\.?\s*([0-9,]+(?:\.\d{2})?)\s+debited\s+from',
          caseSensitive: false),
      RegExp(r'debited\s+with\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAmount(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('credited with') ||
        lower.contains('is credited') ||
        lower.contains('credit')) {
      return TransactionType.income;
    }
    if (lower.contains('debited from') ||
        lower.contains('debited with') ||
        lower.contains('debit')) {
      return TransactionType.expense;
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();
    if (lower.contains('airtel payments bank')) {
      return 'Airtel Payments Bank Transaction';
    }
    return super.extractMerchant(message, sender) ?? 'Airtel Payments Bank';
  }

  @override
  String? extractReference(String message) {
    final txnMatch = RegExp(
      r'Txn\s+ID[:\s]+([A-Z0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (txnMatch != null) {
      final txnId = txnMatch.group(1)!;
      if (!txnId.toLowerCase().contains('x')) {
        return txnId;
      }
    }

    final altMatch = RegExp(
      r'Transaction\s+ID[:\s]+([A-Z0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (altMatch != null) {
      return altMatch.group(1);
    }

    return super.extractReference(message);
  }

  @override
  double? extractBalance(String message) {
    final balMatch = RegExp(
      r'Bal[:\s]+([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (balMatch != null) {
      return double.tryParse(balMatch.group(1)!.replaceAll(',', ''));
    }

    final altBalMatch = RegExp(
      r'Balance[:\s]+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (altBalMatch != null) {
      return double.tryParse(altBalMatch.group(1)!.replaceAll(',', ''));
    }

    return super.extractBalance(message);
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('otp') ||
        lower.contains('verification') ||
        lower.contains('request') ||
        lower.contains('failed')) {
      return false;
    }

    if (lower.contains('credited with') ||
        lower.contains('debited from') ||
        (lower.contains('airtel payments bank') &&
            (lower.contains('credited') || lower.contains('debited')))) {
      return true;
    }

    return super.isTransactionMessage(message);
  }
}

/// Parser for Yes Bank SMS messages.
class YesBankParser extends BankParser {
  static final RegExp _dltSender = RegExp(r'^[A-Z]{2}-YESBNK(?:-S)?$');

  @override
  String getBankName() => 'Yes Bank';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return _dltSender.hasMatch(normalized) ||
        normalized == 'YESBNK' ||
        normalized == 'YESBANK';
  }

  @override
  double? extractAmount(String message) {
    final match = RegExp(
      r'INR\s+([0-9,]+(?:\.\d{2})?)\s+spent',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final upiMatch = RegExp(
      r'@UPI_([^0-9]+?)(?:\s+\d{2}-\d{2}-\d{4})',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiMatch != null) {
      final cleaned =
          upiMatch.group(1)!.trim().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleaned.isNotEmpty) return cleaned;
    }

    final upiAltMatch = RegExp(
      r'@UPI_([A-Z\s]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiAltMatch != null) {
      final cleaned =
          upiAltMatch.group(1)!.trim().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleaned.isNotEmpty && isValidMerchantName(cleaned)) {
        return cleaned;
      }
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final cardMatch = RegExp(
      r'YES\s+BANK\s+Card\s+([X\d]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (cardMatch != null) {
      return extractLast4Digits(cardMatch.group(1)!);
    }

    final blkccMatch = RegExp(
      r'SMS\s+BLKCC\s+(\d{4})',
      caseSensitive: false,
    ).firstMatch(message);
    if (blkccMatch != null) {
      return blkccMatch.group(1);
    }

    return null;
  }

  @override
  double? extractAvailableLimit(String message) {
    final match = RegExp(
      r'Avl\s+Lmt\s+INR\s+([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractAvailableLimit(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (isInvestmentTransaction(lower)) {
      return TransactionType.investment;
    }

    if (lower.contains('spent') &&
        lower.contains('yes bank card') &&
        lower.contains('avl lmt')) {
      return TransactionType.credit;
    }

    if (lower.contains('debited') ||
        lower.contains('withdrawn') ||
        lower.contains('spent') ||
        lower.contains('charged') ||
        lower.contains('paid')) {
      return TransactionType.expense;
    }

    if (lower.contains('credited') ||
        lower.contains('deposited') ||
        lower.contains('received') ||
        lower.contains('refund')) {
      return TransactionType.income;
    }

    return null;
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('otp') ||
        lower.contains('verification') ||
        lower.contains('one time password')) {
      return false;
    }

    if (lower.contains('offer') ||
        lower.contains('cashback offer') ||
        lower.contains('discount')) {
      return false;
    }

    const keywords = [
      'spent on yes bank card',
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'avl lmt',
    ];
    if (keywords.any(lower.contains)) {
      return true;
    }

    return super.isTransactionMessage(message);
  }

  @override
  bool detectIsCard(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('yes bank card') || lower.contains('sms blkcc')) {
      return true;
    }
    return super.detectIsCard(message);
  }
}

/// Parser for Canara Bank SMS messages.
class CanaraBankParser extends BankParser {
  static final RegExp _compactDebitPattern = RegExp(
    r'\bDr\.?\s*(?:INR|Rs\.?|₹)\s*([\d,]+(?:\.\d{1,2})?)(?!\d)(?!\.\d)',
    caseSensitive: false,
  );
  static final RegExp _compactCreditPattern = RegExp(
    r'\bCr\.?\s*(?:INR|Rs\.?|₹)\s*([\d,]+(?:\.\d{1,2})?)(?!\d)(?!\.\d)',
    caseSensitive: false,
  );

  @override
  String getBankName() => 'Canara Bank';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('CANBNK') || normalized.contains('CANARA');
  }

  @override
  double? extractAmount(String message) {
    final debitCompact = _compactDebitPattern.firstMatch(message);
    if (debitCompact != null) {
      return double.tryParse(debitCompact.group(1)!.replaceAll(',', ''));
    }
    final creditCompact = _compactCreditPattern.firstMatch(message);
    if (creditCompact != null) {
      return double.tryParse(creditCompact.group(1)!.replaceAll(',', ''));
    }

    final upiMatch = RegExp(
      r'Rs\.?\s*([\d,]+(?:\.\d{2})?)\s+paid',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiMatch != null) {
      return double.tryParse(upiMatch.group(1)!.replaceAll(',', ''));
    }

    final debitMatch = RegExp(
      r'INR\s+([\d,]+(?:\.\d{2})?)\s+has\s+been\s+DEBITED',
      caseSensitive: false,
    ).firstMatch(message);
    if (debitMatch != null) {
      return double.tryParse(debitMatch.group(1)!.replaceAll(',', ''));
    }

    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final rtgsMatch = RegExp(
      r'by\s+Sender\s+([^,]+?)(?:,\s*IFSC|,\s*Sender\s+A/c|\s*$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (rtgsMatch != null) {
      final merchant = cleanMerchantName(rtgsMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final counterpartyMatch = RegExp(
      r'\b(?:to|from)\s+([^;]+?)\s*;\s*(?:UPI|IMPS|NEFT|RTGS)',
      caseSensitive: false,
    ).firstMatch(message);
    if (counterpartyMatch != null) {
      final raw = counterpartyMatch.group(1)!.trim();
      final atIdx = raw.indexOf('@');
      final merchant =
          cleanMerchantName(atIdx != -1 ? raw.substring(0, atIdx) : raw);
      if (merchant.isNotEmpty &&
          (isValidMerchantName(merchant) || raw.contains('@'))) {
        return merchant;
      }
    }

    final upiMatch = RegExp(
      r'\sto\s+([^,;]+?)(?:[,;]\s*UPI|\.|-Canara)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiMatch != null) {
      final merchant = cleanMerchantName(upiMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (message.toUpperCase().contains('DEBITED')) {
      return 'Canara Bank Debit';
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final match = RegExp(
      r'(?:account|A/C)\s+([X*\d]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return extractLast4Digits(match.group(1)!);
    }
    return null;
  }

  @override
  double? extractBalance(String message) {
    final match = RegExp(
      r'(?:Total\s+)?Avail\.?bal\s+INR\s+([\d,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractBalance(message);
  }

  @override
  String? extractReference(String message) {
    final upiRef = RegExp(
      r'UPI\s+Ref\s+(\d+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiRef != null) return upiRef.group(1);

    final impsRef = RegExp(
      r'\b(?:IMPS|NEFT|RTGS)\s*:\s*(\w+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (impsRef != null) return impsRef.group(1);

    return super.extractReference(message);
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('failed due to')) return false;
    if (lower.contains('received for canarabank creditcard')) return false;
    if (super.isTransactionMessage(message)) return true;

    return !isNonTransactionMessage(message) &&
        (_compactDebitPattern.hasMatch(message) ||
            _compactCreditPattern.hasMatch(message));
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('redemption') && lower.contains('credited')) {
      return TransactionType.income;
    }
    if (_compactDebitPattern.hasMatch(message)) {
      return TransactionType.expense;
    }
    if (_compactCreditPattern.hasMatch(message)) {
      return TransactionType.income;
    }
    return super.extractTransactionType(message);
  }
}

/// Parser for Union Bank of India SMS messages.
class UnionBankParser extends BankParser {
  static final RegExp _drCr = RegExp(
    r'\b(Dr|Cr)\.?\s+(?:Rs|INR)',
    caseSensitive: false,
  );

  @override
  String getBankName() => 'Union Bank of India';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('UNIONB') || normalized.contains('UBOI');
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    const keywords = [
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'spent',
      'received',
      'transferred',
      'paid',
    ];
    if (keywords.any(lower.contains)) return true;

    if (_drCr.hasMatch(message) && !isNonTransactionMessage(message)) {
      return true;
    }

    return super.isTransactionMessage(message);
  }

  @override
  double? extractAmount(String message) {
    final match1 = RegExp(
      r'Rs[:.]?\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match1 != null) {
      return double.tryParse(match1.group(1)!.replaceAll(',', ''));
    }

    final match2 = RegExp(
      r'INR\s+([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match2 != null) {
      return double.tryParse(match2.group(1)!.replaceAll(',', ''));
    }

    return super.extractAmount(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final drCrMatch = _drCr.firstMatch(message);
    if (drCrMatch != null) {
      if (drCrMatch.group(1)!.toLowerCase() != 'dr') {
        return TransactionType.income;
      }
      return isInvestmentTransaction(message.toLowerCase())
          ? TransactionType.investment
          : TransactionType.expense;
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final mbPayeeMatch = RegExp(
      r'\bby\s+MB\s+\d+\s+([^,]+?)\s*,\s*Bal\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (mbPayeeMatch != null) {
      final merchant = cleanMerchantName(mbPayeeMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }
    if (RegExp(r'\bby\s+MB\b').hasMatch(message)) {
      return 'Mobile Banking Transfer';
    }

    if (message.toLowerCase().contains('mob bk')) {
      return 'Mobile Banking Transfer';
    }

    if (message.toLowerCase().contains('atm')) {
      final atmMatch = RegExp(
        r'at\s+([^.\s]+(?:\s+[^.\s]+)*)(?:\s+on|\s+Avl|$)',
        caseSensitive: false,
      ).firstMatch(message);
      if (atmMatch != null) {
        return cleanMerchantName(atmMatch.group(1)!.trim());
      }
      return 'ATM Withdrawal';
    }

    if (message.toLowerCase().contains('upi')) {
      final upiMatch = RegExp(
        r'UPI[/:]?\s*([^,.\s]+)',
        caseSensitive: false,
      ).firstMatch(message);
      if (upiMatch != null) {
        return cleanMerchantName(upiMatch.group(1)!.trim());
      }
    }

    if (message.toLowerCase().contains('vpa')) {
      final vpaMatch = RegExp(
        r'VPA\s+([^@\s]+)',
        caseSensitive: false,
      ).firstMatch(message);
      if (vpaMatch != null) {
        return _parseUPIMerchant(vpaMatch.group(1)!.trim());
      }
    }

    final toMatch = RegExp(
      r'to\s+([^.\n]+?)(?:\s+on|\s+Avl|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (toMatch != null) {
      final merchant = toMatch.group(1)!.trim();
      if (!merchant.toLowerCase().contains('avl')) {
        return cleanMerchantName(merchant);
      }
    }

    final fromMatch = RegExp(
      r'from\s+([^.\n]+?)(?:\s+on|\s+Avl|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (fromMatch != null) {
      final merchant = fromMatch.group(1)!.trim();
      if (!merchant.toLowerCase().contains('avl')) {
        return cleanMerchantName(merchant);
      }
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractReference(String message) {
    final refPatterns = [
      RegExp(r'\bby\s+MB\s+(\d+)', caseSensitive: false),
      RegExp(r'ref\s+no\s+([\w]+)', caseSensitive: false),
      RegExp(r'ref[:#]?\s*([\w]+)', caseSensitive: false),
      RegExp(r'reference[:#]?\s*([\w]+)', caseSensitive: false),
      RegExp(r'txn[:#]?\s*([\w]+)', caseSensitive: false),
    ];
    for (final pattern in refPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1)!.trim();
    }
    return super.extractReference(message);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final accountPatterns = [
      RegExp(r'A/[Cc]\s*[*X](\d{4})', caseSensitive: false),
      RegExp(r'Account\s*[*X](\d{4})', caseSensitive: false),
      RegExp(r'Acc\s*[*X](\d{4})', caseSensitive: false),
      RegExp(r'A/[Cc]\s+(\d{4})', caseSensitive: false),
    ];
    for (final pattern in accountPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1);
    }
    return null;
  }

  @override
  double? extractBalance(String message) {
    final balancePatterns = [
      RegExp(r'Avl\s+Bal\s+Rs[:.]?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Available\s+Balance[:.]?\s*Rs[:.]?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Balance[:.]?\s*Rs[:.]?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Bal[:.]?\s*Rs[:.]?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];
    for (final pattern in balancePatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractBalance(message);
  }

  String _parseUPIMerchant(String vpa) {
    final clean = vpa.toLowerCase();
    if (clean.contains('paytm')) return 'Paytm';
    if (clean.contains('phonepe')) return 'PhonePe';
    if (clean.contains('googlepay') || clean.contains('gpay')) {
      return 'Google Pay';
    }
    if (clean.contains('bharatpe')) return 'BharatPe';
    if (clean.contains('amazon')) return 'Amazon';
    if (clean.contains('flipkart')) return 'Flipkart';
    if (clean.contains('swiggy')) return 'Swiggy';
    if (clean.contains('zomato')) return 'Zomato';
    if (clean.contains('uber')) return 'Uber';
    if (clean.contains('ola')) return 'Ola';
    if (RegExp(r'^\d+$').hasMatch(clean)) return 'Individual';

    final parts = clean.split(RegExp(r'[.\-_]'));
    final matched = parts.firstWhere(
      (p) => p.length > 3 && !RegExp(r'^\d+$').hasMatch(p),
      orElse: () => 'merchant',
    );
    if (matched.isEmpty) return matched;
    return matched[0].toUpperCase() + matched.substring(1);
  }
}

/// Parser for Slice payments bank transactions.
class SliceParser extends BankParser {
  @override
  String getBankName() => 'Slice';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('SLICE') ||
        normalized.contains('SLICEIT') ||
        normalized.contains('SLCEIT') ||
        normalized.contains('SLCBNK');
  }

  bool _isSuccessMessage(String message) {
    final lower = message.toLowerCase();
    return RegExp(r'\bsuccessful\b').hasMatch(lower) ||
        RegExp(r'\bsuccess\b').hasMatch(lower) ||
        lower.contains('approved') ||
        lower.contains('confirmed');
  }

  bool _isFailureMessage(String message) {
    final lower = message.toLowerCase();
    return lower.contains('declined') ||
        lower.contains('failed') ||
        lower.contains('rejected') ||
        lower.contains('error') ||
        lower.contains('denied') ||
        lower.contains('unsuccessful');
  }

  bool _isDatePhrase(String text) {
    return RegExp(
      r'\b(?:\d{1,2}\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+\d{1,2})\b',
      caseSensitive: false,
    ).hasMatch(text);
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('otp')) return false;

    if (lower.contains('credit card') &&
        RegExp(r'\b(?:re)?payment of\b.*\breceived\b').hasMatch(lower)) {
      return false;
    }

    if (lower.contains('revoked') ||
        lower.contains('is paused') ||
        lower.contains('is suspended')) {
      return false;
    }

    if (lower.contains('sent')) return true;

    if (lower.contains('transaction')) {
      return _isSuccessMessage(message) && !_isFailureMessage(message);
    }

    return super.isTransactionMessage(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();

    final atMatch = RegExp(
      r'\bat\s+(.+?)(?:\s+from\b|\s+on\b|\s+is\b|\.\s|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (atMatch != null) {
      final merchant = cleanMerchantName(atMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (RegExp(r'\ba/c\b', caseSensitive: false).hasMatch(message)) {
      final payeeKeyword = lower.contains('received') ? 'from' : 'to';
      final payeeMatch = RegExp(
        r'\b' +
            payeeKeyword +
            r'\s+(.+?)(?:\s+in\s+your\b|\s+on\b|\s+via\b|\s+is\b|\s*\(|\.\s|$)',
        caseSensitive: false,
      ).firstMatch(message);
      if (payeeMatch != null) {
        final merchant = cleanMerchantName(payeeMatch.group(1)!.trim());
        if (isValidMerchantName(merchant)) return merchant;
      }
    }

    final sentToMatch = RegExp(
      r'sent.*to\s+([A-Z][A-Z0-9\s./&-]+?)\s*\(',
      caseSensitive: false,
    ).firstMatch(message);
    if (sentToMatch != null) {
      final merchant = sentToMatch.group(1)!.trim();
      if (merchant.isNotEmpty) return cleanMerchantName(merchant);
    }

    final fromMatch = RegExp(
      r'from\s+([A-Z][A-Z0-9\s]+?)(?:\s+on|\s+\(|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (fromMatch != null) {
      final merchant = fromMatch.group(1)!.trim();
      if (merchant.isNotEmpty && merchant.toUpperCase() != 'NEFT') {
        return cleanMerchantName(merchant);
      }
    }

    final onMatch = RegExp(
      r'\bon\s+([A-Za-z0-9\s./&-]+?)(?:\s+is|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (onMatch != null) {
      final merchant = onMatch.group(1)!.trim();
      if (merchant.isNotEmpty &&
          merchant.toLowerCase() != 'slice' &&
          merchant.toUpperCase() != 'RS' &&
          !_isDatePhrase(merchant)) {
        return cleanMerchantName(merchant);
      }
    }

    if (lower.contains('paypal')) return 'PayPal';
    if (lower.contains('slice') && lower.contains('credited')) {
      return 'Slice Credit';
    }
    return super.extractMerchant(message, sender) ?? 'Slice';
  }

  @override
  bool detectIsCard(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('transaction of') &&
        RegExp(r'\bat\s', caseSensitive: false).hasMatch(message) &&
        !lower.contains('sent') &&
        !lower.contains('received') &&
        !lower.contains('paid')) {
      return true;
    }
    return super.detectIsCard(message);
  }

  @override
  double? extractBalance(String message) {
    final match = RegExp(
      r'Avl\.?\s*Bal\.?\s*(?:Rs\.?|INR|₹)?\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractBalance(message);
  }

  @override
  String? extractReference(String message) {
    final upiRef = RegExp(
      r'UPI\s+Ref(?:\s+ID)?[:\s]+([0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiRef != null) return upiRef.group(1);

    final refId = RegExp(
      r'Ref\s+ID[:\s]+([0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (refId != null) return refId.group(1);

    return super.extractReference(message);
  }

  bool _hasCardContext(String lower) {
    return lower.contains('credit card') ||
        lower.contains('credit limit') ||
        lower.contains('available limit') ||
        lower.contains('card ending') ||
        lower.contains('card xx') ||
        lower.contains('card no') ||
        lower.contains('on your slice card') ||
        lower.contains('slice card');
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    final cardContext = _hasCardContext(lower);

    if (lower.contains('credited') ||
        lower.contains('received') ||
        lower.contains('cashback') ||
        lower.contains('refund')) {
      return TransactionType.income;
    }

    if (lower.contains('debited') || lower.contains('sent')) {
      return TransactionType.expense;
    }
    if (lower.contains('spent') || lower.contains('paid')) {
      return cardContext ? TransactionType.credit : TransactionType.expense;
    }
    if (lower.contains('payment') && !lower.contains('received')) {
      return cardContext ? TransactionType.credit : TransactionType.expense;
    }
    if (lower.contains('transaction') &&
        !lower.contains('credited') &&
        _isSuccessMessage(message) &&
        !_isFailureMessage(message)) {
      return cardContext ? TransactionType.credit : TransactionType.expense;
    }

    return super.extractTransactionType(message);
  }
}

/// Parser for AU Small Finance Bank SMS messages.
class AUBankParser extends BankParser {
  static final RegExp _drInrRegex = RegExp(r'\bdr\s+inr\b');
  static final RegExp _crInrRegex = RegExp(r'\bcr\s+inr\b');

  @override
  String getBankName() => 'AU Small Finance Bank';

  @override
  bool canHandle(String sender) {
    return sender.toUpperCase().contains('AUBANK');
  }

  @override
  double? extractAmount(String message) {
    final patterns = [
      RegExp(r'Credited\s+INR\s+([0-9,]+(?:\.\d{2})?)\s+to',
          caseSensitive: false),
      RegExp(r'Debited\s+INR\s+([0-9,]+(?:\.\d{2})?)\s+from',
          caseSensitive: false),
      RegExp(r'\b(?:Dr|Cr)\s+INR\s+([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'INR\s+([0-9,]+(?:\.\d{2})?)\s+spent', caseSensitive: false),
      RegExp(r'withdrawn\s+INR\s+([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final spentAtMatch = RegExp(
      r'spent\s+at\s+(.+?)\s+on\s+(?:AU\s+Bank|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (spentAtMatch != null) {
      final merchant = cleanMerchantName(spentAtMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiDrCrMatch = RegExp(
      r'UPI/(?:DR|CR)/\d+/([^/]+)/[A-Z]{4}\d*/\d+',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiDrCrMatch != null) {
      final merchant = cleanMerchantName(upiDrCrMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiShortMatch = RegExp(
      r'UPI/(?:DR|CR)/\d+/([^/\n]+?)(?:/[A-Z]|/\s|\n|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiShortMatch != null) {
      final candidate = upiShortMatch.group(1)!.trim();
      if (!RegExp(r'^Bank\s+Account\s+X+$', caseSensitive: false)
          .hasMatch(candidate)) {
        final merchant = cleanMerchantName(candidate);
        if (isValidMerchantName(merchant)) return merchant;
      }
    }

    final upiMatch = RegExp(
      r'Ref\s+UPI/[^/]+/[^/]+/[^/]+\s+([^(]+)\([^)]+\)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiMatch != null) {
      final merchant = cleanMerchantName(upiMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiParenMatch = RegExp(
      r'UPI/[^/]+/[^/]+/[^/]+\s+[^(]*\(([^)]+)\)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiParenMatch != null) {
      final merchant = cleanMerchantName(upiParenMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final lower = message.toLowerCase();
    if (lower.contains('atm') || lower.contains('withdrawn')) {
      return 'ATM Withdrawal';
    }

    final toMatch = RegExp(
      r'(?:to|from)\s+([^.\n]+?)(?:\.\s*|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (toMatch != null) {
      final merchant = cleanMerchantName(toMatch.group(1)!.trim());
      if (isValidMerchantName(merchant) &&
          !merchant.toLowerCase().contains('a/c')) {
        return merchant;
      }
    }

    return super.extractMerchant(message, sender);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('credit card')) return TransactionType.credit;
    if (_drInrRegex.hasMatch(lower)) return TransactionType.expense;
    if (_crInrRegex.hasMatch(lower)) return TransactionType.income;

    if (lower.contains('credited') ||
        lower.contains('received') ||
        lower.contains('deposited') ||
        lower.contains('refund')) {
      return TransactionType.income;
    }
    if (lower.contains('debited') ||
        lower.contains('withdrawn') ||
        lower.contains('spent') ||
        lower.contains('paid')) {
      return TransactionType.expense;
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final match = RegExp(
      r'A/c\s+[A-Za-z]*(\d+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return extractLast4Digits(match.group(1)!);
    }
    return null;
  }

  @override
  double? extractBalance(String message) {
    final match = RegExp(
      r'Bal\s+INR\s+([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractBalance(message);
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('otp') ||
        lower.contains('one time password') ||
        lower.contains('verification code')) {
      return false;
    }

    const keywords = [
      'credited inr',
      'debited inr',
      'withdrawn inr',
      'dr inr',
      'cr inr',
      'bal inr',
      'ref upi',
      'spent',
    ];
    if (keywords.any(lower.contains)) return true;

    return super.isTransactionMessage(message);
  }
}

/// Parser for Axis Bank SMS messages.
class AxisBankParser extends BankParser {
  static const String _spendAmount = r'(?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2})';
  static final RegExp _cardSpend = RegExp(
    r'^\s*Spent\s+[A-Z]{3}\s+' +
        _spendAmount +
        r'\s+(?:using\s+)?Axis\s+Bank\s+(?:Credit\s+)?Card\s+no\.\s*[X*]*([0-9]{4})(?!\d)',
    caseSensitive: false,
  );
  static final RegExp _olderCardSpend = RegExp(
    r'^\s*Spent\s+Card\s+no\.\s*[X*]*([0-9]{4})(?!\d)\s+[A-Z]{3}\s+' +
        _spendAmount +
        r'(?=\s|$)',
    caseSensitive: false,
  );
  static final RegExp _availableCreditLabel = RegExp(
    r'\b(?:Avl\s+(?:Limit|Lmt)|Available\s+Limit)\b\s*:?',
    caseSensitive: false,
  );
  static final RegExp _dltSender = RegExp(r'^[A-Z]{2}-AXIS(?:-S)?$');

  static final RegExp _foreignSpendPattern = RegExp(
    r'\bSpent\s+(?:Card\s+no\.\s*\S+\s+)?([A-Z]{3})\s+((?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2}))\b',
  );

  @override
  String getBankName() => 'Axis Bank';

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final parsed = super.parse(smsBody, sender, timestamp);
    if (parsed == null) return null;
    if (parsed.type != TransactionType.credit || parsed.amount <= 0) {
      return parsed;
    }
    final card = _cardSpend.firstMatch(smsBody)?.group(1) ??
        _olderCardSpend.firstMatch(smsBody)?.group(1);
    if (card == null || card != parsed.accountLast4) return parsed;
    final available =
        labeledCardAvailability(smsBody, _availableCreditLabel, 'INR');
    if (available == null) return parsed;
    return parsed.copyWith(reportedAvailableCredit: available);
  }

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('AXIS BANK') ||
        normalized.contains('AXISB') ||
        _dltSender.hasMatch(normalized) ||
        normalized == 'AXIS';
  }

  RegExpMatch? _foreignSpend(String message) {
    final match = _foreignSpendPattern.firstMatch(message);
    if (match != null && match.group(1) != 'INR') return match;
    return null;
  }

  @override
  String transactionCurrency(String message) =>
      _foreignSpend(message)?.group(1) ?? getCurrency();

  @override
  String? accountCurrency(String message) =>
      _foreignSpend(message) != null ? getCurrency() : null;

  @override
  double? extractAmount(String message) {
    final foreign = _foreignSpend(message);
    if (foreign != null) {
      return double.tryParse(foreign.group(2)!.replaceAll(',', ''));
    }

    final patterns = [
      RegExp(r'INR\s+([0-9,]+(?:\.\d{2})?)\s+debited', caseSensitive: false),
      RegExp(r'INR\s+([0-9,]+(?:\.\d{2})?)\s+credited', caseSensitive: false),
      RegExp(r'Payment\s+of\s+INR\s+([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }

    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();
    if (lower.contains('debited from a/c no.') &&
        lower.contains(' on axis bank')) {
      return 'ATM';
    }

    if ((lower.contains('atm') || lower.contains('cash withdrawal')) &&
        lower.contains('debited')) {
      return 'ATM';
    }

    final debitCardMatch = RegExp(
      r'debited from A/c no\. [^\s]+ on ([^0-9]+?)(?:\d{2}-\d{2}-\d{4})',
      caseSensitive: false,
    ).firstMatch(message);
    if (debitCardMatch != null) {
      final merchant = cleanMerchantName(debitCardMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final spentAtMatch = RegExp(
      r'\bIST\s+at\s+([^\n]+?)\.?\s*(?:\n|Avl\s+L(?:imit|mt)|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (spentAtMatch != null) {
      final merchant = cleanMerchantName(spentAtMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final spentWithIst = RegExp(
      r'Spent[\s\S]*?IST\s*\n\s*([^\n]+?)(?:\s*\n|\s*Avl Limit:|\s*Avl Lmt|\s*Not you?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (spentWithIst != null) {
      var merchant = spentWithIst.group(1)!.trim();
      merchant = merchant.replaceAll(RegExp(r'\s+Limi$'), '');
      merchant = merchant.replaceAll(RegExp(r'\s+Pay$'), '');
      merchant = merchant.replaceAll(RegExp(r'\s+SUPE$'), '');
      merchant = cleanMerchantName(merchant);
      if (isValidMerchantName(merchant)) return merchant;
    }

    final spentWithTime = RegExp(
      r'Spent[\s\S]*?\d{2}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\s*\n\s*([^\n]+?)(?:\s*\n|\s*Avl Limit:|\s*Avl Lmt|\s*Not you?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (spentWithTime != null) {
      var merchant = spentWithTime.group(1)!.trim();
      merchant = merchant.replaceAll(RegExp(r'\s+Limi$'), '');
      merchant = merchant.replaceAll(RegExp(r'\s+Pay$'), '');
      merchant = merchant.replaceAll(RegExp(r'\s+SUPE$'), '');
      merchant = cleanMerchantName(merchant);
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiMerchantMatch = RegExp(
      r'UPI/[^/]+/[^/]+/([^\n]+?)(?:\s*Not you|\s*$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiMerchantMatch != null) {
      final merchant = cleanMerchantName(upiMerchantMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiPersonMatch = RegExp(
      r'UPI/P2A/[^/]+/([^\n]+?)(?:\s*Not you|\s*$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiPersonMatch != null) {
      final merchant = cleanMerchantName(upiPersonMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final infoMatch = RegExp(
      r'Info\s*[-–]\s*([^.\n]+?)(?:\.\s*Chk|\s*$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (infoMatch != null) {
      final info = infoMatch.group(1)!.trim();
      if (info.toUpperCase().contains('SALARY')) return 'Salary';
      return cleanMerchantName(info);
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final patterns = [
      RegExp(r'A/c\s+no\.\s+([X*xX\d]+)', caseSensitive: false),
      RegExp(r'Card\s+no\.\s+([X*\d]+)', caseSensitive: false),
      RegExp(r'Credit\s+Card\s+([X*\d]+)', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return extractLast4Digits(match.group(1)!);
    }
    return null;
  }

  @override
  String? extractReference(String message) {
    final match = RegExp(
      r'UPI/[^/]+/([0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) return match.group(1);
    return super.extractReference(message);
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('payment') &&
        lower.contains('has been received') &&
        lower.contains('towards your axis bank')) {
      return false;
    }
    return super.isTransactionMessage(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('avl limit') || lower.contains('avl lmt')) {
      return TransactionType.credit;
    }
    if ((lower.contains('credit card') || lower.contains(' cc ')) &&
        (lower.contains('debited') || lower.contains('spent'))) {
      return TransactionType.credit;
    }
    return super.extractTransactionType(message);
  }

  @override
  double? extractAvailableLimit(String message) {
    final patterns = [
      RegExp(r'Avl\s+Limit:?\s*INR\s+([0-9,]+(?:\.\d{1,2})?)',
          caseSensitive: false),
      RegExp(r'Avl\s+Lmt\s+INR\s+([0-9,]+(?:\.\d{1,2})?)',
          caseSensitive: false),
      RegExp(r'Available\s+limit:?\s*INR\s+([0-9,]+(?:\.\d{1,2})?)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAvailableLimit(message);
  }
}

/// Parser for IndusInd Bank SMS messages (India).
class IndusIndBankParser extends BankParser {
  static final RegExp _cardMaskPattern = RegExp(
    r'card\s+x{2,}\d',
    caseSensitive: false,
  );
  static final RegExp _refundMerchantPattern = RegExp(
    r'refund\s+of\s+(?:INR|Rs\.?|₹)\s*[0-9,]+(?:\.\d{2})?\s+from\s+(.+?)\s+has\s+been\s+credited',
    caseSensitive: false,
  );
  static final RegExp _legalEntitySuffixPattern = RegExp(
    r'\s+(?:Limited|Ltd\.?|Pvt\.?|Private).*$',
    caseSensitive: false,
  );
  static final RegExp _indusbSender = RegExp(r'^[A-Z]{2}-INDUSB(?:-[A-Z])?$');
  static final RegExp _indusindSender =
      RegExp(r'^[A-Z]{2}-INDUSIND(?:-[A-Z])?$');
  static final RegExp _indusRouteSender =
      RegExp(r'^[A-Z]{2}-INDUS(?:[A-Z]{2,})?-[A-Z]$');

  @override
  String getBankName() => 'IndusInd Bank';

  @override
  bool canHandle(String sender) {
    final s = sender.toUpperCase();
    if (s == 'INDUSB' || s == 'INDUSIND' || s.contains('INDUSIND BANK')) {
      return true;
    }
    if (_indusbSender.hasMatch(s) ||
        _indusindSender.hasMatch(s) ||
        _indusRouteSender.hasMatch(s)) {
      return true;
    }
    return false;
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('card') && lower.contains('avl lmt')) {
      return TransactionType.credit;
    }
    if (lower.contains('spent') ||
        lower.contains('debited') ||
        lower.contains('purchase')) {
      return TransactionType.expense;
    }
    if (lower.contains('deposit') ||
        lower.contains('fd') ||
        lower.contains('ach')) {
      return TransactionType.investment;
    }
    return super.extractTransactionType(message);
  }

  @override
  bool detectIsCard(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('ach db') ||
        lower.contains('ach cr') ||
        lower.contains('nach')) {
      return false;
    }
    if (lower.contains('credit card') && _cardMaskPattern.hasMatch(message)) {
      return true;
    }
    return super.detectIsCard(message);
  }

  @override
  bool isBalanceUpdateNotification(String message) {
    final lower = message.toLowerCase();
    final hasBalanceCue = lower.contains('avl bal') ||
        lower.contains('available bal') ||
        lower.contains('account balance') ||
        lower.contains('a/c balance');
    const verbs = [
      'debited',
      'credited',
      'withdrawn',
      'spent',
      'transferred',
    ];
    final hasTxnVerb = verbs.any(lower.contains);
    return hasBalanceCue && lower.contains('as on') && !hasTxnVerb;
  }

  @override
  BaseBalanceUpdateInfo? parseBalanceUpdate(String message) {
    if (!isBalanceUpdateNotification(message)) return null;
    final accountLast4 = extractAccountLast4(message);
    if (accountLast4 == null) return null;

    double? balance;
    final p1 = RegExp(
      r'Avl\s*BAL\s+of\s+INR\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (p1 != null) {
      balance = double.tryParse(p1.group(1)!.replaceAll(',', ''));
    } else {
      final p2 = RegExp(
        r'(?:Avl\s*BAL|Available\s+Balance(?:\s+is)?|Bal)[:\s]+INR\s*([0-9,]+(?:\.\d{2})?)',
        caseSensitive: false,
      ).firstMatch(message);
      if (p2 != null) {
        balance = double.tryParse(p2.group(1)!.replaceAll(',', ''));
      }
    }
    if (balance == null) return null;

    DateTime? asOfDate;
    final dateMatch = RegExp(
      r'as\s+on\s+(\d{1,2}/\d{1,2}/\d{2})\s+(\d{1,2}:\d{2})\s*(AM|PM)',
      caseSensitive: false,
    ).firstMatch(message);
    if (dateMatch != null) {
      final dateParts = dateMatch.group(1)!.split('/');
      final timeParts = dateMatch.group(2)!.split(':');
      final ampm = dateMatch.group(3)!.toUpperCase();
      final day = int.tryParse(dateParts[0]);
      final month = int.tryParse(dateParts[1]);
      final yearShort = int.tryParse(dateParts[2]);
      var hour = int.tryParse(timeParts[0]);
      final minute = int.tryParse(timeParts[1]);
      if (day != null &&
          month != null &&
          yearShort != null &&
          hour != null &&
          minute != null) {
        if (ampm == 'PM' && hour < 12) hour += 12;
        if (ampm == 'AM' && hour == 12) hour = 0;
        asOfDate = DateTime(2000 + yearShort, month, day, hour, minute);
      }
    }

    return BaseBalanceUpdateInfo(
      bankName: getBankName(),
      accountLast4: accountLast4,
      balance: balance,
      asOfDate: asOfDate,
    );
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('net interest') && lower.contains('deposit no')) {
      return false;
    }
    return super.isTransactionMessage(message);
  }

  @override
  double? extractAmount(String message) {
    final match = RegExp(
      r'(?:INR|Rs\.?|₹)\s*([0-9,]+(?:\.\d{2})?)\s+(?:debited|credited|spent|withdrawn|paid|purchase)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final refundMatch = _refundMerchantPattern.firstMatch(message);
    if (refundMatch != null) {
      var m = refundMatch.group(1)!.trim();
      m = m.replaceAll(_legalEntitySuffixPattern, '');
      if (m.isNotEmpty) return cleanMerchantName(m);
    }

    final towardsMatch =
        RegExp(r'towards\s+(\S+)', caseSensitive: false).firstMatch(message);
    if (towardsMatch != null) {
      var m = towardsMatch
          .group(1)!
          .trim()
          .replaceAll(RegExp(r'[.,;]+$'), '');
      if (m.contains('/')) m = m.split('/').first;
      if (m.contains('@')) m = m.split('@').first.trim();
      if (m.isNotEmpty) return cleanMerchantName(m);
    }

    final fromAccountMatch = RegExp(
      r'from\s+account\s+[^\s/]+/([^\s(]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (fromAccountMatch != null) {
      final merchant = fromAccountMatch
          .group(1)!
          .trim()
          .replaceAll(RegExp(r'[.,;)]+$'), '');
      if (merchant.isNotEmpty) return cleanMerchantName(merchant);
    }

    final fromMatch =
        RegExp(r'from\s+(\S+)', caseSensitive: false).firstMatch(message);
    if (fromMatch != null) {
      var m =
          fromMatch.group(1)!.trim().replaceAll(RegExp(r'[.,;]+$'), '');
      if (m.contains('/')) m = m.split('/').first;
      if (m.contains('@')) {
        m = m.split('@').first.trim();
        if (m.isNotEmpty) return cleanMerchantName(m);
      }
    }

    final atMatch = RegExp(
      r'at\s+([^\n]+?)(?:\s+Ref|\s+on|\.\s|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (atMatch != null) {
      final merchant = atMatch.group(1)!.trim();
      if (merchant.isNotEmpty) return cleanMerchantName(merchant);
    }

    final beforeBalMatch = RegExp(
      r'/(?!\s)([^/.\s]+)\.\s*Bal',
      caseSensitive: false,
    ).firstMatch(message);
    if (beforeBalMatch != null) {
      final m = beforeBalMatch.group(1)!.trim();
      if (m.isNotEmpty) return cleanMerchantName(m);
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final patterns = [
      RegExp(r'IndusInd\s+Account\s+([\dX]+)', caseSensitive: false),
      RegExp(r'account\s+([X\d]+)', caseSensitive: false),
      RegExp(r'A/?C\s+([\d*xX#]+)', caseSensitive: false),
      RegExp(r'A/?c\s+([*X\d]+)', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return extractLast4Digits(match.group(1)!);
    }
    return null;
  }

  @override
  double? extractBalance(String message) {
    final p1 = RegExp(
      r'Avl\s*BAL\s+of\s+INR\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (p1 != null) {
      return double.tryParse(p1.group(1)!.replaceAll(',', ''));
    }

    final p2 = RegExp(
      r'(?:Avl\s*BAL|Available\s+Balance(?:\s+is)?|Bal)[:\s]+INR\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (p2 != null) {
      return double.tryParse(p2.group(1)!.replaceAll(',', ''));
    }

    return super.extractBalance(message);
  }

  @override
  String? extractReference(String message) {
    final rrnMatch =
        RegExp(r'RRN[:\s]+([0-9]+)', caseSensitive: false).firstMatch(message);
    if (rrnMatch != null) return rrnMatch.group(1);

    final refNoMatch = RegExp(
      r'(?:IMPS\s+)?Ref\s+no\.?\s*([0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (refNoMatch != null) return refNoMatch.group(1);

    return super.extractReference(message);
  }
}

/// Kotak Bank specific parser.
class KotakBankParser extends BankParser {
  @override
  String getBankName() => 'Kotak Bank';

  @override
  bool canHandle(String sender) {
    return sender.toUpperCase().contains('KOTAK');
  }

  @override
  String? extractMerchant(String message, String sender) {
    if (RegExp(r'\bwithdrawn\s+via\s+Kotak\s+Debit\s+Card\b',
            caseSensitive: false)
        .hasMatch(message)) {
      return 'ATM Withdrawal';
    }

    final refundMatch = RegExp(
      r'(?:INR|Rs\.?|₹)\s*[0-9,]+(?:\.\d{2})?\s+from\s+(.+?)\s+refunded\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (refundMatch != null) {
      final merchant = cleanMerchantName(refundMatch.group(1)!.trim());
      if (merchant.isNotEmpty) return merchant;
    }

    final neftMatch = RegExp(
      r'via\s+NEFT\s+from\s+(?:beneficiary\s+)?(.+?)\s*(?:\.\s*(?:UTR|Ref|Avl|Bal|Not|Call|Info)\b|\.?\s*$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (neftMatch != null) {
      final merchant = cleanMerchantName(neftMatch.group(1)!.trim());
      if (merchant.isNotEmpty) return merchant;
    }

    final mobileMatch = RegExp(
      r'linked\s+to\s+mobile\s+([xX*]+\d{2,})',
      caseSensitive: false,
    ).firstMatch(message);
    if (mobileMatch != null) {
      return mobileMatch.group(1);
    }

    final cardMatch = RegExp(
      r'on\s+\d{1,2}-\w{3}-\d{2,4}\s+at\s+([^.]+?)(?:\.|\s+Avl|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (cardMatch != null) {
      final merchant = _cleanKotakCardMerchant(cardMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final toMatch = RegExp(
      r'to\s+([^\s]+@[^\s]+)\s+on',
      caseSensitive: false,
    ).firstMatch(message);
    final fromMatch = RegExp(
      r'from\s+([^\s]+@[^\s]+)\s+on',
      caseSensitive: false,
    ).firstMatch(message);
    final upiMatch = toMatch ?? fromMatch;

    if (upiMatch != null) {
      final upiId = upiMatch.group(1)!.trim();
      String? merchantName;
      if (upiId.toLowerCase().startsWith('upi')) {
        final rest = upiId.substring(3);
        final name = rest.contains('@') ? rest.split('@').first : rest;
        if (name.isNotEmpty) merchantName = cleanMerchantName(name);
      } else {
        final parts = upiId.split('@');
        final name = parts.first;
        final bankCode = parts.length > 1 ? parts[1] : '';

        if (_isPaymentAppGeneratedId(name)) {
          merchantName =
              _extractMerchantFromBankCode(bankCode) ?? cleanMerchantName(name);
        } else if (name.isNotEmpty &&
            (!RegExp(r'^\d+$').hasMatch(name) ||
                name.contains('-') ||
                name.contains('_'))) {
          if (RegExp(r'^[\d\-_]+$').hasMatch(name)) {
            merchantName = _extractMerchantFromBankCode(bankCode) ?? name;
          } else {
            merchantName = cleanMerchantName(name);
          }
        } else if (name.isNotEmpty && RegExp(r'^\d+$').hasMatch(name)) {
          merchantName = name;
        }
      }

      if (merchantName != null) {
        return merchantName;
      }
    }

    return super.extractMerchant(message, sender);
  }

  String _cleanKotakCardMerchant(String rawMerchant) {
    final match = RegExp(r'^UPI-\d+-(.+)$', caseSensitive: false)
        .firstMatch(rawMerchant);
    if (match != null) {
      return cleanMerchantName(match.group(1)!.trim());
    }
    return cleanMerchantName(rawMerchant);
  }

  bool _isPaymentAppGeneratedId(String name) {
    final lower = name.toLowerCase();
    const prefixes = [
      'paytmqr',
      'phonepeqr',
      'phonepe.qr',
      'gpay',
      'amazonpayqr',
      'bhimqr',
      'bharatpeqr',
      'freechargeqr',
      'mobikwikqr',
    ];
    if (prefixes.any(lower.startsWith)) return true;
    if (name.length > 20 &&
        RegExp(r'[a-zA-Z]').hasMatch(name) &&
        RegExp(r'\d').hasMatch(name)) {
      return true;
    }
    return false;
  }

  String? _extractMerchantFromBankCode(String bankCode) {
    switch (bankCode.toLowerCase()) {
      case 'okaxis':
        return 'Axis Bank';
      case 'okbizaxis':
        return 'Axis Bank Business';
      case 'okhdfcbank':
        return 'HDFC Bank';
      case 'okicici':
        return 'ICICI Bank';
      case 'oksbi':
        return 'State Bank of India';
      case 'paytm':
        return 'Paytm';
      case 'ybl':
        return 'PhonePe';
      case 'amazonpay':
        return 'Amazon Pay';
      case 'googlepay':
        return 'Google Pay';
      case 'airtel':
        return 'Airtel Money';
      case 'freecharge':
        return 'Freecharge';
      case 'mobikwik':
        return 'MobiKwik';
      case 'jupiteraxis':
        return 'Jupiter';
      case 'razorpay':
        return 'Razorpay';
      case 'bharatpe':
        return 'BharatPe';
      default:
        return null;
    }
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('avl limit') || lower.contains('avl lmt')) {
      return TransactionType.credit;
    }
    if (lower.contains('credit card') &&
        (lower.contains('spent') || lower.contains('debited'))) {
      return TransactionType.credit;
    }

    if (lower.contains('sent rs') ||
        lower.contains('debited') ||
        lower.contains('withdrawn') ||
        lower.contains('spent') ||
        lower.contains('charged') ||
        lower.contains('paid') ||
        lower.contains('purchase')) {
      return TransactionType.expense;
    }

    if (lower.contains('credited') ||
        lower.contains('deposited') ||
        lower.contains('received') ||
        lower.contains('refund') ||
        (lower.contains('cashback') && !lower.contains('earn cashback'))) {
      return TransactionType.income;
    }

    return null;
  }

  @override
  String? extractReference(String message) {
    final patterns = [
      RegExp(r'UPI\s+Ref\s+([0-9]+)', caseSensitive: false),
      RegExp(r'UPI\s+ref\s+no\.?\s+([0-9]+)', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1)!.trim();
    }
    return super.extractReference(message);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final patterns = [
      RegExp(r'Credit\s+Card\s+[xX*]*(\d{4})', caseSensitive: false),
      RegExp(r'AC\s+[X*]*([0-9]{4})(?:\s|,|\.)', caseSensitive: false),
      RegExp(r'from\s+[xX*]{2,}(\d{4})\b', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1);
    }
    return null;
  }

  @override
  double? extractAvailableLimit(String message) {
    final patterns = [
      RegExp(r'Avl\s+limit:?\s*INR\s+([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Avl\s+Lmt:?\s*INR\s+([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Available\s+limit:?\s*INR\s+([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAvailableLimit(message);
  }

  @override
  bool isTransactionMessage(String message) {
    if (isNonTransactionMessage(message)) return false;
    final lower = message.toLowerCase();
    const keywords = [
      'sent',
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'spent',
      'received',
      'transferred',
      'paid',
      'refund',
    ];
    return keywords.any(lower.contains);
  }
}

/// Parser for IDFC First Bank SMS messages.
class IDFCFirstBankParser extends BankParser {
  static final RegExp _monthAbbreviation =
      RegExp(r'^(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)$');

  @override
  String getBankName() => 'IDFC First Bank';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('IDFCBK') ||
        normalized.contains('IDFCFB') ||
        normalized.contains('IDFC');
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    if (!isTransactionMessage(smsBody)) return null;
    final amount = extractAmount(smsBody);
    if (amount == null) return null;
    final type = extractTransactionType(smsBody);
    if (type == null) return null;

    final currency = _extractCurrencyFromMessage(smsBody) ?? 'INR';
    final availableLimit =
        type == TransactionType.credit ? extractAvailableLimit(smsBody) : null;

    return ParsedTransaction(
      amount: amount,
      type: type,
      merchant: extractMerchant(smsBody, sender),
      reference: extractReference(smsBody),
      accountLast4: extractAccountLast4(smsBody),
      balance: extractBalance(smsBody),
      creditLimit: availableLimit,
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: detectIsCard(smsBody),
      currency: currency,
    );
  }

  String? _extractCurrencyFromMessage(String message) {
    final match = RegExp(
      r'([A-Z]{3})\s+[0-9,]+(?:\.\d{2})?\s+spent',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      final currency = match.group(1)!.toUpperCase();
      if (!_monthAbbreviation.hasMatch(currency)) {
        return currency;
      }
    }
    return null;
  }

  @override
  double? extractAmount(String message) {
    final patterns = [
      RegExp(r'[A-Z]{3}\s+([0-9,]+(?:\.\d{2})?)\s+spent',
          caseSensitive: false),
      RegExp(r'Debit\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
      RegExp(r'debited\s+by\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'debited\s+by\s+INR\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'credited\s+by\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'credited\s+with\s+INR\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'credited\s+by\s+INR\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'interest\s+of\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAmount(message);
  }

  @override
  bool isTransactionMessage(String message) {
    if (isNonTransactionMessage(message)) return false;
    final lower = message.toLowerCase();
    if (lower.contains('reminder') ||
        (lower.contains('bill of rs') && lower.contains('due'))) {
      return false;
    }

    const keywords = [
      'debit',
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'spent',
      'received',
      'transferred',
      'paid',
      'interest',
    ];
    return keywords.any(lower.contains);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('debit') ||
        lower.contains('debited') ||
        lower.contains('spent') ||
        lower.contains('withdrawn') ||
        lower.contains('withdrawal')) {
      return TransactionType.expense;
    }
    if (lower.contains('credited') ||
        lower.contains('deposited') ||
        lower.contains('deposit') ||
        lower.contains('cash deposit') ||
        (lower.contains('interest') && lower.contains('earned')) ||
        lower.contains('monthly interest')) {
      return TransactionType.income;
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();
    if (lower.contains('monthly interest')) return 'Interest Credit';

    if (lower.contains('cash deposit')) {
      final atmMatch = RegExp(r'ATM\s+(?:ID\s+)?([A-Z0-9]+)',
              caseSensitive: false)
          .firstMatch(message);
      if (atmMatch != null) return 'Cash Deposit - ATM ${atmMatch.group(1)}';
      return 'Cash Deposit';
    }

    final creditedMatch = RegExp(
      r';\s*([A-Z][A-Z0-9\s]+?)\s+credited',
      caseSensitive: false,
    ).firstMatch(message);
    if (creditedMatch != null) {
      final merchant = cleanMerchantName(creditedMatch.group(1)!);
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (lower.contains('upi')) {
      final upiMatch = RegExp(
        r'(?:to|from|at)\s+([a-zA-Z0-9._-]+@[a-zA-Z0-9]+)',
        caseSensitive: false,
      ).firstMatch(message);
      if (upiMatch != null) return 'UPI - ${upiMatch.group(1)}';
      return 'UPI Transaction';
    }

    if (lower.contains('imps')) {
      final mobileMatch =
          RegExp(r'mobile\s+[X]*(\d{3,4})', caseSensitive: false)
              .firstMatch(message);
      if (mobileMatch != null) {
        return 'IMPS Transfer - Mobile XXX${mobileMatch.group(1)}';
      }
      return 'IMPS Transfer';
    }

    if (lower.contains('neft')) return 'NEFT Transfer';
    if (lower.contains('rtgs')) return 'RTGS Transfer';

    if (lower.contains('atm')) {
      final atmIdMatch =
          RegExp(r'ATM\s+([A-Z]{2}\d+)', caseSensitive: false)
              .firstMatch(message);
      if (atmIdMatch != null) return 'ATM - ${atmIdMatch.group(1)}';
      return 'ATM Transaction';
    }

    final toMatch = RegExp(
      r'(?:to|at|for)\s+([A-Z][A-Z0-9\s&.-]+?)(?:\s+on|\s+New|\.|\,|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (toMatch != null) {
      final merchant = cleanMerchantName(toMatch.group(1)!);
      if (isValidMerchantName(merchant)) return merchant;
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final cardMatch = RegExp(
      r'Credit\s+Card\s+ending\s+([X\d]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (cardMatch != null) return extractLast4Digits(cardMatch.group(1)!);

    final acMatch = RegExp(
      r'A/C\s+([X\d]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (acMatch != null) return extractLast4Digits(acMatch.group(1)!);

    return null;
  }

  @override
  double? extractBalance(String message) {
    final patterns = [
      RegExp(r'New\s+Bal\s*:\s*(?:INR|Rs\.?)\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'New\s+balance\s+is\s+INR\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Updated\s+balance\s+is\s+INR\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Available\s+balance\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractBalance(message);
  }

  @override
  String? extractReference(String message) {
    final patterns = [
      RegExp(r'RRN\s+(\d+)', caseSensitive: false),
      RegExp(r'IMPS\s+Ref\s+no\s+(\d+)', caseSensitive: false),
      RegExp(r'UPI[:/]\s*([0-9]+)', caseSensitive: false),
      RegExp(r'(?:txn|transaction)\s*(?:id|ref|no)[:\s]*([A-Z0-9]+)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1);
    }
    return super.extractReference(message);
  }
}

/// UPI Mandate info for PNB.
class PNBUPIMandateInfo implements MandateInfo {
  @override
  final double amount;
  @override
  final String? nextDeductionDate;
  @override
  final String merchant;
  @override
  final String? umn;
  @override
  final String? accountLast4;

  @override
  String get dateFormat => 'dd-MMM-yy';

  PNBUPIMandateInfo({
    required this.amount,
    required this.nextDeductionDate,
    required this.merchant,
    required this.umn,
    this.accountLast4,
  });
}

/// Parser for Punjab National Bank (PNB) SMS messages.
class PNBBankParser extends BankParser {
  static final RegExp _pnbSSender = RegExp(r'^[A-Z]{2}-PNB-S$');
  static final RegExp _pnbLegacySender = RegExp(r'^[A-Z]{2}-PNB$');
  static final RegExp _pnbccdSender =
      RegExp(r'^(?:[A-Z]{2}-)?PNBCCD(?:-[ST])?$');

  @override
  String getBankName() => 'Punjab National Bank';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('PUNJAB NATIONAL BANK') ||
        normalized.contains('PNBBNK') ||
        normalized.contains('PUNBN') ||
        normalized.contains('PNBSMS') ||
        _pnbSSender.hasMatch(normalized) ||
        _pnbLegacySender.hasMatch(normalized) ||
        _pnbccdSender.hasMatch(normalized) ||
        normalized == 'PNB';
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final normalizedBody = _normalizeUnicodeText(smsBody);
    return super.parse(normalizedBody, sender, timestamp);
  }

  String _normalizeUnicodeText(String text) {
    return text.replaceAll(RegExp(r'[^\x00-\x7F₹]'), '');
  }

  @override
  double? extractAmount(String message) {
    final debitedFor = RegExp(
      r'debited\s+for\s+(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (debitedFor != null) {
      return double.tryParse(debitedFor.group(1)!.replaceAll(',', ''));
    }

    final initialDebit = RegExp(
      r'initial\s+amount\s+of\s+(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{2})?)\s+has\s+been\s+debited',
      caseSensitive: false,
    ).firstMatch(message);
    if (initialDebit != null) {
      return double.tryParse(initialDebit.group(1)!.replaceAll(',', ''));
    }

    final debitMatch = RegExp(
      r'debited\s+(?:(?:with|by)\s+)?(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (debitMatch != null) {
      return double.tryParse(debitMatch.group(1)!.replaceAll(',', ''));
    }

    final creditMatch = RegExp(
      r'(?:(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{2})?)\s+(?:has\s+been\s+)?credited|credited\s+(?:(?:with|by|for)\s+)?(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{2})?))',
      caseSensitive: false,
    ).firstMatch(message);
    if (creditMatch != null) {
      final g1 = creditMatch.group(1) ?? '';
      final g2 = creditMatch.group(2) ?? '';
      final raw = (g1.isNotEmpty ? g1 : g2).replaceAll(',', '');
      return double.tryParse(raw);
    }

    return super.extractAmount(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (isUPIMandateNotification(message)) return null;
    if (_isCardSpend(message)) return TransactionType.credit;
    if (lower.contains('auto pay facility') && lower.contains('debited')) {
      return TransactionType.expense;
    }
    return super.extractTransactionType(message);
  }

  bool isUPIMandateNotification(String message) {
    final lower = message.toLowerCase();
    return (lower.contains('upi-mandate') || lower.contains('upi mandate')) &&
        lower.contains('successfully created');
  }

  PNBUPIMandateInfo? parseUPIMandateSubscription(String message) {
    if (!isUPIMandateNotification(message)) return null;

    final amountMatch = RegExp(
      r'for\s+(?:Rs\.?|INR)\s*([0-9,]+(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    final amount = amountMatch != null
        ? double.tryParse(amountMatch.group(1)!.replaceAll(',', ''))
        : super.parseMandateSubscription(message)?.amount;
    if (amount == null) return null;

    String? merchant;
    final towardsMatch = RegExp(
      r'towards\s+(.+?)\s+for\s+(?:Rs\.?|INR)',
      caseSensitive: false,
    ).firstMatch(message);
    if (towardsMatch != null) {
      final cleaned = cleanMerchantName(towardsMatch.group(1)!.trim());
      if (isValidMerchantName(cleaned)) merchant = cleaned;
    }
    merchant ??= super.parseMandateSubscription(message)?.merchant;
    if (merchant == null) return null;

    final umn = RegExp(r'UMN:?\s*([^.\s]+)', caseSensitive: false)
        .firstMatch(message)
        ?.group(1);

    return PNBUPIMandateInfo(
      amount: amount,
      nextDeductionDate: null,
      merchant: merchant,
      umn: umn,
      accountLast4: extractAccountLast4(message),
    );
  }

  @override
  String? extractMerchant(String message, String sender) {
    if (_isCardSpend(message)) {
      final match = RegExp(r'\bat\s+(.+?)\s+on\s+\d', caseSensitive: false)
          .firstMatch(message);
      if (match != null) {
        final raw = match.group(1)!;
        final atIdx = raw.indexOf('@');
        final payee =
            cleanMerchantName(atIdx != -1 ? raw.substring(0, atIdx) : raw);
        if (payee.isNotEmpty) return payee;
      }
    }

    final lower = message.toLowerCase();
    if (lower.contains('imps')) return 'IMPS Transfer';

    final autoPayMatch = RegExp(
      r'auto\s+pay.*?activated.*?from\s+([^.]+?)(?:\s+An\s+initial|\.|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (autoPayMatch != null) return autoPayMatch.group(1)!.trim();

    final mandateMatch = RegExp(
      r'UPI-Mandate.*towards\s+(.+?)\s+for',
      caseSensitive: false,
    ).firstMatch(message);
    if (mandateMatch != null) return mandateMatch.group(1)!.trim();

    final cardMatch = RegExp(
      r'thru\s+card\s+([X*]+\d{4})',
      caseSensitive: false,
    ).firstMatch(message);
    if (cardMatch != null) return 'Card ${cardMatch.group(1)}';

    if (lower.contains('pnb atm')) return 'PNB ATM Withdrawal';
    if (RegExp(r'\bATM\b', caseSensitive: false).hasMatch(message)) {
      return 'ATM Transaction';
    }

    if (RegExp(r'thru\s+debitcard\b', caseSensitive: false).hasMatch(message)) {
      return super.extractMerchant(message, sender) ?? 'Debit Card Transaction';
    }

    if (lower.contains('neft')) return 'NEFT Transfer';

    final upiPayeeMatch = RegExp(
      r'\bto\s+(.+?)\s+thru\s+UPI\s*:',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiPayeeMatch != null) {
      final payee = cleanMerchantName(upiPayeeMatch.group(1)!.trim());
      if (isValidMerchantName(payee)) return payee;
    }

    if (lower.contains('upi')) {
      final byMatch = RegExp(
        r'\bby\s+((?:(?!\bby\b).)+?)\s+thru\s+UPI\b',
        caseSensitive: false,
      ).firstMatch(message);
      if (byMatch != null) {
        final payee = cleanMerchantName(byMatch.group(1)!.trim());
        if (isValidMerchantName(payee)) return payee;
      }

      final fromMatch = RegExp(
        r'\bfrom\s+([^/\r\n]+)/',
        caseSensitive: false,
      ).firstMatch(message);
      if (fromMatch != null) {
        final payee = cleanMerchantName(fromMatch.group(1)!.trim());
        if (isValidMerchantName(payee)) return payee;
      }
      return 'UPI Transaction';
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final acNoMatch = RegExp(
      r'(?:a/c\s+(?:no\.?\s*)?|ac\s+)[X*]+(\d{2,16})\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (acNoMatch != null) {
      final digits = acNoMatch.group(1)!;
      return digits.length > 4 ? digits.substring(digits.length - 4) : digits;
    }

    final acMatch = RegExp(
      r'(?:A/c(?:\s*No\.)?|Ac|Card)\s*(?:[X*]+)?(\d{4,16})',
      caseSensitive: false,
    ).firstMatch(message);
    if (acMatch != null) {
      final digits = acMatch.group(1)!;
      return digits.length > 4 ? digits.substring(digits.length - 4) : digits;
    }

    return super.extractAccountLast4(message);
  }

  @override
  String? extractReference(String message) {
    final rrnMatch = RegExp(r'\bRRN\s*[-:]\s*(\d{6,})', caseSensitive: false)
        .firstMatch(message);
    if (rrnMatch != null) return rrnMatch.group(1);

    if (message.toLowerCase().contains('imps')) {
      final impsRef = RegExp(
        r'IMPS\s+\w*\s*Ref\s*(?:no\.?\s*)?(\d{6,})',
        caseSensitive: false,
      ).firstMatch(message);
      if (impsRef != null) return impsRef.group(1);

      final impsFallback =
          RegExp(r'IMPS[^0-9]*(\d{12,})', caseSensitive: false)
              .firstMatch(message);
      if (impsFallback != null) return impsFallback.group(1);
    }

    final neftRef =
        RegExp(r'ref\s+no\.\s+([A-Z0-9]+)', caseSensitive: false)
            .firstMatch(message);
    if (neftRef != null) return neftRef.group(1);

    final upiRefId = RegExp(r'UPI\s+Ref\s+ID:?\s*(\d+)', caseSensitive: false)
        .firstMatch(message);
    if (upiRefId != null) return upiRefId.group(1);

    final upiRef =
        RegExp(r'UPI:\s*([0-9]+)', caseSensitive: false).firstMatch(message);
    if (upiRef != null) return upiRef.group(1);

    final baseRef = super.extractReference(message);
    if (baseRef != null && baseRef.toUpperCase() == 'PNB') return null;
    return baseRef;
  }

  @override
  double? extractBalance(String message) {
    final balMatch = RegExp(
      r'(?:Aval\s+Bal|Avl\s+Bal|Avl|Bal)\s*(?:INR\s*|Rs\.?\s*|₹\s*)?([0-9,]+(?:\.\d{2})?)(?:\s+(?:CR|DR))?',
      caseSensitive: false,
    ).firstMatch(message);
    if (balMatch != null) {
      return double.tryParse(balMatch.group(1)!.replaceAll(',', ''));
    }

    final simpleBalMatch = RegExp(
      r'Bal\s*([0-9,]+(?:\.\d{2})?)\s+(?:CR|DR)',
      caseSensitive: false,
    ).firstMatch(message);
    if (simpleBalMatch != null) {
      return double.tryParse(simpleBalMatch.group(1)!.replaceAll(',', ''));
    }

    return super.extractBalance(message);
  }

  @override
  double? extractAvailableLimit(String message) {
    final match = RegExp(
      r'Avl\s+limit\s*(?:Rs\.?|INR)\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', ''));
    }
    return super.extractAvailableLimit(message);
  }

  bool _isCardSpend(String message) => RegExp(
        r'PNB\s+Credit\s+Card\s+(?:XX)?\d{4}\s+debited',
        caseSensitive: false,
      ).hasMatch(message);

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (isUPIMandateNotification(message)) return false;
    if (lower.contains('received as payment towards your pnb credit card')) {
      return false;
    }
    if (lower.contains('auto pay facility') && lower.contains('debited')) {
      return true;
    }
    if (lower.contains('register for e-statement')) return true;
    if (lower.contains('imps') && lower.contains('debited')) return true;
    return super.isTransactionMessage(message);
  }
}

/// E-Mandate information for HDFC Bank.
class HDFCEMandateInfo implements MandateInfo {
  @override
  final double amount;
  @override
  final String? nextDeductionDate;
  @override
  final String merchant;
  @override
  final String? umn;
  @override
  final String? accountLast4;

  @override
  String get dateFormat => 'dd/MM/yy';

  HDFCEMandateInfo({
    required this.amount,
    required this.nextDeductionDate,
    required this.merchant,
    required this.umn,
    this.accountLast4,
  });
}

/// HDFC Bank specific parser.
class HDFCBankParser extends BankParser {
  static final RegExp _reversalByMerchant =
      RegExp(r'\bBy\s+(.+?)(?:\s{2,}|\s+On\s)', caseSensitive: false);
  static final RegExp _cardSpendOnDate =
      RegExp(r'\s+On\s+\d', caseSensitive: false);
  static final RegExp _txnAtMerchant = RegExp(
    r'At\s+(.+?)\s*(?:by\s+UPI|on\s+\d|$)',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _atmLocation =
      RegExp(r'At\s+\+?([^O]+?)\s+On', caseSensitive: false);
  static final RegExp _blockCcAtMerchant = RegExp(
    r'at\s+([^@\s]+(?:@[^\s]+)?(?:\s+[^\s]+)?)(?:\s+by\s+|\s+via\s+UPI\b|\s+on\s+|$)',
    caseSensitive: false,
  );
  static final RegExp _pixelPlayUpiPattern = RegExp(
    r'\bwas made using your\b.*\bcredit card\b.*\bvia upi\b',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _netbankingMerchant = RegExp(
    r'to\s+(.+?)\s+via\s+HDFC\s+Bank\s+NetBanking',
    caseSensitive: false,
  );
  static final RegExp _neftCreditMerchant = RegExp(
    r'(?:NEFT|RTGS)\s+Cr-[A-Z]{4}0[A-Z0-9]{6}-([^-]+)',
    caseSensitive: false,
  );
  static final RegExp _fromVpaUsername = RegExp(
    r'from\s+VPA\s*([^@\s]+)@[^\s]+\s*\(UPI\s+\d+\)',
    caseSensitive: false,
  );
  static final RegExp _towardsMerchant = RegExp(
    r'towards\s+([^\n]+?)(?:\s+UMRN|\s+ID:|\s+Alert:|$)',
    caseSensitive: false,
  );
  static final RegExp _forColonMerchant = RegExp(
    r'For:\s+([^\n]+?)(?:\s+From|\s+Via|$)',
    caseSensitive: false,
  );
  static final RegExp _forMerchant = RegExp(
    r'for\s+([^\n]+?)(?:\s+mandate|\s+will\s+be|\s+ID:|\s+Act:|$)',
    caseSensitive: false,
  );
  static final RegExp _blockCcInstruction = RegExp(r'\bblock\s?p?cc\b');
  static final RegExp _cardXLast4 =
      RegExp(r'Card\s+x(\d{4})', caseSensitive: false);
  static final RegExp _plainCardLast4 = RegExp(
    r'HDFC\s+Bank\s+(?:Credit|Debit)\s+Card\s+(\d{4})\b',
    caseSensitive: false,
  );
  static final RegExp _blockCardLast4 = RegExp(
    r'BLOCK\s*(?:DC|P?CC)\s+(\d{4})\b',
    caseSensitive: false,
  );
  static final RegExp _hdfcBankAccountMask = RegExp(
    r'HDFC\s+Bank\s+([X*]+\d{3,6})',
    caseSensitive: false,
  );
  static final RegExp _avlBalInr = RegExp(
    r'Avl\s+bal:?\s*INR\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _availableBalInr = RegExp(
    r'Available\s+Balance:?\s*INR\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _balRs = RegExp(
    r'Bal\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );

  @override
  String getBankName() => 'HDFC Bank';

  @override
  bool canHandle(String sender) {
    final upper = sender.toUpperCase();
    const hdfcSenders = {'HDFCBK', 'HDFCBANK', 'HDFC', 'HDFCB'};
    if (hdfcSenders.contains(upper)) return true;
    return CompiledPatterns.hdfc.dltPatterns.any((p) => p.hasMatch(upper));
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();

    if (lower.contains('reversed') || lower.contains('reversal')) {
      final match = _reversalByMerchant.firstMatch(message);
      if (match != null) {
        final merchant = cleanMerchantName(match.group(1)!.trim());
        if (merchant.isNotEmpty) return merchant;
      }
    }

    if ((lower.contains('from hdfc bank card') ||
            (lower.startsWith('spent') &&
                lower.contains('on hdfc bank card'))) &&
        lower.contains(' at ') &&
        lower.contains(' on ')) {
      final atIndex = lower.indexOf(' at ');
      int onIndex = -1;
      if (atIndex != -1) {
        final dateMatch =
            _cardSpendOnDate.firstMatch(message.substring(atIndex + 4));
        if (dateMatch != null) {
          onIndex = atIndex + 4 + dateMatch.start;
        } else {
          onIndex = lower.indexOf(' on ', atIndex + 4);
        }
      }
      if (atIndex != -1 && onIndex != -1) {
        final merchant = message
            .substring(atIndex + 4, onIndex)
            .trim()
            .replaceAll(RegExp(r'^[._]+|[._]+$'), '')
            .trim();
        if (merchant.isNotEmpty) return cleanMerchantName(merchant);
      }
    }

    if (lower.contains('txn') &&
        lower.contains('at ') &&
        lower.contains('card')) {
      final match = _txnAtMerchant.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        if (merchant.isNotEmpty) return cleanMerchantName(merchant);
      }
    }

    if (lower.contains('withdrawn')) {
      final match = _atmLocation.firstMatch(message);
      if (match != null) {
        final location = match.group(1)!.trim();
        return location.isNotEmpty
            ? 'ATM at ${cleanMerchantName(location)}'
            : 'ATM';
      }
      return 'ATM';
    }

    if (lower.contains('atm')) return 'ATM';

    if (lower.contains('card') &&
        lower.contains(' at ') &&
        _blockCcInstruction.hasMatch(lower)) {
      final match = _blockCcAtMerchant.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        String cleaned;
        if (merchant.contains('@')) {
          final vpaName = merchant.split('@').first.trim();
          cleaned = vpaName.toLowerCase().endsWith('qr')
              ? vpaName.substring(0, vpaName.length - 2)
              : vpaName;
        } else {
          cleaned = merchant;
        }
        final finalMerchant = cleanMerchantName(cleaned);
        if (finalMerchant.isNotEmpty &&
            (merchant.contains('@') || isValidMerchantName(finalMerchant))) {
          return finalMerchant;
        }
      }
    }

    if (lower.contains('netbanking')) {
      final match = _netbankingMerchant.firstMatch(message);
      if (match != null) {
        final merchant = cleanMerchantName(match.group(1)!.trim());
        if (merchant.isNotEmpty) return merchant;
      }
    }

    if (lower.contains('neft') || lower.contains('rtgs')) {
      final match = _neftCreditMerchant.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        if (merchant.isNotEmpty && !RegExp(r'^\d+$').hasMatch(merchant)) {
          return cleanMerchantName(merchant);
        }
      }
    }

    if (lower.contains('salary') && lower.contains('deposited')) {
      final salaryMatch = CompiledPatterns.hdfc.salaryPattern.firstMatch(message);
      if (salaryMatch != null) {
        return cleanMerchantName(salaryMatch.group(1)!.trim());
      }
      final simpleSalary =
          CompiledPatterns.hdfc.simpleSalaryPattern.firstMatch(message);
      if (simpleSalary != null) {
        final merchant = simpleSalary.group(1)!.trim();
        if (merchant.isNotEmpty && !RegExp(r'^\d+$').hasMatch(merchant)) {
          return cleanMerchantName(merchant);
        }
      }
    }

    if (lower.contains('info:')) {
      final match = CompiledPatterns.hdfc.infoPattern.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        if (merchant.isNotEmpty && merchant.toUpperCase() != 'UPI') {
          return cleanMerchantName(merchant);
        }
      }
    }

    if (lower.contains('vpa')) {
      if (lower.contains('from vpa') && lower.contains('credited')) {
        final match = _fromVpaUsername.firstMatch(message);
        if (match != null) {
          final vpaUsername = match.group(1)!.trim();
          if (vpaUsername.isNotEmpty) return cleanMerchantName(vpaUsername);
        }
      }
      final withName = CompiledPatterns.hdfc.vpaWithName.firstMatch(message);
      if (withName != null) {
        return cleanMerchantName(withName.group(1)!.trim());
      }
      final vpaOnly = CompiledPatterns.hdfc.vpaPattern.firstMatch(message);
      if (vpaOnly != null) {
        final vpaName = vpaOnly.group(1)!.trim();
        if (vpaName.length > 3 && !RegExp(r'^\d+$').hasMatch(vpaName)) {
          return cleanMerchantName(vpaName);
        }
      }
    }

    if (lower.contains('spent on card')) {
      final match = CompiledPatterns.hdfc.spentPattern.firstMatch(message);
      if (match != null) return cleanMerchantName(match.group(1)!.trim());
    }

    if (lower.contains('debited for')) {
      final match = CompiledPatterns.hdfc.debitForPattern.firstMatch(message);
      if (match != null) return cleanMerchantName(match.group(1)!.trim());
    }

    if (lower.contains('upi mandate')) {
      final match = CompiledPatterns.hdfc.mandatePattern.firstMatch(message);
      if (match != null) return cleanMerchantName(match.group(1)!.trim());
    }

    if (lower.contains('towards')) {
      final match = _towardsMerchant.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        if (merchant.isNotEmpty) return cleanMerchantName(merchant);
      }
    }

    if (lower.contains('for:')) {
      final match = _forColonMerchant.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        if (merchant.isNotEmpty) return cleanMerchantName(merchant);
      }
    }

    if (lower.contains('for ') && lower.contains('will be debited')) {
      final match = _forMerchant.firstMatch(message);
      if (match != null) {
        final merchant = match.group(1)!.trim();
        if (merchant.isNotEmpty) return cleanMerchantName(merchant);
      }
    }

    return super.extractMerchant(message, sender);
  }

  @override
  bool detectIsCard(String message) =>
      RegExp(r'\bblock\s?(?:p?cc|dc)\b', caseSensitive: false)
          .hasMatch(message) ||
      super.detectIsCard(message);

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (isInvestmentTransaction(lower)) return TransactionType.investment;

    if (lower.contains('reversed') || lower.contains('reversal')) {
      return TransactionType.income;
    }
    if (_blockCcInstruction.hasMatch(lower)) return TransactionType.credit;
    if (lower.contains('deposited in')) return TransactionType.income;
    if (lower.contains('spent on card') && !lower.contains('block dc')) {
      return TransactionType.credit;
    }
    if (lower.contains('payment') && lower.contains('credit card')) {
      return TransactionType.expense;
    }
    if (lower.contains('towards') && lower.contains('credit card')) {
      return TransactionType.expense;
    }
    if (lower.contains('payment successful')) return TransactionType.expense;
    if (lower.contains('sent') && lower.contains('from hdfc')) {
      return TransactionType.expense;
    }
    if (lower.contains('spent') && lower.contains('from hdfc bank card')) {
      return TransactionType.expense;
    }

    if (lower.contains('debited') ||
        lower.contains('deducted') ||
        (lower.contains('withdrawn') && !lower.contains('block cc')) ||
        (lower.contains('spent') && !lower.contains('card')) ||
        lower.contains('charged') ||
        lower.contains('paid') ||
        lower.contains('purchase')) {
      return TransactionType.expense;
    }

    if (lower.contains('credited') ||
        lower.contains('deposited') ||
        lower.contains('received') ||
        lower.contains('refund') ||
        (lower.contains('cashback') && !lower.contains('earn cashback'))) {
      return TransactionType.income;
    }

    return null;
  }

  @override
  String? extractReference(String message) {
    final hdfcPatterns = [
      CompiledPatterns.hdfc.refSimple,
      CompiledPatterns.hdfc.upiRefNo,
      CompiledPatterns.hdfc.refNo,
      CompiledPatterns.hdfc.refEnd,
    ];
    for (final pattern in hdfcPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1)!.trim();
    }
    return super.extractReference(message);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final cardX = _cardXLast4.firstMatch(message);
    if (cardX != null) return cardX.group(1);

    final plainCard = _plainCardLast4.firstMatch(message);
    if (plainCard != null) return plainCard.group(1);

    final blockCard = _blockCardLast4.firstMatch(message);
    if (blockCard != null) return blockCard.group(1);

    final bankMask = _hdfcBankAccountMask.firstMatch(message);
    if (bankMask != null) return extractLast4Digits(bankMask.group(1)!);

    final hdfcPatterns = [
      CompiledPatterns.hdfc.accountDeposited,
      CompiledPatterns.hdfc.accountFrom,
      CompiledPatterns.hdfc.accountSimple,
      CompiledPatterns.hdfc.accountGeneric,
    ];
    for (final pattern in hdfcPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return extractLast4Digits(match.group(1)!);
    }

    return null;
  }

  @override
  double? extractBalance(String message) {
    for (final pattern in [_avlBalInr, _availableBalInr, _balRs]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractBalance(message);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final balInfo = parseBalanceUpdate(smsBody);
    if (balInfo != null) {
      return ParsedTransaction(
        amount: 0.0,
        type: TransactionType.balanceUpdate,
        merchant: 'Balance Inquiry',
        reference: null,
        accountLast4: balInfo.accountLast4,
        balance: balInfo.balance,
        smsBody: smsBody,
        sender: sender,
        timestamp: timestamp,
        bankName: getBankName(),
        isFromCard: false,
        currency: getCurrency(),
      );
    }
    return super.parse(smsBody, sender, timestamp);
  }

  @override
  bool isBalanceUpdateNotification(String message) {
    final lower = message.toLowerCase();
    final hasBalanceCue = lower.contains('available balance') ||
        lower.contains('avl bal') ||
        lower.contains('account balance') ||
        lower.contains('a/c balance');
    if (!hasBalanceCue) return false;

    const verbs = [
      'debited',
      'credited',
      'withdrawn',
      'spent',
      'transferred',
      'deducted',
      'paid',
      'sent',
      'received',
    ];
    return !verbs.any(lower.contains);
  }

  @override
  BaseBalanceUpdateInfo? parseBalanceUpdate(String message) {
    if (!isBalanceUpdateNotification(message)) return null;
    final accountLast4 = extractAccountLast4(message);
    if (accountLast4 == null) return null;

    final balanceMatch = RegExp(
      r'(?:Available\s+balance|Avl\s*Bal|Account\s+balance|A/c\s+balance).*?\b(?:is|:)?\s*(?:Rs\.?|INR|₹)\s*([0-9,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (balanceMatch == null) return null;

    final balance = double.tryParse(balanceMatch.group(1)!.replaceAll(',', ''));
    if (balance == null) return null;

    return BaseBalanceUpdateInfo(
      bankName: getBankName(),
      accountLast4: accountLast4,
      balance: balance,
    );
  }

  @override
  bool isEMandateNotification(String message) {
    final lower = message.toLowerCase();
    final isUpcomingCue = lower.contains('will be debited') ||
        lower.contains('scheduled') ||
        lower.contains('will be processed') ||
        lower.contains('mandate created') ||
        lower.contains('mandate registered') ||
        lower.contains('e-mandate') ||
        lower.contains('emandate');
    if (!isUpcomingCue) return false;

    final hasCompletedDebit = (lower.contains('has been debited') ||
            (lower.contains('debited') && !lower.contains('will be debited'))) &&
        !lower.contains('mandate created') &&
        !lower.contains('mandate registered');
    if (hasCompletedDebit) return false;

    return lower.contains('e-mandate') ||
        lower.contains('emandate') ||
        lower.contains('upi mandate') ||
        lower.contains('nach mandate') ||
        lower.contains('umn') ||
        lower.contains('umrn');
  }

  @override
  bool isFutureDebitNotification(String message) {
    final lower = message.toLowerCase();
    return (lower.contains('will be debited') ||
            lower.contains('will be deducted') ||
            lower.contains('standing instruction')) &&
        !lower.contains('has been debited');
  }

  @override
  bool isTransactionMessage(String message) {
    if (isEMandateNotification(message)) return false;
    if (isFutureDebitNotification(message)) return false;

    final lower = message.toLowerCase();
    if (lower.contains('nach mandate') &&
        lower.contains('received') &&
        lower.contains('for processing')) {
      return false;
    }
    if (lower.contains('bill alert') ||
        (lower.contains('bill') && lower.contains('is due on'))) {
      return false;
    }
    if (lower.contains('payment alert') && !lower.contains('will be')) {
      return true;
    }
    if (lower.contains('to pay, download')) return false;
    if (lower.contains('received towards your credit card')) return false;
    if (lower.contains('payment') &&
        lower.contains('credited to your card')) {
      return false;
    }
    if (isNonTransactionMessage(message)) return false;

    const keywords = [
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'spent',
      'received',
      'transferred',
      'paid',
      'sent',
      'deducted',
      'txn',
      'used on',
      'refund',
      'reversed',
      'reversal',
      'payment successful',
    ];
    if (keywords.any(lower.contains)) return true;

    return _pixelPlayUpiPattern.hasMatch(lower);
  }

  HDFCEMandateInfo? parseEMandateSubscription(String message) {
    if (!isEMandateNotification(message)) return null;

    double? amount;
    for (final pattern in [
      RegExp(r'Rs\.?\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
      RegExp(r'INR\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        amount = double.tryParse(match.group(1)!.replaceAll(',', ''));
        if (amount != null) break;
      }
    }
    if (amount == null) return null;

    var merchant = 'Unknown Subscription';
    for (final pattern in [
      RegExp(
          r'towards\s+([^.\n]+?)(?:\s+e-?mandate|\s+mandate|\s+UMN|\s+UMRN|\s+from|\s+A/c|\s+ID:|\s+Alert:|\s*\.|$)',
          caseSensitive: false),
      RegExp(
          r'for\s+([^.\n]+?)(?:\s+mandate|\s+will\s+be|\s+ID:|\s+Act:|\s*\.|$)',
          caseSensitive: false),
      RegExp(r'Info:\s*([^.\n]+?)(?:\s*$)', caseSensitive: false),
      RegExp(r'To\s+([^.\n]+?)(?:\s+UPI|,|$)', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final m = cleanMerchantName(match.group(1)!.trim());
        if (isValidMerchantName(m) && m.length > 2) {
          merchant = m;
          break;
        }
      }
    }

    String? nextDeductionDate;
    for (final pattern in [
      RegExp(r'on\s+(\d{2}-\w{3}-\d{2,4})', caseSensitive: false),
      RegExp(r'date[:\s]+(\d{2}/\d{2}/\d{2,4})', caseSensitive: false),
      RegExp(r'(\d{2}-\d{2}-\d{4})', caseSensitive: false),
      RegExp(r'(\d{2}/\d{2}/\d{2,4})', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        nextDeductionDate = match.group(1);
        break;
      }
    }

    String? umn;
    for (final pattern in [
      RegExp(r'UMN[:\s]+([^.\s]+)', caseSensitive: false),
      RegExp(r'UMRN[:\s]+([^.\s]+)', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        umn = match.group(1);
        break;
      }
    }

    return HDFCEMandateInfo(
      amount: amount,
      nextDeductionDate: nextDeductionDate,
      merchant: merchant,
      umn: umn,
      accountLast4: extractAccountLast4(message),
    );
  }

  HDFCEMandateInfo? parseFutureDebit(String message) {
    if (!isFutureDebitNotification(message)) return null;

    double? amount;
    for (final pattern in [
      RegExp(r'Rs\.?\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
      RegExp(r'INR\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        amount = double.tryParse(match.group(1)!.replaceAll(',', ''));
        if (amount != null) break;
      }
    }
    if (amount == null) return null;

    var merchant = 'Unknown Subscription';
    for (final pattern in [
      RegExp(
          r'for\s+([^.\n]+?)(?:\s+mandate|\s+will\s+be|\s+ID:|\s+Act:|\s*\.|$)',
          caseSensitive: false),
      RegExp(
          r'towards\s+([^.\n]+?)(?:\s+e-?mandate|\s+mandate|\s+UMN|\s+UMRN|\s+from|\s+A/c|\s+ID:|\s*\.|$)',
          caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final m = cleanMerchantName(match.group(1)!.trim());
        if (isValidMerchantName(m) && m.length > 2) {
          merchant = m;
          break;
        }
      }
    }

    String? nextDeductionDate;
    for (final pattern in [
      RegExp(r'on\s+(\d{2}-\w{3}-\d{2,4})', caseSensitive: false),
      RegExp(r'on\s+(\d{2}/\d{2}/\d{2,4})', caseSensitive: false),
      RegExp(r'(\d{2}-\d{2}-\d{4})', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        nextDeductionDate = match.group(1);
        break;
      }
    }

    return HDFCEMandateInfo(
      amount: amount,
      nextDeductionDate: nextDeductionDate,
      merchant: merchant,
      umn: null,
      accountLast4: extractAccountLast4(message),
    );
  }
}

/// Parser for ICICI Bank SMS messages.
class ICICIBankParser extends BankParser {
  static const String _spendAmount = r'(?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2})';
  static final RegExp _cardSpend = RegExp(
    r'^\s*[A-Z]{3}\s+' +
        _spendAmount +
        r'\s+spent\s+using\s+ICICI\s+Bank\s+Card\s+[X*]*([0-9]{4})(?!\d)',
    caseSensitive: false,
  );
  static final RegExp _cardDebit = RegExp(
    r'^\s*Dear\s+Customer,\s*[A-Z]{3}\s+' +
        _spendAmount +
        r'\s+is\s+debited\s+on\s+ICICI\s+Bank\s+Credit\s+Card\s+[X*]*([0-9]{4})(?!\d)',
    caseSensitive: false,
  );
  static final RegExp _availableCreditLabel = RegExp(
    r'\b(?:Avl|Available)\s+Limit\s*:',
    caseSensitive: false,
  );
  static final RegExp _monthAbbreviation =
      RegExp(r'^(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)$');

  @override
  String getBankName() => 'ICICI Bank';

  @override
  bool canHandle(String sender) {
    return sender.toUpperCase().contains('ICICI');
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    if (!isTransactionMessage(smsBody)) return null;
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    final transferAccounts = _extractTransferAccounts(smsBody);
    final type = transferAccounts != null
        ? TransactionType.transfer
        : extractTransactionType(smsBody);
    if (type == null) return null;

    final currency = _extractCurrencyFromMessage(smsBody) ?? 'INR';
    final availableLimit =
        type == TransactionType.credit ? extractAvailableLimit(smsBody) : null;
    final merchant = transferAccounts != null
        ? _labelTransferRail(smsBody)
        : extractMerchant(smsBody, sender);
    final account = transferAccounts?.$1 ?? extractAccountLast4(smsBody);
    final card = _cardSpend.firstMatch(smsBody)?.group(1) ??
        _cardDebit.firstMatch(smsBody)?.group(1);
    final reportedCredit = (type == TransactionType.credit &&
            amount > 0 &&
            card != null &&
            card == account)
        ? labeledCardAvailability(smsBody, _availableCreditLabel, 'INR')
        : null;

    return ParsedTransaction(
      amount: amount,
      type: type,
      merchant: merchant,
      reference: extractReference(smsBody),
      accountLast4: account,
      balance: extractBalance(smsBody),
      creditLimit: availableLimit,
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: detectIsCard(smsBody),
      currency: currency,
      accountCurrency: currency != 'INR' ? 'INR' : null,
      fromAccount: transferAccounts?.$1,
      toAccount: transferAccounts?.$2,
      reportedAvailableCredit: reportedCredit,
    );
  }

  String _labelTransferRail(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('imps')) return 'IMPS Transfer';
    if (lower.contains('neft')) return 'NEFT Transfer';
    return 'Account Transfer';
  }

  (String, String)? _extractTransferAccounts(String message) {
    final debitedMatch = RegExp(
      r'Acct\s+([X*\d]+)\s+(?:is\s+)?debited',
      caseSensitive: false,
    ).firstMatch(message);
    final creditedMatch = RegExp(
      r'Acct\s+([X*\d]+)\s+(?:is\s+)?credited',
      caseSensitive: false,
    ).firstMatch(message);

    if (debitedMatch == null || creditedMatch == null) return null;

    final fromAcct = extractLast4Digits(debitedMatch.group(1)!);
    final toAcct = extractLast4Digits(creditedMatch.group(1)!);
    if (fromAcct == null ||
        fromAcct.trim().isEmpty ||
        toAcct == null ||
        toAcct.trim().isEmpty ||
        fromAcct == toAcct) {
      return null;
    }
    return (fromAcct, toAcct);
  }

  String? _extractCurrencyFromMessage(String message) {
    final match = RegExp(
      r'([A-Z]{3})\s+(?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2})\s+(?:spent|is\s+debited)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      final currency = match.group(1)!.toUpperCase();
      if (currency.length == 3 && !_monthAbbreviation.hasMatch(currency)) {
        return currency;
      }
    }
    return null;
  }

  @override
  double? extractAmount(String message) {
    final patterns = [
      RegExp(
          r'[A-Z]{3}\s+((?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2}))\s+(?:spent|is\s+debited)',
          caseSensitive: false),
      RegExp(
          r'(?:Rs\.?|INR)\s+((?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2}))\s+spent',
          caseSensitive: false),
      RegExp(r'debited\s+with\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'debited\s+for\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'credited\s+with\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'credited:\s*Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();

    final infoColonMatch = RegExp(
      r'\bInfo[:\-]\s*(.+?)\.\s+(?:The\s+)?(?:Available|Avl|Call|Not\s+you)\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (infoColonMatch != null) {
      final merchant = cleanMerchantName(infoColonMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final neftMatch = RegExp(
      r'Info\s+NEFT-[A-Za-z0-9]+-(.+?)(?:\.|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (neftMatch != null) {
      final merchant = cleanMerchantName(neftMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (RegExp(r'Info\s+INF\*[^*]+\*[^*]*SAL[^.]*', caseSensitive: false)
        .hasMatch(message)) {
      return 'Salary';
    }

    if (lower.contains('nfscash wdl') ||
        lower.contains('nfs cash wdl') ||
        lower.contains('nfs*cash wdl') ||
        lower.contains('cash wdl') ||
        lower.contains('nfscash')) {
      return 'Cash Withdrawal';
    }

    if (RegExp(r'\bCAM\*[A-Za-z0-9]+\*?', caseSensitive: false)
        .hasMatch(message)) {
      return 'ATM Withdrawal';
    }

    final infoBilMatch = RegExp(
      r'InfoBIL\*(.+?)(?=\.|\s*Av[bl]\s*Bal|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (infoBilMatch != null) {
      final merchant = cleanMerchantName(infoBilMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final cardMatch = RegExp(
      r'on\s+\d{1,2}-\w{3}-\d{2}\s+(?:at|on)\s+([^.]+?)(?:\.|\s+Avl|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (cardMatch != null) {
      final merchant = cleanMerchantName(cardMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiMatch = RegExp(
      r'for\s+UPI-\d+-([A-Za-z][\w\s]*?)(?:\.|$|\s+To\s)',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiMatch != null) {
      final merchant = cleanMerchantName(upiMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final achMatch = RegExp(
      r'Info\s+(?:ACH|NACH)\*([^*]+)\*',
      caseSensitive: false,
    ).firstMatch(message);
    if (achMatch != null) {
      final company = cleanMerchantName(achMatch.group(1)!.trim());
      return '$company Dividend';
    }

    final towardsMatch = RegExp(
      r'towards\s+([^.\n]+?)\s+for',
      caseSensitive: false,
    ).firstMatch(message);
    if (towardsMatch != null) {
      final merchant = cleanMerchantName(towardsMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final fromUpiMatch = RegExp(
      r'from\s+([^.\n]+?)\.\s*UPI',
      caseSensitive: false,
    ).firstMatch(message);
    if (fromUpiMatch != null) {
      final merchant = cleanMerchantName(fromUpiMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final creditedMatch = RegExp(
      r';\s*([^.\n]+?)\s+credited\.\s*UPI',
      caseSensitive: false,
    ).firstMatch(message);
    if (creditedMatch != null) {
      final merchant = cleanMerchantName(creditedMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (lower.contains('info by cash')) return 'Cash Deposit';

    if (lower.contains('autopay')) {
      if (lower.contains('google play')) return 'Google Play Store';
      if (lower.contains('netflix')) return 'Netflix';
      if (lower.contains('spotify')) return 'Spotify';
      if (lower.contains('amazon prime')) return 'Amazon Prime';
      if (lower.contains('disney') || lower.contains('hotstar')) {
        return 'Disney+ Hotstar';
      }
      if (lower.contains('youtube')) return 'YouTube Premium';
      return 'AutoPay Subscription';
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final patterns = [
      RegExp(r'ICICI\s+Bank\s+Card\s+([X*\d]+)', caseSensitive: false),
      RegExp(r'ICICI\s+Bank\s+Credit\s+Card\s+([X*\d]+)',
          caseSensitive: false),
      RegExp(r'ICICI\s+Bank\s+Account\s+([X*\d]+)', caseSensitive: false),
      RegExp(r'ICICI\s+Bank\s+Acct\s+([X*\d]+)', caseSensitive: false),
      RegExp(r'ICICI\s+Bank\s+Acc\s+([X*\d]+)', caseSensitive: false),
      RegExp(r'Acct\s+([X*\d]+)(?:\s|$|[,;.])', caseSensitive: false),
      RegExp(r'Acc\s+([X*\d]+)(?:\s|$|[,;.])', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return extractLast4Digits(match.group(1)!);
    }
    return null;
  }

  @override
  double? extractBalance(String message) {
    final patterns = [
      RegExp(r'Available\s+Balance\s+is\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Av[lb]\s+Bal\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Updated\s+Bal[:\s]+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractBalance(message);
  }

  @override
  String? extractReference(String message) {
    final patterns = [
      RegExp(r'IMPS:([A-Za-z0-9]+)', caseSensitive: false),
      RegExp(r'RRN\s+([A-Za-z0-9]+)', caseSensitive: false),
      RegExp(r'UPI:([A-Za-z0-9]+)', caseSensitive: false),
      RegExp(r'transaction\s+reference\s+no\.?([A-Z0-9]+)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1);
    }
    return super.extractReference(message);
  }

  @override
  bool isTransactionMessage(String message) {
    if (isNonTransactionMessage(message)) return false;
    final lower = message.toLowerCase();

    if (lower.contains('cash deposit transaction') &&
        lower.contains('has been completed')) {
      return false;
    }
    if (lower.contains('has been received on your icici bank credit card')) {
      return false;
    }

    const keywords = [
      'debited with',
      'debited for',
      'credited with',
      'credited:',
      'autopay',
      'your account has been',
      'inr',
      'spent using',
    ];
    if (keywords.any(lower.contains)) return true;

    return super.isTransactionMessage(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if ((lower.contains('icici bank credit card') ||
            (lower.contains('icici bank card') && lower.contains('spent'))) &&
        (lower.contains('spent') || lower.contains('debited'))) {
      return TransactionType.credit;
    }
    if (lower.contains('info by cash')) return TransactionType.income;
    return super.extractTransactionType(message);
  }
}

/// UPI-Mandate information for SBI Bank.
class SBIUPIMandateInfo implements MandateInfo {
  @override
  final double amount;
  @override
  final String? nextDeductionDate;
  @override
  final String merchant;
  @override
  final String? umn;
  @override
  final String? accountLast4;

  @override
  String get dateFormat => 'dd-MMM-yy';

  SBIUPIMandateInfo({
    required this.amount,
    required this.nextDeductionDate,
    required this.merchant,
    required this.umn,
    this.accountLast4,
  });
}

/// Parser for State Bank of India (SBI) SMS messages.
class SBIBankParser extends BankParser {
  static final RegExp _nonAscii = RegExp(r'[^\x00-\x7F]');
  static final RegExp _verifiedCardPurchase = RegExp(
    r'^\s*Rs\.?\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?\s+spent\s+on\s+your\s+SBI\s+Credit\s+Card\s+ending\s+(?:with\s+)?[0-9]{4}\b',
    caseSensitive: false,
  );
  static final RegExp _reportedLimitLabel = RegExp(
    r'(?:^|\.\s*)(?:Your\s+)?available\s+limit\s+is\b',
    caseSensitive: false,
  );
  static final RegExp _reportedRupeeLimit = RegExp(
    r'\s*Rs\.?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)(?![\d,]|\.\d)(?:\s*$|\.\s*(?:$|If\s+not\s+done\s+by\s+you\b))',
    caseSensitive: false,
  );
  static final RegExp _txnNumberAmount = RegExp(
    r'transaction\s+number\s+\d+\s+for\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _paymentOfAmount = RegExp(
    r'payment\s+of\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _spentAmount = RegExp(
    r'Rs\.?\s*([0-9,]+(?:\.\d{2})?)\s+spent',
    caseSensitive: false,
  );
  static final RegExp _upiDebitedByAmount = RegExp(
    r'debited\s+by\s+(\d+(?:,\d{3})*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final RegExp _upiCreditedByAmount = RegExp(
    r'credited\s+by\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final RegExp _rsDebitedAmount = RegExp(
    r'Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)\s+(?:has\s+been\s+)?debited',
    caseSensitive: false,
  );
  static final RegExp _inrDebitedAmount = RegExp(
    r'INR\s*(\d+(?:,\d{3})*(?:\.\d{2})?)\s+(?:has\s+been\s+)?debited',
    caseSensitive: false,
  );
  static final RegExp _rsCreditedAmount = RegExp(
    r'Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)\s+(?:has\s+been\s+)?credited',
    caseSensitive: false,
  );
  static final RegExp _inrCreditedAmount = RegExp(
    r'INR\s*(\d+(?:,\d{3})*(?:\.\d{2})?)\s+(?:has\s+been\s+)?credited',
    caseSensitive: false,
  );
  static final RegExp _withdrawnAmount = RegExp(
    r'withdrawn\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _transferredAmount = RegExp(
    r'transferred\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _upiPaidToAmount = RegExp(
    r'paid\s+to\s+[\w.-]+@[\w]+\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _atmWithdrawalAmount = RegExp(
    r'ATM\s+withdrawal\s+of\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _yonoCashAmount = RegExp(
    r'Yono\s+Cash\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
    caseSensitive: false,
  );

  @override
  String getBankName() => 'State Bank of India';

  @override
  bool canHandle(String sender) {
    return sender.toUpperCase().contains('SBI');
  }

  bool _isCreditCardMessage(String sender, String message) {
    final upper = sender.toUpperCase();
    return upper.contains('SBICRD') ||
        upper.contains('SBI CARDS') ||
        message.toLowerCase().contains('credit card');
  }

  String? _extractCreditCardLast4(String message) {
    for (final pattern in [
      RegExp(r'ending\s+with\s+(\d{4})', caseSensitive: false),
      RegExp(r'ending\s+(\d{4})', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1);
    }
    return null;
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final unicodeBody = smsBody;
    final normalizedBody = unicodeBody.replaceAll(_nonAscii, '');

    final parsed = super.parse(normalizedBody, sender, timestamp);
    if (parsed == null) return null;

    if (_isCreditCardMessage(sender, normalizedBody)) {
      final cardLast4 =
          _extractCreditCardLast4(normalizedBody) ?? parsed.accountLast4;
      final creditLimit =
          extractAvailableLimit(normalizedBody) ?? parsed.creditLimit;

      final lower = normalizedBody.toLowerCase();
      final TransactionType transactionType;
      if (lower.contains('payment of') &&
          lower.contains('credited to your sbi credit card')) {
        transactionType = TransactionType.income;
      } else if (lower.contains('spent on') || lower.contains('spent')) {
        transactionType = TransactionType.credit;
      } else {
        transactionType = TransactionType.credit;
      }

      final merchant = lower.contains('via bbps')
          ? 'BBPS Payment'
          : (_extractCreditCardMerchant(normalizedBody) ?? parsed.merchant);

      return parsed.copyWith(
        accountLast4: cardLast4,
        type: transactionType,
        merchant: merchant ?? parsed.merchant,
        creditLimit: creditLimit,
        isFromCard: true,
        reportedAvailableCredit:
            (transactionType == TransactionType.credit && parsed.amount > 0)
                ? _reportedAvailability(unicodeBody)
                : null,
      );
    }

    return parsed;
  }

  ParsedAvailableCredit? _reportedAvailability(String message) {
    if (!_verifiedCardPurchase.hasMatch(message)) return null;
    final labels = _reportedLimitLabel.allMatches(message).take(2).toList();
    if (labels.length != 1) return null;
    final label = labels.first;
    final value =
        _reportedRupeeLimit.matchAsPrefix(message, label.end);
    if (value == null) return null;
    return groupedCardAvailability(value.group(1)!, 'INR');
  }

  String? _extractCreditCardMerchant(String message) {
    final match = RegExp(
      r'at\s+([A-Za-z0-9\s&._-]+?)\s+on\s+\d',
      caseSensitive: false,
    ).firstMatch(message);
    if (match != null) {
      final merchant = cleanMerchantName(match.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }
    return null;
  }

  @override
  double? extractAvailableLimit(String message) {
    for (final pattern in [
      RegExp(r'available\s+limit\s+is\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Your\s+available\s+limit\s+is\s+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
          caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAvailableLimit(message);
  }

  @override
  double? extractAmount(String message) {
    final patterns = [
      _txnNumberAmount,
      _paymentOfAmount,
      _spentAmount,
      _upiDebitedByAmount,
      _upiCreditedByAmount,
      _rsDebitedAmount,
      _inrDebitedAmount,
      _rsCreditedAmount,
      _inrCreditedAmount,
      _withdrawnAmount,
      _transferredAmount,
      _upiPaidToAmount,
      _atmWithdrawalAmount,
      _yonoCashAmount,
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAmount(message);
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('withdrawn') ||
        lower.contains('transferred') ||
        lower.contains('paid to') ||
        lower.contains('atm withdrawal') ||
        lower.contains('by sbi debit card')) {
      return TransactionType.expense;
    }
    return super.extractTransactionType(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final doneAt = RegExp(
      r'done\s+at\s+([^.\n]+?)(?:\s+on\s+|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (doneAt != null) {
      final location = cleanMerchantName(doneAt.group(1)!.trim());
      if (isValidMerchantName(location)) return location;
    }

    final trf = RegExp(
      r'trf\s+to\s+([^.\n]+?)(?:\s+Ref|\s+ref|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (trf != null) {
      final merchant = cleanMerchantName(trf.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final transferFrom = RegExp(
      r'transfer\s+from\s+([^.\n]+?)(?:\s+Ref|\s+ref|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (transferFrom != null) {
      final merchant = cleanMerchantName(transferFrom.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    final upiPaid = RegExp(
      r'paid\s+to\s+([\w.-]+)@[\w]+',
      caseSensitive: false,
    ).firstMatch(message);
    if (upiPaid != null) {
      final merchant = cleanMerchantName(upiPaid.group(1)!);
      if (isValidMerchantName(merchant)) return merchant;
    }

    final yonoAtm = RegExp(
      r'w/d@SBI\s+ATM\s+([A-Z0-9]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (yonoAtm != null) {
      return 'YONO Cash ATM - ${yonoAtm.group(1)}';
    }

    final atm = RegExp(
      r'ATM\s+(?:withdrawal\s+)?(?:at\s+)?([^.\n]+?)(?:\s+on|\s+Avl)',
      caseSensitive: false,
    ).firstMatch(message);
    if (atm != null) {
      final location = cleanMerchantName(atm.group(1)!);
      if (isValidMerchantName(location)) return 'ATM - $location';
    }

    final neft = RegExp(
      r'(?:NEFT|IMPS|RTGS)[^:]*:\s*([^.\n]+?)(?:\s+Ref|\s+on|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (neft != null) {
      final merchant = cleanMerchantName(neft.group(1)!);
      if (isValidMerchantName(merchant)) return merchant;
    }

    return super.extractMerchant(message, sender);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    final debitCard = RegExp(
      r'by\s+SBI\s+Debit\s+Card\s+([\w\-]+)',
      caseSensitive: false,
    ).firstMatch(message);
    if (debitCard != null) return extractLast4Digits(debitCard.group(1)!);

    final p1 = RegExp(r'A/c\s+([X*\d]+)', caseSensitive: false)
        .firstMatch(message);
    if (p1 != null) return extractLast4Digits(p1.group(1)!);

    final p2 = RegExp(r'A/c\s+ending\s+(\d{4})', caseSensitive: false)
        .firstMatch(message);
    if (p2 != null) return p2.group(1);

    final p3 = RegExp(r'a/c\s+no\.?\s+([X*\d]+)', caseSensitive: false)
        .firstMatch(message);
    if (p3 != null) return extractLast4Digits(p3.group(1)!);

    return null;
  }

  @override
  double? extractBalance(String message) {
    final patterns = [
      RegExp(
          r'Your\s+updated\s+available\s+balance\s+is\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Avl\s+Bal\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Available\s+Balance:?\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
          caseSensitive: false),
      RegExp(r'Bal:?\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
          caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractBalance(message);
  }

  @override
  String? extractReference(String message) {
    final patterns = [
      RegExp(r'transaction\s+number\s+([\w\-]+)', caseSensitive: false),
      RegExp(r'Ref\s+No\.?\s*(\w+)', caseSensitive: false),
      RegExp(r'Txn#\s*(\w+)', caseSensitive: false),
      RegExp(r'transaction\s+ID:?\s*(\w+)', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) return match.group(1);
    }
    return super.extractReference(message);
  }

  @override
  bool isTransactionMessage(String message) {
    final normalizedMessage = message.replaceAll(_nonAscii, '');
    final lower = normalizedMessage.toLowerCase();

    if (lower.contains('e-statement of sbi credit card')) return false;
    if (lower.contains('is due for')) return false;
    if (lower.contains('bill pay alert') ||
        lower.contains('fetch and pay bill')) {
      return false;
    }
    if (lower.contains('sbi card application') ||
        lower.contains('process your app.no') ||
        lower.contains('track your application status')) {
      return false;
    }
    if (lower.contains('credited to beneficiary')) return false;
    if (lower.contains('retention of funds')) return false;
    if (isEMandateNotification(normalizedMessage) ||
        isUPIMandateNotification(normalizedMessage)) {
      return false;
    }

    if (lower.contains('by sbi debit card')) return true;
    if (lower.contains('spent') && lower.contains('credit card')) return true;

    return super.isTransactionMessage(normalizedMessage);
  }

  bool isUPIMandateNotification(String message) {
    final lower = message.toLowerCase();
    return lower.contains('upi-mandate') ||
        lower.contains('upi mandate') ||
        (lower.contains('mandate') &&
            lower.contains('created') &&
            lower.contains('upi'));
  }

  SBIUPIMandateInfo? parseUPIMandateSubscription(String message) {
    if (!isUPIMandateNotification(message) &&
        !isEMandateNotification(message)) {
      return null;
    }

    double? amount;
    for (final pattern in [
      RegExp(r'Rs\.?\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
      RegExp(r'INR\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        amount = double.tryParse(match.group(1)!.replaceAll(',', ''));
        if (amount != null) break;
      }
    }
    if (amount == null) return null;

    var merchant = 'Unknown Subscription';
    for (final pattern in [
      RegExp(
          r'towards\s+([^.\n]+?)(?:\s+e-?mandate|\s+mandate|\s+UMN|\s+UMRN|\s+from|\s+A/c|\s+ID:|\s+Alert:|\s*\.|$)',
          caseSensitive: false),
      RegExp(r'for\s+([^.\n]+?)(?:\s+ID:|\s+Act:|\s*\.|$)',
          caseSensitive: false),
      RegExp(r'mandate\s+created\s+for\s+([^.\n]+?)(?:\s+UMN|\s+of|\s*\.|$)',
          caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final m = cleanMerchantName(match.group(1)!.trim());
        if (isValidMerchantName(m)) {
          merchant = m;
          break;
        }
      }
    }

    String? nextDeductionDate;
    for (final pattern in [
      RegExp(r'on\s+(\d{2}-\w{3}-\d{2,4})', caseSensitive: false),
      RegExp(r'date[:\s]+(\d{2}/\d{2}/\d{2,4})', caseSensitive: false),
      RegExp(r'(\d{2}-\d{2}-\d{4})', caseSensitive: false),
    ]) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        nextDeductionDate = match.group(1);
        break;
      }
    }

    final umn = RegExp(r'UMN[:\s]+([^.\s]+)', caseSensitive: false)
        .firstMatch(message)
        ?.group(1);

    return SBIUPIMandateInfo(
      amount: amount,
      nextDeductionDate: nextDeductionDate,
      merchant: merchant,
      umn: umn,
      accountLast4: extractAccountLast4(message),
    );
  }
}

/// E-Mandate information for Federal Bank.
class FederalEMandateInfo implements MandateInfo {
  @override
  final double amount;
  @override
  final String? nextDeductionDate;
  @override
  final String merchant;
  @override
  final String? umn;

  @override
  String? get accountLast4 => null;

  @override
  String get dateFormat => 'dd-MM-yyyy';

  FederalEMandateInfo({
    required this.amount,
    required this.nextDeductionDate,
    required this.merchant,
    required this.umn,
  });
}

/// Parser for Federal Bank SMS messages.
class FederalBankParser extends BankParser {
  @override
  String getBankName() => 'Federal Bank';

  @override
  bool canHandle(String sender) {
    final normalized = sender.toUpperCase();
    return normalized.contains('FEDBNK') ||
        normalized.contains('FEDERAL') ||
        normalized.contains('FEDFIB') ||
        normalized.contains('FEDSMS') ||
        normalized.contains('FEDSCP');
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    if (_isBalanceInquiryMessage(smsBody)) {
      return _parseBalanceInquiry(smsBody, sender, timestamp);
    }
    return super.parse(smsBody, sender, timestamp);
  }

  bool _isBalanceInquiryMessage(String message) {
    return message.toLowerCase().contains('your available balance for a/c');
  }

  ParsedTransaction? _parseBalanceInquiry(
      String message, String sender, int timestamp) {
    final match = RegExp(
      r'([A-Z]{2,3}\d{4})\s+is\s+INR\s+([0-9,]+(?:\.\d{1,2})?)(?=[,.]|\s+\.)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match == null) return null;

    final accountNumber = match.group(1)!;
    final balanceStr = match.group(2)!.replaceAll(',', '');

    final balanceArea = RegExp(
          r'([A-Z]{2,3}\d{4})\s+is\s+INR\s+[0-9,x.]+',
          caseSensitive: false,
        ).firstMatch(message)?.group(0) ??
        '';
    if (balanceArea.toLowerCase().contains('x')) return null;

    final balance = double.tryParse(balanceStr);
    if (balance == null) return null;

    return ParsedTransaction(
      amount: 0.0,
      type: TransactionType.balanceUpdate,
      merchant: 'Balance Inquiry',
      reference: null,
      accountLast4: accountNumber.length >= 4
          ? accountNumber.substring(accountNumber.length - 4)
          : accountNumber,
      balance: balance,
      smsBody: message,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: false,
      currency: 'INR',
    );
  }

  bool detectIsCreditCard(String message) {
    return message.toLowerCase().contains('credit card');
  }

  @override
  bool detectIsCard(String message) {
    final lower = message.toLowerCase();
    if (detectIsCreditCard(message)) return true;
    if (lower.contains('debit card')) return true;
    if (lower.contains('card xx**') || lower.contains('card ending with')) {
      return true;
    }
    if (RegExp(r'inr\s+[\d,]+(?:\.\d{2})?\s+spent').hasMatch(lower)) {
      return true;
    }
    if (lower.contains(' spent ') &&
        lower.contains(' at ') &&
        lower.contains(' on ')) {
      return true;
    }
    if ((lower.contains('e-mandate') || lower.contains('payment of')) &&
        (lower.contains('federal bank debit card') ||
            lower.contains('federal bank credit card'))) {
      return true;
    }
    if (lower.contains('via upi') || lower.contains('to vpa')) return false;
    if (lower.contains('atm') ||
        (lower.contains('withdrawn') && !lower.contains('card'))) {
      return false;
    }
    if (lower.contains('via imps') ||
        lower.contains('via neft') ||
        lower.contains('via rtgs')) {
      return false;
    }
    return false;
  }

  @override
  double? extractAmount(String message) {
    final patterns = [
      RegExp(r'₹\s*([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
      RegExp(r'INR\s+([0-9,]+(?:\.\d{2})?)\s+spent', caseSensitive: false),
      RegExp(r"you've received INR\s+([0-9,]+(?:\.\d{2})?)",
          caseSensitive: false),
      RegExp(r'Rs\s+([0-9,]+(?:\.\d{2})?)\s+debited', caseSensitive: false),
      RegExp(r'Rs\s+([0-9,]+(?:\.\d{2})?)\s+sent', caseSensitive: false),
      RegExp(r'Rs\s+([0-9,]+(?:\.\d{2})?)\s+credited', caseSensitive: false),
      RegExp(r'has\s+received\s+Rs\s+([0-9,]+(?:\.\d{2})?)\s+from',
          caseSensitive: false),
      RegExp(r'withdrawn\s+Rs\s+([0-9,]+(?:\.\d{2})?)', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return double.tryParse(match.group(1)!.replaceAll(',', ''));
      }
    }
    return super.extractAmount(message);
  }

  @override
  String? extractMerchant(String message, String sender) {
    final lower = message.toLowerCase();
    if (lower.contains('withdrawn')) return 'Cash Withdrawal';

    final hasReceivedMatch = RegExp(
      r'^([A-Z][A-Za-z0-9\s]+?)\s+has\s+received\s+Rs',
      caseSensitive: false,
    ).firstMatch(message);
    if (hasReceivedMatch != null) {
      final merchant = cleanMerchantName(hasReceivedMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (lower.contains('credited to your a/c') && lower.contains('via imps')) {
      return 'IMPS Credit';
    }

    if (detectIsCard(message) && lower.contains(' at ')) {
      final scapiaMatch = RegExp(
        r'\bat\s+([^\n]+?)\s+on\s+your\b',
        caseSensitive: false,
      ).firstMatch(message);
      if (scapiaMatch != null) {
        final captured = scapiaMatch.group(1)!.trim();
        if (captured.contains('@')) {
          final handle = captured.split('@').first.trim();
          if (handle.isNotEmpty) return handle;
        }
        final merchant = cleanMerchantName(captured);
        if (isValidMerchantName(merchant)) {
          final cleaned = merchant
              .replaceAll(
                RegExp(r'\s+(limited|ltd|pvt\s+ltd|private\s+limited)$',
                    caseSensitive: false),
                '',
              )
              .trim();
          return cleaned.isEmpty ? merchant : cleaned;
        }
      }

      final creditCardMatch = RegExp(
        r'at\s+([^.\n]+?)\s+on\s+\d',
        caseSensitive: false,
      ).firstMatch(message);
      if (creditCardMatch != null) {
        final merchant = cleanMerchantName(creditCardMatch.group(1)!.trim());
        if (isValidMerchantName(merchant)) {
          final cleaned = merchant
              .replaceAll(
                RegExp(r'\s+(limited|ltd|pvt\s+ltd|private\s+limited)$',
                    caseSensitive: false),
                '',
              )
              .trim();
          return cleaned.isEmpty ? merchant : cleaned;
        }
      }
    }

    if (lower.contains('e-mandate') || lower.contains('payment of')) {
      final emandateMatch = RegExp(
        r'payment of\s+[^.]+?\s+for\s+([^.\n]+?)\s+via\s+e-mandate',
        caseSensitive: false,
      ).firstMatch(message);
      if (emandateMatch != null) {
        final merchant = cleanMerchantName(emandateMatch.group(1)!.trim());
        if (isValidMerchantName(merchant)) return merchant;
      }

      if (RegExp(
        r'payment via e-mandate\s+declined\s+for\s+ID:\s*[^.]+?\s+on\s+Federal Bank\s+Debit Card\s+\d+',
        caseSensitive: false,
      ).hasMatch(message)) {
        return 'E-Mandate Declined';
      }
    }

    if (lower.contains('vpa')) {
      final vpaMatch = RegExp(
        r'to\s+VPA\s+([^\s]+?)(?:\.\s*Ref\s+No|\s*Ref\s+No|$)',
        caseSensitive: false,
      ).firstMatch(message);
      if (vpaMatch != null) {
        return _parseUPIMerchant(vpaMatch.group(1)!.trim());
      }
    }

    final viaUpiMatch = RegExp(
      r'\bvia\s+UPI\s+to\s+(\S+@\S*?)\.?\s+Ref\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (viaUpiMatch != null) {
      return _parseUPIMerchant(viaUpiMatch.group(1)!);
    }

    final toMatch = RegExp(
      r'to\s+([^.\n]+?)(?:\.\s*Ref|Ref\s+No|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (toMatch != null) {
      final merchant = toMatch.group(1)!.trim();
      if (!merchant.toLowerCase().contains('vpa')) {
        final cleaned = cleanMerchantName(merchant);
        if (isValidMerchantName(cleaned)) return cleaned;
      }
    }

    if (lower.contains("you've received")) {
      final sentByMatch = RegExp(
        r'It was sent by\s+([^.\n]+?)(?:\s+on|$)',
        caseSensitive: false,
      ).firstMatch(message);
      if (sentByMatch != null) {
        final senderName = sentByMatch.group(1)!.trim();
        if (RegExp(r'^0+$').hasMatch(senderName) || senderName.length <= 4) {
          return 'Bank Transfer';
        }
        final merchant = cleanMerchantName(senderName);
        if (isValidMerchantName(merchant)) return merchant;
      }
    }

    final fromMatch = RegExp(
      r'from\s+([^.\n]+?)(?:\.\s*|$)',
      caseSensitive: false,
    ).firstMatch(message);
    if (fromMatch != null) {
      final merchant = cleanMerchantName(fromMatch.group(1)!.trim());
      if (isValidMerchantName(merchant)) return merchant;
    }

    if (lower.contains('cash deposit') ||
        lower.contains('deposited') ||
        lower.contains('cdm') ||
        lower.contains('cash credited')) {
      return 'Cash Deposit';
    }

    return super.extractMerchant(message, sender);
  }

  String _parseUPIMerchant(String vpa) {
    final clean = vpa.split('@').first.toLowerCase();
    if (clean.contains('indigo')) return 'Indigo';
    if (clean.contains('spicejet')) return 'SpiceJet';
    if (clean.contains('airasia')) return 'AirAsia';
    if (clean.contains('vistara')) return 'Vistara';
    if (clean.contains('airindia')) return 'Air India';
    if (clean.contains('uber')) return 'Uber';
    if (clean.contains('ola')) return 'Ola';
    if (clean.contains('rapido')) return 'Rapido';
    if (clean.contains('amazon')) return 'Amazon';
    if (clean.contains('flipkart')) return 'Flipkart';
    if (clean.contains('myntra')) return 'Myntra';
    if (clean.contains('meesho')) return 'Meesho';
    if (clean.contains('paytm')) return 'Paytm';
    if (clean.contains('bharatpe')) return 'BharatPe';
    if (clean.contains('phonepe')) return 'PhonePe';
    if (clean.contains('googlepay') || clean.contains('gpay')) {
      return 'Google Pay';
    }
    if (clean.contains('swiggy')) return 'Swiggy';
    if (clean.contains('zomato')) return 'Zomato';
    if (clean.contains('netflix')) return 'Netflix';
    if (clean.contains('spotify')) return 'Spotify';
    if (clean.contains('hotstar') || clean.contains('disney')) {
      return 'Disney+ Hotstar';
    }
    if (clean.contains('prime')) return 'Amazon Prime';
    if (clean.contains('pvr') || clean.contains('inox')) return 'PVR Inox';
    if (clean.contains('bookmyshow') || clean.contains('bms')) {
      return 'BookMyShow';
    }
    if (clean.contains('jio')) return 'Jio';
    if (clean.contains('airtel')) return 'Airtel';
    if (clean.contains('vodafone') || clean.split(RegExp(r'[.\-_]')).contains('vi')) {
      return 'Vi';
    }
    if (clean.contains('bsnl')) return 'BSNL';
    if (clean.contains('irctc')) return 'IRCTC';
    if (clean.contains('redbus')) return 'RedBus';
    if (clean.contains('makemytrip') || clean.contains('mmt')) {
      return 'MakeMyTrip';
    }
    if (clean.contains('goibibo')) return 'Goibibo';
    if (clean.contains('oyo')) return 'OYO';
    if (clean.contains('airbnb')) return 'Airbnb';
    if (clean.contains('razorpay') ||
        clean.contains('razorp') ||
        clean.contains('rzp')) {
      if (clean.contains('pvr')) return 'PVR';
      if (clean.contains('inox')) return 'PVR Inox';
      if (clean.contains('swiggy')) return 'Swiggy';
      if (clean.contains('zomato')) return 'Zomato';
      return 'Online Payment';
    }
    if (clean.contains('payu') ||
        clean.contains('billdesk') ||
        clean.contains('ccavenue')) {
      return 'Online Payment';
    }
    if (RegExp(r'^\d+$').hasMatch(clean)) return 'Individual';
    return vpa.trim();
  }

  @override
  bool isTransactionMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('otp') ||
        lower.contains('one time password') ||
        lower.contains('verification code')) {
      return false;
    }
    if (isMandateCreationNotification(message) ||
        isDeclinedMandatePayment(message)) {
      return false;
    }
    if (_isOutgoingHasReceivedPattern(message) &&
        !isInvestmentTransaction(lower)) {
      return false;
    }
    if (lower.contains('txn of') &&
        (lower.contains('rewards') || lower.contains('was successful')) &&
        !lower.contains('failed') &&
        !lower.contains('declined')) {
      return true;
    }

    const keywords = [
      'sent via upi',
      'debited via upi',
      'credited',
      'withdrawn',
      'received',
      'transferred',
      'spent on your credit card',
      'credit card was successful',
      'payment of',
      'payment via e-mandate',
    ];
    if (keywords.any(lower.contains)) return true;

    return super.isTransactionMessage(message);
  }

  @override
  String? extractAccountLast4(String message) {
    final baseLast4 = super.extractAccountLast4(message);
    if (baseLast4 != null) return baseLast4;

    if (detectIsCard(message)) {
      final endingWith = RegExp(
        r'(?:credit|debit)\s+card\s+ending\s+with\s+(\d{4})',
        caseSensitive: false,
      ).firstMatch(message);
      if (endingWith != null) return endingWith.group(1);

      final card = RegExp(
        r'card\s+XX\*\*?(\d{4})',
        caseSensitive: false,
      ).firstMatch(message);
      if (card != null) return card.group(1);

      final emandateCard = RegExp(
        r'(?:Federal\s+Bank\s+)?(?:Debit|Credit)\s+Card\s+(\d{4})',
        caseSensitive: false,
      ).firstMatch(message);
      if (emandateCard != null) return emandateCard.group(1);
    }

    final acMatch = RegExp(r'A/c\s+([X*\d]+)', caseSensitive: false)
        .firstMatch(message);
    if (acMatch != null) return extractLast4Digits(acMatch.group(1)!);

    final accountMatch = RegExp(r'Account\s+([X*\d]+)', caseSensitive: false)
        .firstMatch(message);
    if (accountMatch != null) return extractLast4Digits(accountMatch.group(1)!);

    return null;
  }

  @override
  String? extractReference(String message) {
    final ref = super.extractReference(message);
    if (ref != null && RegExp(r'\d').hasMatch(ref)) return ref;
    return null;
  }

  @override
  TransactionType? extractTransactionType(String message) {
    final lower = message.toLowerCase();
    if (_isOutgoingHasReceivedPattern(message)) {
      return isInvestmentTransaction(lower)
          ? TransactionType.investment
          : TransactionType.expense;
    }
    if (lower.contains('received your payment') &&
        lower.contains('credit card')) {
      return TransactionType.transfer;
    }
    if (detectIsCreditCard(message) &&
        (lower.contains('spent') ||
            lower.contains('was successful') ||
            lower.contains('txn of'))) {
      return TransactionType.credit;
    }
    if ((lower.contains('e-mandate') || lower.contains('payment of')) &&
        lower.contains('processed successfully')) {
      return TransactionType.expense;
    }
    if (lower.contains('sent via upi') ||
        lower.contains('debited') ||
        lower.contains('withdrawn') ||
        (lower.contains('spent') && !detectIsCreditCard(message)) ||
        lower.contains('paid')) {
      return TransactionType.expense;
    }
    if (lower.contains('credited') ||
        lower.contains('received') ||
        lower.contains('deposited') ||
        lower.contains('refund')) {
      return TransactionType.income;
    }
    return super.extractTransactionType(message);
  }

  bool _isOutgoingHasReceivedPattern(String message) {
    return RegExp(
      r'has\s+received\s+Rs\s+[\d,.]+\s+from\s+your\s+A/c',
      caseSensitive: false,
    ).hasMatch(message);
  }

  bool isMandateCreationNotification(String message) {
    final lower = message.toLowerCase();
    return (lower.contains('mandate') || lower.contains('e-mandate')) &&
        (lower.contains('successfully created a mandate') ||
            lower.contains('you have successfully created') ||
            lower.contains('successfully created') ||
            lower.contains('has been initiated') ||
            lower.contains('registration has been initiated'));
  }

  bool isDeclinedMandatePayment(String message) {
    final lower = message.toLowerCase();
    return (lower.contains('e-mandate') || lower.contains('payment of')) &&
        lower.contains('declined');
  }

  FederalEMandateInfo? parseEMandateSubscription(String message) {
    if (!isMandateCreationNotification(message)) return null;

    final amountMatch = RegExp(
      r'(?:for\s+a\s+)?maximum\s+amount\s+of\s+Rs\.?\s*(\d+(?:,\d{3})*(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (amountMatch == null) return null;
    final amount = double.tryParse(amountMatch.group(1)!.replaceAll(',', ''));
    if (amount == null) return null;

    final startDate = RegExp(
      r'starting\s+from\s+(\d{2}-\d{2}-\d{4})',
      caseSensitive: false,
    ).firstMatch(message)?.group(1);

    final merchantMatch = RegExp(
      r'(?:created\s+a\s+mandate\s+on|mandate\s+on)\s+([^.\n]+?)(?:\s+for|\s*$)',
      caseSensitive: false,
    ).firstMatch(message);
    final merchant = merchantMatch != null
        ? cleanMerchantName(merchantMatch.group(1)!.trim())
        : 'Unknown Subscription';

    final umn = RegExp(
      r'Mandate\s+Ref\s+No-?\s*([^.\s]+)',
      caseSensitive: false,
    ).firstMatch(message)?.group(1);

    return FederalEMandateInfo(
      amount: amount,
      nextDeductionDate: startDate,
      merchant: merchant,
      umn: umn,
    );
  }

  FederalEMandateInfo? parseFutureDebit(String message) {
    final lower = message.toLowerCase();
    if (!lower.contains('payment due') ||
        !lower.contains('will be processed')) {
      return null;
    }

    final amountMatch = RegExp(
      r'INR\s+(\d+(?:,\d{3})*(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (amountMatch == null) return null;
    final amount = double.tryParse(amountMatch.group(1)!.replaceAll(',', ''));
    if (amount == null) return null;

    String? dueDate;
    final dateMatch = RegExp(
      r'on\s+(\d{2}/\d{2}/\d{4})',
      caseSensitive: false,
    ).firstMatch(message);
    if (dateMatch != null) {
      final dateStr = dateMatch.group(1)!;
      final parts = dateStr.split('/');
      if (parts.length == 3 && parts[2].length >= 2) {
        dueDate =
            '${parts[0]}/${parts[1]}/${parts[2].substring(parts[2].length - 2)}';
      } else {
        dueDate = dateStr;
      }
    }

    final merchantMatch = RegExp(
      r'for\s+([^.\n]+?)\s*,\s*INR',
      caseSensitive: false,
    ).firstMatch(message);
    final merchant = merchantMatch != null
        ? cleanMerchantName(merchantMatch.group(1)!.trim())
        : 'Unknown Subscription';

    return FederalEMandateInfo(
      amount: amount,
      nextDeductionDate: dueDate,
      merchant: merchant,
      umn: null,
    );
  }
}
