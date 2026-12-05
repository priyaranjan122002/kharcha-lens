import '../repositories/in_memory_transaction_repository.dart';
import '../repositories/transaction_repository.dart';

/// Opens the in-memory repository on Flutter Web (where `dart:ffi` / `sqlite3`
/// are unavailable).
Future<TransactionRepository> openDefaultRepository() async {
  return InMemoryTransactionRepository();
}

/// Not supported on Web because [KharchaLensDatabase] requires `dart:ffi`.
TransactionRepository repositoryFromDatabase(Object db) {
  throw UnsupportedError(
    'SQLite KharchaLensDatabase is not supported on Flutter Web.',
  );
}
