import 'dart:convert';
import 'dart:math' as math;

import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';

/// Seeds realistic Indian UPI, bank SMS, mandate, needs-review, budget, and
/// split-group demo data into [repo] via [ingestion].
///
/// Idempotent: if transactions already exist or `demo_data_seeded` is `'true'`,
/// returns immediately without duplicating rows.
Future<void> seedDemoData(
  IngestionService ingestion,
  TransactionRepository repo,
) async {
  if (repo.getSetting('demo_data_seeded') == 'true' ||
      repo.listTransactions(includeDeleted: true).isNotEmpty) {
    return;
  }

  final now = DateTime.now();
  final year = now.year;
  final month = now.month;

  int tsForDayOffset(int daysAgo, int hour, int minute) {
    final targetDay = math.max(1, now.day - daysAgo);
    return DateTime(year, month, targetDay, hour, minute)
        .millisecondsSinceEpoch;
  }

  String ddMmYy(int daysAgo) {
    final targetDay = math.max(1, now.day - daysAgo);
    final d = targetDay.toString().padLeft(2, '0');
    final m = month.toString().padLeft(2, '0');
    final y = (year % 100).toString().padLeft(2, '0');
    return '$d/$m/$y';
  }

  // 1. Realistic Indian bank & UPI SMS messages ingested through the live parser.
  final smsSamples = <({String body, String sender, int timestampMs})>[
    (
      body:
          'INR 85,000.00 credited to HDFC Bank A/C *1234 on ${ddMmYy(6)} by NEFT-ACME TECH SALARY. Avl Bal: INR 1,12,450.00',
      sender: 'AD-HDFCBK-S',
      timestampMs: tsForDayOffset(6, 10, 5),
    ),
    (
      body:
          'Sent Rs.389.00 From HDFC Bank A/C *1234 To SWIGGY On ${ddMmYy(0)} Ref 623829102801. Avl Bal: Rs.1,12,061.00',
      sender: 'AD-HDFCBK-S',
      timestampMs: tsForDayOffset(0, 13, 22),
    ),
    (
      body:
          'ICICI Bank Acct XX5678 debited for Rs 465.00 on ${ddMmYy(0)}; ZOMATO credited. UPI:623829102802.',
      sender: 'AX-ICICIB-S',
      timestampMs: tsForDayOffset(0, 20, 15),
    ),
    (
      body:
          'Rs.248.00 debited from Axis Bank A/c XX9012 on ${ddMmYy(1)} to UBER INDIA. UPI Ref 623829102803.',
      sender: 'JD-AXISBK-S',
      timestampMs: tsForDayOffset(1, 9, 40),
    ),
    (
      body:
          'Dear SBI User, your A/c X3456-debited by Rs742.00 on ${ddMmYy(1)} transfer to ZEPTO Ref No 623829102804',
      sender: 'VK-SBIINB-S',
      timestampMs: tsForDayOffset(1, 18, 12),
    ),
    (
      body:
          'Sent Rs.599.00 From HDFC Bank A/C *1234 To AIRTEL PAYMENTS On ${ddMmYy(2)} Ref 623829102805. Avl Bal: Rs.1,11,462.00',
      sender: 'AD-HDFCBK-S',
      timestampMs: tsForDayOffset(2, 11, 30),
    ),
    (
      body:
          'Sent Rs.649.00 From HDFC Bank A/C *1234 To NETFLIX On ${ddMmYy(3)} Ref 623829102806. Avl Bal: Rs.1,10,813.00',
      sender: 'AD-HDFCBK-S',
      timestampMs: tsForDayOffset(3, 8, 15),
    ),
    (
      body:
          'ICICI Bank Acct XX5678 debited for Rs 320.00 on ${ddMmYy(4)} at APOLLO PHARMACY. UPI:623829102807.',
      sender: 'AX-ICICIB-S',
      timestampMs: tsForDayOffset(4, 16, 45),
    ),
  ];

  await ingestion.ingestBatch(smsSamples);

  // 2. Needs-Review transaction (generic VPA transfer waiting for user triage).
  final reviewTs = tsForDayOffset(0, 11, 5);
  repo.insertTransaction(
    TransactionRecord(
      id: 'demo_needs_review_1',
      amountPaise: 125000,
      isIncome: false,
      ledgerType: LedgerType.expense.name,
      merchant: 'UPI-9820144210@okaxis',
      rawMerchant: 'UPI-9820144210@okaxis',
      category: 'Uncategorized',
      upiRef: '623829102899',
      accountLast4: '1234',
      bankName: 'HDFC Bank',
      paymentMethod: 'UPI',
      note: 'Tap to assign a merchant name & category',
      rawBody:
          'Sent Rs.1,250.00 From HDFC Bank A/C *1234 To UPI-9820144210@okaxis Ref 623829102899.',
      sender: 'AD-HDFCBK-S',
      timestampMs: reviewTs,
      parseSource: ParseSource.genericSuggestion.name,
      needsReview: true,
      createdAtMs: reviewTs,
    ),
  );

  // 3. Upcoming HDFC e-Mandate alert.
  final nextMonth = month == 12 ? 1 : month + 1;
  final nextYearShort =
      ((month == 12 ? year + 1 : year) % 100).toString().padLeft(2, '0');
  final dueStr = '05/${nextMonth.toString().padLeft(2, '0')}/$nextYearShort';
  final mandateOutcome = await ingestion.ingestMessage(
    body:
        'HDFC Bank: Rs 649.00 will be debited from A/c XX1234 on $dueStr towards NETFLIX INDIA e-Mandate UMN:ntflx1234@hdfcbank',
    sender: 'AD-HDFCBK-S',
    timestampMs: tsForDayOffset(0, 9, 0),
  );
  if (mandateOutcome != IngestionOutcome.mandate) {
    repo.upsertMandate(
      UpcomingMandateRecord(
        id: 'demo_mandate_hdfc_netflix',
        merchant: 'Netflix India',
        amountPaise: 64900,
        dueDateText: dueStr,
        bankName: 'HDFC Bank',
        upiRef: 'ntflx1234@hdfcbank',
        rawBody:
            'HDFC Bank: Rs 649.00 will be debited from A/c XX1234 on $dueStr towards NETFLIX INDIA e-Mandate.',
        detectedAtMs: tsForDayOffset(0, 9, 0),
      ),
    );
  }

  // 4. Default monthly budget so Safe-to-Spend progress bar is active.
  final periodMonth =
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
  if (repo.getEffectiveMonthlyBudget(year, month) == null) {
    repo.upsertBudget(
      BudgetRecord(
        id: 'demo_budget_$periodMonth',
        category: 'ALL',
        limitPaise: 4500000,
        periodMonth: periodMonth,
      ),
    );
  }

  // 5. Sample Split Group for Bill Split.
  repo.insertSplitGroup(
    SplitGroupRecord(
      id: 'demo_split_goa_trip',
      title: 'Goa Weekend Trip',
      totalPaise: 1240000,
      membersJson: jsonEncode([
        {'name': 'You', 'paidPaise': 720000},
        {'name': 'Aarav', 'paidPaise': 320000},
        {'name': 'Riya', 'paidPaise': 200000},
      ]),
      settlementsJson: jsonEncode([
        {'debtor': 'Riya', 'creditor': 'You', 'amountPaise': 213333},
        {'debtor': 'Aarav', 'creditor': 'You', 'amountPaise': 93333},
      ]),
      createdAtMs: tsForDayOffset(2, 19, 0),
    ),
  );

  repo.setSetting('demo_data_seeded', 'true');
}
