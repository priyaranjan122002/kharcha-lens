/// Core barrel exports for KharchaLens core.
///
/// Re-exports the public money parsing API. Additional core modules
/// (`categorize`, `dedupe`, `dlt`, `engine`, `filter`, `non_transaction`,
/// `parser`, `recurring`, `rules`, `split`) can be exported here as they are
/// translated.
library;

export 'money.dart' show parseAmountPaise;
