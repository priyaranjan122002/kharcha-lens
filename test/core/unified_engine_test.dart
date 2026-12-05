import 'package:flutter_test/flutter_test.dart' hide Skip;
import 'package:kharcha_lens/app/engine/unified_engine.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/core/kharchalens_core.dart';
import 'package:kharcha_lens/parsers/kharchalens_parsers.dart';

void main() {
  late UnifiedTransactionEngine engine;

  setUp(() {
    engine = UnifiedTransactionEngine();
  });

  group('Initialization', () {
    test('registers all 17 Indian bank/wallet parsers once', () {
      expect(BankParserFactory.getAllParsers().length, 17);
      // Instantiating another engine must not duplicate parsers.
      UnifiedTransactionEngine();
      expect(BankParserFactory.getAllParsers().length, 17);
    });
  });

  group('Stage 0: Safety Caps & DLT Gate', () {
    test('drops messages exceeding maxBodyBytes (16 KB)', () {
      final hugeBody = 'Rs. 100.00 debited from A/c XX1234. ${'A' * (maxBodyBytes + 100)}';
      final result = engine.parseMessage(
        body: hugeBody,
        sender: 'AD-HDFCBK-T',
        timestampMs: 1700000000000,
      );
      expect(result, isNull);
    });

    test('drops TRAI DLT promotional (-P) senders', () {
      final result = engine.parseMessage(
        body: 'Rs. 500.00 debited from A/c XX1234 at ZOMATO',
        sender: 'VM-MYNTRA-P',
        timestampMs: 1700000000000,
      );
      expect(result, isNull);
    });

    test('allows TRAI DLT -T, -S, -G senders', () {
      final result = engine.parseMessage(
        body: 'INR 340.00 debited from A/c **1234 to ZOMATO UPI:623829102812. Avl Bal: INR 12,400.00',
        sender: 'AD-HDFCBK-S',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
    });

    test('drops WhatsApp/Telegram promo credited without banking anchor', () {
      final result = engine.parseMessage(
        body: 'Rs. 50 credited to your wallet as cashback reward!',
        sender: 'WhatsApp',
        timestampMs: 1700000000000,
      );
      expect(result, isNull);
    });

    test('allows WhatsApp/Telegram message with banking anchor', () {
      final result = engine.parseMessage(
        body: 'Rs. 250.00 credited to your a/c via UPI Ref 123456789012',
        sender: 'Telegram',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
    });
  });

  group('Stage 1: Non-Transaction Gate & Mandate Extraction', () {
    test('drops OTP messages', () {
      final result = engine.parseMessage(
        body: '482910 is your OTP for transaction of Rs. 1,500.00 on HDFC Card. Do not share.',
        sender: 'AD-HDFCBK-T',
        timestampMs: 1700000000000,
      );
      expect(result, isNull);
    });

    test('drops AutoPay Pre-Debit Notification (PDN) without mandate match', () {
      final result = engine.parseMessage(
        body: 'Upcoming AutoPay pre-debit reminder: Rs. 199.00 will be debited on 10-12-2026.',
        sender: 'AD-AXISBK-S',
        timestampMs: 1700000000000,
      );
      expect(result, isNull);
    });

    test('extracts SBI UPI Mandate into UpcomingMandate', () {
      final result = engine.parseMessage(
        body: 'Dear Customer, UPI Mandate created for Spotify of Rs. 119.00 UMN: spotify@sbi scheduled on 20-12-2026',
        sender: 'JX-SBIUPI-S',
        timestampMs: 1700000000000,
      );
      expect(result, isA<MandateResult>());
      final mandate = (result as MandateResult).mandate;
      expect(mandate.amountPaise, 11900);
      expect(mandate.bankName, 'State Bank of India');
    });

    test('extracts PNB UPI Mandate into UpcomingMandate', () {
      final result = engine.parseMessage(
        body: 'UPI-Mandate successfully created towards Hotstar for Rs. 299.00 from A/c XX4321. UMN: hotstar@pnb',
        sender: 'AD-PNBSMS-S',
        timestampMs: 1700000000000,
      );
      expect(result, isA<MandateResult>());
      final mandate = (result as MandateResult).mandate;
      expect(mandate.amountPaise, 29900);
      expect(mandate.merchant.toLowerCase(), contains('hotstar'));
    });

    test('extracts Federal Future Debit into UpcomingMandate', () {
      final result = engine.parseMessage(
        body: 'Payment due for YouTube Premium, INR 149.00 will be processed on 25/12/2026.',
        sender: 'AD-FEDBNK-S',
        timestampMs: 1700000000000,
      );
      expect(result, isA<MandateResult>());
      final mandate = (result as MandateResult).mandate;
      expect(mandate.amountPaise, 14900);
      expect(mandate.merchant.toLowerCase(), contains('youtube'));
    });
  });

  group('Stage 2: BankParserFactory (Indian Bank SMS)', () {
    test('parses HDFC Bank UPI debit SMS with exact paise, balance, and contentHash', () {
      final result = engine.parseMessage(
        body: 'Sent Rs.340.50 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 623829102812. Avl Bal: Rs.12,400.75',
        sender: 'AD-HDFCBK-T',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.bankParser);
      expect(c.ledgerType, LedgerType.expense);
      expect(c.isIncome, isFalse);
      expect(c.amountPaise, 34050);
      expect(c.balancePaise, 1240075);
      expect(c.accountLast4, '1234');
      expect(c.upiRef, '623829102812');
      expect(c.bankName, 'HDFC Bank');
      expect(c.merchant.toLowerCase(), contains('zomato'));
      expect(c.contentHash, isNonZero);
    });

    test('parses SBI debit SMS', () {
      final result = engine.parseMessage(
        body: 'Dear UPI user A/C X5678 debited by 450.00 on date 05Dec26 trf to SWIGGY Ref No 432198765432. If not u? call 1800111109 -SBI',
        sender: 'VM-SBIINB-T',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.bankParser);
      expect(c.ledgerType, LedgerType.expense);
      expect(c.amountPaise, 45000);
      expect(c.upiRef, '432198765432');
      expect(c.bankName, 'State Bank of India');
    });

    test('parses ICICI credit card spend as LedgerType.credit', () {
      final result = engine.parseMessage(
        body: 'INR 1,299.00 spent on ICICI Bank Card XX9012 on 05-Dec-26 at AMAZON INDIA. Avl Lmt: INR 85,000.00',
        sender: 'AD-ICICIB-T',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.bankParser);
      expect(c.ledgerType, LedgerType.credit);
      expect(c.isIncome, isFalse);
      expect(c.amountPaise, 129900);
      expect(c.creditLimitPaise, 8500000);
      expect(c.accountLast4, '9012');
      expect(c.bankName, 'ICICI Bank');
    });

    test('parses Axis Bank salary/credit SMS as LedgerType.income', () {
      final result = engine.parseMessage(
        body: 'INR 55,000.00 credited to A/c no. XX4455 on 05-12-26 by NEFT/ACME CORP. Avl Bal INR 1,20,000.00 -Axis Bank',
        sender: 'AD-AXISBK-T',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.bankParser);
      expect(c.ledgerType, LedgerType.income);
      expect(c.isIncome, isTrue);
      expect(c.amountPaise, 5500000);
      expect(c.balancePaise, 12000000);
      expect(c.bankName, 'Axis Bank');
    });

    test('parses PhonePe Wallet SMS', () {
      final result = engine.parseMessage(
        body: 'Paid Rs. 120.00 via PhonePe wallet to Chai Point. Remaining balance: Rs. 380.00',
        sender: 'VM-PHONPE-T',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.bankParser);
      expect(c.isMobileWallet, isTrue);
      expect(c.amountPaise, 12000);
      expect(c.balancePaise, 38000);
      expect(c.bankName, 'PhonePe Wallet');
    });
  });

  group('Stage 3: KharchaLens Core Fallback (UPI Push & Generic Bank)', () {
    test('parses GPay push notification', () {
      final result = engine.parseMessage(
        body: 'Paid ₹340 · Zomato · UPI',
        sender: 'com.google.android.apps.nbu.paisa.user',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.coreEngine);
      expect(c.amountPaise, 34000);
      expect(c.isIncome, isFalse);
      expect(c.merchant.toLowerCase(), contains('zomato'));
    });

    test('parses Paytm push notification', () {
      final result = engine.parseMessage(
        body: 'Received ₹500.00 from Rahul Sharma via Paytm UPI Ref 987654321012',
        sender: 'net.one97.paytm',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      expect(c.parseSource, ParseSource.coreEngine);
      expect(c.amountPaise, 50000);
      expect(c.isIncome, isTrue);
      expect(c.upiRef, '987654321012');
    });
  });

  group('Stage 4: GenericTransactionExtractor Fallback', () {
    test('emits needsReview=true when confidence >= 60', () {
      final result = engine.parseMessage(
        body: 'Your A/c XX7890 has been debited with Rs 250.00 on 05-Dec for Cafe Coffee Day. Avl Bal Rs 1,000.00',
        sender: 'AD-NEWBNK-T',
        timestampMs: 1700000000000,
      );
      expect(result, isA<CandidateResult>());
      final c = (result as CandidateResult).candidate;
      // Either coreEngine or genericSuggestion depending on parser match;
      // if genericSuggestion, needsReview must be true.
      if (c.parseSource == ParseSource.genericSuggestion) {
        expect(c.needsReview, isTrue);
      }
      expect(c.amountPaise, 25000);
    });

    test('drops message when confidence < 60 (only amount and verb, no corroborating fields)', () {
      final result = engine.parseMessage(
        body: 'USD 100 debited',
        sender: 'UNKNOWN',
        timestampMs: 1700000000000,
      );
      expect(result, isNull);
    });
  });

  group('Stage 5: Cross-Channel Dedupe & BackfillRef', () {
    test('returns Skip(backfillRef: true) when contentHash matches ref-less row within 5 min', () {
      const t0 = 1700000000000;
      final hdfcResult = engine.parseMessage(
        body: 'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 623829102812. Avl Bal: Rs.12,400.00',
        sender: 'AD-HDFCBK-T',
        timestampMs: t0 + 12000,
      ) as CandidateResult;

      final decision = engine.evaluateCapture(
        candidate: hdfcResult.candidate,
        recentRows: [
          ExistingRow(
            upiRef: null,
            amountPaise: hdfcResult.candidate.amountPaise,
            isIncome: hdfcResult.candidate.isIncome,
            txnMs: t0,
            contentHash: hdfcResult.candidate.contentHash,
          ),
        ],
      );

      expect(decision, const Skip(backfillRef: true));
    });

    test('inserts genuine back-to-back payments with distinct UPI refs', () {
      const t0 = 1700000000000;
      final first = engine.parseMessage(
        body: 'Sent Rs.20.00 From HDFC Bank A/C *1234 To CHAI On 05/12/26 Ref 111111111111',
        sender: 'AD-HDFCBK-T',
        timestampMs: t0,
      ) as CandidateResult;

      final second = engine.parseMessage(
        body: 'Sent Rs.20.00 From HDFC Bank A/C *1234 To CHAI On 05/12/26 Ref 222222222222',
        sender: 'AD-HDFCBK-T',
        timestampMs: t0 + 30000,
      ) as CandidateResult;

      final decision = engine.evaluateCapture(
        candidate: second.candidate,
        recentRows: [
          ExistingRow(
            upiRef: first.candidate.upiRef,
            amountPaise: first.candidate.amountPaise,
            isIncome: first.candidate.isIncome,
            txnMs: first.candidate.timestampMs,
            contentHash: first.candidate.contentHash,
          ),
        ],
      );

      expect(decision, const Insert());
    });
  });

  group('Stage 6: Smart Rules & Categorization', () {
    test('applies highest-priority SmartRule for merchant normalization & category', () {
      final rules = [
        const SmartRule(
          id: 'r1',
          condition: ContainsCondition('zomato'),
          category: 'Dining',
          priority: 1,
        ),
        const SmartRule(
          id: 'r2',
          condition: StartsWithCondition('zomato'),
          category: 'Food Delivery',
          normalizedMerchant: 'Zomato',
          priority: 10,
        ),
      ];

      final result = engine.parseMessage(
        body: 'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO ORDER On 05/12/26 Ref 623829102812',
        sender: 'AD-HDFCBK-T',
        timestampMs: 1700000000000,
        smartRules: rules,
      ) as CandidateResult;

      expect(result.candidate.merchant, 'Zomato');
      expect(result.candidate.category, 'Food Delivery');
    });

    test('falls back to categorize (learned beats builtin) then Uncategorized', () {
      final catRules = [
        const Rule(pattern: 'zomato', ruleType: 'builtin', categoryId: 1),
        const Rule(pattern: 'zomato', ruleType: 'learned', categoryId: 2),
      ];

      final matched = engine.parseMessage(
        body: 'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 623829102812',
        sender: 'AD-HDFCBK-T',
        timestampMs: 1700000000000,
        categoryRules: catRules,
        categoryNames: const {1: 'Dining', 2: 'Treats'},
      ) as CandidateResult;

      expect(matched.candidate.category, 'Treats');
      expect(matched.candidate.categoryId, 2);

      final unmatched = engine.parseMessage(
        body: 'Sent Rs.100.00 From HDFC Bank A/C *1234 To LOCAL KIRANA On 05/12/26 Ref 999999999999',
        sender: 'AD-HDFCBK-T',
        timestampMs: 1700000000000,
        categoryRules: catRules,
        categoryNames: const {1: 'Dining', 2: 'Treats'},
      ) as CandidateResult;

      expect(unmatched.candidate.category, 'Uncategorized');
    });
  });

  group('Batch Processing', () {
    test('parseBatch caps processing at maxBatchItems (10,000)', () {
      final items = List.generate(
        maxBatchItems + 5,
        (i) => (
          body: 'Sent Rs.10.00 From HDFC Bank A/C *1234 To TEA On 05/12/26 Ref ${100000000000 + i}',
          sender: 'AD-HDFCBK-T',
          timestampMs: 1700000000000 + i,
        ),
      );

      final results = engine.parseBatch(items);
      expect(results.length, maxBatchItems + 5);
      expect(results[0], isA<CandidateResult>());
      expect(results[maxBatchItems - 1], isA<CandidateResult>());
      expect(results[maxBatchItems], isNull);
      expect(results[maxBatchItems + 4], isNull);
    });
  });
}
