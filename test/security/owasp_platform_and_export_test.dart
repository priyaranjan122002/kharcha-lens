import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';

TransactionRecord _makeCsvTestTxn({
  String id = 'tx-sec-1',
  String merchant = 'Swiggy',
  String category = 'Food & Dining',
  String paymentMethod = 'UPI',
  String? bankName = 'HDFC',
  String? upiRef = '412345678901',
  String? note,
  String parseSource = 'sms',
}) {
  return TransactionRecord(
    id: id,
    amountPaise: 24900,
    isIncome: false,
    ledgerType: 'expense',
    merchant: merchant,
    category: category,
    upiRef: upiRef,
    bankName: bankName,
    paymentMethod: paymentMethod,
    note: note,
    timestampMs: 1710000000000,
    parseSource: parseSource,
    createdAtMs: 1710000000000,
  );
}

void main() {
  group('CSV formula injection neutralization', () {
    test('prefixes dangerous formula starters with single quote', () {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);

      repo.insertTransaction(
        _makeCsvTestTxn(
          id: 'tx-1',
          merchant: '=CMD()',
          category: '+1+1',
          paymentMethod: '-2+3',
          bankName: '@SUM(A1)',
          upiRef: '\t=1',
          note: '  =HYPERLINK("http://evil")',
          parseSource: '\r=cmd',
        ),
      );

      final csv = repo.exportCsv();
      expect(csv, contains("'=CMD()"));
      expect(csv, contains("'+1+1"));
      expect(csv, contains("'-2+3"));
      expect(csv, contains("'@SUM(A1)"));
      expect(csv, contains("'\t=1"));
      expect(csv, contains("'  =HYPERLINK"));
      expect(csv, contains("'\r=cmd"));
    });

    test('leaves benign values unmodified', () {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);

      repo.insertTransaction(
        _makeCsvTestTxn(
          id: 'tx-2',
          merchant: 'Zomato',
          category: 'Food & Dining',
          paymentMethod: 'UPI',
          bankName: 'ICICI',
          upiRef: '998877665544',
          note: 'Lunch with team',
          parseSource: 'manual',
        ),
      );

      final csv = repo.exportCsv();
      expect(csv, contains(',Zomato,Food & Dining,'));
      expect(csv, isNot(contains("'Zomato")));
      expect(csv, isNot(contains("'ICICI")));
    });
  });

  group('_ExprParser magnitude cap', () {
    test('rejects expressions exceeding 1e11 INR (10,000 crore)', () {
      expect(evaluateAmountExpressionPaise('100000000000'), 10000000000000);
      expect(evaluateAmountExpressionPaise('100000000001'), isNull);
      expect(evaluateAmountExpressionPaise('999999999999'), isNull);
      expect(evaluateAmountExpressionPaise('100000000000*2'), isNull);
      expect(evaluateAmountExpressionPaise('100+200'), 30000);
    });
  });

  group('Platform & rules security static checks', () {
    test('firestore.rules enforces email verification and explicit allowlist', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules, isNot(contains('/users/{userId}/{document=**}')));
      expect(rules, contains("request.auth.token.firebase.sign_in_provider != 'password'"));
      expect(rules, contains('request.auth.token.email_verified == true'));
      expect(rules, contains('match /users/{userId}'));
      for (final sub in [
        'transactions',
        'budgets',
        'splits',
        'accounts',
        'smart_rules',
        'upcoming_mandates',
      ]) {
        expect(rules, contains('match /$sub/{docId}'));
      }
      expect(rules, contains('allow read, write: if false;'));
    });

    test('AndroidManifest disables backup', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('android:allowBackup="false"'));
    });

    test('MainActivity restricts openExternalUrl to https:// only', () {
      final kt = File(
        'android/app/src/main/kotlin/app/kharchalens/MainActivity.kt',
      ).readAsStringSync();
      expect(kt, contains('url.startsWith("https://")'));
      expect(kt, isNot(contains('http://')));
    });

    test('build.gradle.kts enables R8 minification and resource shrinking', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('isShrinkResources = true'));
      expect(gradle, contains('proguard-rules.pro'));
    });

    test('web/index.html defines strict Content-Security-Policy', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('http-equiv="Content-Security-Policy"'));
      expect(html, contains("object-src 'none'"));
      expect(html, contains("base-uri 'self'"));
      expect(html, contains('script-src'));
      expect(html, contains('connect-src'));
      expect(html, contains('frame-src'));
      expect(html, contains('style-src'));
      expect(html, contains('img-src'));
    });
  });
}
