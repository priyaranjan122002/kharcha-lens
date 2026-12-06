import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/engine/unified_engine.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/app/services/native_capture_bridge.dart';
import 'package:kharcha_lens/app/services/p2p_contact_resolver.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P2pContactResolver.extractPhoneFromVpa', () {
    test('detects phone-number VPAs in various Indian UPI formats', () {
      expect(
        P2pContactResolver.extractPhoneFromVpa('9876543210@paytm'),
        '9876543210',
      );
      expect(
        P2pContactResolver.extractPhoneFromVpa('919876543210@ybl'),
        '9876543210',
      );
      expect(
        P2pContactResolver.extractPhoneFromVpa('+919876543210@okicici'),
        '9876543210',
      );
      expect(
        P2pContactResolver.extractPhoneFromVpa('UPI-9876543210@okaxis'),
        '9876543210',
      );
      expect(
        P2pContactResolver.extractPhoneFromVpa('upi/919876543210@ibl'),
        '9876543210',
      );
      expect(
        P2pContactResolver.extractPhoneFromVpa('09876543210@okhdfcbank'),
        '9876543210',
      );
    });

    test('detects bare Indian mobile numbers and ignores non-phone merchants',
        () {
      expect(
        P2pContactResolver.extractPhoneFromVpa('9876543210'),
        '9876543210',
      );
      expect(
        P2pContactResolver.extractPhoneFromVpa('+91 9876543210'),
        '9876543210',
      );
      expect(P2pContactResolver.extractPhoneFromVpa('swiggy@ybl'), isNull);
      expect(P2pContactResolver.extractPhoneFromVpa('ZOMATO'), isNull);
      expect(
        P2pContactResolver.extractPhoneFromVpa('paytmqr28100505@paytm'),
        isNull,
      );
      expect(P2pContactResolver.extractPhoneFromVpa('1234567890@ybl'), isNull);
    });
  });

  group('P2pContactResolver lookup & caching', () {
    test('resolves from offline contact map with normalized phone keys',
        () async {
      final resolver = P2pContactResolver(
        offlineContacts: const {
          '+91 98765-43210': 'Rahul Sharma',
          '9123456789': 'Priya Verma',
        },
        useMethodChannel: false,
      );

      expect(resolver.resolveSync('9876543210@paytm'), 'Rahul Sharma');
      expect(await resolver.resolve('UPI-919876543210@okaxis'), 'Rahul Sharma');
      expect(await resolver.resolve('9123456789@ybl'), 'Priya Verma');
      expect(await resolver.resolve('9999999999@paytm'), isNull);
    });

    test('calls nativeLookup once and caches result', () async {
      var calls = 0;
      final resolver = P2pContactResolver(
        nativeLookup: (phone) async {
          calls++;
          return phone == '9876543210' ? 'Amit Patel' : null;
        },
      );

      expect(await resolver.resolve('9876543210@paytm'), 'Amit Patel');
      expect(await resolver.resolve('UPI-919876543210@okaxis'), 'Amit Patel');
      expect(calls, 1);
      expect(resolver.resolveSync('9876543210@ybl'), 'Amit Patel');
    });

    test('resolves via MethodChannel(com.kharchalens/capture) on Android',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel(P2pContactResolver.channelName);

      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'resolveContact') {
          final args = call.arguments as Map<Object?, Object?>;
          if (args['phone'] == '9876543210') {
            return 'Neha Gupta';
          }
        }
        return null;
      });

      try {
        final resolver = P2pContactResolver();
        final resolved = await resolver.resolve('UPI-9876543210@okaxis');
        expect(resolved, 'Neha Gupta');
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('Engine & IngestionService integration', () {
    late KharchaLensDatabase db;
    late SqliteTransactionRepository repo;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    test('UnifiedTransactionEngine resolves phone VPA synchronously & async',
        () async {
      final resolver = P2pContactResolver(
        offlineContacts: const {'9876543210': 'Kiran Deshmukh'},
        useMethodChannel: false,
      );
      final engine = UnifiedTransactionEngine(contactResolver: resolver);
      final ts = DateTime(2026, 12, 5, 14, 0).millisecondsSinceEpoch;

      final syncResult = engine.parseMessage(
        body:
            'Sent Rs.500.00 From HDFC Bank A/C *1234 To 9876543210@paytm On 05/12/26 Ref 512345678901',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(syncResult, isA<CandidateResult>());
      final candidate = (syncResult as CandidateResult).candidate;
      expect(candidate.merchant, 'Kiran Deshmukh');
      expect(candidate.needsReview, isFalse);
    });

    test('IngestionService resolves phone VPA via async nativeLookup',
        () async {
      final resolver = P2pContactResolver(
        nativeLookup: (phone) async =>
            phone == '9876543210' ? 'Suresh Raina' : null,
      );
      final engine = UnifiedTransactionEngine();
      final service = IngestionService(
        engine,
        repo,
        contactResolver: resolver,
      );
      final ts = DateTime(2026, 12, 5, 15, 0).millisecondsSinceEpoch;

      final outcome = await service.ingestMessage(
        body:
            'Sent Rs.750.00 From HDFC Bank A/C *1234 To 919876543210@ybl On 05/12/26 Ref 612345678902',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(outcome, isA<IngestionInserted>());
      final txns = repo.listTransactions();
      expect(txns, hasLength(1));
      expect(txns.first.merchant, 'Suresh Raina');
      expect(txns.first.needsReview, isFalse);
    });
  });

  group('NativeCaptureBridge', () {
    test('gracefully no-ops on non-Android platforms', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final bridge = NativeCaptureBridge();
        expect(await bridge.isNotificationAccessEnabled(), isFalse);
        expect(await bridge.openNotificationAccessSettings(), isFalse);
        expect(await bridge.hasSmsPermission(), isFalse);
        expect(await bridge.requestSmsPermission(), isFalse);
        expect(await bridge.readSmsBacklog(), isEmpty);
        expect(await bridge.isBiometricAvailable(), isFalse);
        expect(await bridge.authenticate(), isFalse);
        expect(await bridge.captureEvents.isEmpty, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('readSmsBacklog feeds into IngestionService.ingestBatch on Android',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel(NativeCaptureBridge.captureChannelName);

      final ts = DateTime(2026, 12, 5, 16, 0).millisecondsSinceEpoch;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'hasSmsPermission':
            return true;
          case 'isNotificationAccessEnabled':
            return true;
          case 'readSmsBacklog':
            return <Map<String, Object?>>[
              {
                'body':
                    'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 723829102812',
                'sender': 'AD-HDFCBK-S',
                'timestampMs': ts,
                'source': 'sms',
              },
              {
                'body': 'Your OTP for login is 482910. Do not share.',
                'sender': 'AD-HDFCBK-S',
                'timestampMs': ts + 1000,
                'source': 'sms',
              },
            ];
          default:
            return null;
        }
      });

      final db = KharchaLensDatabase.inMemory();
      final repo = SqliteTransactionRepository(db);
      try {
        final bridge = NativeCaptureBridge();
        final ingestion = IngestionService(UnifiedTransactionEngine(), repo);

        expect(await bridge.hasSmsPermission(), isTrue);
        expect(await bridge.isNotificationAccessEnabled(), isTrue);

        final report = await bridge.reparseSmsBacklog(ingestion);
        expect(report.inserted, 1);
        expect(report.ignored, 1);
        expect(repo.listTransactions(), hasLength(1));
        expect(repo.listTransactions().first.merchant, 'ZOMATO');
      } finally {
        repo.dispose();
        db.close();
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
