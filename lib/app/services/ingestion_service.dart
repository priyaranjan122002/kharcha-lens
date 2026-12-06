import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../core/categorize.dart' as kc_cat;
import '../../core/dedupe.dart' as kc_dedupe;
import '../../core/engine.dart' as kc_engine;
import '../../core/parser.dart' as kc_parser;
import '../../core/rules.dart' as kc_rules;
import '../data/repositories/transaction_repository.dart';
import '../engine/unified_engine.dart';
import '../engine/unified_models.dart';
import 'p2p_contact_resolver.dart';

/// Outcome of ingesting a single SMS or push notification into KharchaLens.
sealed class IngestionOutcome {
  const IngestionOutcome();

  const factory IngestionOutcome.inserted(String txId) = IngestionInserted;
  const factory IngestionOutcome.backfilled(String txId) = IngestionBackfilled;

  static const IngestionOutcome mandate = IngestionMandate();
  static const IngestionOutcome balanceUpdated = IngestionBalanceUpdated();
  static const IngestionOutcome duplicate = IngestionDuplicate();
  static const IngestionOutcome ignored = IngestionIgnored();
}

final class IngestionInserted extends IngestionOutcome {
  final String txId;
  const IngestionInserted(this.txId);

  @override
  bool operator ==(Object other) =>
      other is IngestionInserted && other.txId == txId;

  @override
  int get hashCode => Object.hash(IngestionInserted, txId);
}

final class IngestionBackfilled extends IngestionOutcome {
  final String txId;
  const IngestionBackfilled(this.txId);

  @override
  bool operator ==(Object other) =>
      other is IngestionBackfilled && other.txId == txId;

  @override
  int get hashCode => Object.hash(IngestionBackfilled, txId);
}

final class IngestionMandate extends IngestionOutcome {
  const IngestionMandate();
}

final class IngestionBalanceUpdated extends IngestionOutcome {
  const IngestionBalanceUpdated();
}

final class IngestionDuplicate extends IngestionOutcome {
  const IngestionDuplicate();
}

final class IngestionIgnored extends IngestionOutcome {
  const IngestionIgnored();
}

/// Summary counts produced by [IngestionService.ingestBatch].
class BatchIngestionReport {
  final int inserted;
  final int backfilled;
  final int mandates;
  final int duplicates;
  final int ignored;
  final int balanceUpdates;

  const BatchIngestionReport({
    this.inserted = 0,
    this.backfilled = 0,
    this.mandates = 0,
    this.duplicates = 0,
    this.ignored = 0,
    this.balanceUpdates = 0,
  });

  int get totalProcessed =>
      inserted + backfilled + mandates + duplicates + ignored + balanceUpdates;
}

/// Coordinates parsing, deduplication, persistence, manual entry, and rule
/// learning between [UnifiedTransactionEngine] and [TransactionRepository].
class IngestionService {
  final UnifiedTransactionEngine _engine;
  final TransactionRepository _repo;
  final Uuid _uuid;
  final P2pContactResolver? _contactResolver;
  Future<void> _ingestQueue = Future<void>.value();

  IngestionService(
    this._engine,
    this._repo, {
    Uuid uuid = const Uuid(),
    P2pContactResolver? contactResolver,
  })  : _uuid = uuid,
        _contactResolver = contactResolver;

  /// Parses a single SMS or push notification without mutating local storage.
  ///
  /// Uses live `SmartRule`s and `CategoryRule`s from [TransactionRepository]
  /// so UI screens (such as Paste SMS preview) show the exact parsed output.
  Future<UnifiedParseResult?> previewMessage({
    required String body,
    required String sender,
    required int timestampMs,
  }) async {
    final smartRules = _loadSmartRules();
    final (categoryRules, categoryNames) = _loadCategoryRules();

    return _engine.parseMessageAsync(
      body: body,
      sender: sender,
      timestampMs: timestampMs,
      smartRules: smartRules,
      categoryRules: categoryRules,
      categoryNames: categoryNames,
      contactResolver: _contactResolver,
    );
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _ingestQueue = _ingestQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  /// Parses and ingests a single SMS or push notification into local storage.
  Future<IngestionOutcome> ingestMessage({
    required String body,
    required String sender,
    required int timestampMs,
  }) =>
      _synchronized(
        () => _ingestMessageUnlocked(
          body: body,
          sender: sender,
          timestampMs: timestampMs,
        ),
      );

  Future<IngestionOutcome> _ingestMessageUnlocked({
    required String body,
    required String sender,
    required int timestampMs,
  }) async {
    final result = await previewMessage(
      body: body,
      sender: sender,
      timestampMs: timestampMs,
    );

    if (result == null) {
      return IngestionOutcome.ignored;
    }

    switch (result) {
      case MandateResult(:final mandate):
        final umn = mandate.umn?.trim();
        final id = (umn != null && umn.isNotEmpty)
            ? 'mandate_$umn'
            : _uuid.v4();
        _repo.upsertMandate(
          UpcomingMandateRecord(
            id: id,
            merchant: mandate.merchant,
            amountPaise: mandate.amountPaise,
            dueDateText: mandate.nextDeductionDate,
            bankName: mandate.bankName.isEmpty ? null : mandate.bankName,
            upiRef: umn,
            rawBody: mandate.rawBody,
            detectedAtMs: mandate.timestampMs,
          ),
        );
        return IngestionOutcome.mandate;

      case BalanceSnapshotResult(:final snapshot):
        _repo.upsertAccountBalance(
          bankName: snapshot.bankName,
          accountLast4: snapshot.accountLast4,
          balancePaise: snapshot.balancePaise,
          updatedAtMs: snapshot.timestampMs,
        );
        return IngestionOutcome.balanceUpdated;

      case CandidateResult(:final candidate):
        final recentRows = _repo.getRecentExistingRows(
          candidate.timestampMs,
          kc_dedupe.windowMs,
          candidate.upiRef,
        );
        final decision = _engine.evaluateCapture(
          candidate: candidate,
          recentRows: recentRows,
        );

        switch (decision) {
          case kc_dedupe.Insert():
            final txId = _uuid.v4();
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            _repo.insertTransaction(
              TransactionRecord(
                id: txId,
                amountPaise: candidate.amountPaise,
                isIncome: candidate.isIncome,
                ledgerType: candidate.ledgerType.name,
                merchant: candidate.merchant,
                rawMerchant: candidate.rawMerchant ?? candidate.merchant,
                category: candidate.category,
                upiRef: candidate.upiRef,
                accountLast4: candidate.accountLast4,
                bankName: candidate.bankName,
                balancePaise: candidate.balancePaise,
                paymentMethod: candidate.paymentMethod ?? 'UPI',
                note: candidate.note,
                rawBody: candidate.rawBody,
                sender: candidate.sender,
                timestampMs: candidate.timestampMs,
                contentHash: candidate.contentHash,
                parseSource: candidate.parseSource.name,
                needsReview: candidate.needsReview,
                isRefund: candidate.isRefund,
                createdAtMs: nowMs,
              ),
            );
            return IngestionOutcome.inserted(txId);

          case kc_dedupe.Skip(backfillRef: true):
            final target = _findBackfillTarget(candidate);
            if (target == null) {
              return IngestionOutcome.duplicate;
            }
            _repo.backfillTransaction(
              target.id,
              upiRef: candidate.upiRef,
              balancePaise: candidate.balancePaise,
              bankName: candidate.bankName,
              accountLast4: candidate.accountLast4,
            );
            return IngestionOutcome.backfilled(target.id);

          case kc_dedupe.Skip(backfillRef: false):
            return IngestionOutcome.duplicate;
        }
    }
  }

  /// Processes a batch of messages sequentially through [ingestMessage].
  Future<BatchIngestionReport> ingestBatch(
    List<({String body, String sender, int timestampMs})> messages,
  ) async {
    var inserted = 0;
    var backfilled = 0;
    var mandates = 0;
    var duplicates = 0;
    var ignored = 0;
    var balanceUpdates = 0;

    for (final msg in messages) {
      final outcome = await ingestMessage(
        body: msg.body,
        sender: msg.sender,
        timestampMs: msg.timestampMs,
      );
      switch (outcome) {
        case IngestionInserted():
          inserted++;
        case IngestionBackfilled():
          backfilled++;
        case IngestionMandate():
          mandates++;
        case IngestionDuplicate():
          duplicates++;
        case IngestionIgnored():
          ignored++;
        case IngestionBalanceUpdated():
          balanceUpdates++;
      }
    }

    return BatchIngestionReport(
      inserted: inserted,
      backfilled: backfilled,
      mandates: mandates,
      duplicates: duplicates,
      ignored: ignored,
      balanceUpdates: balanceUpdates,
    );
  }

  /// Inserts a user-entered manual transaction (`ParseSource.manual`).
  Future<String> addManualTransaction({
    required int amountPaise,
    required String merchant,
    required String category,
    bool isIncome = false,
    LedgerType? ledgerType,
    String paymentMethod = 'UPI',
    String? bankName,
    String? accountLast4,
    String? note,
    int? timestampMs,
  }) async {
    final cleanMerchant = merchant.trim().isEmpty ? 'Unknown' : merchant.trim();
    final effectiveTimestamp =
        timestampMs ?? DateTime.now().millisecondsSinceEpoch;
    final effectiveLedger =
        ledgerType ?? (isIncome ? LedgerType.income : LedgerType.expense);
    final hash = kc_engine.contentHash(
      kc_parser.ParsedPayment(
        amountPaise: amountPaise,
        merchant: cleanMerchant,
        isIncome: isIncome,
      ),
    );
    final txId = _uuid.v4();

    _repo.insertTransaction(
      TransactionRecord(
        id: txId,
        amountPaise: amountPaise,
        isIncome: isIncome,
        ledgerType: effectiveLedger.name,
        merchant: cleanMerchant,
        rawMerchant: cleanMerchant,
        category: category.trim().isEmpty ? 'Uncategorized' : category.trim(),
        bankName: bankName?.trim().isEmpty ?? true ? null : bankName!.trim(),
        accountLast4:
            accountLast4?.trim().isEmpty ?? true ? null : accountLast4!.trim(),
        paymentMethod: paymentMethod,
        note: note?.trim().isEmpty ?? true ? null : note!.trim(),
        timestampMs: effectiveTimestamp,
        contentHash: hash,
        parseSource: ParseSource.manual.name,
        needsReview: false,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    return txId;
  }

  /// Updates [txId]'s category (and optionally normalized merchant), persists a
  /// `learned` category rule, optionally creates a [SmartRuleRecord], and when
  /// [applyRetroactively] is `true`, updates other uncategorized or
  /// `needsReview` transactions matching the same normalized merchant.
  Future<void> learnCategoryAndRule({
    required String txId,
    required String rawMerchant,
    required String newCategory,
    String? normalizedMerchant,
    bool createSmartRule = false,
    bool applyRetroactively = true,
  }) async {
    final existing = _repo.getTransactionById(txId);
    final cleanNormalized = normalizedMerchant?.trim();
    final effectiveMerchant =
        (cleanNormalized != null && cleanNormalized.isNotEmpty)
            ? cleanNormalized
            : null;
    if (existing != null) {
      _repo.updateTransaction(
        existing.copyWith(
          category: newCategory,
          merchant: effectiveMerchant ?? existing.merchant,
          needsReview: false,
        ),
      );
    }

    final pattern = rawMerchant.trim();
    if (pattern.isNotEmpty) {
      final targetNorm = kc_cat.normalizeMerchant(pattern);
      final normKey = targetNorm.replaceAll(' ', '_');
      final ruleId = normKey.isEmpty ? 'learned_${_uuid.v4()}' : 'learned_$normKey';
      _repo.upsertLearnedRule(
        id: ruleId,
        pattern: pattern,
        category: newCategory,
        priority: 100,
      );

      if (createSmartRule) {
        final smartId =
            normKey.isEmpty ? 'smart_${_uuid.v4()}' : 'smart_$normKey';
        _repo.upsertSmartRule(
          SmartRuleRecord(
            id: smartId,
            conditionType: 'contains',
            pattern: pattern,
            normalizedMerchant: effectiveMerchant,
            category: newCategory,
            priority: 100,
            createdAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }

      if (applyRetroactively && targetNorm.isNotEmpty) {
        final effectiveNorm = effectiveMerchant != null
            ? kc_cat.normalizeMerchant(effectiveMerchant)
            : null;
        for (final row in _repo.listTransactions()) {
          if (row.id == txId) continue;
          if (row.category != 'Uncategorized' && !row.needsReview) continue;

          final rowRawNorm =
              kc_cat.normalizeMerchant(row.rawMerchant ?? row.merchant);
          final rowMerchantNorm = kc_cat.normalizeMerchant(row.merchant);
          final matches = rowRawNorm == targetNorm ||
              rowMerchantNorm == targetNorm ||
              (effectiveNorm != null &&
                  effectiveNorm.isNotEmpty &&
                  rowMerchantNorm == effectiveNorm);
          if (matches) {
            _repo.updateTransaction(
              row.copyWith(
                category: newCategory,
                merchant: effectiveMerchant ?? row.merchant,
                needsReview: false,
              ),
            );
          }
        }
      }
    }
  }

  List<kc_rules.SmartRule> _loadSmartRules() {
    return _repo.listSmartRules().map((r) {
      final condition = switch (r.conditionType.toLowerCase()) {
        'starts_with' || 'startswith' => kc_rules.StartsWithCondition(r.pattern),
        'exact' => kc_rules.ExactCondition(r.pattern),
        _ => kc_rules.ContainsCondition(r.pattern),
      };
      return kc_rules.SmartRule(
        id: r.id,
        condition: condition,
        category: r.category,
        normalizedMerchant: r.normalizedMerchant,
        priority: r.priority,
      );
    }).toList();
  }

  (List<kc_cat.Rule>, Map<int, String>) _loadCategoryRules() {
    final records = _repo.listCategoryRules();
    final nameToId = <String, int>{};
    final idToName = <int, String>{};
    var nextId = 1;

    final rules = <kc_cat.Rule>[];
    for (final rec in records) {
      final catId = nameToId.putIfAbsent(rec.category, () {
        final id = nextId++;
        idToName[id] = rec.category;
        return id;
      });
      rules.add(
        kc_cat.Rule(
          pattern: rec.pattern,
          ruleType: rec.ruleType,
          categoryId: catId,
        ),
      );
    }
    return (rules, idToName);
  }

  TransactionRecord? _findBackfillTarget(UnifiedCandidate candidate) {
    final nearby = _repo.listTransactions(
      startMs: candidate.timestampMs - kc_dedupe.windowMs,
      endMs: candidate.timestampMs + kc_dedupe.windowMs,
    );
    for (final row in nearby) {
      final hasNoRef = row.upiRef == null || row.upiRef!.trim().isEmpty;
      if (!hasNoRef) continue;
      if (row.contentHash == candidate.contentHash ||
          (row.amountPaise == candidate.amountPaise &&
              row.isIncome == candidate.isIncome)) {
        return row;
      }
    }
    return null;
  }
}
