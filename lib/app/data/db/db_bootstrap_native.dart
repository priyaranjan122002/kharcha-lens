import '../repositories/sqlite_transaction_repository.dart';
import '../repositories/transaction_repository.dart';
import 'kharchalens_database.dart';

/// Opens the native SQLite database and returns a [SqliteTransactionRepository].
Future<TransactionRepository> openDefaultRepository() async {
  final db = await KharchaLensDatabase.openDefault();
  return SqliteTransactionRepository(db);
}

/// Wraps an already-opened [KharchaLensDatabase] (used by tests overriding
/// `databaseProvider`) into a [SqliteTransactionRepository].
TransactionRepository repositoryFromDatabase(Object db) {
  if (db is KharchaLensDatabase) {
    return SqliteTransactionRepository(db);
  }
  throw ArgumentError.value(db, 'db', 'Expected a KharchaLensDatabase');
}
