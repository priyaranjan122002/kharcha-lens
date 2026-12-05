abstract final class CompiledPatterns {
  static final amount = _AmountPatterns();
  static final reference = _ReferencePatterns();
  static final account = _AccountPatterns();
  static final balance = _BalancePatterns();
  static final merchant = _MerchantPatterns();
  static final hdfc = _HdfcPatterns();
  static final cleaning = _CleaningPatterns();
  static final currency = _CurrencyPatterns();
  static final date = _DatePatterns();
}

class _AmountPatterns {
  // Banks sometimes print an amount with no leading digit ("Rs..6 Credited",
  // "USD .28 spent"), so the integer part is optional. Without this the
  // pattern skipped the real amount and matched a later balance/limit.
  static const String _num = r'(?:[0-9,]+(?:\.\d{1,2})?|\.\d{1,2})';

  final RegExp rsPattern = RegExp('Rs\\.?\\s*($_num)', caseSensitive: false);
  final RegExp inrPattern = RegExp('INR\\s*($_num)', caseSensitive: false);
  final RegExp rupeeSymbolPattern = RegExp('₹\\s*($_num)');

  late final List<RegExp> allPatterns = <RegExp>[
    rsPattern,
    inrPattern,
    rupeeSymbolPattern,
  ];
}

class _ReferencePatterns {
  final RegExp genericRef = RegExp(
    r'(?:Ref|Reference|Txn|Transaction)\.?(?:\s+No\.?)?[:\s]+([A-Z0-9]*\d[A-Z0-9]*)',
    caseSensitive: false,
  );
  final RegExp upiRef = RegExp(r'UPI[:\s]+([0-9]+)', caseSensitive: false);
  final RegExp refNumber = RegExp(
    r'Reference\s+Number[:\s]+([A-Z0-9]+)',
    caseSensitive: false,
  );

  late final List<RegExp> allPatterns = <RegExp>[
    genericRef,
    upiRef,
    refNumber,
  ];
}

class _AccountPatterns {
  final RegExp acWithMask = RegExp(
    r'(?:A/c|Account|Acct)(?:\s+No)?\.?\s+(\S+)',
    caseSensitive: false,
  );
  final RegExp cardWithMask = RegExp(r'Card\s+(\S+)', caseSensitive: false);
  final RegExp endingPattern = RegExp(
    r'(?:ending|ends with|ending with)\s+(\d{4})',
    caseSensitive: false,
  );
  final RegExp acNoSlash = RegExp(r'(?<![/])AC\s+(\S+)', caseSensitive: false);
  final RegExp debitCreditCard = RegExp(
    r'(?:debit|credit)\s+card\s+(\S+)',
    caseSensitive: false,
  );
  final RegExp yourAccount = RegExp(
    r'Your\s+(?:a/c|account|acct|card|#)\s*(\S+)',
    caseSensitive: false,
  );
  final RegExp linkedAccount = RegExp(
    r'linked\s+(?:a/c|account|acct)\s+(\S+)',
    caseSensitive: false,
  );

  late final List<RegExp> allPatterns = <RegExp>[
    acWithMask,
    cardWithMask,
    endingPattern,
    acNoSlash,
    debitCreditCard,
    yourAccount,
    linkedAccount,
  ];
}

class _BalancePatterns {
  final RegExp avlBalRs = RegExp(
    r'(?:Bal|Balance|Avl Bal|Available Balance)[-:\s]+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  final RegExp avlBalInr = RegExp(
    r'(?:Bal|Balance|Avl Bal|Available Balance)[-:\s]+INR\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  final RegExp avlBalRupee = RegExp(
    r'(?:Bal|Balance|Avl Bal|Available Balance)[-:\s]+₹\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  final RegExp avlBalNoCurrency = RegExp(
    r'(?:Bal|Balance|Avl Bal|Available Balance)[-:\s]+([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  final RegExp updatedBalRs = RegExp(
    r'(?:Updated Balance|Remaining Balance)[-:\s]+Rs\.?\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );
  final RegExp updatedBalInr = RegExp(
    r'(?:Updated Balance|Remaining Balance)[-:\s]+INR\s*([0-9,]+(?:\.\d{2})?)',
    caseSensitive: false,
  );

  late final List<RegExp> allPatterns = <RegExp>[
    avlBalRs,
    avlBalInr,
    avlBalRupee,
    avlBalNoCurrency,
    updatedBalRs,
    updatedBalInr,
  ];
}

class _MerchantPatterns {
  final RegExp toPattern = RegExp(
    r'to\s+([^\.\n]+?)(?:\s+on|\s+at|\s+Ref|\s+UPI)',
    caseSensitive: false,
  );
  final RegExp fromPattern = RegExp(
    r'from\s+([^\.\n]+?)(?:\s+on|\s+at|\s+Ref|\s+UPI)',
    caseSensitive: false,
  );
  final RegExp atPattern = RegExp(
    r'at\s+([^\.\n]+?)(?:\s+on|\s+Ref)',
    caseSensitive: false,
  );
  final RegExp forPattern = RegExp(
    r'for\s+([^\.\n]+?)(?:\s+on|\s+at|\s+Ref)',
    caseSensitive: false,
  );

  late final List<RegExp> allPatterns = <RegExp>[
    toPattern,
    fromPattern,
    atPattern,
    forPattern,
  ];
}

class _HdfcPatterns {
  final List<RegExp> dltPatterns = <RegExp>[
    RegExp(r'^[A-Z]{2}-HDFCBK.*$'),
    RegExp(r'^[A-Z]{2}-HDFC.*$'),
    RegExp(r'^HDFC-[A-Z]+$'),
    RegExp(r'^[A-Z]{2}-HDFCB.*$'),
  ];

  final RegExp salaryPattern = RegExp(
    r'for\s+[^-]+-[^-]+-[^-]+\s+[A-Z]+\s+SALARY-([^\.\n]+)',
    caseSensitive: false,
  );
  final RegExp simpleSalaryPattern = RegExp(
    r'SALARY[- ]([^\.\n]+?)(?:\s+Info|$)',
    caseSensitive: false,
  );
  final RegExp infoPattern = RegExp(
    r'Info:\s*(?:UPI/)?([^/\.\n]+?)(?:/|$)',
    caseSensitive: false,
  );
  final RegExp vpaWithName = RegExp(
    r'VPA\s+[^@\s]+@[^\s]+\s*\(([^)]+)\)',
    caseSensitive: false,
  );
  final RegExp vpaPattern = RegExp(
    r'VPA\s+([^@\s]+)@',
    caseSensitive: false,
  );
  final RegExp spentPattern = RegExp(
    r'at\s+([^\.\n]+?)\s+on\s+\d{2}',
    caseSensitive: false,
  );
  final RegExp debitForPattern = RegExp(
    r'debited\s+for\s+([^\.\n]+?)\s+on\s+\d{2}',
    caseSensitive: false,
  );
  final RegExp mandatePattern = RegExp(
    r'To\s+([^\n]+?)\s*(?:\n|\d{2}/\d{2})',
    caseSensitive: false,
  );

  final RegExp refSimple = RegExp(r'Ref\s+(\d{9,12})', caseSensitive: false);
  final RegExp upiRefNo = RegExp(
    r'UPI\s+Ref\s+No\s+(\d{12})',
    caseSensitive: false,
  );
  final RegExp refNo = RegExp(
    r'Ref\s+No\.?\s+([A-Z0-9]+)',
    caseSensitive: false,
  );
  final RegExp refEnd = RegExp(
    r'(?:Ref|Reference)[:.\s]+([A-Z0-9]{6,})(?:\s*$|\s*Not\s+You)',
    caseSensitive: false,
  );

  final RegExp accountDeposited = RegExp(
    r'deposited\s+in\s+(?:HDFC\s+Bank\s+)?A/c\s+(?:XX+)?(\d{3,6})',
    caseSensitive: false,
  );
  final RegExp accountFrom = RegExp(
    r'from\s+(?:HDFC\s+Bank\s+)?A/c\s+(?:XX+)?(\d{3,6})',
    caseSensitive: false,
  );
  final RegExp accountSimple = RegExp(
    r'HDFC\s+Bank\s+A/c\s+(\d{3,6})',
    caseSensitive: false,
  );
  final RegExp accountGeneric = RegExp(
    r'A/c\s+(?:XX+)(\d{3,4})',
    caseSensitive: false,
  );
}

class _CleaningPatterns {
  final RegExp trailingParentheses = RegExp(r'\s*\(.*?\)\s*$');
  final RegExp refNumberSuffix = RegExp(
    r'\s+Ref\s+No.*',
    caseSensitive: false,
  );
  final RegExp dateSuffix = RegExp(r'\s+on\s+\d{2}.*');
  final RegExp upiSuffix = RegExp(r'\s+UPI.*', caseSensitive: false);
  final RegExp timeSuffix = RegExp(r'\s+at\s+\d{2}:\d{2}.*');
  final RegExp trailingDash = RegExp(r'\s*-\s*$');
  final RegExp pvtLtd = RegExp(
    r'(\s+PVT\.?\s*LTD\.?|\s+PRIVATE\s+LIMITED)$',
    caseSensitive: false,
  );
  final RegExp ltd = RegExp(
    r'(\s+LTD\.?|\s+LIMITED)$',
    caseSensitive: false,
  );
}

class _CurrencyPatterns {
  final RegExp isoCode = RegExp(r'[A-Z]{3}');
}

class _DatePatterns {
  /// dd/MM/yyyy e.g. 20/10/2025
  final RegExp ddMmYyyy = RegExp(r'\d{1,2}/\d{1,2}/\d{4}');

  /// dd-MMM-yy e.g. 20-OCT-25
  final RegExp ddMmmYy = RegExp(
    r'\d{1,2}-[A-Za-z]{3}-\d{2}',
    caseSensitive: false,
  );
}
