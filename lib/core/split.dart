import 'dart:math' as math;

/// Splits `totalPaisa` across `count` people so the parts sum EXACTLY to total.
/// Counts <= 0 or > 10,000 return empty.
List<int> splitBillPaisa(int totalPaisa, int count) {
  if (count <= 0 || count > 10000) {
    return [];
  }
  if (count == 1) {
    return [totalPaisa];
  }
  final rem = totalPaisa % count;
  final base = (totalPaisa - rem) ~/ count;
  return List<int>.generate(
    count,
    (i) => base + (i < rem ? 1 : 0),
  );
}

/// A simplified debt transfer from debtor to creditor.
class DebtSettlement {
  final String debtor;
  final String creditor;
  final int amountPaise;

  const DebtSettlement({
    required this.debtor,
    required this.creditor,
    required this.amountPaise,
  });

  @override
  bool operator ==(Object other) =>
      other is DebtSettlement &&
      other.debtor == debtor &&
      other.creditor == creditor &&
      other.amountPaise == amountPaise;

  @override
  int get hashCode => Object.hash(debtor, creditor, amountPaise);

  @override
  String toString() =>
      'DebtSettlement(debtor: $debtor, creditor: $creditor, amountPaise: $amountPaise)';
}

/// Simplifies bilateral debts into at most N - 1 net transfers using greedy min-cash-flow.
/// Takes a list of `(participantName, netBalancePaise)` where positive is owed money
/// (creditor) and negative owes money (debtor).
///
/// Returns empty if total net balances don't sum to 0 (conservation of money) or if count is 0.
List<DebtSettlement> simplifyDebts(List<(String, int)> balances) {
  if (balances.isEmpty) {
    return [];
  }

  var sum = 0;
  for (final (_, b) in balances) {
    sum += b;
  }
  if (sum != 0) {
    return [];
  }

  final debtors = <(String, int)>[];
  final creditors = <(String, int)>[];
  for (final (name, b) in balances) {
    if (b < 0) {
      debtors.add((name, -b));
    } else if (b > 0) {
      creditors.add((name, b));
    }
  }

  final settlements = <DebtSettlement>[];

  while (debtors.isNotEmpty && creditors.isNotEmpty) {
    debtors.sort((a, b) => b.$2.compareTo(a.$2));
    creditors.sort((a, b) => b.$2.compareTo(a.$2));

    final (debtorName, debt) = debtors.removeAt(0);
    final (creditorName, credit) = creditors.removeAt(0);

    final settleAmount = math.min(debt, credit);
    settlements.add(
      DebtSettlement(
        debtor: debtorName,
        creditor: creditorName,
        amountPaise: settleAmount,
      ),
    );

    if (debt > settleAmount) {
      debtors.add((debtorName, debt - settleAmount));
    } else if (credit > settleAmount) {
      creditors.add((creditorName, credit - settleAmount));
    }
  }

  return settlements;
}
