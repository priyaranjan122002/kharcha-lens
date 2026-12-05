import 'hashing.dart';

enum TransactionType {
  income,
  expense,
  credit,
  transfer,
  investment,
  balanceUpdate,
}

/// An explicit bank-reported available-credit amount, independent of debt, limits and deposits.
class ParsedAvailableCredit {
  final double amount;
  final String currency;

  const ParsedAvailableCredit({
    required this.amount,
    required this.currency,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedAvailableCredit &&
          runtimeType == other.runtimeType &&
          amount == other.amount &&
          currency == other.currency;

  @override
  int get hashCode => Object.hash(amount, currency);
}

class ParsedTransaction {
  final double amount;
  final TransactionType type;
  final String? merchant;
  final String? reference;
  final String? accountLast4;
  final double? balance;
  final double? creditLimit;
  final String smsBody;
  final String sender;
  final int timestamp;
  final String bankName;
  final String? transactionHash;
  final bool isFromCard;
  final String currency;
  final String? fromAccount;
  final String? toAccount;
  final bool isMobileWallet;
  final String? accountCurrency;
  final ParsedAvailableCredit? reportedAvailableCredit;

  const ParsedTransaction({
    required this.amount,
    required this.type,
    this.merchant,
    this.reference,
    this.accountLast4,
    this.balance,
    this.creditLimit,
    required this.smsBody,
    required this.sender,
    required this.timestamp,
    required this.bankName,
    this.transactionHash,
    this.isFromCard = false,
    this.currency = 'INR',
    this.fromAccount,
    this.toAccount,
    this.isMobileWallet = false,
    this.accountCurrency,
    this.reportedAvailableCredit,
  });

  ParsedTransaction copyWith({
    double? amount,
    TransactionType? type,
    String? merchant,
    String? reference,
    String? accountLast4,
    double? balance,
    double? creditLimit,
    String? smsBody,
    String? sender,
    int? timestamp,
    String? bankName,
    String? transactionHash,
    bool? isFromCard,
    String? currency,
    String? fromAccount,
    String? toAccount,
    bool? isMobileWallet,
    String? accountCurrency,
    ParsedAvailableCredit? reportedAvailableCredit,
  }) {
    return ParsedTransaction(
      amount: amount ?? this.amount,
      type: type ?? this.type,
      merchant: merchant ?? this.merchant,
      reference: reference ?? this.reference,
      accountLast4: accountLast4 ?? this.accountLast4,
      balance: balance ?? this.balance,
      creditLimit: creditLimit ?? this.creditLimit,
      smsBody: smsBody ?? this.smsBody,
      sender: sender ?? this.sender,
      timestamp: timestamp ?? this.timestamp,
      bankName: bankName ?? this.bankName,
      transactionHash: transactionHash ?? this.transactionHash,
      isFromCard: isFromCard ?? this.isFromCard,
      currency: currency ?? this.currency,
      fromAccount: fromAccount ?? this.fromAccount,
      toAccount: toAccount ?? this.toAccount,
      isMobileWallet: isMobileWallet ?? this.isMobileWallet,
      accountCurrency: accountCurrency ?? this.accountCurrency,
      reportedAvailableCredit:
          reportedAvailableCredit ?? this.reportedAvailableCredit,
    );
  }

  String generateTransactionId() {
    final normalizedAmount = amount.toStringAsFixed(2);
    final smsBodyHash = md5Hex(smsBody).substring(0, 16);
    final data = '$sender|$normalizedAmount|$smsBodyHash';
    return md5Hex(data);
  }
}

/// Common interface for mandate information across all banks.
abstract interface class MandateInfo {
  double get amount;
  String? get nextDeductionDate;
  String get merchant;
  String? get umn;
  String get dateFormat => 'dd/MM/yy';
  String? get accountLast4 => null;
}

/// What one piece of a taught message is. Stored by name, so never rename a value.
enum TemplateField {
  literal,
  amount,
  merchant,
  account,
  number,
  token,
  dateWord,
}

class TemplatePart {
  final TemplateField field;
  final String text;

  const TemplatePart({
    required this.field,
    this.text = '',
  });
}

/// Which separator marks the decimals of this sender's amounts.
enum AmountFormat {
  dotDecimal,
  commaDecimal,
}

class MessageTemplate {
  final String id;
  final String senderKey;
  final List<TemplatePart> parts;
  final TransactionType type;
  final String currency;
  final String bankName;
  final AmountFormat? amountFormat;
  final String? fixedMerchant;

  const MessageTemplate({
    required this.id,
    required this.senderKey,
    required this.parts,
    required this.type,
    required this.currency,
    required this.bankName,
    this.amountFormat,
    this.fixedMerchant,
  });
}

class IntRange {
  final int start;
  final int endInclusive;

  const IntRange(this.start, this.endInclusive);
}

class TeachSelection {
  final IntRange amount;
  final IntRange? merchant;
  final IntRange? account;

  const TeachSelection({
    required this.amount,
    this.merchant,
    this.account,
  });
}

class TappableSpan {
  final IntRange range;
  final bool isNumber;

  const TappableSpan({
    required this.range,
    required this.isNumber,
  });
}

class TeachGuess {
  final IntRange? amount;
  final IntRange? merchant;
  final IntRange? account;
  final TransactionType? type;
  final String? currency;

  const TeachGuess({
    this.amount,
    this.merchant,
    this.account,
    this.type,
    this.currency,
  });
}
